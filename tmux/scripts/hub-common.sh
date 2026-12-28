#!/bin/bash
# The list pane of a hub, shared by the agents hub (ai-sessions.sh) and the
# overmind hub (overmind-hub.sh). Sourced, not run.
#
# hub.sh makes the session and sets HUB_SESSION. The list pane runs fzf. The
# view pane runs "<script> view <key file>": a nested tmux client that shows
# the row under the cursor. The key file holds that row's hidden columns.
#
# A row is tab-separated: hidden columns, the key first, then what is shown.
# The last column is the row's status: an action writes "stopping…" there.
# The caller sets SELF, STATE_DIR and REFRESH, defines kill_views, and has the
# command "list" (print the rows), hands other commands to hub_command, and has
# the functions show <hidden columns>, question <verb> <key> <2nd column>, which
# prints what to ask first or nothing, and one per verb: stop, delete <key>.

HUB_LIST_PERCENT=22
printf -v HUB_REFRESH 'bg-transform(%q refresh)' "$SELF"

# Clients go back to where each one opened the hub from. Not from a script
# run by hand in a real session: leaving would detach its clients.
hub_leave() { [[ -n ${HUB_SESSION:-} ]] && "${SELF%/*}/hub.sh" leave "$HUB_SESSION"; }

# Sets HUB_THEME, and HUB_ORANGE to the status bar's orange, darker on the
# light ground.
hub_theme() {
    HUB_THEME="" HUB_ORANGE='#fab387'
    read -r HUB_THEME 2>/dev/null < "$HOME/.config/kris-theme"
    [[ $HUB_THEME == light ]] && HUB_ORANGE='#9a4a00'
    return 0
}

# hub_empty <title> <hint>: a box in the middle while there is nothing to list.
# Any key closes the hub. The list comes by itself once there is something.
hub_empty() {
    local title=$1 hint=$2 keys='Press any key to close' size drawn="" col top inner line r=250 g=179 b=135
    hub_theme
    [[ $HUB_THEME == light ]] && r=154 g=74 b=0
    inner=$(( (${#hint} > ${#title} ? ${#hint} : ${#title}) + 8 ))
    printf -v line '%*s' "$inner" ''
    line=${line// /─}
    # box_line <text> <style>: the text in the middle of the box.
    box_line() {
        local left=$(( (inner - ${#1}) / 2 ))
        printf '\e[%dG\e[2m│\e[0m%*s\e[%sm%s\e[0m%*s\e[2m│\e[0m\n' "$col" "$left" '' "$2" "$1" "$((inner - left - ${#1}))" ''
    }
    printf '\e[?25l'
    while [[ -t 0 ]]; do
        # From tmux: right after the view pane closes, stty has the old size.
        size=$(tmux display-message -p -t "$TMUX_PANE" '#{pane_height} #{pane_width}')
        if [[ $size != "$drawn" ]]; then
            drawn=$size
            col=$(( (${size#* } - inner - 2) / 2 + 1 )) top=$(( (${size% *} - 9) / 2 + 1 ))
            (( col < 1 )) && col=1
            (( top < 1 )) && top=1
            printf '\e[H\e[2J\e[%dH\e[%dG\e[2m╭%s╮\e[0m\n' "$top" "$col" "$line"
            box_line '' 0
            box_line "$title" "1;38;2;$r;$g;$b"
            box_line '' 0
            box_line "$hint" 0
            box_line '' 0
            box_line "$keys" 2
            box_line '' 0
            printf '\e[%dG\e[2m╰%s╯\e[0m' "$col" "$line"
        fi
        read -r -n1 -s -t "$REFRESH" && break
        [[ -n $("$SELF" list compact) ]] && exec "$SELF" hub
    done
    hub_leave
}

hub_cleanup() {
    [[ -n ${HUB_FZF:-} ]] && kill "$HUB_FZF" 2>/dev/null
    [[ -n ${HUB_FOLLOW:-} ]] && kill "$HUB_FOLLOW" 2>/dev/null
    [[ -n ${HUB_VIEW_PANE:-} ]] && tmux kill-pane -t "$HUB_VIEW_PANE" 2>/dev/null
    [[ -n ${HUB_VIEW_KEY:-} ]] && rm -f "$HUB_VIEW_KEY" "$HUB_VIEW_KEY".*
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

# Vim's keys: the list starts without a search field and letters are commands.
# "/" shows the field and gives the letters back to it. Enter there returns to
# the whole list with the cursor on the match (--track), Esc does so too.
HUB_LETTERS='j,k,l,g,G,/'
export HUB_NORMAL="clear-query+hide-input+rebind($HUB_LETTERS)"

# The view follows the cursor from here, so fzf never waits for tmux. Moves
# made meanwhile fold into one: only the last key in the file counts.
hub_follow() {
    local key _
    while read -r _ <&9; do
        IFS= read -r key 2>/dev/null < "$HUB_VIEW_KEY.want" && show "$key"
    done
}

# hub_list <rows> <first column shown> <footer> [fzf option ...]
# Runs fzf until Esc, then leaves.
hub_list() {
    local rows=$1 nth=$2 footer=$3 key self colors
    shift 3
    # fzf's own scheme is dark: its grey cursor row swallowed the dim status
    # text on the light ground. Light: ink on Ghostty's selection colour.
    hub_theme
    colors="footer:$HUB_ORANGE"
    [[ $HUB_THEME == light ]] &&
        colors='light,bg+:#d3a184,fg+:#111110,hl:#5d2713,hl+:#5d2713,gutter:-1,pointer:#7a2318,prompt:#5d2713,footer:'$HUB_ORANGE',info:#3d3d3c,separator:#bbb0a1'

    printf -v key '%q' "$HUB_VIEW_KEY"      # the paths may hold a space
    printf -v self '%q' "$SELF"
    # Read and write: a write to the pipe then never waits for a reader.
    rm -f "$HUB_VIEW_KEY.move"
    mkfifo "$HUB_VIEW_KEY.move" && exec 9<>"$HUB_VIEW_KEY.move"
    hub_follow >/dev/null 2>&1 &
    HUB_FOLLOW=$!

    # every() is fzf's own timer, and fzf kills what it started when it
    # exits, so no process outlives the hub. It was a nohup loop that posted
    # to fzf --listen: an open port that runs commands.
    # --track --id-nth 1 keeps the cursor on its key when a refresh reorders
    # the rows or changes their text. fzf locks the cursor while it reloads,
    # so hub_refresh makes the list in the background, and reloads only when
    # it changed.
    # focus blocks fzf, so it only writes the key. bash, not $SHELL: zsh takes
    # three times as long to start.
    printf '%s\n' "$rows" > "$HUB_VIEW_KEY.rows"
    fzf --ansi --delimiter $'\t' --with-nth "$nth.." --no-sort --track --id-nth 1 \
        --with-shell '/bin/bash -c' --tabstop 1 \
        --layout reverse --info hidden --no-input --prompt '/' --footer "$footer" --color "$colors" \
        --bind "focus:execute-silent(printf '%s\n' {1..$((nth - 1))} > $key.want; echo > $key.move)" \
        --bind "j:down,k:up,g:first,G:last" \
        --bind "l:execute-silent(tmux select-pane -t $HUB_VIEW_PANE)" \
        --bind "/:show-input+unbind($HUB_LETTERS)" \
        --bind "enter:transform([[ -f $key.ask ]] && exit; [[ \$FZF_INPUT_STATE == hidden ]] && tmux select-pane -t $HUB_VIEW_PANE || echo '$HUB_NORMAL')" \
        --bind "esc:transform($self answer esc)" \
        --bind "ctrl-r:$HUB_REFRESH" \
        --bind "every($REFRESH):$HUB_REFRESH" \
        --bind "start:unbind(y,n)" \
        --bind "ctrl-d:$(hub_key stop)" \
        --bind "ctrl-q:$(hub_key delete)" \
        --bind "y:bg-transform($self do)+transform($self answer y)" \
        --bind "n:transform($self answer n)" \
        ${@+"$@"} < "$HUB_VIEW_KEY.rows" >/dev/null &
    # In the background, so a signal runs the trap at once: bash holds a trap
    # back while a foreground command runs, and an fzf that did not exit on
    # HUP kept this script and its refresh alive after the session had gone.
    HUB_FZF=$!
    wait "$HUB_FZF"
    HUB_FZF=""
    # The last row has gone: hub() starts over, and shows the empty screen.
    [[ -f $HUB_VIEW_KEY.empty ]] && return 1
    hub_leave
}

# hub_refresh: list again, and print the fzf action that shows it when it
# differs from what fzf has.
hub_refresh() {
    local new="$HUB_VIEW_KEY.rows.$$" file
    "$SELF" list > "$new"
    if [[ ! -s $new ]]; then
        mv "$new" "$HUB_VIEW_KEY.empty"
        printf 'abort\n'
        return
    fi
    if cmp -s "$new" "$HUB_VIEW_KEY.rows"; then
        rm -f "$new"
        return
    fi
    mv "$new" "$HUB_VIEW_KEY.rows"
    printf -v file '%q' "$HUB_VIEW_KEY.rows"
    printf 'reload-sync(cat %s)\n' "$file"
}

# What the keys run. fzf keeps the screen: a command that took the terminal
# made the whole list blink. So the question is fzf's prompt, and the work
# runs in the background while the row says so.

# busy_file <key>: sets REPLY. "list" shows the text in it as the row's status.
busy_file() {
    local name=${1//[^A-Za-z0-9@_-]/_}
    (( ${#name} > 150 )) && name=${name: -150}      # a file name has a limit
    REPLY="$HUB_VIEW_KEY.busy.$name"
}

# start_action <verb> <key>: mark the row, print the action that shows it, and
# leave the work to "do", which the same key started.
start_action() {
    local text
    case $1 in stop) text=stopping… ;; delete) text=deleting… ;; restart) text=starting… ;; *) return 1 ;; esac
    busy_file "$2"
    printf '%s\t%s' "$2" "$text" > "$REPLY"
    # The row in fzf's own copy: a new list takes 150 ms.
    awk -F'\t' -v OFS='\t' -v key="${2//\\/\\\\}" -v text="$text" \
        '$1 == key { $NF = "\033[33m" text "\033[0m" } 1' "$HUB_VIEW_KEY.rows" > "$HUB_VIEW_KEY.rows.$$" &&
        mv "$HUB_VIEW_KEY.rows.$$" "$HUB_VIEW_KEY.rows"
    printf '%s\t%s\n' "$1" "$2" > "$HUB_VIEW_KEY.do"
    printf 'reload-sync(cat %q)' "$HUB_VIEW_KEY.rows"
}

# hub_key <verb>: the fzf action for a key. y and n answer a question, and are
# letters of the search otherwise.
hub_key() { printf 'bg-transform(%q do)+transform(%q ask %s {1} {2})' "$SELF" "$SELF" "$1"; }

# ask <verb> <key> <second column>
ask() {
    local text
    text=$(question "$@")
    if [[ -n $text ]]; then
        printf '%s\t%s\n' "$1" "$2" > "$HUB_VIEW_KEY.ask"
        printf 'clear-query+show-input+unbind(/)+rebind(y,n)+change-prompt:%s y/n ' "$text"
        return
    fi
    start_action "$1" "$2"
}

# answer <y|n|esc>: Esc without a question ends the search, or closes the hub.
answer() {
    local verb key
    if ! IFS=$'\t' read -r verb key 2>/dev/null < "$HUB_VIEW_KEY.ask"; then
        [[ $1 == esc ]] || return 0
        [[ $FZF_INPUT_STATE == hidden ]] && printf 'abort' || printf '%s' "$HUB_NORMAL"
        return 0
    fi
    rm -f "$HUB_VIEW_KEY.ask"
    printf 'unbind(y,n)+change-prompt(/)+%s' "$HUB_NORMAL"
    [[ $1 == y ]] || return 0
    printf '+'
    start_action "$verb" "$key"
}

# do: the work that start_action left, then the new list. The key starts this
# before "ask", as fzf drops what follows a transform that reloads. So wait a
# second for the work. mv takes it: no second "do" gets it too.
run_action() {
    local mine="$HUB_VIEW_KEY.do.$$" verb key i
    for ((i = 0; i < 20; i++)); do
        mv "$HUB_VIEW_KEY.do" "$mine" 2>/dev/null && break
        sleep 0.05
    done
    [[ -f $mine ]] || return 0
    IFS=$'\t' read -r verb key < "$mine"
    rm -f "$mine"
    "$verb" "$key" >/dev/null 2>&1
    busy_file "$key"
    rm -f "$REPLY"
    hub_refresh
}

# The status texts of the rows being worked on, key\ttext per line, for "list".
hub_busy() {
    local file
    export BUSY=""
    for file in "${HUB_VIEW_KEY:-/none}".busy.*; do
        [[ -f $file ]] && BUSY+="$(<"$file")"$'\n'
    done
}

# Sets REPLY to the list pane's width. The first list is made before that pane
# exists.
hub_width() {
    REPLY=${FZF_COLUMNS:-}
    [[ -n $REPLY ]] && return
    read -r _ REPLY < <(stty size 2>/dev/null </dev/tty)
    REPLY=$((${REPLY:-160} * HUB_LIST_PERCENT / 100))
}

# hub_command <command> [argument ...]: the commands fzf runs in both hubs.
hub_command() {
    case $1 in
        refresh) hub_refresh ;;
        ask)     ask "${2:?verb}" "${3:?key}" "${4:-}" ;;
        answer)  answer "${2:?y|n|esc}" ;;
        do)      run_action ;;
        *)       return 2 ;;
    esac
}

# awk functions for "list": what a row looks like is the same in both hubs.
# Names are ASCII: awk counts bytes.
export HUB_AWK='
    function fit(s, w) { return length(s) > w ? substr(s, 1, w - 1) "…" : sprintf("%-" w "s", s) }
    # parent/leaf of a folder. lgtm keeps a review in
    # .git/worktrees/lgtm/<branch, / as __>: the branch says more.
    function folder(path,   n, d, name) {
        n = split(path, d, "/"); name = (n > 2 ? d[n - 1] "/" : "") d[n]
        if (path ~ /\/worktrees\/lgtm\//) { name = d[n]; gsub(/__/, "/", name) }
        return name
    }
    # One status column for all rows, wide enough for "stopping…".
    function column(width, longest) { return width - 13 < longest + 5 ? longest + 5 : width - 13 }
    function read_busy(busy,   n, i, l, w) {
        n = split(ENVIRON["BUSY"], l, "\n")
        for (i = 1; i <= n; i++) if (split(l[i], w, "\t") == 2) busy[w[1]] = w[2]
    }
    function note(key, text, busy) { return (key in busy) ? "\033[33m" busy[key] "\033[0m" : text }
'
