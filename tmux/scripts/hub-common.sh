#!/bin/bash
# The list pane of a hub, shared by the agents hub (ai-sessions.sh) and the
# overmind hub (overmind-hub.sh). Sourced, not run.
#
# hub.sh makes the session and sets HUB_SESSION. The list pane runs fzf. The
# view pane runs "<script> view <key file>": a nested tmux client that shows
# the row under the cursor. The key file holds that row's hidden columns.
#
# A row is tab-separated: hidden columns, the key first, then what is shown.
# The caller sets SELF, STATE_DIR and REFRESH, defines kill_views, and has the
# commands "list" (print the rows) and "show <hidden columns>".

HUB_LIST_PERCENT=22

# Clients go back to where each one opened the hub from. Not from a script
# run by hand in a real session: leaving would detach its clients.
hub_leave() { [[ -n ${HUB_SESSION:-} ]] && "${SELF%/*}/hub.sh" leave "$HUB_SESSION"; }

hub_empty() {
    printf '\n  %s\n\n  press any key\n' "$1"
    read -r -n1 -s
    hub_leave
}

hub_cleanup() {
    [[ -n ${HUB_FZF:-} ]] && kill "$HUB_FZF" 2>/dev/null
    [[ -n ${HUB_VIEW_PANE:-} ]] && tmux kill-pane -t "$HUB_VIEW_PANE" 2>/dev/null
    [[ -n ${HUB_VIEW_KEY:-} ]] && rm -f "$HUB_VIEW_KEY" "$HUB_VIEW_KEY.server" "$HUB_VIEW_KEY.rows"
    kill_views
}

# hub_view <hidden columns>: split the view pane off this one, with that row
# shown first. The view's client is found by its tty.
hub_view() {
    local out
    [[ -d $STATE_DIR ]] || mkdir -p "$STATE_DIR"
    export HUB_VIEW_KEY="$STATE_DIR/view.${TMUX_PANE#%}" HUB_VIEW_PANE="" HUB_VIEW_TTY=""
    printf '%s\n' "$1" > "$HUB_VIEW_KEY"
    # A killed session sends HUP: exit, so the EXIT trap runs once.
    trap 'exit 1' HUP INT TERM
    trap hub_cleanup EXIT
    out=$(tmux split-window -h -d -l "$((100 - HUB_LIST_PERCENT))%" -t "$TMUX_PANE" \
        -P -F '#{pane_id} #{pane_tty}' "$SELF" view "$HUB_VIEW_KEY") || return 1
    HUB_VIEW_PANE=${out%% *}
    HUB_VIEW_TTY=${out#* }
}

# hub_list <rows> <first column shown> <header> [fzf option ...]
# Runs fzf until Esc, then leaves.
hub_list() {
    local rows=$1 nth=$2 header=$3 self file theme="" colors='header:dim'
    shift 3
    printf -v self '%q' "$SELF"     # the paths may hold a space
    printf -v file '%q' "$HUB_VIEW_KEY.rows"
    # fzf's own scheme is dark: its grey cursor row swallowed the dim status
    # text on the light ground. Light: ink on Ghostty's selection colour.
    read -r theme 2>/dev/null < "$HOME/.config/kris-theme"
    [[ $theme == light ]] &&
        colors='light,bg+:#d3a184,fg+:#111110,hl:#5d2713,hl+:#5d2713,gutter:-1,pointer:#7a2318,prompt:#5d2713,header:#3d3d3c,info:#3d3d3c,separator:#bbb0a1'

    # every() is fzf's own timer, and fzf kills what it started when it
    # exits, so no process outlives the hub. It was a nohup loop that posted
    # to fzf --listen: an open port that runs commands.
    # --track --id-nth 1 keeps the cursor on its key when a refresh reorders
    # the rows or changes their text. fzf locks the cursor while it reloads,
    # so the list is made in the background (bg-transform) and the reload
    # only reads the file.
    # focus fires on every refresh too. "show" returns at once for the row
    # that is already in the view.
    printf '%s\n' "$rows" | fzf --ansi --delimiter $'\t' --with-nth "$nth.." --no-sort --track --id-nth 1 \
        --layout reverse --info hidden --prompt '› ' --header "$header" --color "$colors" \
        --bind "focus:execute-silent($self show {1..$((nth - 1))})" \
        --bind "enter:execute-silent(tmux select-pane -t $HUB_VIEW_PANE)" \
        --bind "ctrl-r:reload($self list)" \
        --bind "every($REFRESH):bg-transform($self list > $file; echo 'reload-sync(cat $file)')" \
        ${@+"$@"} >/dev/null &
    # In the background, so a signal runs the trap at once: bash holds a trap
    # back while a foreground command runs, and an fzf that did not exit on
    # HUP kept this script and its refresh alive after the session had gone.
    HUB_FZF=$!
    wait "$HUB_FZF"
    HUB_FZF=""
    hub_leave
}
