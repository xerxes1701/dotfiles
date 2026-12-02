#!/usr/bin/env bash
# Deploy this repository's packages inside a devcontainer.
#
# The image's build already does this (see DOTFILES_STOW_EXCLUDE in the
# project's .devcontainer/Dockerfile), so a container needs this script only
# after a `git pull` in ~/dotfiles brought a package it does not have yet.
#
# It deploys a different set than stow-deploy.sh: a container replaces two
# packages of its own, which is what keeps a herdr or a git config in there
# from being mistaken for the one on the host.
#
# Stowing is not the whole story for the navigation scheme: tmux and herdr both
# consume nvim's smart-splits.nvim checkout, which only nvim can create, so a
# first deploy is followed by nav-setup.sh. nav-parity.sh reports it if that
# step is missing.

set -uo pipefail

# readlink -f, so this still finds the library when the launcher is reached
# through the symlink that stowing `scripts` puts in ~/.local/bin.
. "$(dirname -- "$(readlink -f -- "$0")")/../lib/dotfiles/stow-lib.sh" || exit 1

sd_where=devcontainer
#   git    the container runs `git config --global`, which would follow a
#          ~/.gitconfig symlink and dirty a tracked file. It writes a real
#          ~/.gitconfig that [include]s the packaged one instead.
#   herdr  the config of the host machine. .herdr-devcontainer takes its
#          place, so the two herdr instances do not look alike.
#   ssh    the container mounts the host's ~/.ssh, config included, and has
#          no systemd for the agent unit; it forwards the host's agent instead.
#   powershell  the Windows profile, left out for the reason in stow-deploy.sh.
sd_exclude=(git herdr powershell ssh)
# Hidden, so neither `stow */` on the host nor the `for d in */` loop in the
# Dockerfile matches it. That is the point: only a container deploys it.
sd_extra=(.herdr-devcontainer)
# See stow-deploy.sh for what folding costs. herdr's package is not deployed
# here, but the container's replacement for it needs the same treatment.
sd_unfolded=(claude fish .herdr-devcontainer scripts whisrs)
sd_examples=(
    "$self"
    "$self -n"
    "$self --list"
    "$self nvim"
)

sd_main "$@"
