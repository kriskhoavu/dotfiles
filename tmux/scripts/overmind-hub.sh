#!/bin/bash
# Overmind hub for Ctrl+Cmd+O (hub.sh): a tmux session listing every
# process of every running overmind on the left, with a live view of the one
# under the cursor on the right. The agents hub (ai-sessions.sh) with less to
# find: each overmind is a tmux server of its own, one window per process.
# The list pane itself is in hub-common.sh.
#
# The view is a tmux client on a grouped session (_ov_<session>) inside that
# server, so an `overmind connect` client never moves. Typing there goes to
# the process: Ctrl-C stops it. Closing removes the grouped sessions.
#
# Usage: overmind-hub.sh list|hub|view <keyfile>|show <key>|refresh
#        overmind-hub.sh restart|stop|delete <key>       at once, no question
#        overmind-hub.sh ask|answer|do ...      for fzf, see hub-common.sh
# Keys: <tmux socket>|<session>|<window id>, the id empty for a project row:
# the view then stays on the window it shows. Not the index: tmux renumbers
# after a delete, and a second Ctrl-Q on a list not yet refreshed would then
# hit the next process.

set -uo pipefail

# tmux may come with a minimal PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin:$PATH"

SELF=${BASH_SOURCE[0]}
[[ $SELF == /* ]] || SELF="$PWD/$SELF"
SOCK_DIR="${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/overmind-hub"
VIEW_PREFIX=_ov_
REFRESH=3

. "${SELF%/*}/hub-common.sh"

cmd=${1:-hub}
shift || true

# One tmux call per overmind for all the list needs: a K line with the
# socket, then its sessions (S), clients (C) and windows (W), or D when no
# server answers. overmind names each socket overmind-<dir>-<random>, and a
# stopped one leaves the file behind.
scan() {
    local sock
    for sock in "$SOCK_DIR"/overmind-*; do
        [[ -S $sock ]] || continue
        printf 'K|%s\n' "$sock"
        tmux -S "$sock" list-sessions -F 'S|#{session_name}|#{session_path}' \; \
            list-clients -F 'C|#{client_control_mode}|#{client_pid}' \; \
            list-windows -a -F 'W|#{session_name}|#{window_id}|#{window_name}|#{pane_dead}|#{pane_dead_status}' \
            2>/dev/null || echo D
    done
}

# Sets PROJECTS and ROWS from one scan, two ps calls and one awk. The hub runs
# this every $REFRESH seconds. It was about 13 processes per overmind.
#
# PROJECTS, one line per overmind:
#   tmux socket|session|daemon pid|root|control socket|Procfile|state|running
# The daemon is the parent of the server's control-mode client. The states:
#   live
#   stale   Started twice on one control socket, the newer overmind takes the
#           socket file over, so the older one can no longer be told
#           anything. So is a server whose daemon has gone.
#   orphan  Only a hub's grouped session is left.
#   dead    A socket file with no server.
#
# ROWS, key\trunning\tname\tstatus: a row per project (its key has no window),
# then its processes in Procfile order. Running is what a delete of a project
# asks about: 0 for a stale one, which goes without a question.
snapshot() {
    local line sock="" mode pid ppid clients="" daemons=""
    PROJECTS="" ROWS=""
    export SCAN PARENTS="" DAEMONS=""
    hub_width
    hub_busy
    SCAN=$(scan)
    [[ -n $SCAN ]] || return 0
    while IFS='|' read -r line mode pid _; do
        [[ $line == C && $mode == 1 ]] && clients+="${clients:+,}$pid"
    done <<<"$SCAN"
    [[ -n $clients ]] && PARENTS=$(ps -o pid=,ppid= -p "$clients" 2>/dev/null)
    while read -r pid ppid; do
        [[ -n $ppid ]] && daemons+="${daemons:+,}$ppid"
    done <<<"$PARENTS"
    # lstart is only parsed in the C locale. args is last: it holds spaces.
    [[ -n $daemons ]] && DAEMONS=$(LC_ALL=C ps -o pid=,lstart=,args= -p "$daemons" 2>/dev/null)

    while IFS= read -r line; do
        case $line in
            P\|*) PROJECTS+="${line#P|}"$'\n' ;;
            *)    ROWS+="$line"$'\n' ;;
        esac
    done < <(awk -F'|' -v view="$VIEW_PREFIX" -v width="$REPLY" "$HUB_AWK"'
        BEGIN {
            split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", m, " ")
            for (i = 1; i <= 12; i++) month[m[i]] = i
            n = split(ENVIRON["PARENTS"], l, "\n")
            for (i = 1; i <= n; i++) { split(l[i], w, " "); parent[w[1]] = w[2] }
            # <pid> Sat Dec 26 13:52:46 2026 overmind start -s <socket> -f <Procfile>
            n = split(ENVIRON["DAEMONS"], l, "\n")
            for (i = 1; i <= n; i++) {
                k = split(l[i], w, " "); if (k < 6) continue
                started[w[1]] = sprintf("%04d%02d%02d%s", w[6], month[w[3]], w[4], w[5])
                for (j = 8; j <= k; j++) {
                    if (w[j - 1] == "-s" || w[j - 1] == "--socket") opt_ctl[w[1]] = w[j]
                    if (w[j - 1] == "-f" || w[j - 1] == "--procfile") opt_procfile[w[1]] = w[j]
                }
            }
        }
        # A signal (tmux then gives no code) is how a stop ends a process.
        function status(code) {
            if (code == "" || code == "130" || code == "137" || code == "143") return "\033[2mstopped\033[0m"
            return code == "0" ? "\033[2mdone\033[0m" : "\033[31mexit " code "\033[0m"
        }
        BEGIN { read_busy(busy) }
        $1 == "K" { sock = substr($0, 3); socks[++ns] = sock; next }
        $1 == "D" { dead[sock] = 1; next }
        $1 == "S" { if (index($2, view) != 1 && !(sock in session)) { session[sock] = $2; root[sock] = $3 }; next }
        $1 == "C" { if ($2 == 1 && !(sock in client)) client[sock] = $3; next }
        $1 == "W" {
            if (index($2, view) == 1) next          # grouped sessions repeat the windows
            proj = sock "|" $2 "|"
            if (!(proj in total)) { order[++np] = proj; of[proj] = sock }
            total[proj]++
            if ($5 != "1") up[proj]++
            j = ++rows[proj]
            id[proj, j] = $3; label[proj, j] = $4
            text[proj, j] = ($5 == "1") ? status($6) : ""
            mark[proj, j] = ($5 != "1") ? "\033[32m●\033[0m" : (text[proj, j] ~ /exit/) ? "\033[31m✕\033[0m" : "\033[2m○\033[0m"
            if (length($4) > longest) longest = length($4)
        }
        END {
            for (i = 1; i <= ns; i++) {
                s = socks[i]
                if (dead[s] || !(s in session)) continue
                d = (s in client) ? parent[client[s]] : ""
                daemon[s] = d
                c = (d in opt_ctl) ? opt_ctl[d] : ".overmind.sock"
                if (c !~ /^\//) { sub(/^\.\//, "", c); c = root[s] "/" c }
                ctl[s] = c
                f = (d in opt_procfile) ? opt_procfile[d] : "Procfile"
                sub(/.*\//, "", f); procfile[s] = f
                if (d != "" && started[d] > newest[c]) newest[c] = started[d]
            }
            for (i = 1; i <= ns; i++) {
                s = socks[i]
                if (dead[s]) state[s] = "dead"
                else if (!(s in session)) state[s] = "orphan"
                else state[s] = (started[daemon[s]] != "" && started[daemon[s]] == newest[ctl[s]]) ? "live" : "stale"
                printf "P|%s|%s|%s|%s|%s|%s|%s|%d\n", s, session[s], daemon[s], root[s], ctl[s], procfile[s], state[s], up[s "|" session[s] "|"]
            }
            for (i = 1; i <= np; i++) {
                k = order[i]; s = of[k]
                name = folder(root[s])
                if (procfile[s] != "Procfile") name = name " " procfile[s]
                c = (up[k] == total[k]) ? "32" : up[k] ? "33" : "2"
                text1 = sprintf("\033[%sm%d/%d\033[0m", c, up[k], total[k])
                if (state[s] == "stale") text1 = "\033[2mstale\033[0m"
                w1 = column(width, longest)
                printf "%s\t%d\t\033[1m%s\033[0m\t%s\n", k, (state[s] == "stale" ? 0 : up[k]), fit(name, w1), note(k, text1, busy)
                for (j = 1; j <= rows[k]; j++) {
                    key = k id[k, j]
                    printf "%s\t0\t  %s %s\t%s\n", key, mark[k, j], fit(label[k, j], w1 - 4), note(key, text[k, j], busy)
                }
            }
        }' <<<"$SCAN")
}

# Sets P_* from the PROJECTS line of one tmux socket.
project_of() {
    local sock
    P_SESSION="" P_DAEMON="" P_CTL="" P_STATE="" P_UP=0
    while IFS='|' read -r sock P_SESSION P_DAEMON _ P_CTL _ P_STATE P_UP; do
        [[ $sock == "$1" ]] && return 0
    done <<<"$PROJECTS"
    P_SESSION="" P_DAEMON="" P_CTL="" P_STATE="" P_UP=0
    return 1
}

# Nothing can restart a stale overmind, so one with nothing left running is
# removed on sight. So is a server whose overmind session has gone while a
# hub's grouped session kept its windows, and a socket file a minute old
# with no server behind it. Returns 1 when nothing was removed.
gc() {
    local sock state up removed=1
    while IFS='|' read -r sock _ _ _ _ _ state up; do
        case $state in
            dead)   [[ -n $(find "$sock" -mmin +1 2>/dev/null) ]] && rm -f "$sock" ;;
            orphan) tmux -S "$sock" kill-server 2>/dev/null; rm -f "$sock"; removed=0 ;;
            stale)  [[ $up == 0 ]] && { remove "$sock"; removed=0; } ;;
        esac
    done <<<"$PROJECTS"
    return $removed
}

list() {
    snapshot
    gc && snapshot
    printf '%s' "$ROWS"
}

# The grouped session for an overmind session, created on first use.
view_session() {
    tmux -S "$1" has-session -t "=$VIEW_PREFIX$2" 2>/dev/null ||
        tmux -S "$1" new-session -d -t "$2" -s "$VIEW_PREFIX$2"
}

# The right pane: a client on the grouped session of the process in the key
# file. show() detaches it to move to another overmind's server. Ends when
# the hub removes the key file.
view() {
    local keyfile=$1 sock session win
    while [[ -r $keyfile ]]; do
        IFS='|' read -r sock session win < "$keyfile"
        if view_session "$sock" "$session"; then
            printf '%s\n' "$sock" > "$keyfile.server"
            tmux -S "$sock" select-window -t "=$VIEW_PREFIX$session:$win"
            env -u TMUX tmux -S "$sock" attach-session -t "=$VIEW_PREFIX$session"
            printf '\e[H\e[2J'
            sleep 0.3
        else
            sleep 1     # the project has gone; the list moves the key on
        fi
    done
}

# Put the process under the cursor into the view pane. This runs on every
# cursor move: one tmux call.
show() {
    local key=${1%%$'\t'*} shown="" sock session win view server=""
    # fzf sends focus on every refresh too.
    IFS= read -r shown 2>/dev/null < "$HUB_VIEW_KEY"
    [[ $key == "$shown" ]] && return 0
    IFS='|' read -r sock session win <<<"$key"
    printf '%s\n' "$key" > "$HUB_VIEW_KEY"
    IFS= read -r server 2>/dev/null < "$HUB_VIEW_KEY.server"
    if [[ -n $server && $server != "$sock" ]]; then
        # another tmux server: view() re-attaches from the key file
        tmux -S "$server" detach-client -t "$HUB_VIEW_TTY" 2>/dev/null
        return 0
    fi
    view="$VIEW_PREFIX$session"
    go() { tmux -S "$sock" select-window -t "=$view:$win" \; switch-client -c "$HUB_VIEW_TTY" -t "=$view" 2>/dev/null; }
    # It fails before the grouped session exists, and while the view has no
    # client: view() reads the key file.
    go || { tmux -S "$sock" new-session -d -t "$session" -s "$view" 2>/dev/null && go; }
}

# overmind restart|stop through the project's own control socket, given
# relative: a socket path over 104 bytes fails on macOS. It fails when the
# socket file has gone while the overmind still runs. An older overmind of the
# same folder removes the file when it exits, and so does `git clean`. The
# callers then act on the processes themselves.
overmind_ctl() { (cd "${P_CTL%/*}" && overmind "$1" -s "./${P_CTL##*/}" "${@:2}") >/dev/null 2>&1; }

# stop_window <socket> <session> <window id>: end what runs in the window as
# overmind does: INT to the whole tree, then KILL after 5s.
stop_window() {
    local pid tree i
    pid=$(tmux -S "$1" display-message -p -t "=$2:$3" '#{?pane_dead,,#{pane_pid}}') || return 1
    [[ -n $pid ]] || return 0
    tree=$(ps -Ao pid=,ppid= | awk -v root="$pid" '
        { kids[$2] = kids[$2] " " $1 }
        function walk(p,  n, i, k) { print p; n = split(kids[p], k, " "); for (i = 1; i <= n; i++) walk(k[i]) }
        END { walk(root) }')
    # Unquoted: one argument per pid.
    kill -INT $tree 2>/dev/null
    for ((i = 0; i < 25; i++)); do
        kill -0 $tree 2>/dev/null || return 0
        sleep 0.2
    done
    kill -KILL $tree 2>/dev/null
    return 0
}

# Ctrl-X: restart the process under the cursor, or on a project row all of
# them. By name also then: with no names overmind restarts deleted processes
# too, finds no window for them, and can no longer quit. A stale overmind
# cannot hear it.
restart() {
    local sock session win name
    local -a names=()
    IFS='|' read -r sock session win <<<"$1"
    snapshot
    project_of "$sock"
    [[ $P_STATE == live ]] || return 0
    while IFS= read -r name; do
        names+=("$name")
    done < <(tmux -S "$sock" list-windows -t "=$session" ${win:+-f "#{==:#{window_id},$win}"} -F '#{window_name}')
    [[ ${#names[@]} -gt 0 ]] || return 1
    overmind_ctl restart "${names[@]}" && return 0
    # No control socket: start the commands again in their windows.
    for win in ${win:-$(tmux -S "$sock" list-windows -t "=$session" -F '#{window_id}')}; do
        stop_window "$sock" "$session" "$win"
        tmux -S "$sock" respawn-pane -k -t "=$session:$win"
    done
}

# Remove an overmind and its tmux server. A live one is told to quit and
# given up to 15s to stop its processes. A stale one gets SIGKILL after its
# tmux server is gone: a clean exit unlinks its socket path, which the newer
# one owns. Needs a snapshot.
remove() {
    local sock=$1 i
    project_of "$sock"
    if [[ $P_STATE == live ]]; then
        overmind_ctl quit || kill -INT "$P_DAEMON" 2>/dev/null     # the same to overmind
        for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
            kill -0 "$P_DAEMON" 2>/dev/null || break
            sleep 0.5
        done
    fi
    tmux -S "$sock" kill-server 2>/dev/null
    # A live one that did not quit in time leaves its control socket, and the
    # next `overmind start` would refuse to run.
    if [[ -n $P_DAEMON ]] && kill -KILL "$P_DAEMON" 2>/dev/null && [[ $P_STATE == live ]]; then
        rm -f "$P_CTL"
    fi
    rm -f "$sock"
}

# Ctrl-D. On a process row, `overmind stop` for that process; Ctrl-X starts
# it again. On a project row, remove the project.
stop() {
    local sock session win name
    IFS='|' read -r sock session win <<<"$1"
    snapshot
    project_of "$sock"
    if [[ -n $win ]]; then
        [[ $P_STATE == live ]] || return 0
        name=$(tmux -S "$sock" display-message -p -t "=$session:$win" '#{window_name}') || return 1
        overmind_ctl stop "$name" || stop_window "$sock" "$session" "$win"
        return 0
    fi
    remove "$sock"
}

# Ctrl-Q: stop the process under the cursor and take it off the list, by
# closing its window. overmind keeps running without it, and the next `overmind
# start` has it again. The last process takes its project along. On a project
# row it is Ctrl-D.
delete() {
    local sock session win
    IFS='|' read -r sock session win <<<"$1"
    snapshot
    project_of "$sock" || return 0
    if [[ -z $win ]]; then
        stop "$1"
        return
    fi
    tmux -S "$sock" list-windows -t "=$session" -F '#{window_id}' | grep -qx "$win" || return 0
    if [[ $(tmux -S "$sock" list-windows -t "=$session" -F x | wc -l) -le 1 ]]; then
        remove "$sock"
        return
    fi
    stop "$1"
    # `overmind stop` returns before the process has ended.
    stop_window "$sock" "$session" "$win"
    tmux -S "$sock" kill-window -t "=$session:$win"
}

# A project with something running needs a yes.
question() {
    [[ $1 != restart && $3 -gt 0 ]] && printf 'Quit it all, %d running?' "$3"
}

kill_views() {
    local sock s
    for sock in "$SOCK_DIR"/overmind-*; do
        [[ -S $sock ]] || continue
        tmux -S "$sock" list-sessions -f "#{m:$VIEW_PREFIX*,#{session_name}}" -F '#{session_name}' 2>/dev/null |
            while IFS= read -r s; do tmux -S "$sock" kill-session -t "=$s"; done
    done
}

# The list pane.
hub() {
    kill_views            # leftovers from a hub that died

    local rows
    rows=$(list)
    if [[ -z $rows ]]; then
        hub_empty 'No Overmind Running' 'Start one in a project folder: overmind start -D'
        return
    fi
    hub_view "${rows%%$'\t'*}" || return 1
    hub_list "$rows" 3 $'/ search | ^x restart\n^d stop  | ^q delete' \
        --bind "ctrl-x:$(hub_key restart)" && return
    hub_cleanup
    exec "$SELF" hub
}

case $cmd in
    list)    list ;;
    hub)     hub ;;
    view)    view "${1:?keyfile}" ;;
    show)    show "${1:?key}" ;;
    restart) restart "${1:?key}" ;;
    stop)    stop "${1:?key}" ;;
    delete)  delete "${1:?key}" ;;
    refresh|ask|answer|do) hub_command "$cmd" "$@" ;;
    *) echo "usage: overmind-hub.sh list|hub|view <keyfile>|show <key>|refresh|restart <key>|stop <key>|delete <key>" >&2; exit 2 ;;
esac
