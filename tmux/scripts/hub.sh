#!/bin/bash
# Ctrl+Cmd+A / O / 2 / 3 / 4 for Ghostty, which cannot start a command from a
# key: it sends a private sequence, and .tmux.conf (user-keys) or .zshrc runs
# this.
#
#   agents, overmind  a session of its own (_hub_<name>), so its prefix and
#                     status bar can be off and every key reaches the view.
#   2, 3, 4           nvim's Diffview, lazygit or org git in a window.
#
# The same key opens it, switches to it, or closes it.
#
# Usage: hub.sh agents|overmind|2|3|4 [client session_id session window tool tools width height path]
#        hub.sh leave <hub session>                the hub closed itself
#
# The binding passes the client and what it shows as formats ($HUB_CTX in
# .tmux.conf): asking tmux for them took a call or more, 15 ms each, before
# anything showed. .zshrc passes the first argument only.

set -uo pipefail

SCRIPTS="$HOME/.config/tmux/scripts"
PREFIX=_hub_
what=${1:?agents|overmind|2|3|4|leave}
client=${2:-}
session_id=${3:-}       # $N: a session name may match another by prefix
session=${4:-}
window=${5:-}
tool=${6:-}             # @tool of the window in front
tools=${7:-}            # "<digit>=<window id> " per tool window of the session
width=${8:-}
height=${9:-}
path=${10:-}

# A server that loaded .tmux.conf before $HUB_CTX existed passes the client
# only, until prefix + r. Ask tmux for the rest, in the same order.
if [[ -n $client && -z $session_id ]]; then
    IFS='|' read -r session_id session window tool tools width height path < <(tmux list-clients \
        -f "#{==:#{client_name},$client}" \
        -F '#{session_id}|#{session_name}|#{window_id}|#{@tool}|#{W:#{?@tool,#{@tool}=#{window_id} ,}}|#{client_width}|#{client_height}|#{pane_current_path}')
fi

# Where a client goes back to: an option on the hub session, one per client,
# so two terminals on one hub each return to their own session. Sets REPLY.
return_option() { REPLY="@hub_return_${1//[^A-Za-z0-9]/_}"; }

# Every client on the hub goes back to where it opened the hub from. One that
# attached from a plain shell, or whose session has gone, detaches.
leave() {
    local hub=$1 c back
    while read -r c; do
        return_option "$c"
        back=$(tmux show-options -qv -t "=$hub:" "$REPLY")
        [[ -n $back ]] && tmux switch-client -c "$c" -t "$back" 2>/dev/null && continue
        tmux detach-client -t "$c"
    done < <(tmux list-clients -t "=$hub" -F '#{client_name}' 2>/dev/null)
}

hub() {
    local name=$1 hub="$PREFIX$1" script view old="" back=$session_id panes label
    local -a create=() show
    case $name in
        agents)   script=ai-sessions.sh  view=Agent ;;
        overmind) script=overmind-hub.sh view=Process ;;
    esac

    if [[ $session == "$hub" ]]; then
        leave "$hub"
        tmux kill-session -t "=$hub" 2>/dev/null
        return
    fi
    # From one hub to the other: closing goes back to the real session.
    if [[ $session == "$PREFIX"* ]]; then
        old=$session
        return_option "$client"
        back=$(tmux show-options -qv -t "=$old:" "$REPLY")
    fi
    [[ -n $client ]] || read -r height width < <(stty size </dev/tty)

    # A hub has two panes, the list and the view. With one pane it died, or it
    # found nothing to list: start again. This also tells if the hub exists.
    panes=$(tmux display-message -p -t "=$hub:" '#{window_panes}' 2>/dev/null)
    if [[ $panes != 2 ]]; then
        [[ -n $panes ]] && tmux kill-session -t "=$hub"
        # Which pane has the keyboard: its top line and label are in the status
        # bar's orange, the other's are grey. Inside #{?...} a comma is "#,".
        label="#{?#{==:#{pane_index},#{pane-base-index}},List,$view}"
        label="#{?pane_active,#[fg=#{@kris_ink}#,bg=#{@kris_peach}#,bold]  ★ $label  ,#[fg=#{@kris_pane_inactive_fg}]  $label  }#[default]"
        # -x -y: the script splits by percent before a client is attached.
        # Every option names the hub: a bare "set" could hit the session the
        # key came from. client-detached: a closed terminal must not leave the
        # hub and its refresh loop running with nobody on it.
        create=(new-session -d -s "$hub" -n "$name" -x "${width:-200}" -y "${height:-50}" -c "$HOME"
            -e "HUB_SESSION=$hub" "$SCRIPTS/$script" hub \;
            set-option -t "=$hub:" status off \;
            set-option -t "=$hub:" prefix None \;
            set-option -t "=$hub:" prefix2 None \;
            set-option -t "=$hub:" key-table hub \;
            set-option -w -t "=$hub:" pane-active-border-style "fg=#{@kris_peach},bold" \;
            set-option -w -t "=$hub:" pane-border-format "$label" \;
            set-hook -t "=$hub:" client-detached
            "if -F -t '=$hub:' '#{==:#{session_attached},0}' \"kill-session -t '=$hub'\"" \;)
    fi
    if [[ -n $client ]]; then
        return_option "$client"
        show=(set-option -t "=$hub:" "$REPLY" "$back" \; switch-client -c "$client" -t "=$hub")
        # The hub left behind closes, unless another client is on it.
        [[ -n $old ]] && show+=(\; if -F -t "=$old:" '#{==:#{session_attached},0}' "kill-session -t '=$old'")
    else
        show=(attach-session -t "=$hub")
    fi
    # One tmux call for all of it. ${a[@]+...}: bash 3.2 calls an empty array unset.
    tmux ${create[@]+"${create[@]}"} "${show[@]}"
}

tool() {
    local digit=$1 name target
    case $digit in 2) name=diffview ;; 3) name=lazygit ;; 4) name="org git" ;; esac
    if [[ -z $client ]]; then        # a plain shell: q in the tool comes back
        NVIM_TOOL_TAB=$digit nvim
        return
    fi
    if [[ $tool == "$digit" ]]; then
        tmux kill-window -t "$window"       # tmux shows the last window
        return
    fi
    if [[ " $tools" == *" $digit="* ]]; then
        target=${tools#*"$digit="}
        tmux select-window -t "${target%% *}"
        return
    fi
    # nvim itself, not through zsh: .zshrc took 0.3 s each time and 5 s the
    # first. The tmux server has the PATH of the shell that started it. When
    # the tools are not on it, a login shell finds them.
    local run=(nvim)
    { command -v nvim && command -v lazygit && command -v delta; } >/dev/null || run=("${SHELL:-/bin/zsh}" -lic 'exec nvim')
    # The new window is the session's current one, so "$session_id:" is it.
    # If new-window fails, tmux stops there and no other window is marked.
    # @manual_name: nvim must not rename the window
    # (nvim/lua/features/window-title.lua).
    tmux new-window -t "$session_id:" -c "$path" -n "$name" -e NVIM_TOOL_TAB="$digit" "${run[@]}" \; \
        set-option -w -t "$session_id:" @tool "$digit" \; \
        set-option -w -t "$session_id:" @manual_name 1
}

case $what in
    agents|overmind) hub "$what" ;;
    2|3|4)           tool "$what" ;;
    leave)           leave "${2:?hub session}" ;;
    *) echo "usage: hub.sh agents|overmind|2|3|4 [client ...] | leave <session>" >&2; exit 2 ;;
esac
