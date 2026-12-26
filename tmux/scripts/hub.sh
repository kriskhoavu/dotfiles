#!/bin/bash
# Ctrl+Cmd+A / O / 2 / 3 / 4 for Ghostty, which cannot start a command from a
# key: it sends a private sequence, and .tmux.conf (user-keys) or .zshrc runs
# this. WezTerm does the same in wezterm/lua/hubs.lua, without tmux.
#
#   agents, overmind  a session of its own (_hub_<name>), so its prefix and
#                     status bar can be off and every key reaches the view.
#   2, 3, 4           nvim's Diffview, lazygit or org git in a window.
#
# The same key opens it, switches to it, or closes it.
#
# Usage: hub.sh agents|overmind|2|3|4 [client]     client: from the binding
#        hub.sh leave <hub session>                the hub closed itself

set -uo pipefail

SCRIPTS="$HOME/.config/wezterm/scripts"
PREFIX=_hub_
what=${1:?agents|overmind|2|3|4|leave}
client=${2:-}

of_client() { tmux display-message -p -c "$client" -t "$(tmux list-clients -F '#{client_name}|#{pane_id}' | awk -F'|' -v c="$client" '$1 == c { print $2; exit }')" "$1"; }

# Every client on the hub goes back to where the hub was opened from. One that
# attached from a plain shell detaches, which returns it to its prompt.
leave() {
    local hub=$1 back c
    back=$(tmux show-options -qv -t "=$hub:" @hub_return)
    [[ -n $back ]] && ! tmux has-session -t "$back" 2>/dev/null && back=""
    while read -r c; do
        if [[ -n $back ]]; then tmux switch-client -c "$c" -t "$back"; else tmux detach-client -t "$c"; fi
    done < <(tmux list-clients -t "=$hub" -F '#{client_name}' 2>/dev/null)
}

hub() {
    local name=$1 hub="$PREFIX$1" script here="" back="" w h
    case $name in agents) script=ai-sessions.sh ;; overmind) script=overmind-hub.sh ;; esac
    if [[ -n $client ]]; then
        here=$(of_client '#{session_name}')
        back=$(of_client '#{session_id}')
        read -r w h < <(of_client '#{client_width} #{client_height}')
    else
        read -r h w < <(stty size </dev/tty)
    fi

    if [[ $here == "$hub" ]]; then
        leave "$hub"
        tmux kill-session -t "=$hub"
        return
    fi
    # From one hub to the other: closing goes back to the real session.
    [[ $here == "$PREFIX"* ]] && back=$(tmux show-options -qv -t "=$here:" @hub_return)

    if ! tmux has-session -t "=$hub" 2>/dev/null; then
        # -x -y: the script splits by percent before a client is attached.
        tmux new-session -d -s "$hub" -n "$name" -x "$w" -y "$h" -c "$HOME" -e HUB_MUX=tmux "$SCRIPTS/$script" hub \; \
            set status off \; set prefix None \; set prefix2 None \; set key-table hub \; \
            set-hook -w window-layout-changed 'setw pane-border-status off' || return 1
    fi
    tmux set-option -t "=$hub:" @hub_return "$back"
    if [[ -n $client ]]; then
        tmux switch-client -c "$client" -t "=$hub"
    else
        tmux attach-session -t "=$hub"
    fi
}

tool() {
    local digit=$1 name session window id path
    case $digit in 2) name=diffview ;; 3) name=lazygit ;; 4) name="org git" ;; esac
    if [[ -z $client ]]; then        # a plain shell: q in the tool comes back
        NVIM_TOOL_TAB=$digit nvim
        return
    fi
    if [[ $(of_client '#{@tool}') == "$digit" ]]; then
        tmux kill-window -t "$(of_client '#{window_id}')"      # tmux shows the last window
        return
    fi
    session=$(of_client '#{session_id}')
    window=$(tmux list-windows -t "$session" -F '#{window_id} #{@tool}' | awk -v d="$digit" '$2 == d { print $1; exit }')
    if [[ -n $window ]]; then
        tmux select-window -t "$window"
        return
    fi
    path=$(of_client '#{pane_current_path}')
    # A login shell gives nvim the full PATH. @manual_name: nvim must not
    # rename the window (nvim/lua/features/window-title.lua).
    id=$(tmux new-window -P -F '#{window_id}' -t "$session:" -c "$path" -n "$name" \
        -e NVIM_TOOL_TAB="$digit" "${SHELL:-/bin/zsh}" -lic 'exec nvim') || return 1
    tmux set-option -w -t "$id" @tool "$digit" \; set-option -w -t "$id" @manual_name 1
}

case $what in
    agents|overmind) hub "$what" ;;
    2|3|4)           tool "$what" ;;
    leave)           leave "${2:?hub session}" ;;
    *) echo "usage: hub.sh agents|overmind|2|3|4 [client] | leave <session>" >&2; exit 2 ;;
esac
