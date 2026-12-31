# Shortcut Help Center

Leader key: `\` unless a tool says otherwise.

Use this as the human reference for custom shortcuts in this dotfiles repo. It focuses on shortcuts and aliases that were added here, not every default binding from each tool.

## macOS Window Pairing

Requires Rectangle and Hammerspoon with Accessibility permission. Hammerspoon calls Rectangle directly, so this works even if you customise Rectangle's own shortcuts.

| Shortcut                  | What it does                                                                                                  | How to use it                                                                                                                               |
|---------------------------|---------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| `Ctrl-Option-Shift-Left`  | Moves the focused window to the left half, then opens a searchable picker for a window to place on the right. | Type an app or window title, then press `Enter`.                                                                                            |
| `Ctrl-Option-Shift-Right` | Moves the focused window to the right half, then opens a searchable picker for a window to place on the left. | Type an app or window title, then press `Enter`.                                                                                            |
| `Cmd-Shift-Space`         | Command switcher: pinned app tiles, then a search over the other windows.                                     | Type a name, then press `Enter`. Arrow keys move between tiles and rows.                                                                    |
| `Cmd-1` … `Cmd-4`         | Command 1-4: open Ghostty, Chrome, Safari, Claude.                                                            | Only inside `Cmd-Shift-Space`. Focuses the app, or opens it.                                                                                |
| `Cmd-Delete`              | Command delete: force quit the highlighted app.                                                               | Only inside the picker.                                                                                                                     |
| `>`                       | Actions: type it first in `Cmd-Shift-Space` to list actions.                                                  | "Split two apps side by side": pick the left app, the right app, then screen `1` (DELL) or `2`. Works with Stage Manager. `Esc` steps back. |

## Neovim

Source: `nvim/lua/**`

### Help And Discovery

| Shortcut        | Mode    | What it does                                         | How to use it                                                                                                                                                                                                                                                                                           |
|-----------------|---------|------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `\?`            | Normal  | Open this shortcut help center in a floating window. | One tab per section below, so you land in the one you want instead of scrolling the whole file. See [Floating Windows](#floating-windows) for the keys every float shares; `1`-`9` also pick a tab here, and `/` searches every section at once: `Enter` jumps to the row and `n` finds the next match. |
| `:ShortcutHelp` | Command | Open this shortcut help center.                      | Run as an Ex command. Called again while open, it closes the float.                                                                                                                                                                                                                                     |

The tabs are read from this file's `##` headings every time the float opens, so adding a section here adds a tab with no code change, and an edit shows up on the next `\?`.

### Floating Windows

Every float in this config is built by one function (`nvim/lua/ui/floats.lua`), so they look and behave alike no matter which one you opened. Five of them exist:

| Float           | Opens with   | Tabs | Pressing it again                             |
|-----------------|--------------|------|-----------------------------------------------|
| lazygit         | `\3`         | —    | hides; the lazygit session keeps running      |
| org git         | `\4`         | ✔    | hides; every repo's lazygit keeps running     |
| terminal        | `\9`         | —    | hides; the shell keeps its history and cwd    |
| shortcut help   | `\?`         | ✔    | closes; sections are re-read on the next open |
| markdown runner | `\mr`, `\ml` | —    | closes; warns if the job is still running     |

**What they all share**

| Shortcut        | What it does                            | How to use it                                                                           |
|-----------------|-----------------------------------------|-----------------------------------------------------------------------------------------|
| `✕` (click)     | Close or hide the float.                | Top right of every float. Does whatever pressing the float's own key again would do.    |
| `Ctrl-h/j/k/l`  | Move between **tmux panes**.            | Never moves to a Neovim window: a float left behind the editor cannot be reached again. |
| `Alt-1`-`Alt-9` | Jump to that tab, in a float with tabs. | In a float without tabs, tmux takes these for its own windows.                          |

They are also centred at a ratio of the editor rather than a fixed size, share their colours with the tmux status bar, and turn off `scrolloff` so a full-width TUI is never scrolled out of alignment. `:help` opens as a float too, but is deliberately *not* modal — it is a place you read and leave.

**In a tabbed float** (`\4`, `\?`)

| Shortcut          | What it does               | How to use it                                                                                                                                     |
|-------------------|----------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| `Alt-<digit>`     | Jump straight to that tab. | The digit on the chip is the digit you press. Works inside a lazygit tab, where plain digits belong to lazygit. `Ctrl-Opt-<digit>` does the same. |
| `Alt-h` / `Alt-l` | Previous / next tab.       | Wraps around through the first tab.                                                                                                               |
| Click a tab       | Jump to it.                | The whole chip is clickable, rounded ends included.                                                                                               |

tmux owns `Alt-<digit>`, so Neovim marks its pane with `@float_tabs` while such a float has the focus (`nvim/lua/ui/float-tabs.lua`). tmux then passes the key on. When the float closes, the keys change tmux windows again.

`Ctrl-Opt-<digit>` needs three things, and all three are in this repo: `ghostty/config.ghostty` sends the CSI-u form explicitly (a terminal has no control code for that combination, so nothing would be transmitted at all), `tmux/.tmux.conf` sets `extended-keys on` with the `extkeys` feature so tmux re-encodes it, and Neovim reads it as `<C-M-digit>`.

### Terminal And Floating Tools

| Shortcut        | Mode             | What it does                                   | How to use it                                                                                                                                                                                           |
|-----------------|------------------|------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `\9`            | Normal, Terminal | Toggle the floating terminal.                  | Opens or hides the reusable floating terminal. Clicking the `✕` in its top-right hides it too — same as `\9`, so the shell keeps its history, cwd and whatever is running.                              |
| `\tt`           | Normal           | Terminal tab: open a terminal as a buffer tab. | Creates a new terminal buffer and enters insert mode.                                                                                                                                                   |
| `Esc`           | Terminal         | Leave terminal insert mode.                    | Use before normal-mode commands like `q`. If vim, nvim, less, lazygit, Claude, Codex or another full-screen app runs in the terminal, `Esc` and the `\` shortcuts (except `\9`) go to that app instead. |
| `Ctrl-]`        | Terminal         | Send a real Escape key to the terminal app.    | Works for any program, also one `Esc` does not reach.                                                                                                                                                   |
| `Ctrl-\ Ctrl-n` | Terminal         | Leave terminal insert mode, always.            | Use when a full-screen app runs and `Esc` goes to it.                                                                                                                                                   |
| `\3`            | Normal, Terminal | Toggle lazygit in a floating terminal.         | Press again to hide, click the `✕` at its top right, or quit lazygit with `q`; `Esc` stays inside lazygit, and `Ctrl-h/j/k/l` / `Alt-h/l` cannot move focus out of the float.                           |
| `e`             | Terminal         | Edit: open lazygit's selected file in nvim.    | Inside lazygit only: hides the float and edits the file in the nvim hosting it; `\3` or `\4` returns to the same session. `o` still opens in the default app.                                           |
| `\4`            | Normal, Terminal | Toggle the org git float: one tab per repo.    | For a folder of sibling repos. Same float as `\3`, but tabbed across every repo in the org. See [Org Git](#org-git-many-repos-at-once).                                                                 |

### Markdown

| Shortcut   | Mode                  | What it does                                             | How to use it                                                                                                                                                                                        |
|------------|-----------------------|----------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `\mr`      | Normal, Markdown      | Markdown run: run the shell code block under the cursor. | Put cursor inside a fenced `sh`, `bash`, or `shell` block, then press `\mr`.                                                                                                                         |
| `mr`       | Normal, Markdown      | Markdown run: run the shell code block under the cursor. | Shorter reach for `\mr`; buffer-local, so it shadows `m r` (set mark r) only in Markdown.                                                                                                            |
| _(both)_   | Normal, Markdown      | Blocks run from the document's repository root.          | So relative paths like `deploy/docker/...` resolve the way the block intends, wherever Neovim was started. Outside a repo, the document's own folder is used. The float's title names the directory. |
| `Q` or `✕` | Normal, runner window | Close the runner float.                                  | Works directly in terminal mode; the process keeps running in the background, and either way you are told when it is still going.                                                                    |
| `\ml`      | Normal, Markdown      | Markdown list: background runner tasks.                  | Reopen running or finished task output.                                                                                                                                                              |
| `\mt`      | Normal, global        | Markdown toggle: turn Render Markdown on or off.         | Not `\mr`: the runner owns that in Markdown buffers.                                                                                                                                                 |

### Files, Search, Buffers

| Shortcut    | Mode                     | What it does                                          | How to use it                                                                                                                                                                                                     |
|-------------|--------------------------|-------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `\1`        | Normal                   | Toggle Neo-tree file explorer.                        | Opens or closes the left explorer.                                                                                                                                                                                |
| `\f.`       | Normal                   | Find this file: reveal it in Neo-tree.                | Useful when you are deep in buffers.                                                                                                                                                                              |
| `\gs`       | Normal                   | Git status: toggle the Git status tree.               | Same view as `<` / `>` cycling in Neo-tree.                                                                                                                                                                       |
| `gf`        | Neo-tree                 | Go to Finder: open Finder at the node's directory.    | Press inside Neo-tree on any file or folder.                                                                                                                                                                      |
| `\ff`       | Normal                   | Find files: by name.                                  | Dotfiles included; `.gitignore` respected. Uses the Neo-tree directory when possible.                                                                                                                             |
| `\fF`       | Normal                   | Find Files, all: by name, **ignored ones too**.       | The only one that reaches secrets, `.env` files, build output, `node_modules`.                                                                                                                                    |
| `\fg`       | Normal                   | Find git files: Git-**tracked** files by name.        | Nothing untracked, nothing outside a repo.                                                                                                                                                                        |
| `\ft`       | Normal                   | Find text: live grep through **file contents**.       | Same visibility as `\ff`, minus dotfiles. Results of `\ff`, `\fF`, `\ft` and `\fT` are sorted by path, so one directory's hits sit together; once you type into `\ff` / `\fF`, the best matches still come first. |
| `\fT`       | Normal                   | Find Text, all: live grep **including hidden files**. | Contents, not names. Excludes `.git`.                                                                                                                                                                             |
| `\fb`       | Normal                   | Find buffers: list open buffers.                      | Switch between open buffers.                                                                                                                                                                                      |
| `\fh`       | Normal                   | Find help: search help tags.                          | Opens Neovim help picker.                                                                                                                                                                                         |
| `\fs`       | Normal                   | Find string: type a string, then grep for it.         | Prompts `Grep For >`. Uses the Neo-tree directory when possible.                                                                                                                                                  |
| `⌥h` / `⌥l` | Normal, Insert, Terminal | Previous / next buffer.                               | Works in all modes including terminal buffers.                                                                                                                                                                    |
| `\[` / `\]` | Normal, Insert, Terminal | Step back / forward through the files you visited.    | Like IntelliJ's `Cmd+[` / `Cmd+]`. Returns to where the cursor was, and reopens the file even if you closed it.                                                                                                   |
| `\x`        | Normal                   | eXit buffer: close the buffer or a diff window.       | Keeps terminal buffers handled specially.                                                                                                                                                                         |
| `\X`        | Normal                   | eXit others: close the other buffers.                 | Keeps terminal buffers.                                                                                                                                                                                           |

### Editing And Clipboard

| Shortcut                     | Mode           | What it does                                                   | How to use it                                                               |
|------------------------------|----------------|----------------------------------------------------------------|-----------------------------------------------------------------------------|
| `K` / `J`                    | Visual         | Move selected lines up / down.                                 | Select lines, press `K` or `J`.                                             |
| `\p`                         | Visual         | Paste: over the selection, keep the yank.                      | Keeps the original copied text available.                                   |
| `d`, `D`, `c`, `C`, `s`, `S` | Normal, Visual | Delete/change/substitute without using clipboard.              | Uses the black-hole register by default.                                    |
| `\p`                         | Normal         | Paste file: from Finder into Neo-tree.                         | Focus Neo-tree on target dir, copy file in Finder (Cmd+C), then press `\p`. |
| `\ce`                        | Normal         | Copy error: copy the diagnostic to the clipboard.              | Put cursor on a diagnostic first.                                           |
| `\ob`                        | Normal         | Open in browser: the current buffer (works in Neo-tree).       | Local HTML, and Markdown, which a Chrome extension renders.                 |
| `\of`                        | Normal         | Open in Finder: reveal the current buffer (works in Neo-tree). | Selects files in Finder; opens directories directly.                        |

### Windows And Navigation

| Shortcut       | Mode     | What it does                                                          | How to use it                                                                                                                             |
|----------------|----------|-----------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| `Ctrl-h/j/k/l` | Normal   | Move between Neovim/tmux panes.                                       | Works with vim-tmux-navigator.                                                                                                            |
| `Ctrl-h/j/k/l` | Terminal | Exit terminal mode, then move pane.                                   | Useful from terminal buffers. Inside a float they only switch tmux panes, never nvim windows — see [Floating Windows](#floating-windows). |
| `Ctrl-w c`     | Normal   | Close: close the current split window.                                | Use to hide the active pane while keeping others open.                                                                                    |
| `\wr`          | Normal   | Window resize: toggle resize mode.                                    | `h/j/k/l` move the divider that way; `Esc` or `\wr` stops.                                                                                |
| `\sd`          | Normal   | Split right (d as in WASD): split, or move the editor right.          | Splits inside Neovim. Also triggered by Ghostty `Ctrl+Cmd+Shift+D`.                                                                       |
| `\sa`          | Normal   | Split left (a as in WASD): close the split, bring its file back left. | The reverse of `\sd`. The left split keeps showing its file; the closed one stays in the tab bar (`Alt-h/l`).                             |

### Git In Neovim

**The words first.** A **hunk** is one contiguous block of changed lines; a single file usually has several. A **buffer** is Neovim's word for the whole file you have open. **Staged** means "this is what `git commit` will record" — Git tracks that separately from the text in front of you:
```
              staged                        working copy
             ("index")                   (what you see in nvim)
                 | <------ \hs   \hS ------------ |  stage:   mark it for the next commit
                 | ------- \hu -----------------> |  unstage: unmark it, text untouched
                 | ======= \hr   \hR ===========> |  reset:   OVERWRITE your text with the staged copy
```

Stage and unstage only move that mark, so they can never lose work. **Reset is the one that destroys**, and plain `u` undoes it, because a reset is just an edit to the buffer. The last commit (`HEAD`) only enters the picture for `\hD` and `gr`.

| Shortcut    | Mode             | What it does                                                         | How to use it                                                                                                                                                |
|-------------|------------------|----------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `]h` / `[h` | Normal           | Next / previous hunk: jump between changed blocks.                   | Fastest way to walk everything you touched. Needs a file inside a Git repo.                                                                                  |
| `\hp`       | Normal           | Hunk preview: peek at what you changed here.                         | Shows the lines you replaced, in a float. `q` closes it.                                                                                                     |
| `\hP`       | Normal           | Hunk Patch view: every change in the repo, in one buffer.            | Like `git diff`, unstaged then staged. `]c`/`[c` next hunk, `]f`/`[f` next file, `<CR>` full diff of that file, `q` closes.                                  |
| `\hs`       | Normal, Visual   | Hunk stage: include this hunk in the next commit.                    | In Visual mode it stages only the lines you selected. Same idea as `git add -p`.                                                                             |
| `\hS`       | Normal           | Hunk Stage, whole file: stage the whole file.                        | `\hs` when you want all of it rather than one block.                                                                                                         |
| `\hu`       | Normal           | Hunk unstage: take it back out of the next commit.                   | Your text is untouched, nothing is lost. For when you staged something too early.                                                                            |
| `\hr`       | Normal           | Hunk reset: ⚠️ throw away your edit to this hunk.                    | Puts back the **staged** version, so staged work survives. Pressed it by mistake? `u` undoes it.                                                             |
| `\hR`       | Normal           | Hunk Reset, whole file: ⚠️ throw away every unstaged edit.           | Also reverts to the staged version, not to the last commit. `u` undoes it while the file is open.                                                            |
| `\hb`       | Normal           | History Blame, every line: date and author left of each line number. | A toggle, as "Annotate" in IntelliJ. Green is the newest commit of the file, red the oldest. Lines not committed yet are empty. `\hB` tells the message.     |
| `\hB`       | Normal           | History blame: who last changed this line, and why.                  | Author, date and commit message for the cursor line, in a float. `q` closes it.                                                                              |
| `\hd`       | Normal           | History diff: your file vs. the staged version.                      | Shows what you have not staged yet. `q`, `Esc` or `\hd` again closes it.                                                                                     |
| `\hD`       | Normal           | History Diff, one back: your file vs. one commit back.               | Compares against `HEAD~`, so it shows your uncommitted edits **plus** the last commit's. `q`, `Esc` or `\hD` again closes it.                                |
| `\hf`       | Normal           | History of file: every commit that touched it.                       | Walk the file's history and diff any version. `q` or `Esc` closes it.                                                                                        |
| `ih`        | Operator, Visual | Inner hunk: the hunk as a target for other commands.                 | Combine it: `dih` deletes the hunk, `vih` selects it, `yih` copies it.                                                                                       |
| `\2`        | Normal           | Every changed file in the repo, side by side.                        | The full review pass before committing. `q` or `Esc` closes it, from the diff or the file list.                                                              |
| `\<Down>`   | Normal           | Stop reviewing this file, start editing it.                          | From inside `\2`: closes the diff and opens the real file. VSCode calls this `git.openFile`.                                                                 |
| `gd`        | Git status tree  | Git diff: diff just the file under the cursor.                       | In the `\gs` tree. Same side-by-side view, scoped to one file.                                                                                               |
| `ga` / `gu` | Git status tree  | Git add / Git unstage: the file under the cursor.                    | `gt` toggles between the two; `A` stages every changed file at once.                                                                                         |
| `gr`        | Git status tree  | Git revert: ⚠️ throw away every edit to that file.                   | Runs `git checkout HEAD -- <file>`: it reverts to the last commit, drops staged work too, and writes the file on disk, so Neovim's `u` cannot bring it back. |
| `gc` / `gp` | Git status tree  | Git commit / Git push: commit / push.                                | `gg` does both at once. `gU` undoes the last commit but keeps its changes, staged.                                                                           |

### Org Git: Many Repos At Once

Source: `nvim/lua/features/multi-repo-lazygit.lua`

`\3` shows one repo — the one you are in. `\4` shows **all of them**: a folder of sibling repos (a GitHub org checked out side by side, like `fen`) becomes tabs in one float, with an overview tab across the whole set. The org root is found on every open: the directory you are in if it holds repos, otherwise the parent of the repo you are in.

Every git action inside a repo tab is lazygit's own — stage with `space`, commit with `c`, amend with `A`, push with `P`, drill into hunks with `Enter`. Nothing is reimplemented here; the module only draws the tabs and the overview, because a single lazygit can only ever show one repo.

| Shortcut          | Mode             | What it does                                 | How to use it                                                                                                                                     |
|-------------------|------------------|----------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| `\4`              | Normal, Terminal | Open or hide the org float.                  | Hiding keeps every repo's lazygit running, so `\4` returns to the same tab.                                                                       |
| `Alt-<digit>`     | Any tab          | Jump to that repo; `0` is the overview.      | Works inside a repo tab too, and so does `Ctrl-Opt-<digit>`. Returning to the overview puts the cursor on the repo you came from.                 |
| `Alt-h` / `Alt-l` | Any tab          | Previous / next repo.                        | Wraps around through the overview.                                                                                                                |
| `1`-`9`           | Overview         | Jump to that repo.                           | On the overview the digits need no modifier, since lazygit is not listening there.                                                                |
| `Enter`           | Overview         | Open the repo under the cursor.              | Its lazygit starts on first visit, not before.                                                                                                    |
| `r`               | Overview         | Refresh: re-read every repo's status.        | Counts also refresh on their own each time you switch tabs.                                                                                       |
| `q`               | Overview         | Quit: close the float.                       | Same as `\4`, as is the `✕`.                                                                                                                      |
| `:OrgGit`         | Command          | Open the float, optionally for another root. | `:OrgGit ~/some/other/org` switches roots, and that choice sticks across `\4`; a bare `:OrgGit` hands the float back to the directory you are in. |

Everything the float shares with the others — the `✕`, the modal `Ctrl-hjkl`, how the tab keys are carried from the keyboard — is in [Floating Windows](#floating-windows).

**Why not plain digits.** A repo tab is a live lazygit, and it binds nearly everything: the digits focus its panels, `[` / `]` switch panel tabs, `Tab` cycles, and every Ctrl key except `g`, `n`, `q`, `v` and `x` is taken. `Ctrl-Left` / `Ctrl-Right` belong to macOS Spaces. `Alt-<digit>` is free in lazygit, and tmux gives it up while the float has the focus.

The overview lists each repo with its branch, how many files are dirty (`●`), how far it is ahead or behind (`↑` / `↓`), and its last commit subject. The tabline carries the same badges, so you can see which repos need attention without leaving the tab you are in.

### LSP And Code

**The words first.** An **LSP** (language server) is a background process that actually parses your project, so it knows where things are defined and what they mean — unlike plain text search. These keys are dead until a server has attached to the file, which is why nothing happens in, say, a scratch buffer. A **diagnostic** is one error, warning or hint the server reported.

Note `gd`, `gr` and `gs` do something different inside the Git status tree (`\gs`) — those bindings are per-window, so there is no real clash.

| Shortcut    | Mode           | What it does                                                            | How to use it                                                                                           |
|-------------|----------------|-------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------|
| `za`        | Normal         | Fold: close or open the block under the cursor.                         | A class, method, `if` or `else`. `zc` / `zo` close / open. In a diff the folds are the unchanged parts. |
| `zM` / `zR` | Normal         | Fold all / unfold all.                                                  | `zr` / `zm` do one level. In a diff, `zr` shows the whole file.                                         |
| `K`         | Normal         | Keyword docs: docs and type, in a float.                                | Cursor on a name. Press `K` twice to jump inside the float and scroll it.                               |
| `gd` / `gD` | Normal         | Go to definition / Declaration: jump to where it is defined / declared. | `Ctrl-o` jumps back. `gD` matters mostly in C-like languages, where the two differ.                     |
| `gi`        | Normal         | Go to implementation: jump to the code that implements it.              | For an interface or abstract method, this is the concrete code; `gd` would only reach the interface.    |
| `gr`        | Normal         | Go to references: everywhere this is used, as a list.                   | Check before renaming or deleting something. Pick an entry to jump there.                               |
| `gs`        | Normal         | Go to signature: which argument am I typing?                            | Shows the function's parameters with the current one highlighted. Useful mid-call.                      |
| `\rn`       | Normal         | ReName: rename this everywhere at once.                                 | Type the new name, press `Enter`. Renames every reference across the project, not just this file.       |
| `\ca`       | Normal, Visual | Code action: offer fixes for the problem here.                          | Import the missing thing, fill in the interface, silence the warning. Pick from the list.               |
| `[d` / `]d` | Normal         | Previous / next diagnostic: walk the problems in this file.             | Walk the errors instead of hunting for the squiggles.                                                   |
| `\e`        | Normal         | Error: read the full error under the cursor.                            | For messages too long to fit inline. `\ce` copies it to the clipboard.                                  |
| `\q`        | Normal         | Quick list: collect every problem into a list.                          | Then `:cnext` / `:cprev` to work through them. Better than `]d` for a long list.                        |
| `\fm`       | Normal         | Find methods: list this file's functions, classes.                      | Needs a language server. Without one, fzf-lua only prints "no client attached".                         |
| `\gf`       | Normal, Visual | Go format: reformat the file or the selection.                          | conform runs the formatter for the filetype, else falls back to the language server.                    |
| `\co`       | Normal, Java   | Code organize: sort imports, drop the unused ones.                      | Java only.                                                                                              |
| `\crv`      | Normal, Java   | Code refactor variable: extract the expression into a variable.         | Java only. Put the cursor on the expression first.                                                      |
| `\crc`      | Normal, Java   | Code refactor constant: extract it as a constant.                       | Java only.                                                                                              |
| `\crm`      | Visual, Java   | Code refactor method: extract the selected lines into a method.         | Java only. Select the lines first, then press it.                                                       |

## Tmux

Source: `tmux/.tmux.conf`

Prefix key: `Ctrl-a`.

| Shortcut                | What it does                               | How to use it                                                                                                                             |
|-------------------------|--------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| `Ctrl-a Ctrl-a`         | Send prefix to nested tmux.                | Useful inside nested sessions.                                                                                                            |
| `Ctrl-a \`              | Split pane horizontally.                   | Opens split in current pane path.                                                                                                         |
| `Ctrl-a -`              | Split pane vertically.                     | Opens split in current pane path.                                                                                                         |
| `Ctrl-a r`              | Reload: reload the tmux config.            | Sources `~/.tmux.conf`.                                                                                                                   |
| `Ctrl-a h/j/k/l`        | Resize pane left/down/up/right.            | Repeatable; moves by 5 cells.                                                                                                             |
| `Ctrl-a m`              | Maximize: zoom or unzoom the current pane. | Toggle full-pane zoom.                                                                                                                    |
| `Ctrl-a [` then `v`     | Visual: begin a copy selection.            | Copy mode uses vi keys.                                                                                                                   |
| `Ctrl-a [` then `y`     | Yank: copy the selection.                  | Copies from tmux copy mode.                                                                                                               |
| drag the right-edge bar | Scroll a pane by mouse.                    | Enters copy mode; `q` leaves. Hidden while Neovim runs in the pane.                                                                       |
| `Ctrl-a T`              | Theme: flip light/dark everywhere.         | Neovim picks it up after a restart.                                                                                                       |
| `Ctrl-a L`              | cLear: clear the screen and scrollback.    | In nested tmux, use `Ctrl-a Ctrl-a L`.                                                                                                    |
| `Ctrl-a Left/Right`     | Previous / next tmux window.               | Also works with `Ctrl-a Ctrl-Left/Right`.                                                                                                 |
| `⌥1`-`⌥8`               | Jump to tmux window 1-8.                   | No prefix. While a Neovim float with tabs (`\4`, `\?`) has the focus, they pick its tab instead.                                          |
| `⌥9`                    | Jump to the last tmux window.              | Highest-numbered window, however many. In a float with tabs: tab 9.                                                                       |
| `Ctrl-a c`              | Create: a new tmux window.                 | Starts in current pane path.                                                                                                              |
| `Ctrl-Alt-<digit>`      | Passed through to the program.             | `extended-keys` is on, so Neovim can bind combinations a plain terminal cannot encode.                                                    |
| `Ctrl-a G`              | Git repos: a window per repo in a folder.  | Prompts for a root (prefilled with fen); one window per `<root>/*/.git`, each a shell in that repo. Re-running only adds what is missing. |
| `Ctrl-a e`              | Edit note: open an hourly scratch note.    | Splits right and opens `notes_YYMMDDHH.md`.                                                                                               |
| `Ctrl-a o`              | Open todo: open today's todo note.         | Splits right and opens `todo_YYMMDD.md`.                                                                                                  |
| `Ctrl-a v`              | Vim: open Neovim in a right split.         | Starts from current pane path.                                                                                                            |
| `Ctrl-a Ctrl-s`         | Save: save the tmux session.               | From tmux-resurrect plugin.                                                                                                               |
| `Ctrl-a Ctrl-r`         | Restore: restore the tmux session.         | From tmux-resurrect plugin.                                                                                                               |

## Zsh Navigation

Source: `zsh/navigation.zsh`

| Command         | What it does                                       | How to use it                                                            |
|-----------------|----------------------------------------------------|--------------------------------------------------------------------------|
| `op`            | Open project: fuzzy project navigator.             | Pick a root/group, drill into folders, then `cd` there.                  |
| `op-add [path]` | Open project, add: save a directory as a root.     | Defaults to the current directory; persists in `~/.config/zsh/op-roots`. |
| `op-rmv [path]` | Open project, remove: remove a saved root.         | Pass a path, or omit it to fuzzy-pick a saved root.                      |
| `itmux`         | Interactive tmux: fuzzy session picker.            | Select an existing session or create one if none exists.                 |
| `chrome [path]` | Open a file or directory in Chrome with `file://`. | Defaults to current directory.                                           |

## Git Stuff

Source: `zsh/git-stuff.zsh`, `zsh/lgtm.zsh`, `git/.gitconfig`

### Daily Flow

| Command         | Expands to / does                                                    | How to use it                                        |
|-----------------|----------------------------------------------------------------------|------------------------------------------------------|
| `gs`            | Git status: `git status -sb`                                         | Compact status.                                      |
| `ga <file>`     | Git add: `git add <file>`                                            | Stage selected files.                                |
| `gaa`           | Git add all: `git add .`                                             | Stage all changes under current directory.           |
| `gcm "msg"`     | Git commit message: `git commit -m "msg"`                            | Commit with a message.                               |
| `gca`           | Git commit amend: `git commit --amend`                               | Amend previous commit.                               |
| `gca-now [msg]` | Git commit amend, now: amend and update the dates.                   | Pass a message or omit to keep the old message.      |
| `gcap`          | Git commit amend, pick: fixup into a picked commit, then autosquash. | Stage changes first, run `gcap`, pick commit in fzf. |
| `gP`            | Git Push: `git push`                                                 | Push current branch.                                 |
| `gp`            | Git pull: `git pull --rebase --autostash`                            | Pull cleanly while preserving local work.            |
| `gf`            | Git fetch: `git fetch --all --prune`                                 | Fetch and prune deleted remote refs.                 |
| `git root`      | `git rev-parse --show-toplevel`                                      | Print repo root.                                     |
| `cdr`           | cd root: `cd` to the Git repo root.                                  | Use inside any Git worktree.                         |

### Branches, Logs, Rebase

| Command        | Expands to / does                                     | How to use it                  |
|----------------|-------------------------------------------------------|--------------------------------|
| `gb` / `gba`   | Git branches / all: list local / all branches.        | Branch inspection.             |
| `gbd <branch>` | Git branch delete: safe delete.                       | Uses `git branch -d`.          |
| `gbD <branch>` | Git branch Delete: force delete.                      | Uses `git branch -D`.          |
| `gc <branch>`  | Git checkout: check out a branch.                     | Alias for `git checkout`.      |
| `gcb <branch>` | Git checkout branch: create and check out.            | Alias for `git checkout -b`.   |
| `gl` / `gla`   | Git log / all: pretty graph log, branch / all.        | Includes changed file names.   |
| `gnew`         | Git new: remote commits not in local.                 | Fetches first.                 |
| `gmine`        | Git mine: local commits not pushed.                   | Fetches first.                 |
| `gconf`        | Git conflicts: list conflicted files.                 | During merge/rebase conflicts. |
| `grc` / `gra`  | Git rebase continue / abort: rebase continue / abort. | Rebase recovery.               |
| `grshow`       | Git rebase show: show the current rebase patch.       | Inspect failed patch.          |
| `gdiff`        | Git diff: local branch vs. its origin branch.         | Fetches first.                 |

### Review a Branch

`lgtm` checks the branch out in a worktree under the repo's `.git/worktrees/lgtm`, so your own branch and its uncommitted changes stay as they are. Diffview shows what the branch changed since it split off. The right side is the real file, so `gd` and `gr` work there.

| Command                   | What it does                                                                       | How to use it                                                                                                   |
|---------------------------|------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| `lgtm`                    | Pick a remote branch or a worktree, and open it in a new tmux window.              | `Tab` switches between Branches (30 days, not merged) and Worktrees. Inside a review, opens its diff again.     |
| `b` in `lgtm`             | Compare the selected line with another branch.                                     | The default branch is on top. `Enter` opens the diff, `Esc` goes back.                                          |
| `j` `k` `g` `G` in `lgtm` | Move in the list. `Ctrl-d` / `Ctrl-u` move half a page, `h` / `l` switch the tab.  | `q` or `Esc` leaves.                                                                                            |
| `/` in `lgtm`             | Search.                                                                            | `Enter` opens the line, `Esc` ends the search and stays on it. `Ctrl-b` compares from inside the search.        |
| A number in `lgtm`        | Open that pull request.                                                            | When the selected branch has the number in its name, `Enter` opens the branch. `#789` is always a pull request. |
| `lgtm . [base]`           | Diff of the worktree you are in, with uncommitted changes, in its own tmux window. | Worktrees that `lgtm` did not make, such as those of Claude. Untracked files are not in the diff.               |
| `lgtm <branch> [base]`    | Review that branch.                                                                | The base is the remote's default branch unless you name one.                                                    |
| `lgtm <number> [base]`    | Review a pull request by number.                                                   | Bitbucket Data Center and GitHub. With a token, the base is the request's own target.                           |
| `lgtm done`               | Remove this review, or pick one to remove.                                         | Asks first when it holds changes or commits of yours.                                                           |
| `lgtm token`              | Store a Bitbucket HTTP access token in the Keychain.                               | Once per server, read permission is enough.                                                                     |

Keys in the review:

| Shortcut            | What it does                                             | How to use it                                                                                     |
|---------------------|----------------------------------------------------------|---------------------------------------------------------------------------------------------------|
| `j` / `k`           | Move in the file list. The diff stays as it is.          | `Tab` / `Shift-Tab` open the next / previous file from anywhere.                                  |
| `Enter` / `Space`   | Open the file's diff and stay in the list.               | On a folder: open or close it. `l` opens the diff and goes into it. `o` does the same as `Enter`. |
| `Ctrl-h` / `Ctrl-l` | Move between the file list, the old and the new version. |                                                                                                   |
| `]c` / `[c`         | Next / previous change in the file.                      | In the diff.                                                                                      |
| `gf`                | Open the file itself, at the same line.                  | `\2` goes back to the review. Java LSP starts only here, not in the diff.                         |
| `\b`                | Hide or show the file list.                              |                                                                                                   |
| `\ru`               | Take the new commits, or look for them.                  | A review that exists opens at once, and a message tells when there are new commits.               |
| `]r` / `[r`         | Next / previous review comment, across files.            | Only for `lgtm <number>` on Bitbucket, with a token.                                              |
| `\rl`               | List every comment, also general and outdated ones.      | `Enter` goes to the comment in the diff.                                                          |
| `\rt`               | Hide or show the comments in the diff.                   |                                                                                                   |
| `q` or `Esc`        | Close the review.                                        | `lgtm` opens it again.                                                                            |

### Tags, Stash, Reset

| Command            | Expands to / does                                 | How to use it                                                        |
|--------------------|---------------------------------------------------|----------------------------------------------------------------------|
| `glast`            | Git last tag: latest tag name.                    | Sorts by tagger date.                                                |
| `gnight`           | Git nightly: latest `nightly*` tag.               | Nightly release helper.                                              |
| `glastc`           | Git last tag commit: commit of the latest tag.    | Dereferences annotated tags.                                         |
| `gst` / `gstp`     | Git stash / stash pop: stash / stash pop.         | Save and restore local work.                                         |
| `gstd` / `gstl`    | Git stash drop / list: drop stash / list stashes. | Stash management.                                                    |
| `gro`              | Git reset origin: soft reset to `origin/current`. | Use `gro --hard` only when you really want to discard local changes. |
| `deploy <tag>`     | Create annotated tag and push it.                 | Tag message includes timestamp.                                      |
| `delete_tag <tag>` | Delete local and remote tag.                      | Removes remote ref then local tag.                                   |
| `redeploy <tag>`   | Delete tag, wait, recreate and push.              | Release helper.                                                      |

## Development And AI CLI Helpers

Source: `zsh/development.zsh`

### Kubernetes And Docker

| Command                  | What it does                                           | How to use it                            |
|--------------------------|--------------------------------------------------------|------------------------------------------|
| `k ...`                  | Kubectl: run it, current namespace first.              | Use like `k get pods`.                   |
| `kd ...`                 | Kubectl describe: `kubectl describe ...`               | Describe resources.                      |
| `kns [pattern]`          | Kube namespace: fuzzy-pick and set the namespace.      | Defaults to `KUBE_NS_PATTERN`.           |
| `kns-add <namespace>`    | Kube namespace, add: save it in the local list.        | Adds to `~/.kube/my-namespaces`.         |
| `kns-remove [namespace]` | Kube namespace, remove: remove it from the local list. | Pass name or pick with fzf.              |
| `kns-ls`                 | Kube namespace, list: list saved namespaces.           | Shows the namespace cache.               |
| `kp ...`                 | Kube pods: `kubectl get pods -o wide ...`              | List pods.                               |
| `kl ...`                 | Kube logs: pick a pod and stream its logs.             | Uses fzf, tails 200 lines.               |
| `ke [shell]`             | Kube exec: pick a pod and exec into it.                | Defaults to `sh`.                        |
| `kdocker`                | Kill docker: remove all Docker containers.             | Runs `docker rm -vf $(docker ps -a -q)`. |
| `kport <port>`           | Kill port: kill processes on a port.                   | Uses `lsof` then `kill -9`.              |
| `kjava`                  | Kill java: kill Java processes.                        | Runs `pkill -9 java`.                    |

### AI CLI

| Command             | What it does                                      | How to use it                        |
|---------------------|---------------------------------------------------|--------------------------------------|
| `copilot-god`       | Copilot CLI with all tools/paths allowed.         | Use for trusted workspaces.          |
| `copilot-god-r`     | Resume Copilot CLI with all tools/paths allowed.  | Continue previous session.           |
| `qcopilot "prompt"` | Quick copilot: one-shot Copilot prompt.           | Silent print mode.                   |
| `icopilot ...`      | Interactive copilot: interactive Copilot helper.  | Pass args to enter interactive mode. |
| `claude-god`        | Claude CLI skipping permissions.                  | Use for trusted workspaces.          |
| `claude-god-r`      | Resume Claude CLI skipping permissions.           | Continue previous session.           |
| `qclaude "prompt"`  | Quick claude: one-shot Claude prompt.             | Uses `--print -p`.                   |
| `iclaude ...`       | Interactive claude: interactive Claude helper.    | Pass args to enter interactive mode. |
| `codex-god`         | Codex CLI bypassing approvals and sandbox.        | Use for trusted workspaces.          |
| `codex-god-r`       | Resume Codex CLI bypassing approvals and sandbox. | Continue previous session.           |
| `serena-ps`         | Show Serena MCP and JDTLS processes.              | Debug orphaned language servers.     |
| `serena-kill`       | Kill orphaned Serena JDTLS processes.             | Cleanup helper.                      |

### Shell

| Command        | What it does                               | How to use it                                                              |
|----------------|--------------------------------------------|----------------------------------------------------------------------------|
| `x`            | eXit: exit the shell.                      | Alias for `exit`.                                                          |
| `hc`           | History clear: clear shell history.        | Alias for `history -c`.                                                    |
| `hg <pattern>` | History grep: search shell history.        | Pipes `history` into `grep`.                                               |
| `Up` / `Down`  | Search history for what you already typed. | Matches anywhere in the command, not just the start. Source: `zsh/.zshrc`. |

## Ghostty

Source: `ghostty/config.ghostty`

| Shortcut                       | What it does                                                                 | How to use it                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
|--------------------------------|------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Option-Left` / `Option-Right` | Move one word back / forward.                                                | Ghostty default.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `Option-Enter`                 | Send Alt-Enter.                                                              | Useful for CLIs that bind Alt-Enter.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `Ctrl-Cmd-Shift-D`             | Send `\sd` to the terminal.                                                  | Triggers Neovim split/move-right.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `Ctrl-1/2/3/9`                 | Neovim `\1`, `\2`, `\3`, `\9`.                                               | Works from insert and terminal mode.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `Cmd-T`                        | Tab: open a new tab at home.                                                 | `Cmd-1` … `Cmd-8` jump to a tab, `Cmd-9` to the last.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| `Ctrl-Cmd-A`                   | Agents: toggle the AI agents hub.                                            | A tmux session of its own: every claude, opencode or codex session on the left under its folder with live status, and the one under the cursor shown live on the right as a second tmux view you can type into. In the list `j` / `k` move and `/` searches. `l`, `Enter` or Ctrl-L puts the keyboard there, Ctrl-H brings it back to the list; press again or Esc to close and return to where you were. `Ctrl-D` ends the agent under the cursor, or on a folder row all agents there, after a `y/n`. `Ctrl-Q` does the same and also closes the pane, when only an idle shell is left in it and it is not the session's last one. Nothing else moves. Needs tmux or a shell prompt in front; agents outside tmux are not listed. With nothing to list, both hubs say so, and show the list as soon as something starts. Source: `tmux/scripts/ai-sessions.sh`.                                                                                                                                                                                                                                                                                                                                                                               |
| `Ctrl-Cmd-O`                   | Overmind: toggle the overmind hub.                                           | The same layout as `Ctrl-Cmd-A`, for every running overmind: a row per project with how many of its processes run (`7/8`), and its processes under it, green `●` running, grey `○` stopped, red `✕` ended with an error. The view on the right is the process's own tmux window, so typing there goes to the process (`Ctrl-C` stops it). In the list `j` / `k` move, `g` / `G` go to the first / last row, `l` or `Enter` goes into the view and `Ctrl-H` comes back. `/` searches: `Enter` keeps the match under the cursor, `Esc` leaves the search. `Ctrl-X` restarts the process under the cursor, or on a project row, all of that project's processes. `Ctrl-D` stops the process under the cursor (`Ctrl-X` starts it again), or on a project row quits that whole overmind, after a `y/n` when something in it runs. `Ctrl-Q` deletes: it stops the process under the cursor and takes it off the list until the next `overmind start`, or on a project row does the same as `Ctrl-D`. A project started twice on one socket marks the older copy `stale`: nothing can restart it, so it is removed by itself once nothing in it runs, or at once with `Ctrl-D` on its row, no question asked. Source: `tmux/scripts/overmind-hub.sh`. |
| `Ctrl-Cmd-2/3/4`               | Tool tab: Neovim `\2` Diffview, `\3` lazygit, `\4` org git in a tmux window. | Opens in the current pane's folder. Press again to close it. From another window of the session the key goes to the open tool. At a prompt outside tmux it runs in place: quit the tool to come back.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| `Ctrl-Cmd-T`                   | Quick terminal: show or hide it, from any app.                               | Drops from the top of the active screen and hides when it loses focus. The shell keeps running. Needs Accessibility for Ghostty.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `Cmd-Shift-Enter`              | Split right.                                                                 | In the current directory.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `Cmd-Option-Enter`             | Split down.                                                                  | In the current directory.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `Ctrl-Cmd-Arrow`               | Focus split in that direction.                                               | Switches between Ghostty splits.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `Ctrl-Cmd-Shift-Arrow`         | Resize active split.                                                         | Moves the divider by about 5 cells.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| `Ctrl-Cmd-F`                   | Fullscreen: toggle fullscreen.                                               | Same shortcut macOS uses.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `Ctrl-C`                       | Copy if text is selected; otherwise send Ctrl-C.                             | Clears the selection, so the next `Ctrl-C` interrupts.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| `Cmd-F`                        | Find in the scrollback.                                                      | `Cmd-G` next match. Ghostty default.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `Cmd-Shift-P`                  | Palette: every Ghostty action, searchable.                                   | Ghostty default.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `Cmd-Shift-,`                  | Reload the config.                                                           | Ghostty default.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |

## VSCode

Source: `vscode/keybindings.json`

Leader key in VSCode Vim bindings: `\`.

| Shortcut                       | What it does                                                                              | How to use it                                            |
|--------------------------------|-------------------------------------------------------------------------------------------|----------------------------------------------------------|
| `Cmd-1`                        | Toggle/focus Explorer.                                                                    | Opens Explorer, or hides sidebar if Explorer is focused. |
| `Cmd-2`                        | Toggle/focus Source Control.                                                              | Opens SCM, or hides sidebar if SCM is focused.           |
| `Cmd-3`                        | Open Git Graph.                                                                           | Requires Git Graph extension.                            |
| `Cmd-4`                        | Open Debug view.                                                                          | Replaces default Shift-Cmd-D debug shortcut.             |
| `Cmd-7`                        | Open Gradle view.                                                                         | Requires Gradle extension.                               |
| `Cmd-9`                        | Toggle integrated terminal.                                                               | Terminal must be active.                                 |
| `Ctrl-t`                       | Terminal: open in the integrated terminal.                                                | Uses `openInIntegratedTerminal`.                         |
| `Ctrl-h/j/k/l`                 | Navigate editor groups/views.                                                             | Vim-style focus movement.                                |
| `\e`                           | Explorer: toggle it / return to the editor.                                               | Normal mode.                                             |
| `\,`                           | Show all editors.                                                                         | Normal mode.                                             |
| `⌥h` / `⌥l`                    | Previous / next editor in group.                                                          | Works in any focus state.                                |
| `\space`                       | Quick Open.                                                                               | Normal mode.                                             |
| `\ff`                          | Find in files: search file contents.                                                      | Normal mode.                                             |
| `\f.`                          | Find this file: reveal it in Explorer.                                                    | Normal mode.                                             |
| `\ca`                          | Code action: code action.                                                                 | Normal mode.                                             |
| `K`                            | Keyword docs: hover.                                                                      | Normal mode.                                             |
| `\cr`                          | Code rename: rename symbol.                                                               | Normal mode.                                             |
| `\cs`                          | Code symbol: go to symbol.                                                                | Normal mode.                                             |
| `\gd` / `\gr` / `\gi`          | Go to definition / references / implementation: definition / references / implementation. | Normal mode.                                             |
| `\bd` / `\bo`                  | Buffer delete / Buffer others: close editor / others.                                     | Normal mode.                                             |
| `\hv`                          | History view: open the SCM view.                                                          | Normal mode.                                             |
| `\hf`                          | History of file: file history.                                                            | Normal mode.                                             |
| `\hd`                          | History diff: diff line with previous.                                                    | Normal mode.                                             |
| `]h` / `[h`                    | Next / previous hunk: next / previous change.                                             | Normal mode.                                             |
| `Ctrl-n`                       | Next match: add the next match to the selection.                                          | Normal or visual mode.                                   |
| `\da` / `\dt`                  | Debug attach / Debug terminate: start / stop debugging.                                   | Normal mode.                                             |
| `\do` / `\dc`                  | Debug over / Debug continue: step over / continue.                                        | While stopped in debugger.                               |
| `\db`                          | Debug breakpoint: toggle a breakpoint.                                                    | Normal mode.                                             |
| `\de`                          | Debug evaluate: show the debug hover.                                                     | While stopped in debugger.                               |
| Explorer `a/r/c/p/x/d/s/Enter` | New, rename, copy, paste, cut, delete, open side/open.                                    | When Explorer has focus.                                 |

## IdeaVim And IntelliJ

Sources: `vim/.ideavimrc`, `intellij/Kris.xml`

### IdeaVim

| Shortcut                                 | What it does                                                                                                              | How to use it                                  |
|------------------------------------------|---------------------------------------------------------------------------------------------------------------------------|------------------------------------------------|
| `gR`                                     | Go Replace: replace the symbol across the file.                                                                           | Starts a confirm substitution from definition. |
| `gr`                                     | Go replace: replace the symbol in this block.                                                                             | Starts a confirm substitution in block.        |
| Visual `\(`, `\[`, `\q`, `\"`            | Wrap selection in parentheses, brackets, single quotes, or double quotes.                                                 | Select text first.                             |
| Visual `\p`                              | Paste: without overwriting the yank.                                                                                      | Keeps copied text.                             |
| Visual `J` / `K`                         | Move selected lines down / up.                                                                                            | Visual-line selections work best.              |
| `Ctrl-h/l`                               | Move between splitters.                                                                                                   | IntelliJ splitter navigation.                  |
| `H` / `L`                                | Previous / next tab.                                                                                                      | Editor tab navigation.                         |
| `\ff` / `\fg` / `\ft` / `\f.`            | Find file / Find git file / Find text / Find this file: go to file / Git-tracked file / find in path / select in project. | Search and project navigation.                 |
| `\hd` / `\hf` / `\hv`                    | History diff / History of file / History view: compare file / file history / commits tool window.                         | VCS workflow.                                  |
| `]h` / `[h`                              | Next / previous hunk: next / previous change marker.                                                                      | VCS hunk navigation.                           |
| `\wh/wl/wj/wk`                           | Window resize: resize the split left/right/down/up.                                                                       | Split management.                              |
| `\1`, `\2`, `\3`, `\4`, `\7`, `\8`, `\9` | Project, Commit, Git, Services, Gradle, Database, Terminal.                                                               | Tool window access.                            |

### IntelliJ Keymap Highlights

| Shortcut                | What it does                                               |
|-------------------------|------------------------------------------------------------|
| `Cmd-1/2/3/4/5/6/7/8/9` | Open common tool windows according to `intellij/Kris.xml`. |
| `Cmd-Esc`               | Hide active tool window.                                   |
| `Ctrl--` / `Ctrl-=`     | Decrease / increase font size.                             |
| `Alt-0`                 | Hide all windows.                                          |
| `Ctrl-t`                | Terminal: open in terminal.                                |
| `Cmd-r`                 | Rename: rename the terminal session.                       |
| `Ctrl-Alt-h/j/k/l`      | Navigate splitters.                                        |
| `Shift-Ctrl-Cmd-s/d/r`  | Window movement/session actions from the custom keymap.    |
