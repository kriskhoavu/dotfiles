# lgtm: review a branch in a worktree of its own, so the branch you work on
# keeps its uncommitted changes.
#
#   lgtm                    pick a remote branch, or a worktree (Tab). Vim keys move, /
#                           searches, b compares with another branch, a number opens
#                           that pull request
#   lgtm <branch> [base]    base defaults to the remote's default branch
#   lgtm <number> [base]    a pull request (Bitbucket Data Center or GitHub)
#   lgtm                    inside a review: open its diff again
#   lgtm . [base]           the diff of the worktree you are in, with its
#                           uncommitted changes
#   lgtm done               remove this review, or pick one to remove
#   lgtm token              store a Bitbucket token: a pull request then shows its
#                           comments and is compared with its own target branch
#
# Diffview shows base...HEAD in a new tmux window. When nvim closes, a shell
# stays in the worktree. A review that exists opens as it is, and nvim looks for
# new commits behind it (nvim/lua/features/review.lua).

LGTM_SCRIPT="${${(%):-%x}:A}"
LGTM_DAYS=30

# lgtm keeps one line on the screen: each message replaces the one before. Keep
# progress short, a line that wraps cannot be replaced.
# _lgtm_say is for progress, _lgtm_end for the last message.
function _lgtm_say() { print -rn -- $'\r\e[K'"lgtm: $1" >&2; }
function _lgtm_end() { print -r -- $'\r\e[K'"lgtm: $1" >&2; }

# Why git or curl failed, in a few words. ssh ends its lines with \r.
function _lgtm_reason() {
  case "$1" in
    *"Could not resolve"* | *"timed out"* | *"unreachable"* | *"No route"*) print offline ;;
    *) print -r -- "${${1%%$'\n'*}//$'\r'/}" ;;
  esac
}

# Where this repo's reviews are: .git/worktrees/lgtm. Git keeps its own notes on
# each worktree in .git/worktrees, and "git gc" deletes what it does not know
# there, with the files in it. A file named "locked" keeps it away.
function _lgtm_root() { print -r -- "${$(git rev-parse --path-format=absolute --git-common-dir):A}/worktrees/lgtm"; }
function _lgtm_protect() {
  mkdir -p "$1" && [[ -e "$1/locked" ]] || print "lgtm keeps its reviews here" > "$1/locked"
}

# The review worktrees of this repo, one path per line.
function _lgtm_worktrees() {
  local root="$(_lgtm_root)"
  git worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r wt; do
    [[ "$wt" == "$root"/* ]] && print -r -- "$wt"
  done
}

# A review's note in its git dir:
#   ref       what it follows: refs/heads/<branch>, or the pull request's ref
#   tip       the commit lgtm checked out
#   base      what it is compared with. own-base: you named it
#   fresh     its age is the age of the last fetch, no need to look for news
#   next      the commit and the base that _lgtm_check found
function _lgtm_note() { print -r -- "$(git -C "$1" rev-parse --absolute-git-dir)/lgtm-$2"; }

# git fetch, with an ssh connection that stays open 5 minutes for the next one:
# an ssh login takes seconds on a slow line. When the VPN drops, the keepalive
# closes it within a minute. An ssh command of your own wins.
function _lgtm_fetch() {
  if [[ -z "$GIT_SSH_COMMAND$GIT_SSH" ]] && ! git config core.sshCommand >/dev/null; then
    local -x GIT_SSH_COMMAND="ssh -o ControlMaster=auto -o ControlPersist=300 -o ServerAliveInterval=15"
    GIT_SSH_COMMAND+=" -o ControlPath=~/.ssh/lgtm-%C"
  fi
  # A request's ref is not in the default refspec, so name both.
  local -a refs
  [[ -n "$1" && "$1" != refs/heads/* ]] && refs=("$1" '+refs/heads/*:refs/remotes/origin/*')
  git fetch --quiet --prune origin $refs
}

# The same where nobody can answer a question of ssh.
function _lgtm_fetch_silent() {
  SSH_ASKPASS=/usr/bin/false SSH_ASKPASS_REQUIRE=force GIT_TERMINAL_PROMPT=0 _lgtm_fetch "$@"
}

# The commit of a ref after _lgtm_fetch.
function _lgtm_commit() {
  if [[ "$1" == refs/heads/* ]]; then
    git rev-parse --quiet --verify "refs/remotes/origin/${1#refs/heads/}^{commit}"
  else
    awk -v ref="'$1'" '$2 == ref || $3 == ref { print $1; exit }' "$(git rev-parse --git-path FETCH_HEAD)"
  fi
}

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
# With $2, the files on disk against that commit, where $3 split off.
function _lgtm_diff() {
  local old="$PWD" base
  base="${2:-$(cat "$(_lgtm_note "$1" base)")}"
  [[ -n "$base" ]] || return
  cd -q "$1" || return
  [[ -n "$TMUX" ]] && tmux set-option -w -t "$TMUX_PANE" @lgtm_base "${3:-$base}"
  local -x NVIM_TOOL_TAB=review LGTM_BASE="$base" LGTM_SCRIPT="$LGTM_SCRIPT" LGTM_LOCAL="${2:+1}"
  # Read by nvim/lua/features/pr-comments.lua.
  [[ "$1" == "$(_lgtm_root)"/pr-<-> && "$(git remote get-url origin)" != *github.com* ]] && local -x LGTM_PR="${1:t:s/pr-/}"
  # Read by nvim/lua/features/review.lua.
  local -a fresh=("$(_lgtm_note "$1" fresh)"(Nms-60))
  [[ -z "$2$fresh" && -e "$(_lgtm_note "$1" ref)" ]] && local -x LGTM_CHECK=1
  nvim
  cd -q "$old"
}

# origin on Bitbucket, one per line: web address, project, repo. The web address
# is https on the host of origin, or `git config lgtm.url`.
function _lgtm_server() {
  local url="$(git remote get-url origin)" host dir
  host="${${url#*://}#*@}"
  host="${host%%[:/]*}"
  dir="${url:h}"
  print -rl -- "$(git config lgtm.url || print -r -- "https://$host")" "${${dir:t}##*:}" "${${url:t}%.git}"
}

# GET a path below the repo's REST address. The token's Keychain entry is named
# after the server, so another origin never gets it. It goes to curl by stdin:
# arguments show up in ps.
function _lgtm_api() {
  local token
  local -a server=("${(@f)$(_lgtm_server)}")
  token="$(security find-generic-password -s lgtm -a "$server[1]" -w 2>/dev/null)" ||
    { echo "No Bitbucket token, run: lgtm token" >&2; return 1; }
  print -r -- "header = \"Authorization: Bearer $token\"" |
    curl --config - --silent --show-error --fail --max-time 15 \
      "$server[1]/rest/api/1.0/projects/$server[2]/repos/$server[3]/$1"
}

# The target branch of a pull request, as origin/<branch>.
function _lgtm_target() {
  local json
  json="$(_lgtm_api "pull-requests/$1")" && jq -er '"origin/" + .toRef.displayId' <<< "$json"
}

function _lgtm_token() {
  local -a server=("${(@f)$(_lgtm_server)}")
  echo "Create an HTTP access token at $server[1] (Manage account > HTTP access tokens)."
  echo "Read permission is enough. Paste it here, it stays hidden:"
  security add-generic-password -U -s lgtm -a "$server[1]" -w || return
  _lgtm_api "branches?limit=1" >/dev/null && echo "lgtm: the token works"
}

# The rows of the picker before the layout, newest first. Fields between tabs: key,
# name, age, who, commits not in base, last commit. $2 is the picker's tab:
#   Branches    remote branches of the last LGTM_DAYS days with new commits
#   Worktrees   the other worktrees of this repo. The key is the path
# or Base: base itself, then all other remote branches.
function _lgtm_rows() {
  local base="$1" all commit here root line wt head who name
  local -a wts heads whos f
  local -A info
  local -i i
  if [[ "$2" == Base ]]; then
    git for-each-ref "refs/remotes/$base" --format="%(refname:lstrip=3)%09%(refname:lstrip=3)%09%(committerdate:relative)%09%(authorname)%090%09%(subject)"
    all=1
  fi
  if [[ "$2" != Worktrees ]]; then
    # The commit, not the name: ahead-behind fails on a name with a bracket.
    commit="$(git rev-parse "$base^{commit}")" || return
    git for-each-ref --sort=-committerdate refs/remotes/origin --exclude=refs/remotes/origin/HEAD \
      --format="%(refname:lstrip=3)%09%(committerdate:relative)%09%(authorname)%09%(ahead-behind:$commit)%09%(committerdate:unix)%09%(subject)" |
      awk -F'\t' -v OFS='\t' -v base="$base" -v all="$all" -v since=$(( $(date +%s) - LGTM_DAYS * 86400 )) '
        "origin/" $1 != base && (all || ($5 >= since && $4 !~ /^0 /)) { sub(/ .*/, "", $4); print $1, $1, $2, $3, $4, $6 }'
    return
  fi

  here="$(git rev-parse --show-toplevel)" root="$(_lgtm_root)"
  git worktree list --porcelain | while IFS= read -r line; do
    case "$line" in
      "worktree "*) wt="${line#worktree }" head="" who="no branch" ;;
      "HEAD "*) head="${line#HEAD }" ;;
      "branch "*) who="${line#branch refs/heads/}" ;;
      # A blank line ends a worktree. One without a commit has a HEAD of zeros.
      "") [[ -e "$wt/.git" && "$wt" != "$here" && "$head" == *[1-9a-f]* ]] && wts+=("$wt") heads+=("$head") whos+=("$who") ;;
    esac
  done
  (( $#wts )) || return 0
  # One git log for all: a git call per worktree adds up.
  git log --no-walk=unsorted --format='%H%x09%ct%x09%cr%x09%s' $heads |
    while IFS= read -r line; do info[${line%%$'\t'*}]="${line#*$'\t'}"; done
  for i in {1..$#wts}; do
    name="${wts[i]:t}" who="$whos[i]"
    [[ "$wts[i]" == "$root"/* ]] && name="${name//__//}" who="lgtm review"
    f=("${(@ps:\t:)info[$heads[i]]}")
    print -r -- "$f[1]"$'\t'"$wts[i]"$'\t'"$name"$'\t'"$f[2]"$'\t'"$who"$'\t'"$(git rev-list --count "$base..$heads[i]")"$'\t'"$f[3]"
  done | sort -rn | cut -f2-
}

# Those rows as a table for fzf: the key, a tab, then the row. The first line is
# the header.
function _lgtm_table() {
  local line b age author sep=$'\e[90m │ \e[0m' first=Branch second=Author
  local -a rows f
  local -i wb=8 wa=6 amax=18 max=$(( COLUMNS * 45 / 100 ))
  [[ "$2" == Worktrees ]] && first=Worktree second=Branch amax=$(( COLUMNS * 30 / 100 ))

  rows=("${(@f)$(_lgtm_rows "$1" "$2")}")
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    (( ${(m)#f[2]} > wb )) && wb=${(m)#f[2]}
    (( ${(m)#f[4]} > wa )) && wa=${(m)#f[4]}
  done
  (( wb > max )) && wb=max
  (( wa > amax )) && wa=amax

  # (mr:n:) pads or cuts to n columns, and (m) counts wide letters right.
  print -r -- $'\t'"${(mr:wb:):-$first}$sep${(ml:4:):-Age}$sep${(mr:wa:):-$second}$sep${(ml:3:):-New}${sep}Last commit"
  for line in $rows; do
    f=("${(@ps:\t:)line}")
    b=$f[2] age=$f[3] author=$f[4]
    # "3 days ago" -> 3d, "2 months ago" -> 2mo
    age=${age%% ago*}; age=${age%%,*}
    case $age in
      *month*) age=${age%% *}mo ;;
      *) age=${age%% *}${${age#* }[1]} ;;
    esac
    (( ${(m)#b} > wb )) && b="${(mr:wb-1:)b}…"
    (( ${(m)#author} > wa )) && author="${(mr:wa-1:)author}…"
    print -r -- "$f[1]"$'\t'"${(mr:wb:)b}$sep"$'\e[33m'"${(ml:4:)age}$sep"$'\e[36m'"${(mr:wa:)author}$sep"$'\e[32m'"${(ml:3:)f[5]}$sep$f[6]"
  done
}

LGTM_TABS=(Branches Worktrees)

# As in the tmux hubs: letters are vim keys until "/" opens the search. A digit or
# "#" opens it too, for a pull request.
LGTM_LETTERS="/,#,j,k,g,G,h,l,b,q,0,1,2,3,4,5,6,7,8,9"
LGTM_SEARCH="show-input+unbind($LGTM_LETTERS)"
LGTM_NORMAL="hide-input+rebind($LGTM_LETTERS)"

# The picker keeps its state in files of one folder, $1 in the functions below:
#   tab       the open tab
#   base      the remote's default branch
#   item      exists while the list shows branches to compare with. What to review:
#             a branch, the path of a worktree, or #<pull request>
#   query     what you typed before that list opened
#   pos       the line of the cursor at that time
#   fetched   has a line when the fetch worked
#   pick      the result, as in item
#   chosen    the branch to compare it with, if you picked one

# The table for that state. With $2, fetch first. The keys of the bases start with
# "base:", so a fast Enter on the list before does not count for the next one.
function _lgtm_view() {
  local base="$(<"$1/base")"
  [[ -z "$2" || -s "$1/fetched" ]] || { _lgtm_fetch_silent 2>/dev/null && echo ok > "$1/fetched"; }
  if [[ -e "$1/item" ]]; then _lgtm_table "$base" Base | sed '2,$s/^/base:/'; else _lgtm_table "$base" "$(<"$1/tab")"; fi
}

# No brackets in the prompt and the footer: they end the fzf action.
function _lgtm_prompt() {
  local item
  [[ -e "$1/item" ]] || { print -rn -- "Review > "; return; }
  item="$(<"$1/item")"
  [[ "$item" == /* ]] && item="${${item:t}//__//}"
  print -rn -- "Compare ${item//[()]/} with > "
}

function _lgtm_footer() {
  local tab base="$(<"$1/base")"
  local -a out
  if [[ -e "$1/item" ]]; then
    print -rn -- $'\e[1;38;5;208m'"${"$(_lgtm_prompt "$1")"% > }"$'\e[0m   \e[90mEnter: open the diff | /: search | Esc: back\e[0m'
    return
  fi
  for tab in $LGTM_TABS; do
    [[ "$tab" == "$(<"$1/tab")" ]] && out+=($'\e[1;38;5;208m'"★ $tab"$'\e[0m') || out+=($'\e[90m'"$tab"$'\e[0m')
  done
  print -rn -- "${(pj: \e[90m|\e[0m :)out}"$'   \e[90mEnter: compare with '"${${base#origin/}//[()]/}"$' | b: with another branch | /: search | Number: pull request\e[0m'
}

# The pull request in the query $2, or nothing. $1 is the row under the cursor:
# 789 means that row when its name has 789. #789 is always a pull request.
function _lgtm_typed_pr() {
  local key="$1" query="${2// /}"
  [[ "$key" == /* ]] && key="${key:t}"
  [[ "$query" == \#<-> || ( "$query" == <-> && "$key" != *"$query"* ) ]] && print -r -- "${query#\#}"
}

# What a key does. Prints the actions for fzf. $3 is the row, $4 the query.
function _lgtm_key() {
  local state="$1" item pr load="source ${(q)LGTM_SCRIPT}; _lgtm_view ${(q)1}" query="clear-query+first+$LGTM_NORMAL"
  if [[ "$2" != loaded && "$3" != base:* ]]; then
    pr="$(_lgtm_typed_pr "$3" "$4")"
    # A fast key after a new tab still has a row of the tab before: ignore it.
    [[ "$(<"$state/tab")" == Worktrees ]] && item="${(M)3:#/*}" || item="${3:#/*}"
    [[ -n "$pr" ]] && item="#$pr"
  fi
  case "$2" in
    loaded)
      if [[ -e "$state/pos" && ! -e "$state/item" ]]; then
        print -rn -- "pos($(<"$state/pos"))"
        rm "$state/pos"
      fi
      [[ -s "$state/fetched" ]] || print -rn -- "+reload-sync($load fetch)"
      return ;;
    next | previous)
      [[ -e "$state/item" ]] && return
      local -i step=0
      [[ "$2" == previous ]] && step=$(( $#LGTM_TABS - 2 ))
      print -r -- "$LGTM_TABS[$(( (${LGTM_TABS[(Ie)$(<"$state/tab")]} + step) % $#LGTM_TABS + 1 ))]" > "$state/tab"
      query="" ;;
    choose)
      [[ -n "$item" && ! -e "$state/item" ]] || return
      print -r -- "$item" > "$state/item"
      print -r -- "$4" > "$state/query"
      print -r -- "${FZF_POS:-1}" > "$state/pos" ;;
    enter)
      if [[ -e "$state/item" ]]; then
        [[ "$3" == base:* ]] || return
        print -r -- "origin/${3#base:}" > "$state/chosen"
        item="$(<"$state/item")"
      fi
      [[ -n "$item" ]] || return
      print -r -- "$item" > "$state/pick"
      print abort
      return ;;
    escape)
      if [[ "$FZF_INPUT_STATE" == enabled ]]; then
        # The cursor stays on the line that you found.
        print -r -- "track-current+clear-query+$LGTM_NORMAL"
        return
      fi
      [[ -e "$state/item" ]] || { print abort; return; }
      rm "$state/item"
      query="clear-query"
      [[ -n "$(<"$state/query")" ]] && query="$LGTM_SEARCH+transform-query(cat ${(q)state}/query)" ;;
  esac
  # A reload stops a fetch that still runs, so the next load starts it again.
  [[ -s "$state/fetched" && "$2" != escape ]] || print -rn -- "rebind(load)+"
  print -r -- "${query:+$query+}change-prompt($(_lgtm_prompt "$state"))+change-footer($(_lgtm_footer "$state"))+reload-sync($load)"
}

function _lgtm_preview() {
  local state="$1" key="$2" pr item base="$(<"$1/base")"
  local -a log=(log --color=always --format='%C(yellow)%h%Creset %s %C(dim)%an, %ar%Creset' -50)
  if [[ -e "$state/item" ]]; then
    [[ "$key" == base:* ]] || return
    key="${key#base:}" item="$(<"$state/item")"
    case "$item" in
      \#<->) print -r -- "Enter: compare pull request ${item#\#} with $key" ;;
      /*) git -C "$item" $log "origin/$key..HEAD" ;;
      *) git $log "origin/$key..origin/$item" ;;
    esac
    return
  fi
  pr="$(_lgtm_typed_pr "$key" "$3")"
  if [[ -n "$pr" ]]; then
    print -r -- "Enter: open pull request $pr"
  elif [[ "$key" == /* ]]; then
    # No lock: fzf kills the preview, and a lock left behind blocks a commit.
    git --no-optional-locks -C "$key" -c color.status=always status --short
    git -C "$key" $log "$base..HEAD"
  elif [[ -n "$key" && "$key" != base:* ]]; then
    git $log "$base..origin/$key"
  fi
}

# Pick from the last fetch at once, while a new fetch runs. The result is in the
# files of the folder $2.
function _lgtm_pick() {
  local state="$2" load="source ${(q)LGTM_SCRIPT}; " key bind
  local -a binds
  print -r -- "$1" > "$state/base"
  print -r -- $LGTM_TABS[1] > "$state/tab"
  for key bind in tab,l next shift-tab,h previous ctrl-b,b choose enter enter esc escape; do
    binds+=(--bind="${key}:transform($load _lgtm_key ${(q)state} $bind {1} {q})")
  done
  for key in \# {0..9}; do
    binds+=(--bind="${key}:$LGTM_SEARCH+change-query($key)")
  done
  binds+=(
    --bind="/:$LGTM_SEARCH"
    --bind="j:down,k:up,g:first,G:last,q:abort"
    --bind="ctrl-d:half-page-down"
    --bind='ctrl-u:transform:[[ $FZF_INPUT_STATE == hidden ]] && echo half-page-up || echo unix-line-discard'
  )
  _lgtm_view "$state" |
    COLUMNS=$COLUMNS fzf --ansi --reverse --height=70% --delimiter=$'\t' --with-nth=2 --header-lines=1 --info=inline-right --no-input \
      --prompt="$(_lgtm_prompt "$state")" \
      --footer="$(_lgtm_footer "$state")" \
      --with-shell='zsh -fc' \
      --bind="load:unbind(load)+transform($load _lgtm_key ${(q)state} loaded)" \
      $binds \
      --preview="$load _lgtm_preview ${(q)state} {1} {q}" \
      --preview-window=down,35%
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

# By tty: tmux names the shell that started nvim, not nvim.
function _lgtm_in_nvim() {
  local win="$(_lgtm_window "$1")"
  [[ -n "$win" ]] && ps -o comm= -t "${win#* }" | grep -q nvim
}

# The base of a review: the one its open diff has, or the one in its note.
function _lgtm_shown_base() {
  local win="$(_lgtm_window "$1")" base
  _lgtm_in_nvim "$1" && base="$(tmux show-options -wqv -t "${win%% *}" @lgtm_base)"
  print -r -- "${base:-$(cat "$(_lgtm_note "$1" base)" 2>/dev/null)}"
}

function _lgtm_done() {
  local top wt why reply win main
  top="$(git rev-parse --show-toplevel)"
  if [[ "$top" == "$(_lgtm_root)"/* ]]; then
    wt="$top"
  else
    wt="$(_lgtm_worktrees)"
    [[ -n "$wt" ]] || { echo "lgtm: no reviews in this repo"; return 0; }
    wt="$(fzf --reverse --height=12 --delimiter=/ --with-nth=-1 --prompt='Remove review > ' <<< "$wt")" || return 0
    win="$(_lgtm_window "$wt")"
    if _lgtm_in_nvim "$wt"; then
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

# Put the review $1 at commit $2, unless it holds work of yours: then it adds to
# the caller's `notes`. The repo's hooks
# stay out: a review needs no install step, and husky costs time.
function _lgtm_checkout() {
  local wt="$1" commit="$2" why
  local -a git=(git -c core.hooksPath=/dev/null -c checkout.workers=0)
  if [[ -d "$wt" ]]; then
    why="$(_lgtm_own_work "$wt")"
    if [[ -n "$why" ]]; then
      notes+=("not updated: $why")
      return 0
    fi
    [[ "$(git -C "$wt" rev-parse HEAD)" == "$commit" ]] && return 0
    $git -C "$wt" checkout --quiet --detach "$commit" || return
  else
    _lgtm_say "checking out..."
    _lgtm_protect "${wt:h}" || return
    # Detached: no local branch to clean up, and no clash with one checked out.
    $git worktree add --quiet --detach "$wt" "$commit" || return
  fi
  # Git distrusts an index as old as its files and reads every file again. Each
  # first read waits for the virus scanner: 12-25 s for 3600 files. So date the
  # index 2 s later. Nothing can edit the files in between.
  /usr/bin/touch -A 02 "$(git -C "$wt" rev-parse --absolute-git-dir)/index"
  print -r -- "$commit" > "$(_lgtm_note "$wt" tip)"
}

# For nvim, inside a review: look for news. Prints "commits <n>" (0: the branch was
# rewritten) and "base <branch>", or nothing.
function _lgtm_check() {
  local wt="$PWD" ref base target commit api
  ref="$(cat "$(_lgtm_note "$wt" ref)")" && base="$(cat "$(_lgtm_note "$wt" base)")" || return
  if [[ "$ref" == refs/pull-requests/* && ! -e "$(_lgtm_note "$wt" own-base)" ]]; then
    exec {api}< <(_lgtm_target "${wt:t:s/pr-/}" 2>/dev/null)
  fi
  _lgtm_fetch_silent "$ref" || return
  commit="$(_lgtm_commit "$ref")"
  [[ -n "$commit" ]] || { echo "the branch is gone from origin" >&2; return 1; }
  [[ -n "$api" ]] && { target="$(cat <&$api)"; exec {api}<&-; }
  git rev-parse --quiet --verify "$target^{commit}" >/dev/null || target="$base"

  print -rl -- "$commit" "$target" > "$(_lgtm_note "$wt" next)"
  [[ "$commit" != "$(cat "$(_lgtm_note "$wt" tip)")" ]] && echo "commits $(git rev-list --count "HEAD..$commit")"
  [[ "$target" != "$base" ]] && echo "base $target"
  return 0
}

# For nvim, inside a review: take what _lgtm_check found. Prints the base.
function _lgtm_update() {
  local wt="$PWD" why
  local -a next=("${(@f)$(<"$(_lgtm_note "$wt" next)")}")
  why="$(_lgtm_own_work "$wt")"
  [[ -n "$why" ]] && { echo "the review has $why" >&2; return 1; }
  _lgtm_checkout "$wt" "$next[1]" || return
  [[ -n "$TMUX" ]] && tmux set-option -w -t "$TMUX_PANE" @lgtm_base "$next[2]"
  print -r -- "$next[2]" | tee "$(_lgtm_note "$wt" base)"
}

# nvim-jdtls keeps an index per folder, up to hundreds of MB. The name comes from
# nvim/lua/plugins/jdtls.lua.
function _lgtm_drop_java_index() {
  local hash="$(print -rn -- "$1" | shasum -a 256)"
  rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/jdtls-workspace/${1:t}-${hash[1,8]}"
}

# An empty window for a review, in the background. Prints its id.
function _lgtm_new_window() {
  local win name="${1:t}"
  win="$(tmux new-window -d -P -F '#{window_id}' -c "$PWD" -n "review ${name##*__}" -e LGTM_WINDOW=1)" || return
  tmux set-option -w -t "$win" @lgtm "$1" \; set-option -w -t "$win" @manual_name 1
  print -r -- "$win"
}

# Show a review or another worktree: in its window, or here without tmux. $2 is a
# base that you named.
function _lgtm_open() {
  local wt="$1" base="$2" win
  local -a run=(lgtm)
  [[ -n "$base" || "$wt" != "$(_lgtm_root)"/* ]] && run+=(. $base)
  if [[ -z "$TMUX" ]]; then
    ( cd -q "$wt" && $run )
    return
  fi
  win="$(_lgtm_window "$wt")"
  win="${win%% *}"
  # An open diff keeps its base, so do not show it as the one you asked for.
  if [[ -n "$base" && -n "$win" && "$(tmux show-options -wqv -t "$win" @lgtm_base)" != "$base" ]] && _lgtm_in_nvim "$wt"; then
    _lgtm_end "this worktree is open against another base, close that diff first (q)"
    return 1
  fi
  [[ -n "$win" ]] || win="$(_lgtm_new_window "$wt")" || return
  # Not when nvim runs there. Ctrl-u: a half-typed line must not run.
  if [[ "$(tmux display-message -p -t "$win" '#{pane_current_command}')" == zsh ]]; then
    tmux send-keys -t "$win" C-u " cd ${(q)wt} && ${(j: :)${(@q)run}}" Enter
  fi
  tmux select-window -t "$win" \; switch-client -t "$(tmux display-message -p -t "$win" '#{session_id}')"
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
  [[ "$1" == token ]] && { _lgtm_token; return; }

  local what="$1" base="$2" root="$(_lgtm_root)" url ref name commit wt why state new api
  local -a notes
  wt="$(git rev-parse --show-toplevel)"
  if [[ ( -z "$what" || "$what" == . && -z "$base" ) && "$wt" == "$root"/* ]]; then
    _lgtm_diff "$wt"
    return
  fi

  url="$(git remote get-url origin)" || return
  if [[ -z "$base" ]]; then
    base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD)" ||
      { echo "lgtm: no default branch known, run: git remote set-head origin --auto" >&2; return 1; }
  fi

  if [[ "$what" == . ]]; then
    git rev-parse --quiet --verify "refs/remotes/origin/$base" >/dev/null && base="origin/$base"
    git rev-parse --quiet --verify "$base^{commit}" >/dev/null || { _lgtm_end "unknown base $base"; return 1; }
    commit="$(git merge-base "$base" HEAD)" || { _lgtm_end "nothing in common with $base"; return 1; }
    # Here only without tmux, or in the worktree's own window.
    if [[ -n "$TMUX" && ( -n "$NVIM" || "$(tmux display-message -p -t "$TMUX_PANE" '#{@lgtm}')" != "$wt" ) ]]; then
      _lgtm_open "$wt" "${2:+$base}"
      return
    fi
    _lgtm_diff "$wt" "$commit" "$base"
    return
  fi

  if [[ -z "$what" ]]; then
    state="$(mktemp -d)" || return
    # The window can close under the picker.
    setopt local_options local_traps
    trap "rm -rf ${(q)state}; exit 129" HUP
    _lgtm_pick "$base" "$state"
    what="$(cat "$state/pick" 2>/dev/null)" why="$(cat "$state/fetched" 2>/dev/null)"
    # A base picked there counts as one that you named.
    [[ -e "$state/chosen" ]] && base="$(<"$state/chosen")" && 2="$base"
    rm -rf "$state"
    trap - HUP
    [[ -n "$what" ]] || return 0
    if [[ "$what" == "$root"/* ]]; then
      ref="$(cat "$(_lgtm_note "$what" ref)")" || return
      if [[ -z "$2" && ( "$ref" != refs/heads/* || "$(_lgtm_shown_base "$what")" == "$base" ) ]]; then
        _lgtm_open "$what"
        return
      fi
      # Against another base: the same as its branch or pull request.
      [[ "$ref" == refs/heads/* ]] && what="${ref#refs/heads/}" || what="#${what:t:s/pr-/}"
    elif [[ "$what" == /* ]]; then
      _lgtm_open "$what" "$base"
      return
    fi
    # The picker's fetch has no pull requests.
    [[ "$what" == \#<-> ]] && what="${what#\#}" why=""
  fi
  if [[ "$what" == <-> ]]; then
    # Both servers publish a request's head as a ref; only the name differs.
    ref="refs/pull-requests/$what/from"
    [[ "$url" == *github.com* ]] && ref="refs/pull/$what/head"
    name="pr-$what"
  else
    what="${what#origin/}"
    ref="refs/heads/$what"
    name="${what//\//__}"
  fi
  wt="$root/$name"

  # The picker tells the base, so a review with another one takes that. A pull
  # request keeps its own target.
  if [[ -n "$state" && "$ref" == refs/heads/* && -d "$wt" && "$(_lgtm_shown_base "$wt")" != "$base" ]]; then
    2="$base"
  fi

  # A new base never goes under a running nvim.
  if [[ -n "$2" ]] && _lgtm_in_nvim "$wt"; then
    if [[ "$(_lgtm_shown_base "$wt")" == (origin/|)"$base" ]]; then
      _lgtm_open "$wt"
      return
    fi
    _lgtm_end "$what is open against another base, close that diff first (q)"
    return 1
  fi

  # A review that exists opens without the network. Not for a base that you name
  # now, or when the picker's fetch is done already ($why): then it is updated,
  # but never under a running nvim.
  if [[ -z "$2" && -d "$wt" && "$(cat "$(_lgtm_note "$wt" ref)" 2>/dev/null)" == "$ref" ]]; then
    if [[ -z "$why" ]] || _lgtm_in_nvim "$wt"; then
      _lgtm_open "$wt"
      return
    fi
  fi

  if [[ -z "$why" ]]; then
    _lgtm_say "fetching..."
    # The target branch, asked for during the fetch.
    [[ -z "$2" && "$ref" == refs/pull-requests/* ]] && exec {api}< <(_lgtm_target "$what" 2>&1)
    if ! why="$(_lgtm_fetch "$ref" 2>&1)"; then
      if [[ "$ref" != refs/heads/* ]]; then
        _lgtm_end "cannot fetch pull request $what ($(_lgtm_reason "$why"))"
        [[ -n "$api" ]] && exec {api}<&-
        return 1
      fi
      why="$(_lgtm_reason "$why")"
      [[ "$why" == offline ]] || why="fetch failed"
      notes+=("$why")
    fi
  fi
  commit="$(_lgtm_commit "$ref")"
  [[ -n "$commit" ]] || { _lgtm_end "no branch $what on origin"; return 1; }

  git rev-parse --quiet --verify "refs/remotes/origin/$base" >/dev/null && base="origin/$base"
  if [[ -n "$api" ]]; then
    why="$(cat <&$api)"
    exec {api}<&-
    if [[ "$why" == origin/* ]]; then
      base="$why"
    else
      notes+=("compared with ${base#origin/}")
    fi
  fi
  git rev-parse --quiet --verify "$base^{commit}" >/dev/null || { _lgtm_end "unknown base $base"; return 1; }

  # The window opens in the background now: its shell starts during the checkout.
  if [[ -n "$TMUX" && -z "$(_lgtm_window "$wt")" ]]; then
    new="$(_lgtm_new_window "$wt")" || return
  fi

  if ! _lgtm_checkout "$wt" "$commit"; then
    [[ -n "$new" ]] && tmux kill-window -t "$new"
    return 1
  fi
  print -r -- "$base" > "$(_lgtm_note "$wt" base)"
  print -r -- "$ref" > "$(_lgtm_note "$wt" ref)"
  : > "$(_lgtm_note "$wt" fresh)"
  if [[ -n "$2" ]]; then : > "$(_lgtm_note "$wt" own-base)"; else rm -f "$(_lgtm_note "$wt" own-base)"; fi
  [[ -n "$notes" ]] && what+=$' \e[33m⚠ '"${(j:, :)notes}"$'\e[0m'
  _lgtm_end "$what"
  _lgtm_open "$wt"
}
