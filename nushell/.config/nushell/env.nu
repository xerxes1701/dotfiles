# env.nu -- loaded before config.nu.
#
# Sections mirror fish/.config/fish/config.fish and zsh/.zshrc; keep them in
# the same order with the same contents. shell-parity.sh reports drift.

# ===== env =====

$env.EDITOR = "nvim"
$env.VISUAL = "nvim"
$env.BAT_THEME = "Catppuccin Macchiato"
$env.MANROFFOPT = "-c"
$env.MANPAGER = "sh -c 'col -bx | bat -l man -p'"
$env.BUN_INSTALL = ($nu.home-dir | path join ".bun")

# fzf. Previously zsh-only (in .zshrc_fzf); plain env vars, so all three shells
# share them. nushell has no `fzf --nu` integration upstream, so unlike fish and
# zsh it gets the settings but not the keybindings.
$env.FZF_DEFAULT_COMMAND = "fd --type f --hidden --follow --exclude .git"
$env.FZF_CTRL_T_COMMAND = $env.FZF_DEFAULT_COMMAND
$env.FZF_ALT_C_COMMAND = "fd --type d --hidden --follow --exclude .git"
$env.FZF_DEFAULT_OPTS = "--height=40% --layout=reverse --preview-window=right:60% --preview '[ -f {} ] && bat --style=numbers --color=always {} || eza --tree --color=always --icons=always {} | head -200'"

# herdr's side of the unified navigation scheme. smart-splits.nvim's herdr
# plugin knows to leave ctrl+hjkl to a pane that holds nvim, but nothing else;
# fzf binds ctrl+j and ctrl+k itself and runs in ordinary shell panes, so it
# has to be named. tmux covers the same case in ~/.config/tmux/pane-owns-key.sh.
# The plugin runs on the herdr server, which inherits this from the shell that
# launched it -- so a `herdr server stop` and relaunch is what picks up a change.
$env.SMART_SPLITS_HERDR_PASSTHROUGH_RE = '^fzf$'

# Claude Code inside herdr: draw images (the mermaid mod's diagrams, pasted
# screenshots). herdr passes the kitty graphics protocol through to an outer
# terminal that has it (Ghostty here), but its panes answer XTVERSION as
# "libghostty", which Claude Code does not count as able to show images. Set
# only in herdr panes: an outer terminal without kitty graphics would show the
# escape sequences as text, and `herdr --remote` does not forward the image
# files Claude Code then sends by path. Keyed on HERDR_ENV: TERM_PROGRAM in a pane
# is the outer terminal's (ghostty), not herdr.
if ($env.HERDR_ENV? != null) {
  $env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES = '1'
}

# Ollama. Server-side settings: they apply to an `ollama serve` started from a
# shell, not to the systemd unit, which needs its own drop-in. Quoted as strings
# -- nushell only exports string-valued env vars to external commands, so a bare
# 16384 would not reach the server.
$env.OLLAMA_CONTEXT_LENGTH = "16384"
$env.OLLAMA_KV_CACHE_TYPE = "q8_0"
$env.OLLAMA_KEEP_ALIVE = "30m"

# The agent listens here: openssh's own ssh-agent.socket on arch, the ssh
# package's ssh-agent-fallback.service elsewhere. Exported only when the
# socket exists and nothing has set SSH_AUTH_SOCK already -- a devcontainer
# forwards the host's agent and a desktop session may bring its own -- so this
# never displaces an agent, it only supplies one where there was none. An `if`
# block is not a closure, so the assignment inside it reaches the shell.
# XDG_RUNTIME_DIR is unset on a WSL distro that logs in without pam_systemd,
# while the socket is there all the same, so /run/user/<uid> -- the path the
# unit's %t expands to -- is the fallback.
if ($env.SSH_AUTH_SOCK? | is-empty) {
    let agent_dir = if ($env.XDG_RUNTIME_DIR? | is-not-empty) {
        $env.XDG_RUNTIME_DIR
    } else {
        $"/run/user/(^id -u | str trim)"
    }
    let sock = ($agent_dir | path join "ssh-agent.socket")
    if ($sock | path exists) { $env.SSH_AUTH_SOCK = $sock }
}

# ===== path =====

# Built with `path join` rather than a literal "~/..." string: nushell does not
# tilde-expand inside a quoted list element, so the old `$env.PATH ++= ['~/...']`
# never resolved to a real directory.
$env.PATH = (
    $env.PATH
    | split row (char esep)
    | prepend [
        ($nu.home-dir | path join ".local" "bin")
        ($nu.home-dir | path join ".cargo" "bin")
        ($nu.home-dir | path join ".dotnet" "tools")
        ($nu.home-dir | path join ".dotnetup")
        ($env.BUN_INSTALL | path join "bin")
    ]
    | uniq
)
