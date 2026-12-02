#!/usr/bin/env bash
# Deploy this repository's packages to ~ on this machine.
#
# The README's `stow */`, plus the packages that must not be folded into the
# working tree. stow-lib.sh does the work; this file only says which packages
# belong to this machine.
#
# Stowing is not the whole story for the navigation scheme: tmux and herdr both
# consume nvim's smart-splits.nvim checkout, which only nvim can create, so a
# first deploy is followed by nav-setup.sh. nav-parity.sh reports it if that
# step is missing.

set -uo pipefail

# readlink -f, so this still finds the library when the launcher is reached
# through the symlink that stowing `scripts` puts in ~/.local/bin.
. "$(dirname -- "$(readlink -f -- "$0")")/../lib/dotfiles/stow-lib.sh" || exit 1

sd_where=host
# Nothing is replaced here: this is the machine the packages are written for.
# Only powershell is left out. It is the Windows profile, which pwsh on Linux
# does not read from ~/Documents, and where ~/Documents does not exist yet --
# WSL -- stow would fold it into a link into this repository.
sd_exclude=(powershell)
sd_extra=()
# Folded, a package's ~/.config/<name> is a symlink into this repository, and
# whatever the tool writes there shows up as a change to the working tree:
#   fish   fisher and `fish_config theme save` write into ~/.config/fish
#   ghostty config.local, a machine's own settings, sits next to the shared
#          config, and on WSL comes from the other repository
#   herdr  its socket, its logs and session.json live in ~/.config/herdr
#   noctalia config.toml, which the cachyos skel puts in ~/.config/noctalia,
#          is the machine's own and sits next to the tracked bar.toml
#   scripts ~/.local/lib does not exist on a fresh machine, and folded it would
#          become a link into this repository for anything else to write into
#   claude ~/.claude holds this machine's sessions, history, projects and the
#          plugin cache next to the four tracked files
#   ssh    ~/.ssh holds the keys and known_hosts, which must never land here;
#          and ~/.config/systemd/user is where `systemctl --user enable` writes
#   whisrs it has a drop-in under ~/.config/systemd/user too, and `whisrs setup`
#          writes into ~/.config/whisrs
# nvim and nushell stay folded on purpose -- what they generate in there is
# either tracked (lazy-lock.json) or listed in .gitignore.
sd_unfolded=(claude fish ghostty herdr noctalia scripts ssh whisrs)
sd_examples=(
    "$self"
    "$self -n"
    "$self nvim tmux"
    "$self -R nushell"
)

sd_main "$@"
