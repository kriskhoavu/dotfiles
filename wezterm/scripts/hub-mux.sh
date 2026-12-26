# The panes of a hub (ai-sessions.sh, overmind-hub.sh), in WezTerm or in tmux.
# Sourced, after WEZTERM is set. HUB_MUX=tmux comes from tmux/scripts/hub.sh,
# which Ghostty uses; without it the hub is a WezTerm tab.

if [[ ${HUB_MUX:-} == tmux ]]; then
    HUB_PANE=${HUB_PANE:-${TMUX_PANE:-}}
    # Stale when the tmux server started in a WezTerm that has since quit.
    unset WEZTERM_PANE WEZTERM_UNIX_SOCKET
else
    HUB_PANE=${WEZTERM_PANE:-}
fi

# hub_split <percent> <command...>: a pane right of the list; prints its id.
hub_split() {
    local percent=$1; shift
    if [[ ${HUB_MUX:-} == tmux ]]; then
        tmux split-window -h -d -l "$percent%" -t "$HUB_PANE" -P -F '#{pane_id}' -e HUB_MUX=tmux "$@"
    else
        "$WEZTERM" cli split-pane --right --percent "$percent" --pane-id "$HUB_PANE" -- "$@"
    fi
}

hub_tty() {
    if [[ ${HUB_MUX:-} == tmux ]]; then
        tmux display-message -p -t "$1" '#{pane_tty}'
    else
        "$WEZTERM" cli list --format json | jq -r --argjson p "$1" '.[] | select(.pane_id == $p) | .tty_name'
    fi
}

hub_focus() {
    if [[ ${HUB_MUX:-} == tmux ]]; then tmux select-pane -t "$1"
    else "$WEZTERM" cli activate-pane --pane-id "$1"; fi
}

hub_kill() {
    if [[ ${HUB_MUX:-} == tmux ]]; then tmux kill-pane -t "$1" 2>/dev/null
    else "$WEZTERM" cli kill-pane --pane-id "$1" 2>/dev/null; fi
}

# Back to where the hub was opened from. HUB_RETURN_TAB comes from lua/hubs.lua:
# closing the active tab makes WezTerm pick a neighbour.
hub_return() {
    if [[ ${HUB_MUX:-} == tmux ]]; then
        "$HOME/.config/tmux/scripts/hub.sh" leave "$(tmux display-message -p -t "$HUB_PANE" '#{session_name}')"
    elif [[ -n ${HUB_RETURN_TAB:-} ]]; then
        "$WEZTERM" cli activate-tab --tab-id "$HUB_RETURN_TAB"
    fi
}

# Attach this terminal to a tmux session, also from inside tmux.
hub_attach() {
    env -u TMUX tmux -S "$1" attach-session -t "$2"
}
