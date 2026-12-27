# lgtm: review a branch in a worktree of its own, so the branch you work on
# keeps its uncommitted changes.
#
#   lgtm                    pick a remote branch
#   lgtm <branch> [base]    base defaults to the remote's default branch
#   lgtm <number> [base]    a pull request (Bitbucket Data Center or GitHub)
#   lgtm                    inside a review: open its diff again
#   lgtm done               remove this review, or pick one to remove
#
# Diffview shows base...HEAD in a new tmux window. When nvim closes, a shell
# stays in the worktree.

LGTM_ROOT="${LGTM_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/lgtm}"
LGTM_SCRIPT="${${(%):-%x}:A}"

# The review worktrees of this repo, one path per line.
function _lgtm_worktrees() {
  git worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r wt; do
    [[ "$wt" == "${LGTM_ROOT:A}"/* ]] && print -r -- "$wt"
  done
}

# A review's note in its git dir: "tip", the commit lgtm checked out, or "base".
function _lgtm_note() { print -r -- "$(git -C "$1" rev-parse --absolute-git-dir)/lgtm-$2"; }

# Why a worktree holds work of yours, or nothing. HEAD away from
# the tip means a commit made here.
function _lgtm_own_work() {
  local wt="$1" tip
  [[ -n "$(git -C "$wt" status --porcelain)" ]] && { print "uncommitted changes"; return; }
  tip="$(cat "$(_lgtm_note "$wt" tip)" 2>/dev/null)"
  [[ "$(git -C "$wt" rev-parse HEAD)" != "$tip" ]] && print "commits made in the review"
}

# Diffview in a review. NVIM_TOOL_TAB: no session, no tree, and nvim quits with
# Diffview (nvim/lua/features/tool-tab.lua). Not in a subshell: tmux would see
# zsh in front, not nvim, and keep Ctrl-h/j/k/l for itself.
function _lgtm_diff() {
  local old="$PWD" base
  base="$(cat "$(_lgtm_note "$1" base)")" || return
  cd -q "$1" || return
  NVIM_TOOL_TAB=review LGTM_BASE="$base" nvim
  cd -q "$old"
}

# The remote branches as a table for fzf, newest first: the branch, a tab, then
# the row. The first line is the header. "New" counts the commits not in base.
function _lgtm_table() {
  local base="$1" line b age author ahead subject
  local -a rows f
  local -i wb=6 wa=6 max=$(( COLUMNS * 45 / 100 ))
  local sep=$'\e[90m │ \e[0m'

  rows=("${(@f)$(git for-each-ref --sort=-committerdate refs/remotes/origin --exclude=refs/remotes/origin/HEAD \
    --format="%(refname:lstrip=3)%09%(committerdate:relative)%09%(authorname)%09%(ahead-behind:$base)%09%(subject)")}")
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    (( ${(m)#f[1]} > wb )) && wb=${(m)#f[1]}
    (( ${(m)#f[3]} > wa )) && wa=${(m)#f[3]}
  done
  (( wb > max )) && wb=max
  (( wa > 18 )) && wa=18

  # (mr:n:) pads or cuts to n columns, and (m) counts wide letters right.
  print -r -- $'\t'"${(mr:wb:):-Branch}$sep${(ml:4:):-Age}$sep${(mr:wa:):-Author}$sep${(ml:3:):-New}${sep}Last commit"
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    b=$f[1] age=$f[2] author=$f[3] ahead=${f[4]%% *} subject=$f[5]
    [[ "origin/$b" == "$base" ]] && continue
    # "3 days ago" -> 3d, "2 months ago" -> 2mo
    age=${age%% ago*}; age=${age%%,*}
    case $age in
      *month*) age=${age%% *}mo ;;
      *) age=${age%% *}${${age#* }[1]} ;;
    esac
    (( ${(m)#b} > wb )) && b="${(mr:wb-1:)b}…"
    (( ${(m)#author} > wa )) && author="${(mr:wa-1:)author}…"
    print -r -- "$f[1]"$'\t'"${(mr:wb:)b}$sep"$'\e[33m'"${(ml:4:)age}$sep"$'\e[36m'"${(mr:wa:)author}$sep"$'\e[32m'"${(ml:3:)ahead}$sep$subject"
  done
}

# Fetch, then print the table again. fzf runs this behind the open picker, so ssh
# must not ask for anything here. $2 gets a line when the fetch worked.
function _lgtm_refresh() {
  SSH_ASKPASS=/usr/bin/false SSH_ASKPASS_REQUIRE=force GIT_TERMINAL_PROMPT=0 \
    git fetch --quiet --prune origin 2>/dev/null && echo ok > "$2"
  _lgtm_table "$1"
}

# Pick a branch from the last fetch at once, while a new fetch runs. Prints it.
function _lgtm_pick() {
  local base="$1" fetched="$2" row
  row="$(_lgtm_table "$base" |
    COLUMNS=$COLUMNS fzf --ansi --reverse --height=70% --delimiter=$'\t' --with-nth=2 --header-lines=1 --info=inline-right \
      --prompt="Review against $base > " \
      --with-shell='zsh -fc' \
      --bind="load:unbind(load)+reload-sync(source ${(q)LGTM_SCRIPT}; _lgtm_refresh ${(q)base} ${(q)fetched})" \
      --preview="git log --color=always --format='%C(yellow)%h%Creset %s %C(dim)%an, %ar%Creset' -50 $base..origin/{1}" \
      --preview-window=down,35%)" || return
  print -r -- "${row%%$'\t'*}"
}

# The tmux window of a review, as "<window id> <tty>".
function _lgtm_window() {
  [[ -n "$TMUX" ]] || return
  local id tty wt
  tmux list-panes -a -F '#{window_id} #{pane_tty} #{@lgtm}' |
    while read -r id tty wt; do
      [[ "$wt" == "$1" ]] && { print -r -- "$id $tty"; return; }
    done
}

function _lgtm_done() {
  local top wt why reply win main
  top="$(git rev-parse --show-toplevel)"
  if [[ "$top" == "${LGTM_ROOT:A}"/* ]]; then
    wt="$top"
  else
    wt="$(_lgtm_worktrees)"
    [[ -n "$wt" ]] || { echo "lgtm: no reviews in this repo"; return 0; }
    wt="$(fzf --reverse --height=12 --delimiter=/ --with-nth=-1 --prompt='Remove review > ' <<< "$wt")" || return 0
    win="$(_lgtm_window "$wt")"
    # By tty: tmux names the shell that started nvim, not nvim.
    if [[ -n "$win" ]] && ps -o comm= -t "${win#* }" | grep -q nvim; then
      echo "lgtm: nvim is still open in that review, close it first" >&2
      return 1
    fi
  fi

  why="$(_lgtm_own_work "$wt")"
  if [[ -n "$why" ]]; then
    git -C "$wt" status --short
    read -r "reply?This review has $why. Delete them? [y/N] "
    [[ "$reply" == [yY] ]] || return 1
  fi

  main="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
  [[ "$top" == "$wt" ]] && cd "$main"
  git -C "$main" worktree remove --force "$wt" || return
  _lgtm_drop_java_index "$wt"
  echo "lgtm: removed ${wt:t}"
  if [[ -n "$win" ]]; then
    tmux kill-window -t "${win%% *}"
  elif [[ "$top" == "$wt" && -n "$LGTM_WINDOW" && -z "$NVIM" ]]; then
    exit 0
  fi
}

# Put the review $1 at commit $2, unless it holds work of yours. The repo's hooks
# stay out: a review needs no install step, and husky costs time.
function _lgtm_checkout() {
  local wt="$1" commit="$2" why
  local -a git=(git -c core.hooksPath=/dev/null -c checkout.workers=0)
  if [[ -d "$wt" ]]; then
    why="$(_lgtm_own_work "$wt")"
    if [[ -n "$why" ]]; then
      echo "lgtm: kept the old version of $3, the review has $why" >&2
      return 0
    fi
    [[ "$(git -C "$wt" rev-parse HEAD)" == "$commit" ]] && return 0
    $git -C "$wt" checkout --quiet --detach "$commit" || return
  else
    echo "lgtm: checking out $3..."
    # Detached: no local branch to clean up, and no clash with one checked out.
    $git worktree add --quiet --detach "$wt" "$commit" || return
  fi
  # Git distrusts an index as old as its files and reads every file again. Each
  # first read waits for the virus scanner: 12-25 s for 3600 files. So date the
  # index 2 s later. Nothing can edit the files in between.
  /usr/bin/touch -A 02 "$(git -C "$wt" rev-parse --absolute-git-dir)/index"
  print -r -- "$commit" > "$(_lgtm_note "$wt" tip)"
}

# nvim-jdtls keeps an index per folder, up to hundreds of MB. The name comes from
# nvim/lua/plugins/jdtls.lua.
function _lgtm_drop_java_index() {
  local hash="$(print -rn -- "$1" | shasum -a 256)"
  rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/jdtls-workspace/${1:t}-${hash[1,8]}"
}

function lgtm() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "lgtm: not a git repo" >&2; return 1; }

  # In nvim's :terminal, .zshrc drops $TMUX. Ask nvim for it, or the review
  # opens as an nvim inside nvim.
  if [[ -z "$TMUX" && -n "$NVIM" ]]; then
    local -x TMUX TMUX_PANE
    TMUX="$(nvim --headless --server "$NVIM" --remote-expr '$TMUX' 2>/dev/null)"
    TMUX_PANE="$(nvim --headless --server "$NVIM" --remote-expr '$TMUX_PANE' 2>/dev/null)"
  fi

  [[ "$1" == done ]] && { _lgtm_done; return; }

  local what="$1" base="$2" url ref name commit wt why win fetched new
  wt="$(git rev-parse --show-toplevel)"
  if [[ -z "$what" && "$wt" == "${LGTM_ROOT:A}"/* ]]; then
    _lgtm_diff "$wt"
    return
  fi

  url="$(git remote get-url origin)" || return
  if [[ -z "$base" ]]; then
    base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD)" ||
      { echo "lgtm: no default branch known, run: git remote set-head origin --auto" >&2; return 1; }
  fi

  if [[ -z "$what" ]]; then
    fetched="$(mktemp)"
    what="$(_lgtm_pick "$base" "$fetched")"
    why="$(<"$fetched")"
    rm -f "$fetched"
    [[ -n "$what" ]] || return 0
  fi
  # Also when the pick came before the picker's own fetch was done.
  if [[ -z "$why" ]]; then
    echo "lgtm: fetching..."
    why="$(git fetch --quiet --prune origin 2>&1)" ||
      echo "lgtm: fetch failed, using the branches from the last one (${why%%$'\n'*})" >&2
  fi
  git rev-parse --quiet --verify "refs/remotes/origin/$base" >/dev/null && base="origin/$base"

  if [[ "$what" == <-> ]]; then
    # Both servers publish a request's head as a ref; only the name differs.
    ref="refs/pull-requests/$what/from"
    [[ "$url" == *github.com* ]] && ref="refs/pull/$what/head"
    git fetch --quiet origin "$ref" || { echo "lgtm: cannot fetch pull request $what" >&2; return 1; }
    commit="$(git rev-parse FETCH_HEAD)"
    name="pr-$what"
  else
    what="${what#origin/}"
    commit="$(git rev-parse --quiet --verify "refs/remotes/origin/$what^{commit}")" ||
      { echo "lgtm: no branch $what on origin" >&2; return 1; }
    name="${what//\//__}"
  fi
  git rev-parse --quiet --verify "$base^{commit}" >/dev/null || { echo "lgtm: unknown base $base" >&2; return 1; }

  # One folder per clone: two clones may share a name.
  wt="$(git rev-parse --path-format=absolute --git-common-dir)"
  wt="${LGTM_ROOT:A}/${${url:t}%.git}-$(cksum <<< "$wt" | cut -d' ' -f1)/$name"

  # The window opens in the background now: its shell starts during the checkout.
  if [[ -n "$TMUX" ]]; then
    win="$(_lgtm_window "$wt")"
    win="${win%% *}"
    if [[ -z "$win" ]]; then
      mkdir -p "${wt:h}"
      win="$(tmux new-window -d -P -F '#{window_id}' -c "${wt:h}" -n "review ${name##*__}" -e LGTM_WINDOW=1)" || return
      tmux set-option -w -t "$win" @lgtm "$wt" \; set-option -w -t "$win" @manual_name 1
      new=1
    fi
  fi

  if ! _lgtm_checkout "$wt" "$commit" "$what"; then
    [[ -n "$new" ]] && tmux kill-window -t "$win"
    return 1
  fi
  print -r -- "$base" > "$(_lgtm_note "$wt" base)"

  if [[ -z "$TMUX" ]]; then
    _lgtm_diff "$wt"
    echo "lgtm: the review is in $wt"
    return
  fi
  # Also when its nvim was closed. Ctrl-u: a half-typed line must not run.
  if [[ -n "$new" || "$(tmux display-message -p -t "$win" '#{pane_current_command}')" == zsh ]]; then
    tmux send-keys -t "$win" C-u " cd ${(q)wt} && lgtm" Enter
  fi
  tmux select-window -t "$win" \; switch-client -t "$(tmux display-message -p -t "$win" '#{session_id}')"
}
