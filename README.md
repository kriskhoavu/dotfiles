# Kris's Dotfiles

Personal configuration files for development environment.

## Contents

```text
dotfiles/
├── nvim/           # Neovim configuration (Lua-based)
├── vim/            # Vim and IdeaVim configuration
│   ├── .vimrc
│   └── .ideavimrc
├── zsh/            # Zsh configuration
│   └── .zshrc
├── tmux/           # Tmux configuration
│   ├── .tmux.conf
│   ├── scripts/    # hub.sh (Ghostty's hub and tool keys), the two hubs, theme toggle
│   └── themes/     # dark, light
├── lazygit/        # Lazygit configuration
│   └── config.yml  # Theme, file tree, side-by-side diffs via delta
├── ghostty/        # Ghostty configuration; hubs run through tmux/scripts/hub.sh
│   ├── config.ghostty
│   └── themes/     # dark, light
├── vscode/         # VSCode configuration
│   ├── settings.json
│   ├── keybindings.json
│   └── extensions.txt
├── intellij/       # IntelliJ IDEA configuration
│   ├── Kris.xml    # Custom keymap
│   └── plugins.txt # List of installed plugins
├── iterm2/         # iTerm2 configuration (macOS)
│   ├── com.googlecode.iterm2.plist  # Full preferences
│   └── *.json      # Profile exports (optional)
├── hammerspoon/    # macOS window-pair picker using Rectangle
│   └── init.lua
├── install.sh      # Installation script
├── sync.sh         # Sync app settings back to dotfiles
├── rollback.sh     # Rollback to previous backups
└── README.md
```

## Quick Install

```bash
# Clone this repository
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles

# Make scripts executable
chmod +x install.sh sync.sh

# Install all configurations
./install.sh --all

# Or run interactively
./install.sh
```

## Shortcut Help

See [SHORTCUTS.md](SHORTCUTS.md) for the custom shortcut help center covering Neovim, Tmux, Git aliases, Zsh helpers, Ghostty, VSCode, and IntelliJ/IdeaVim.

## Sync Changes Back to Dotfiles

When you edit settings directly in apps (VSCode, IntelliJ, etc.), sync them back:

```bash
./sync.sh --all       # Sync everything
./sync.sh --vscode    # Only VSCode
./sync.sh --intellij  # Only IntelliJ

# Then commit your changes
git add -A && git commit -m "Sync dotfiles" && git push
```

**Note:** Symlinked configs (Neovim, Zsh, Tmux, Vim) auto-sync - no action needed!

## Selective Installation

```bash
./install.sh --nvim      # Only Neovim
./install.sh --vim       # Only Vim/IdeaVim
./install.sh --zsh       # Only Zsh
./install.sh --tmux      # Only Tmux
./install.sh --ghostty   # Only Ghostty
./install.sh --vscode    # Only VSCode
./install.sh --intellij  # Only IntelliJ
./install.sh --iterm2    # Only iTerm2 (macOS)
./install.sh --hammerspoon # Searchable Rectangle window-pair shortcuts (macOS)
```

## What Gets Installed

### Neovim

- Symlinks `~/.config/nvim` → `dotfiles/nvim`
- Lua-based configuration with lazy.nvim plugin manager

### Vim / IdeaVim

- Symlinks `~/.vimrc` → `dotfiles/vim/.vimrc`
- Symlinks `~/.ideavimrc` → `dotfiles/vim/.ideavimrc`
- Shared keybindings for Vim and IntelliJ IdeaVim plugin

### Zsh

- Symlinks `~/.zshrc` → `dotfiles/zsh/.zshrc`

### Tmux

- Symlinks `~/.tmux.conf` → `dotfiles/tmux/.tmux.conf`
- Installs TPM (Tmux Plugin Manager) if not present
- Catppuccin theme with custom status bar

### Lazygit

- Symlinks `~/.config/lazygit/config.yml` → `dotfiles/lazygit/config.yml`
- Renders diffs side by side through [delta](https://github.com/dandavison/delta), so it needs `brew install git-delta` — the installer warns if it is missing
- Neovim layers `nvim/lazygit-nvim.yml` on top of this when lazygit runs inside the editor (`\3`, `\4`), so `e` opens files in the host Neovim

### VSCode

- Symlinks `settings.json` and `keybindings.json`
- Installs all extensions from `extensions.txt`

### IntelliJ IDEA

- Copies `Kris.xml` keymap to IntelliJ keymaps directory
- Plugins list provided for manual installation via Settings > Plugins

### iTerm2 (macOS only)

- Copies `com.googlecode.iterm2.plist` to `~/Library/Preferences/` (full settings)
- Optional: JSON profile exports for manual import
- Restart iTerm2 after installation for changes to take effect
- Sync with `./sync.sh --iterm2` to save changes back to dotfiles

### Hammerspoon + Rectangle

- Symlinks `~/.hammerspoon` → `dotfiles/hammerspoon`.
- Requires [Hammerspoon](https://www.hammerspoon.org/) (`brew install --cask hammerspoon`) and Accessibility permission.
- Rectangle keeps responsibility for tiling through its direct command URL; Hammerspoon adds the searchable picker for the other window.

## Backup

The install script automatically backs up existing files before creating symlinks.
Backups are named with timestamp: `<filename>.backup.<timestamp>`

## Rollback

If something goes wrong, rollback to your previous configs:

```bash
./rollback.sh --list      # See available backups
./rollback.sh --all       # Rollback everything
./rollback.sh --vscode    # Rollback just VSCode
./rollback.sh             # Interactive mode
```

## Manual VSCode Extension Install

If the install script couldn't install extensions:

```bash
cat vscode/extensions.txt | xargs -L 1 code --install-extension
```

## Manual Export (Update Dotfiles)

```bash
# Export VSCode extensions
code --list-extensions > vscode/extensions.txt

# Copy latest IntelliJ keymap
cp ~/Library/Application\ Support/JetBrains/IntelliJIdea*/keymaps/Kris.xml intellij/
```

## Requirements

- **Neovim** 0.9+ (for Lua config support)
- **Zsh** (usually pre-installed on macOS)
- **VSCode** with `code` CLI in PATH
- **IntelliJ IDEA** (any edition)
