#!/bin/bash
# Agents hub for Ctrl+Cmd+A (hub.sh): a tmux session listing every running
# claude/opencode/codex session on the left, with a live view of the one under
# the cursor on the right. The view is a tmux client on a grouped session
# (_av_<session>): same windows, own current window, so the real client never
# moves. Agents outside tmux are not listed. Closing goes back to the session
# you came from and removes the grouped sessions.
#
# Agents are found by walking each pane's process tree. Status comes from the
# agents' own hooks, written to $STATE_DIR/<agent pid>.json (see agents/).
# The hooks run this script on every agent event, so that path starts as few
# processes as it can. The list pane itself is in hub-common.sh.
#
# Traps, each the cause of a bug once:
#  - Neovim 0.12 detaches its server (`nvim --embed`, ppid 1). nvim_edges()
#    asks each server for its TUI pid so the walk can continue through it.
#  - `ps -o comm=` is the resolved path, and claude resolves to
#    .../claude/versions/<ver>. Adding `args=` truncates comm to 16 chars.
#  - tmux prints a tab in -F output as "_". Formats here use |.
#  - With grouped sessions `display-message -c` reports the wrong session.
#  - Hooks must never print: Claude reads their stdout as a decision.
#  - A hook killed between its temp file and the rename left the temp file
#    behind, 137 of them. Hooks now write the state file in one write.
#
# Usage: ai-sessions.sh [-n] list [compact]|hub|view <keyfile>|show <key>|hook-claude|hook-codex|gc
#        ai-sessions.sh stop|delete <key>       at once, no question
#        ai-sessions.sh refresh|ask|answer|do   for fzf, see hub-common.sh
# Keys: tmux:<pane_id>:<agent_pid>, or dir:<folder> for all agents in a folder

set -uo pipefail

# Hooks come with a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin:$PATH"

SELF=${BASH_SOURCE[0]}
[[ $SELF == /* ]] || SELF="$PWD/$SELF"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/ai-sessions"
VIEW_PREFIX=_av_               # grouped sessions that back the hub's view
REFRESH=3                      # seconds between list refreshes in the hub

DRY=0
[[ ${1:-} == "-n" ]] && { DRY=1; shift; }
cmd=${1:-hub}
shift || true

# Not for the hooks: they run on every agent event.
[[ $cmd == hook-* || $cmd == gc ]] || . "${SELF%/*}/hub-common.sh"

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

# ── hooks ────────────────────────────────────────────────────────────────────

# The agent is an ancestor of the hook. Sets AGENT_PID.
agent_pid_of_caller() {
    local pid=$PPID ppid comm i
    for i in 1 2 3 4 5 6 7 8 9 10; do
        (( pid > 1 )) || break
        # One ps per level. comm is last: a column after it cuts it short.
        read -r ppid comm < <(ps -o ppid=,comm= -p "$pid" 2>/dev/null) || break
        if agent_of "$comm" >/dev/null; then AGENT_PID=$pid; return 0; fi
        pid=$ppid
    done
    return 1
}

# Claude/Codex hook event on stdin → status file. One jq does it all: it
# prints nothing for an event that changes no status, "end" for SessionEnd,
# else the file's content.
hook_from_stdin() {
    local out file
    out=$(jq -c --arg agent "$1" '
        (.hook_event_name // "") as $ev
        | (.notification_type // .matcher // .message // "" | tostring) as $note
        | (if   $ev == "SessionEnd" then "end"
           elif $ev | IN("SessionStart", "Stop", "Interrupt") then "idle"
           elif $ev | IN("UserPromptSubmit", "PreToolUse", "PostToolUse") then "working"
           elif $ev == "PermissionRequest" then "blocked"
           elif $ev == "Notification" then
               (if   $note | test("permission|needs_input|elicitation") then "blocked"
                elif $note | test("agent_completed") then "done"
                elif $note | test("idle") then "idle"
                else empty end)
           else empty end) as $status
        | if $status == "end" then $status
          else {agent: $agent, status: $status, ts: (now | floor),
                cwd: (.cwd // "" | tostring), session_id: (.session_id // "" | tostring)} end' 2>/dev/null)
    [[ -n $out ]] || exit 0
    agent_pid_of_caller || exit 0
    file="$STATE_DIR/$AGENT_PID.json"
    if [[ $out == '"end"' ]]; then
        rm -f "$file"
        exit 0
    fi
    umask 077       # the file holds a path and a session id
    [[ -d $STATE_DIR ]] || mkdir -p "$STATE_DIR"
    # No temp file and rename: see the traps. A reader skips a half-written file.
    printf '%s\n' "$out" > "$file"
    exit 0
}

# ── state registry ───────────────────────────────────────────────────────────

# Sets STATES to pid\tstatus\tcwd per state file, and removes the files of
# dead agents. One jq for every file, not one each. -R with fromjson?: a
# file that does not parse must not hide the ones after it.
read_states() {
    local f pid status stale cwd
    STATES=""
    for f in "$STATE_DIR"/*.json; do
        pid=${f##*/}; pid=${pid%.json}
        [[ -e $f ]] && ! kill -0 "$pid" 2>/dev/null && rm -f "$f"
    done
    while IFS=$'\t' read -r pid status stale cwd; do
        # pids get reused: a day-old entry is stale
        if [[ $stale == 1 ]]; then rm -f "$STATE_DIR/$pid.json"; continue; fi
        STATES+="$pid"$'\t'"$status"$'\t'"$cwd"$'\n'
    done < <(jq -rR '(input_filename | sub(".*/"; "") | sub("\\.json$"; "")) as $pid
        | (fromjson? // {ts: now})
        | [$pid, .status // "unknown", (if now - (.ts // 0) > 86400 then 1 else 0 end), .cwd // ""]
        | @tsv' "$STATE_DIR"/*.json 2>/dev/null)
}

# ── discovery ────────────────────────────────────────────────────────────────

# Sets EDGES to "<server pid> <tui pid>" for each detached nvim server in the
# ps table $1, cached in $STATE_DIR/nvim-ui.map. The RPC is capped: a server
# in a prompt never answers.
nvim_edges() {
    local cache="$STATE_DIR/nvim-ui.map" old="" pid ppid comm s t tui socks
    EDGES=""
    [[ $1 == *nvim* ]] || return 0
    [[ -r $cache ]] && old=$(< "$cache")
    while read -r pid ppid comm; do
        [[ $ppid == 1 && $comm == *nvim ]] || continue
        tui=""
        while read -r s t; do [[ $s == "$pid" ]] && tui=$t; done <<<"$old"
        if [[ -z $tui ]] || ! kill -0 "$tui" 2>/dev/null; then
            [[ $(ps -o args= -p "$pid" 2>/dev/null) == *" --embed"* ]] || continue
            socks=("${TMPDIR:-/tmp}/nvim.$USER"/*/"nvim.$pid.0")
            [[ -S ${socks[0]} ]] || continue
            tui=$(perl -e 'alarm 2; exec @ARGV' nvim --server "${socks[0]}" \
                --remote-expr 'nvim_get_chan_info(nvim_list_uis()[0].chan).client.attributes.pid' 2>/dev/null)
            [[ $tui =~ ^[0-9]+$ ]] || continue
        fi
        EDGES+="$pid $tui"$'\n'
    done <<<"$1"
    if [[ ${EDGES%$'\n'} != "$old" ]]; then
        [[ -d $STATE_DIR ]] || mkdir -p "$STATE_DIR"
        printf '%s' "$EDGES" > "$cache"
    fi
}

# The ps table on stdin, with PANES, STATES and EDGES in the environment. Walks
# down from each pane's process to the first agent and prints
# rank\tpane\tagent_pid\tagent\tstatus\ttarget\tlocation\tcwd, blocked first. The
# status file may belong to a forked child of the agent, so its descendants
# are looked up too.
walk_tree() {
    awk -v view="$VIEW_PREFIX" '
    # Mirrors agent_of() above.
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
    function found(p, pid, agent,   n, pids, i, s, cwd) {
        s = "unknown"; cwd = path[p]
        n = split(pid descendants(pid), pids, ",")
        for (i = 1; i <= n; i++) if (pids[i] in status) {
            s = status[pids[i]]
            if (state_cwd[pids[i]] != "") cwd = state_cwd[pids[i]]
            break
        }
        nrow++
        sortkey[nrow] = (s in rank ? rank[s] : 4) " " agent " " loc[p]
        row[nrow] = id[p] "\t" pid "\t" agent "\t" s "\t" target[p] "\t" loc[p] "\t" cwd
    }
    function walk(p, pid,   a, n, kids, i) {
        a = agent_of(cm[pid])
        if (a != "") { found(p, pid, a); return }
        n = split(children[pid], kids, " ")
        for (i = 1; i <= n; i++) walk(p, kids[i])
    }
    BEGIN {
        rank["blocked"] = 0; rank["working"] = 1; rank["idle"] = 2; rank["done"] = 3
        n = split(ENVIRON["PANES"], line, "\n")
        for (i = 1; i <= n; i++) {
            # grouped sessions repeat the real windows
            if (split(line[i], f, "|") < 5 || index(f[4], view) == 1) continue
            np++; id[np] = substr(f[1], 2); root[np] = f[2]; loc[np] = f[4]
            session = f[4]; sub(/:[0-9]+\.[0-9]+$/, "", session)
            target[np] = f[3] " " session
            path[np] = substr(line[i], length(f[1] f[2] f[3] f[4]) + 5)    # may hold a |
        }
        n = split(ENVIRON["STATES"], line, "\n")
        for (i = 1; i < n; i++) { split(line[i], f, "\t"); status[f[1]] = f[2]; state_cwd[f[1]] = f[3] }
        n = split(ENVIRON["EDGES"], line, "\n")
        for (i = 1; i < n; i++) { split(line[i], f, " "); adopt[f[1]] = f[2] }
    }
    {
        line0 = $0; sub(/^ +/, "", line0)
        match(line0, /^[0-9]+ +[0-9]+ +/)
        pid = $1; ppid = (pid in adopt) ? adopt[pid] : $2
        cm[pid] = substr(line0, RLENGTH + 1)
        children[ppid] = children[ppid] " " pid
    }
    END {
        for (p = 1; p <= np; p++) walk(p, root[p])
        # Sorted here: a few rows, and sort(1) is one more process per refresh.
        for (i = 2; i <= nrow; i++)
            for (j = i; j > 1 && sortkey[j] < sortkey[j - 1]; j--) {
                t = sortkey[j]; sortkey[j] = sortkey[j - 1]; sortkey[j - 1] = t
                t = row[j]; row[j] = row[j - 1]; row[j - 1] = t
            }
        for (i = 1; i <= nrow; i++) print substr(sortkey[i], 1, 1) "\t" row[i]
    }'
}

# Sets REPLY to parent/leaf, or ~/leaf directly under home.
short_path() {
    local rel=${1#"$HOME"} parent
    rel=${rel#/}
    if [[ -z $rel ]]; then
        REPLY="~"
    elif [[ $rel == */* ]]; then
        parent=${rel%/*}
        REPLY="${parent##*/}/${rel##*/}"
    else
        REPLY="~/$rel"
    fi
}

# key\ttarget\tdisplay, blocked first. COMPACT=1 makes the hub's rows: one per
# folder, then its agents, as key\ttarget\tname\tstatus. A folder has the
# target of its first agent.
# target is "<window id> <session>": what show() needs, so it asks tmux nothing.
# The hub runs this every $REFRESH seconds: ps, jq, tmux and awk, and no
# process per agent.
list_agents() {
    local table rank pane apid agent status target loc cwd c branch
    table=$(ps -axo pid=,ppid=,comm=)       # 60 ms, the slowest call: once
    nvim_edges "$table"
    read_states
    export EDGES STATES PANES
    PANES=$(tmux list-panes -a \
        -F '#{pane_id}|#{pane_pid}|#{window_id}|#{session_name}:#{window_index}.#{pane_index}|#{pane_current_path}' 2>/dev/null)

    if (( DRY )); then
        echo "── panes (id pid window location path) ──"; printf '%s\n' "$PANES"
        echo "── nvim server → tui ──"; printf '%s' "$EDGES"
        echo "── agents (rank pane agent_pid agent status target location cwd) ──"
        walk_tree <<<"$table"
        return
    fi

    if [[ ${COMPACT:-0} == 1 ]]; then
        hub_busy
        hub_width
        walk_tree <<<"$table" | awk -F'\t' -v width="$REPLY" "$HUB_AWK"'
            BEGIN {
                read_busy(busy)
                color["blocked"] = 31; color["working"] = 33; color["idle"] = 90; color["done"] = 32
            }
            {
                dir = $8
                if (!(dir in count)) { order[++nd] = dir; first[dir] = $6 }
                j = ++count[dir]
                key[dir, j] = "tmux:" $2 ":" $3; target[dir, j] = $6; name[dir, j] = $4; loc[dir, j] = $7
                c = ($5 in color) ? color[$5] : 2
                mark[dir, j] = "\033[" c "m●\033[0m"; text[dir, j] = "\033[" c "m" $5 "\033[0m"
                if (length($4) + 1 > longest) longest = length($4) + 1
            }
            END {
                w = column(width, longest)
                for (i = 1; i <= nd; i++) {
                    dir = order[i]; k = "dir:" dir
                    printf "%s\t%s\t\033[1m%s\033[0m\t%s\n", k, first[dir], fit(folder(dir), w), \
                        note(k, "\033[2m" count[dir] (count[dir] > 1 ? " agents" : " agent") "\033[0m", busy)
                    for (j = 1; j <= count[dir]; j++)
                        printf "%s\t%s\t  %s %s \033[2m%s\033[0m\t%s\n", key[dir, j], target[dir, j], mark[dir, j], \
                            name[dir, j], fit(loc[dir, j], w - 5 - length(name[dir, j])), note(key[dir, j], text[dir, j], busy)
                }
            }'
        return
    fi

    while IFS=$'\t' read -r rank pane apid agent status target loc cwd; do
        case $rank in
            0) c=$'\e[31m' ;; 1) c=$'\e[33m' ;; 2) c=$'\e[90m' ;; 3) c=$'\e[32m' ;; *) c=$'\e[2m' ;;
        esac
        short_path "$cwd"
        printf 'tmux:%s:%s\t%s\t' "$pane" "$apid" "$target"
        branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
        printf '%s● %-8s\e[0m · %-9s %-28s \e[36m%-18s\e[0m %s\n' "$c" "$status" "$agent" "$REPLY" "$branch" "$loc"
    done < <(walk_tree <<<"$table")
}

# ── hub ──────────────────────────────────────────────────────────────────────

# Sets VIEW to the grouped session of a real session.
view_name() {
    local session=${1#"$VIEW_PREFIX"}   # a shared pane may report the grouped session
    VIEW="$VIEW_PREFIX$session"
}

# Put the agent under the cursor into the view pane: the view's client
# switches to that agent's grouped session. $1 is the row's hidden columns,
# key\ttarget. This runs on every cursor move: one tmux call.
show() {
    local shown="" target window session
    [[ -n ${HUB_VIEW_KEY:-} ]] || return 0
    # fzf sends focus on every refresh too.
    IFS= read -r shown 2>/dev/null < "$HUB_VIEW_KEY"
    [[ $1 == "$shown" ]] && return 0
    printf '%s\n' "$1" > "$HUB_VIEW_KEY"
    target=${1#*$'\t'}; window=${target%% *}; session=${target#* }
    view_name "$session"
    # Current window is per session. The active pane is shared, so left alone.
    go() { tmux select-window -t "=$VIEW:$window" \; switch-client -c "$HUB_VIEW_TTY" -t "=$VIEW" 2>/dev/null; }
    # It fails for the first agent of a session, which has no grouped session
    # yet, and while the view has no client: view() reads the key file.
    go || { tmux new-session -d -t "$session" -s "$VIEW" 2>/dev/null && go; }
}

# The right pane: a client on the grouped session of the agent in the key
# file. Ends when the hub removes the key file.
view() {
    local keyfile=$1 target window session
    while [[ -r $keyfile ]]; do
        IFS=$'\t' read -r _ target < "$keyfile"
        window=${target%% *}; session=${target#* }
        if tmux has-session -t "=$session:$window" 2>/dev/null; then
            view_name "$session"
            tmux has-session -t "=$VIEW" 2>/dev/null || tmux new-session -d -t "${VIEW#"$VIEW_PREFIX"}" -s "$VIEW"
            tmux select-window -t "=$VIEW:$window"
            # env -u: tmux refuses to attach inside tmux
            env -u TMUX tmux -S "${TMUX%%,*}" attach-session -t "=$VIEW"
        fi
        printf '\e[H\e[2J'
        sleep 0.5
    done
}

# An agent holds a conversation, so every stop asks.
question() {
    [[ $2 == dir:* ]] && printf 'End all agents here?' || printf 'End this agent?'
}

# each_agent <function> <key>: call it with pane id and pid, for the agent of
# the key, or for every agent in the folder.
each_agent() {
    local rows key pane pid
    COMPACT=1
    if [[ $2 == dir:* ]]; then
        rows=$(list_agents | awk -F'\t' -v dir="${2//\\/\\\\}" '/^dir:/ { on = ($1 == dir); next } on { print $1 }')
    else
        rows=$2
    fi
    while IFS=: read -r key pane pid; do
        [[ $key == tmux && -n $pid ]] && "$1" "$pane" "$pid" </dev/null
    done <<<"$rows"
}

# TERM lets the agent save its session: `claude --resume` finds it again.
end_agent() {
    local pid=$2 i
    agent_of "$(ps -o comm= -p "$pid" 2>/dev/null)" >/dev/null || return 0      # the pid is someone else's by now
    kill -TERM "$pid" 2>/dev/null
    for ((i = 0; i < 25; i++)); do
        kill -0 "$pid" 2>/dev/null || return 0
        sleep 0.2
    done
    kill -KILL "$pid" 2>/dev/null
}

# Close the agent's pane too, but only when an idle shell is all that is left:
# the agent may have run in nvim's terminal. Never a session's last pane, which
# would end the session.
end_agent_and_pane() {
    local root panes windows
    end_agent "$1" "$2"
    sleep 0.5       # the shell draws its prompt
    IFS='|' read -r root panes windows < <(tmux display-message -p -t "%$1" '#{pane_pid}|#{window_panes}|#{session_windows}' 2>/dev/null)
    [[ -n $root ]] && (( panes > 1 || windows > 1 )) || return 0
    ps -axo pid=,ppid=,comm= | awk -v root="$root" '
        { pid = $1; kids[$2] = kids[$2] " " pid; sub(/^ *[0-9]+ +[0-9]+ +/, ""); sub(/.*\//, ""); name[pid] = $0 }
        function busy(p,   n, i, k) {
            if (name[p] !~ /^-?(zsh|bash|sh|fish)$/) return 1
            n = split(kids[p], k, " ")
            for (i = 1; i <= n; i++) if (busy(k[i])) return 1
            return 0
        }
        END { exit busy(root) }' && tmux kill-pane -t "%$1"
}

stop()   { each_agent end_agent "$1"; }
delete() { each_agent end_agent_and_pane "$1"; }

kill_views() {
    local s
    tmux list-sessions -f "#{m:$VIEW_PREFIX*,#{session_name}}" -F '#{session_name}' 2>/dev/null |
        while IFS= read -r s; do tmux kill-session -t "=$s"; done
}

# The list pane.
hub() {
    export COMPACT=1
    kill_views            # leftovers from a hub that died

    local rows
    rows=$(list_agents)
    if [[ -z $rows ]]; then
        hub_empty 'No AI Agent Running' 'Start claude, codex or opencode in any tmux pane'
        return
    fi
    # The first row's hidden columns: key and target.
    local key=${rows%%$'\t'*} rest=${rows#*$'\t'}
    hub_view "$key"$'\t'"${rest%%$'\t'*}" || return 1
    hub_list "$rows" 3 '/ search | ^d stop | ^q delete' && return
    hub_cleanup
    exec "$SELF" hub
}

case $cmd in
    list)        [[ ${1:-} == compact ]] && COMPACT=1; list_agents ;;
    hub)         hub ;;
    view)        view "${1:?keyfile}" ;;
    show)        show "${1:?key}" ;;
    stop)        stop "${1:?key}" ;;
    delete)      delete "${1:?key}" ;;
    refresh|ask|answer|do) hub_command "$cmd" "$@" ;;
    hook-claude) hook_from_stdin claude ;;
    hook-codex)  hook_from_stdin codex ;;
    gc)          read_states ;;
    *) echo "usage: ai-sessions.sh [-n] list [compact]|hub|view <keyfile>|show <key>|stop <key>|delete <key>|hook-claude|hook-codex|gc" >&2; exit 2 ;;
esac
