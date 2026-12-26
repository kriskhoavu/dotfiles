#!/bin/bash
# Agents hub for Ctrl+Cmd+A (hub.sh): a tmux session listing every running
# claude/opencode/codex session on the left, with a live view of the one under
# the cursor on the right. The view is a tmux client on a grouped session
# (_av_<session>): same windows, own current window, so the real client never
# moves. Agents outside tmux are not listed. Closing goes back to the session
# you came from and removes the grouped sessions.
#
# Agents are found by walking each pane's process tree; status comes from the
# agents' own hooks, written to $STATE_DIR/<agent pid>.json (see agents/).
#
# Traps, each the cause of a bug once:
#  - Neovim 0.12 detaches its server (`nvim --embed`, ppid 1); nvim_edges()
#    asks each server for its TUI pid so the walk can continue through it.
#  - `ps -o comm=` is the resolved path, and claude resolves to
#    .../claude/versions/<ver>. Adding `args=` truncates comm to 16 chars.
#  - tmux prints a tab in -F output as "_"; formats here use |.
#  - With grouped sessions `display-message -c` reports the wrong session.
#  - Hooks must never print: Claude reads their stdout as a decision.
#
# Usage: ai-sessions.sh [-n] list [compact]|hub|view <keyfile>|show <key>|hook-claude|hook-codex|gc
# Keys: tmux:<pane_id>:<agent_pid>

set -uo pipefail

# Hooks come with a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin:$PATH"

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/ai-sessions"
VIEW_PREFIX=_av_               # grouped sessions that back the hub's view
LIST_PERCENT=22
REFRESH=3                      # seconds between list refreshes in the hub

DRY=0
[[ ${1:-} == "-n" ]] && { DRY=1; shift; }
cmd=${1:-hub}
shift || true

# ── agent matching ───────────────────────────────────────────────────────────

# agent_of <executable path> → claude|opencode|codex. Mirrored in walk_tree().
agent_of() {
    local p=$1 b=${1##*/}
    case $p in
        *"Application Support/Claude/claude-code/"*|*"ChatGPT.app"*) return 1 ;;
        */.local/share/claude/versions/*) echo claude; return 0 ;;
    esac
    case $b in
        claude|opencode|codex) echo "$b"; return 0 ;;
    esac
    return 1
}

# ── state registry ───────────────────────────────────────────────────────────

gc_state() {
    local f pid now
    [[ -d $STATE_DIR ]] || return 0
    now=$(date +%s)
    for f in "$STATE_DIR"/*.json; do
        [[ -e $f ]] || continue
        pid=${f##*/}; pid=${pid%.json}
        if ! kill -0 "$pid" 2>/dev/null; then rm -f "$f"; continue; fi
        # pids get reused; a day-old entry is stale
        if (( now - $(jq -r '.ts // 0' "$f" 2>/dev/null || echo 0) > 86400 )); then rm -f "$f"; fi
    done
}

# state_write <pid> <agent> <status> <cwd> <session_id>
state_write() {
    local pid=$1 agent=$2 status=$3 cwd=$4 sid=$5 tmp
    mkdir -p "$STATE_DIR"
    tmp=$(mktemp "$STATE_DIR/.$pid.XXXXXX") || return 1
    jq -nc --arg a "$agent" --arg s "$status" --arg c "$cwd" --arg i "$sid" \
        '{agent:$a, status:$s, ts:(now|floor), cwd:$c, session_id:$i}' > "$tmp" \
        && mv -f "$tmp" "$STATE_DIR/$pid.json"
}

# The agent is an ancestor of the hook.
agent_pid_of_caller() {
    local pid=$PPID comm i
    for i in 1 2 3 4 5 6 7 8 9 10; do
        [[ $pid -le 1 ]] && break
        comm=$(ps -o comm= -p "$pid" 2>/dev/null) || break
        if agent_of "$comm" >/dev/null; then echo "$pid"; return 0; fi
        pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ') || break
    done
    return 1
}

# Claude/Codex hook event on stdin → status file.
hook_from_stdin() {
    local agent=$1 json ev note status cwd sid pid
    json=$(cat)
    pid=$(agent_pid_of_caller) || exit 0
    # One jq per hook, not four: this runs on every tool call. \x1f, not a
    # tab, so an empty field does not collapse into the next.
    IFS=$'\x1f' read -r ev note cwd sid < <(jq -r '[.hook_event_name, (.notification_type // .matcher // .message), .cwd, .session_id]
        | map(. // "" | tostring | gsub("[\u001f\n]"; " ")) | join("\u001f")' <<<"$json")
    case $ev in
        SessionEnd)                              rm -f "$STATE_DIR/$pid.json"; exit 0 ;;
        SessionStart|Stop|Interrupt)             status=idle ;;
        UserPromptSubmit|PreToolUse|PostToolUse) status=working ;;
        PermissionRequest)                       status=blocked ;;
        Notification)
            case $note in
                *permission*|*needs_input*|*elicitation*) status=blocked ;;
                *agent_completed*)                        status=done ;;
                *idle*)                                   status=idle ;;
                *)                                        exit 0 ;;
            esac ;;
        *) exit 0 ;;
    esac
    state_write "$pid" "$agent" "$status" "$cwd" "$sid"
    exit 0
}

# ── discovery ────────────────────────────────────────────────────────────────

# walk_tree <roots> <edges>. roots: kind\tid\tpid per pane. edges: extra parent
# links. Prints kind\tid\tagent_pid\tagent\tpids, pids being the agent and
# its descendants (a status file may belong to a forked child).
walk_tree() {
    local roots=$1 edges=$2
    ps -axo pid=,ppid=,comm= | awk -v roots="$roots" -v edges="$edges" '
    function agent_of(c,   n, parts, b) {
        if (c ~ /Application Support\/Claude\/claude-code\// || c ~ /ChatGPT\.app/) return ""
        if (c ~ /\/\.local\/share\/claude\/versions\//) return "claude"
        n = split(c, parts, "/"); b = parts[n]
        if (b == "claude" || b == "opencode" || b == "codex") return b
        return ""
    }
    function descendants(pid,   n, kids, i, out) {
        n = split(children[pid], kids, " ")
        out = ""
        for (i = 1; i <= n; i++) out = out "," kids[i] descendants(kids[i])
        return out
    }
    function walk(kind, id, pid,   a, n, kids, i) {
        a = agent_of(cm[pid])
        if (a != "") { print kind "\t" id "\t" pid "\t" a "\t" pid descendants(pid); return }
        n = split(children[pid], kids, " ")
        for (i = 1; i <= n; i++) walk(kind, id, kids[i])
    }
    BEGIN {
        FS = "\t"
        while ((getline l < roots) > 0) {
            split(l, r, "\t"); nr++
            rk[nr] = r[1]; ri[nr] = r[2]; rp[nr] = r[3]
        }
        while ((getline l < edges) > 0) { split(l, e, " "); adopt[e[1]] = e[2] }
        FS = " "
    }
    {
        line = $0; sub(/^ +/, "", line)
        match(line, /^[0-9]+ +[0-9]+ +/)
        pid = $1; ppid = (pid in adopt) ? adopt[pid] : $2
        cm[pid] = substr(line, RLENGTH + 1)
        children[ppid] = children[ppid] " " pid
    }
    END {
        for (i = 1; i <= nr; i++) walk(rk[i], ri[i], rp[i])
    }'
}

short_path() {
    local rel=${1#"$HOME"} leaf parent
    rel=${rel#/}
    [[ -z $rel ]] && { echo "~"; return; }
    if [[ $rel == */* ]]; then
        leaf=${rel##*/}; parent=${rel%/*}; parent=${parent##*/}
        echo "$parent/$leaf"
    else
        echo "~/$rel"
    fi
}

# COMPACT=1 is the narrow hub row.
format_row() {
    local status=$1 agent=$2 cwd=$3 branch=$4 loc=$5 c
    case $status in
        blocked) c=$'\e[31m' ;; working) c=$'\e[33m' ;; idle) c=$'\e[90m' ;; done) c=$'\e[32m' ;; *) c=$'\e[2m' ;;
    esac
    if [[ ${COMPACT:-0} == 1 ]]; then
        printf '%s%s %-7s%s %-8s %s %s%s%s' \
            "$c" "●" "$status" $'\e[0m' "$agent" "$cwd" $'\e[2m' "$loc" $'\e[0m'
        return
    fi
    printf '%s%s %-8s%s · %-9s %-28s %s%-18s%s %s' \
        "$c" "●" "$status" $'\e[0m' "$agent" "$cwd" $'\e[36m' "$branch" $'\e[0m' "$loc"
}

# "<server pid> <tui pid>" for each detached nvim server, cached in
# $STATE_DIR/nvim-ui.map. The RPC is capped: a server in a prompt never answers.
nvim_edges() {
    local cache="$STATE_DIR/nvim-ui.map" pid tui sock keep=""
    mkdir -p "$STATE_DIR"; touch "$cache"
    while read -r pid; do
        tui=$(awk -v p="$pid" '$1 == p { print $2; exit }' "$cache")
        if [[ -z $tui ]] || ! kill -0 "$tui" 2>/dev/null; then
            sock=$(ls "${TMPDIR:-/tmp}/nvim.$USER"/*/"nvim.$pid.0" 2>/dev/null | head -1)
            [[ -z $sock ]] && continue
            tui=$(perl -e 'alarm 2; exec @ARGV' nvim --server "$sock" \
                --remote-expr 'nvim_get_chan_info(nvim_list_uis()[0].chan).client.attributes.pid' 2>/dev/null)
            [[ $tui =~ ^[0-9]+$ ]] || continue
        fi
        keep+="$pid $tui"$'\n'
    done < <(ps -axo pid=,ppid=,args= | awk '$2 == 1 && $3 ~ /nvim$/ && $4 == "--embed" { print $1 }')
    printf '%s' "$keep" | tee "$cache"
}

# key\tsortkey\tdisplay, blocked first.
list_agents() {
    local tmp roots tmuxp states edges
    tmp=$(mktemp -d) || exit 1
    roots=$tmp/roots; tmuxp=$tmp/tmux; states=$tmp/states; edges=$tmp/edges
    : > "$roots"; : > "$tmuxp"; : > "$states"
    gc_state
    nvim_edges > "$edges"

    if tmux info &>/dev/null; then
        # grouped _av_ sessions repeat the real windows
        tmux list-panes -a -F '#{pane_id}|#{session_name}:#{window_index}.#{pane_index}|#{pane_pid}|#{pane_current_path}' \
            | grep -v "^[^|]*|$VIEW_PREFIX" > "$tmuxp"
        while IFS='|' read -r id _ pid _; do
            printf 'tmux\t%s\t%s\n' "${id#%}" "$pid" >> "$roots"
        done < "$tmuxp"
    fi

    if (( DRY )); then
        echo "── roots ──"; cat "$roots"
        echo "── nvim server → tui ──"; cat "$edges"
        echo "── agents (kind id agent_pid agent pids) ──"
        walk_tree "$roots" "$edges"
        rm -rf "$tmp"; return
    fi

    # pid\tstatus\tcwd
    # One jq for every state file, not one each.
    jq -r '[(input_filename | sub(".*/"; "") | sub("\\.json$"; "")), .status // "unknown", .cwd // ""] | @tsv' \
        "$STATE_DIR"/*.json 2>/dev/null > "$states"

    local kind id apid agent pids status cwd hcwd branch loc sortk hit
    local -a rows=()
    while IFS=$'\t' read -r kind id apid agent pids; do
        status=unknown; hcwd=""
        hit=$(awk -F'\t' -v pids=",$pids," 'index(pids, "," $1 ",") { print; exit }' "$states")
        [[ -n $hit ]] && IFS=$'\t' read -r _ status hcwd <<<"$hit"
        IFS='|' read -r _ loc _ cwd < <(awk -F'|' -v id="%$id" '$1 == id' "$tmuxp")
        [[ -n $hcwd ]] && cwd=$hcwd
        branch=""   # the compact hub row has no branch column
        [[ ${COMPACT:-0} == 1 ]] || branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
        case $status in blocked) sortk=0 ;; working) sortk=1 ;; idle) sortk=2 ;; done) sortk=3 ;; *) sortk=4 ;; esac
        rows+=("$(printf '%s:%s:%s\t%s %s %s\t%s' "$kind" "$id" "$apid" "$sortk" "$agent" "$loc" \
            "$(format_row "$status" "$agent" "$(short_path "$cwd")" "$branch" "$loc")")")
    done < <(walk_tree "$roots" "$edges")
    rm -rf "$tmp"
    (( ${#rows[@]} )) && printf '%s\n' "${rows[@]}" | sort -t$'\t' -k2,2
}

# ── hub ──────────────────────────────────────────────────────────────────────

# The grouped session for a tmux pane, created on first use.
view_session() {
    local session view
    session=$(tmux display-message -p -t "%$1" '#{session_name}') || return 1
    session=${session#"$VIEW_PREFIX"}   # a shared pane may report the grouped session
    view="$VIEW_PREFIX$session"
    tmux has-session -t "=$view" 2>/dev/null || tmux new-session -d -t "$session" -s "$view" || return 1
    echo "$view"
}

# Put the agent under the cursor into the view pane. The viewer's client
# switches to that agent's grouped session.
show() {
    local key=$1 id view
    IFS=: read -r _ id _ <<<"$key"
    [[ -z ${AI_SESSIONS_VIEW_KEY:-} ]] && return 0
    printf '%s\n' "$key" > "$AI_SESSIONS_VIEW_KEY"
    view=$(view_session "$id") || return 1
    # current window is per session; active pane is shared, so left alone
    tmux select-window -t "$view:$(tmux display-message -p -t "%$id" '#{window_index}')"
    case $(client_session "$AI_SESSIONS_VIEW_TTY") in
        "$view") ;;
        "")      ;;   # view() attaches on its next pass
        *)       tmux switch-client -c "$AI_SESSIONS_VIEW_TTY" -t "$view" ;;
    esac
}

client_session() {
    tmux list-clients -F '#{client_tty}|#{client_session}' 2>/dev/null | awk -F'|' -v t="$1" '$1 == t { print $2; exit }'
}

# The right pane: a client on the grouped session of the agent in the key file.
view() {
    local keyfile=$1 id view
    while :; do
        IFS=: read -r _ id _ < "$keyfile"
        # env -u: tmux refuses to attach inside tmux
        view=$(view_session "$id") &&
            env -u TMUX tmux -S "${TMUX%%,*}" attach-session -t "=$view"
        printf '\e[H\e[2J'
        sleep 0.5
    done
}

# Reloads the list until fzf is gone.
ticker() {
    local port=$1
    while curl -s -o /dev/null -XPOST "localhost:$port" -d "reload($SELF list compact)"; do
        sleep "$REFRESH"
    done
}

kill_views() {
    local s
    for s in $(tmux list-sessions -F '#{session_name}' 2>/dev/null | grep "^$VIEW_PREFIX"); do
        tmux kill-session -t "=$s"
    done
}

hub_cleanup() {
    [[ -n ${AI_SESSIONS_VIEW_PANE:-} ]] && tmux kill-pane -t "$AI_SESSIONS_VIEW_PANE" 2>/dev/null
    rm -f "${AI_SESSIONS_VIEW_KEY:-}"
    kill_views
}

# Clients go back to where the hub was opened from.
leave() { "${SELF%/*}/hub.sh" leave "$(tmux display-message -p -t "$TMUX_PANE" '#{session_name}')"; }

# The list pane.
hub() {
    export COMPACT=1
    kill_views            # leftovers from a hub that died

    local rows
    rows=$("$SELF" list compact)
    if [[ -z $rows ]]; then
        printf '\n  no AI agent is running in any pane\n\n  press any key\n'
        read -r -n1 -s
        leave
        return
    fi

    export AI_SESSIONS_VIEW_KEY AI_SESSIONS_VIEW_PANE AI_SESSIONS_VIEW_TTY
    AI_SESSIONS_VIEW_KEY="$STATE_DIR/view.${TMUX_PANE#%}"
    printf '%s\n' "$rows" | head -1 | cut -f1 > "$AI_SESSIONS_VIEW_KEY"
    AI_SESSIONS_VIEW_PANE=$(tmux split-window -h -d -l "$((100 - LIST_PERCENT))%" -t "$TMUX_PANE" \
        -P -F '#{pane_id}' "$SELF" view "$AI_SESSIONS_VIEW_KEY")
    AI_SESSIONS_VIEW_TTY=$(tmux display-message -p -t "$AI_SESSIONS_VIEW_PANE" '#{pane_tty}')
    trap hub_cleanup EXIT HUP

    # fzf's own scheme is dark: its grey cursor row swallowed the dim status
    # text on the light ground. Light: ink on Ghostty's selection colour.
    local colors='header:dim'
    [[ $(cat "$HOME/.config/kris-theme" 2>/dev/null) == light ]] &&
        colors='light,bg+:#d3a184,fg+:#111110,hl:#5d2713,hl+:#5d2713,gutter:-1,pointer:#7a2318,prompt:#5d2713,header:#3d3d3c,info:#3d3d3c,separator:#bbb0a1'

    # --track: a refresh may reorder rows; the cursor stays on its agent
    printf '%s\n' "$rows" | fzf --ansi --delimiter $'\t' --with-nth 3.. --no-sort --track --layout reverse --info hidden \
        --prompt '› ' --header 'enter → agent · esc close' --listen 0 --color "$colors" \
        --bind "start:execute-silent(nohup $SELF ticker \$FZF_PORT >/dev/null 2>&1 &)+pos(1)" \
        --bind "focus:execute-silent($SELF show {1})" \
        --bind "enter:execute-silent($SELF enter)" \
        --bind "ctrl-r:reload($SELF list compact)" >/dev/null

    leave
}

case $cmd in
    list)        [[ ${1:-} == compact ]] && export COMPACT=1; list_agents ;;
    hub)         hub ;;
    view)        view "${1:?keyfile}" ;;
    show)        show "${1:?key}" ;;
    enter)       tmux select-pane -t "$AI_SESSIONS_VIEW_PANE" ;;
    ticker)      ticker "${1:?port}" ;;
    hook-claude) hook_from_stdin claude ;;
    hook-codex)  hook_from_stdin codex ;;
    gc)          gc_state ;;
    *) echo "usage: ai-sessions.sh [-n] list [compact]|hub|show <key>|hook-claude|hook-codex|gc" >&2; exit 2 ;;
esac
