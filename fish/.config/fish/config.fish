if test -e /usr/share/cachyos-fish-config/cachyos-config.fish
  source /usr/share/cachyos-fish-config/cachyos-config.fish
end

# Sections below mirror nushell/.config/nushell/{env,config}.nu and zsh/.zshrc.
# Keep them in the same order with the same contents; shell-parity.sh
# reports any drift.

# ===== env =====

set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx BAT_THEME "Catppuccin Macchiato"
set -gx MANROFFOPT "-c"
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
set -gx BUN_INSTALL "$HOME/.bun"

# fzf. These were previously zsh-only (in .zshrc_fzf); they are plain env vars,
# so all three shells can share them. The preview is deliberately POSIX-ish --
# fzf runs it through $SHELL, which may be any of the three.
set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
set -gx FZF_CTRL_T_COMMAND "$FZF_DEFAULT_COMMAND"
set -gx FZF_ALT_C_COMMAND 'fd --type d --hidden --follow --exclude .git'
set -gx FZF_DEFAULT_OPTS "--height=40% --layout=reverse --preview-window=right:60% --preview '[ -f {} ] && bat --style=numbers --color=always {} || eza --tree --color=always --icons=always {} | head -200'"

# herdr's side of the unified navigation scheme. smart-splits.nvim's herdr
# plugin knows to leave ctrl+hjkl to a pane that holds nvim, but nothing else;
# fzf binds ctrl+j and ctrl+k itself and runs in ordinary shell panes, so it
# has to be named. tmux covers the same case in ~/.config/tmux/pane-owns-key.sh.
# The plugin runs on the herdr server, which inherits this from the shell that
# launched it -- so a `herdr server stop` and relaunch is what picks up a change.
set -gx SMART_SPLITS_HERDR_PASSTHROUGH_RE '^fzf$'

# Claude Code inside herdr: draw images (the mermaid mod's diagrams, pasted
# screenshots). herdr passes the kitty graphics protocol through to an outer
# terminal that has it (Ghostty here), but its panes answer XTVERSION as
# "libghostty", which Claude Code does not count as able to show images. Set
# only in herdr panes: an outer terminal without kitty graphics would show the
# escape sequences as text, and `herdr --remote` does not forward the image
# files Claude Code then sends by path. Keyed on HERDR_ENV: TERM_PROGRAM in a pane
# is the outer terminal's (ghostty), not herdr.
if set -q HERDR_ENV
  set -gx CLAUDE_CODE_FORCE_TERMINAL_IMAGES 1
end

# Ollama. Read by the ollama *server*, not the client, so these apply only to an
# `ollama serve` started from a shell -- the systemd unit needs the same values
# in a `systemctl edit ollama` drop-in. Sized for the 8 GB RTX 4060: qwen3.5:9b
# is 6.14 GiB of weights, leaving ~1.5 GiB, so the q8_0 KV cache (1 byte per
# element against f16's 2) is what keeps 16k context on the GPU. Verify with
# `ollama ps` -- PROCESSOR must read 100% GPU.
set -gx OLLAMA_CONTEXT_LENGTH 16384
set -gx OLLAMA_KV_CACHE_TYPE q8_0
set -gx OLLAMA_KEEP_ALIVE 30m

# The agent listens here: openssh's own ssh-agent.socket on arch, the ssh
# package's ssh-agent-fallback.service elsewhere. Exported only when the
# socket exists and nothing has set SSH_AUTH_SOCK already -- a devcontainer
# forwards the host's agent and a desktop session may bring its own -- so this
# never displaces an agent, it only supplies one where there was none.
#
# The unit puts the socket in XDG_RUNTIME_DIR (%t in the unit file), but a WSL
# distro that logs in without pam_systemd never sets that variable while the
# socket is there all the same -- so /run/user/<uid>, the path %t expands to,
# is the fallback. Without it `ssh-add` has no agent to talk to and herdr's
# background connections never get an unlocked key.
if not set -q SSH_AUTH_SOCK
  set -l agent_dir $XDG_RUNTIME_DIR
  test -n "$agent_dir"; or set agent_dir /run/user/(id -u)
  if test -S "$agent_dir/ssh-agent.socket"
    set -gx SSH_AUTH_SOCK "$agent_dir/ssh-agent.socket"
  end
end

# ===== path =====

# fish_add_path skips entries already in $PATH, so this is idempotent -- unlike
# the `set -gx PATH $PATH ...` appends it replaces, which re-added on every
# nested shell and collided with CachyOS's universal fish_user_paths.
fish_add_path -g $HOME/.local/bin $HOME/.cargo/bin $HOME/.dotnet/tools $HOME/.dotnetup $BUN_INSTALL/bin

# ===== tool init =====

if status is-interactive
  zoxide init fish | source
  starship init fish | source
  fzf --fish | source
  # atuin: shell history in a database, searched with ctrl-r and up. Its init
  # binds no keys here: fish_user_key_bindings does, after fzf took ctrl-r and
  # again after every toggle_vi_mode. `?` at an empty prompt opens Atuin AI,
  # see atuin/.config/atuin/ai-server.toml.
  if type -q atuin
    atuin init fish --disable-ctrl-r --disable-up-arrow | source
  end
end

# ===== aliases: listing =====

alias ls='eza --color=always --icons=always'
alias ll='eza -al --group-directories-first --icons=always'
alias la='eza -a --color=always --group-directories-first --icons=always'
alias lf='eza -lf --color=always --icons=always | grep -v /'
alias lh='eza -dl .* --group-directories-first --icons=always'
alias lt='eza -al --sort=modified --icons=always'
alias ld='eza -lD --icons=always'
alias tree='eza --tree --color=always --icons=always'

# ===== aliases: navigation =====

alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias ......='cd ../../../../..'

# ===== aliases: tools =====

alias gw='git-win'
alias v='nvim'
alias vim='nvim'
alias vid='neovide'
alias code='code --password-store="gnome-libsecret"'
alias c='code'
# yazi, and on quitting with Q the shell changes to the directory yazi was in;
# q quits and leaves the shell where it was (the two are swapped in
# yazi/.config/yazi/keymap.toml). yazi writes that directory to --cwd-file only
# on Q, and only the shell can `cd`. yazi's header draws the starship prompt
# (starship.yazi), so the git counters of this shell's directory must not
# reach it.
function y --description 'yazi; quitting with Q changes to its directory'
  set -l tmp (mktemp -t yazi-cwd.XXXXXX)
  env -u STARSHIP_GIT_STATUS yazi $argv --cwd-file=$tmp
  if read -z cwd <$tmp; and test -n "$cwd" -a "$cwd" != "$PWD" -a -d "$cwd"
    builtin cd -- $cwd
  end
  command rm -f -- $tmp
end
alias f='fzf --preview "bat {} --force-colorization"'
alias neogit='nvim -c :Neogit'
alias conf='tmuxinator start conf'
alias cl='claude'
alias clc='claude --continue'
alias clr='claude --resume'
alias md='mdfried'
alias dn='dotnet'
alias dnb='dotnet build'
alias dnr='dotnet run'
alias dnt='dotnet test'
alias dnpa='dotnet package add'
alias dnap='dotnet package add'
alias dnn='dotnet new'
alias dnsa='dotnet sln add'
alias dnpub='dotnet publish'
alias dnto='dotnet tool'

# Pick a running container with fzf and open a shell in it. A script in
# scripts/, not three copies of a function: it is the same picker in all three
# shells, and the fzf preview has to be a command fzf can re-run per row.
alias dsh='docker-shell.sh'

# Open a file, a URL or piped content in a real browser. A script for the same
# reason as dsh -- and because under WSL this is nowhere near a one-liner:
# explorer.exe has to be named with its full path and handed a windows path,
# which wslpath refuses to make from a relative one, i.e. from exactly what
# `fzf` prints. Takes targets or stdin: `br datei.html`, `fzf | br`.
alias br='browse.sh'

# Save the image on the clipboard as a file: `pimg` for ./clipboard-<stamp>.png,
# `pimg images/` for that directory, `pimg name.png` for exactly that file. A
# script for the same reason as br: on WSL the clipboard is only reachable
# through Windows PowerShell, and elsewhere through wl-paste or xclip.
alias pimg='paste-image.sh'

# Copy the previous command line to the clipboard: run something, then `cpl`.
# copy-text.sh does the copying, for the same reason as pimg; the line itself
# comes from here, because every shell keeps its history its own way.
function cpl --description 'Copy the previous command line to the clipboard'
  printf '%s' $history[1] | copy-text.sh
end

# Open a path in Windows Explorer, like `e` in the Windows PowerShell profile:
# a directory as a folder window, a file with its default program, `.` when no
# path is given. A script for the same reason as br.
alias e='e.sh'

alias cls='clear'

# RDP to the Windows box. The password is piped in from 1Password rather than
# passed as /p:, which would leave it in shell history and in
# /proc/<pid>/cmdline for anything that can run ps.
alias rdp='op read "op://Personal/My Microsoft Account/password" | xfreerdp3 /v:192.168.178.22 /d:MicrosoftAccount /u:michael-gawlik@outlook.com /from-stdin +dynamic-resolution +clipboard /cert:ignore'

# Debian/Ubuntu ship bat as batcat. On Arch the real binary is `bat`, so only
# bridge the name when that is actually the situation.
if not type -q bat; and type -q batcat
  alias bat='batcat'
end

# ===== aliases: system =====

alias update='sudo cachyos-rate-mirrors && sudo pacman -Syu'
alias mirror='sudo cachyos-rate-mirrors'
alias cleanup='sudo pacman -Rns (pacman -Qtdq)'
alias jctl='journalctl -p 3 -xb'
alias grubup='sudo grub-mkconfig -o /boot/grub/grub.cfg'

# ===== functions =====

function ssh-agent-start --description 'Start an ssh-agent and load the default key'
  eval (ssh-agent -c)
  ssh-add $HOME/.ssh/id_rsa
end

# Jump to a FirstX worktree (gz) or to a branch (gsw), like the functions of the
# same names in the Windows PowerShell profile. The fzf pick is done by gz.sh
# and gsw.sh, which print the directory to go to; only the `cd` has to live in
# the shell, because a script cannot change its parent's directory.
function gz --description 'Jump to a FirstX worktree picked with fzf'
  set -l dir (gz.sh $argv); or return
  test -n "$dir"; and cd -- $dir
end

function gsw --description 'Switch to a branch picked with fzf, or jump to its worktree'
  set -l dir (gsw.sh $argv); or return
  test -n "$dir"; and cd -- $dir
end

# ===== shell-specific =====

# functions/fzf.fish  -- wrapper disabling the kitty keyboard protocol
# fish_plugins        -- fisher-managed plugins

# No welcome banner: fish prints none when fish_greeting is empty.
set -g fish_greeting

# Clipboard as in PowerShell: `gc file | scb`, `gcb > file`. Abbreviations, so
# history holds the real command; fish-only, so not compared by shell-parity.sh
# (it reads `alias`). fish's own functions pick wl-copy/wl-paste under WSLg,
# where the Windows clipboard is synced and UTF-8 survives.
abbr -a scb fish_clipboard_copy
abbr -a gcb fish_clipboard_paste

# Colour theme, from the catppuccin/fish fisher plugin. `theme choose` sets the
# fish_color_* variables globally for this session; global beats universal in
# fish's scope lookup, so this wins over whatever a machine happens to have in
# its fish_variables. That is the point: unlike `fish_config theme save`, which
# the README used to tell you to run by hand, nothing machine-local has to stay
# in sync -- the theme lives in this file and travels with the repository.
#
# The name is the file name the plugin installs. Upstream renamed the themes to
# lower case with a hyphen; the old "Catppuccin Mocha" now fails with
# "No such theme". Guarded, so a checkout without the plugin installed does not
# error on every prompt.
if status is-interactive; and test -f $__fish_config_dir/themes/catppuccin-mocha.theme
  fish_config theme choose catppuccin-mocha
end

# bun
set --export BUN_INSTALL "$HOME/.bun"
set --export PATH $BUN_INSTALL/bin $PATH
