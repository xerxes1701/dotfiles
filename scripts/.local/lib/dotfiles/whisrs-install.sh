#!/usr/bin/env bash
# Install whisrs for the gpus this machine has, and point it at the right one.
# Run by install-tools.sh through tools.toml's [whisrs]:
#
#   whisrs-install.sh install   build the aur's whisrs with the vulkan backend
#                               when there is a gpu, the cpu one when not;
#                               run it again to update whisrs
#   whisrs-install.sh setup     download the model, write the systemd drop-in
#                               that picks the gpu, and pin whisrs in
#                               /etc/pacman.conf
#   whisrs-install.sh check     succeed when all three are as setup leaves them
#
# The model: whatever model_path in whisrs's config.toml names, the deployed
# one or else this repository's, downloaded from whisper.cpp's models on
# hugging face by its file name when it is not there. Changing the model is
# changing model_path to another ggml-*.bin of that list and running setup.
#
# The pin: paru upgrades an aur package through its PKGBUILD as it is, which
# here builds all three backends and installs cuda's toolkit to do it. So
# setup adds an IgnorePkg line for the whisrs packages, paru -Syu only warns
# that a new version is there, and `install` above updates. whisrs links only
# glibc, gcc-libs, alsa-lib, vulkan-icd-loader and libxkbcommon; whisper.cpp
# is built in, so a system update leaves a held whisrs working. A pacman.conf
# taken from a .pacnew loses the line, and check then fails until setup runs.
#
# whisper.cpp's vulkan backend takes vulkan device 0, and the order differs
# between machines: here the nvidia card is 0 and the amd igpu 1, on another
# it is the other way round. So with more than one gpu, setup writes
# GGML_VK_VISIBLE_DEVICES=<the first discrete gpu> into
# ~/.config/systemd/user/whisrs.service.d/gpu.conf; with one gpu, or no
# discrete one, it removes that file again, since there is nothing to choose.
#
# cuda is never built: its toolkit is 5 GB, and vulkan runs on nvidia too.
set -euo pipefail

dropin_dir=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/whisrs.service.d
dropin=$dropin_dir/gpu.conf

pacman_conf=/etc/pacman.conf
pin='IgnorePkg = whisrs whisrs-vulkan whisrs-cuda'
# pacman has no comments after a value, so this one goes on the line above.
pin_note='# whisrs: built by dotfiles whisrs-install.sh, which also updates it'

# This file is scripts/.local/lib/dotfiles/ in the repository, or a link to it.
repo=$(cd -- "$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/../../../.." && pwd)
config=${XDG_CONFIG_HOME:-$HOME/.config}/whisrs/config.toml
[ -e "$config" ] || config=$repo/whisrs/.config/whisrs/config.toml
models_url=https://huggingface.co/ggerganov/whisper.cpp/resolve/main

model_path() { sed -n 's/^model_path *= *"\(.*\)"[[:space:]]*$/\1/p' -- "$config" | head -n1; }

# Into a .part file first, so an interrupted download is never taken for the model.
get_model() {
    local path
    path=$(model_path)
    [ -n "$path" ] || { echo "whisrs: no model_path in $config" >&2; return 1; }
    [ -s "$path" ] && return 0
    echo "whisrs: downloading ${path##*/}"
    mkdir -p -- "$(dirname -- "$path")"
    curl -fL --progress-bar -o "$path.part" "$models_url/${path##*/}"
    mv -- "$path.part" "$path"
}

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

pinned() { grep -qxF -- "$pin" "$pacman_conf"; }

# Right below [options], the only section where pacman reads IgnorePkg; an
# IgnorePkg line of its own adds to the others rather than replacing them.
pin_whisrs() {
    pinned && return 0
    grep -qx '\[options\]' "$pacman_conf" || {
        echo "whisrs: no [options] in $pacman_conf, add by hand: $pin" >&2
        return 1
    }
    as_root sed -i "0,/^\[options\]\$/s//[options]\n$pin_note\n$pin/" "$pacman_conf"
    echo "whisrs: pinned in $pacman_conf"
}

# One line per vulkan device, in vulkan's order: "<index> <deviceType>".
# llvmpipe, mesa's software renderer, counts as PHYSICAL_DEVICE_TYPE_CPU.
vk_devices() {
    vulkaninfo --summary 2>/dev/null | awk '
        /^GPU[0-9]+:/ { i = substr($1, 4, length($1) - 4) }
        $1 == "deviceType" && i != "" { print i, $3; i = "" }'
}

# What gpu.conf should hold, or nothing when there should be none.
wanted_dropin() {
    local devices gpus discrete
    devices=$(vk_devices)
    gpus=$(awk '$2 != "PHYSICAL_DEVICE_TYPE_CPU"' <<<"$devices" | wc -l)
    discrete=$(awk '$2 == "PHYSICAL_DEVICE_TYPE_DISCRETE_GPU" { print $1; exit }' <<<"$devices")
    [ "$gpus" -gt 1 ] && [ -n "$discrete" ] || return 0
    printf '%s\n' \
        '# Written by whisrs-install.sh setup: the first discrete gpu, by vulkan index.' \
        '[Service]' \
        "Environment=GGML_VK_VISIBLE_DEVICES=$discrete"
}

case ${1:-} in
install)
    if vk_devices | grep -qv PHYSICAL_DEVICE_TYPE_CPU; then backend=vulkan; else backend=cpu; fi
    echo "whisrs: building the $backend backend"
    # The aur's whisrs, whisrs-cuda and whisrs-vulkan are one PKGBUILD that
    # builds all three, cuda included, unless _backends narrows it; paru would
    # install the makedepends of all three regardless, so makepkg runs
    # directly, and -r removes the build dependencies it installed.
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git clone --depth 1 https://aur.archlinux.org/whisrs.git "$tmp/whisrs"
    cd "$tmp/whisrs"
    _backends=$backend makepkg -sri --noconfirm
    ;;
setup)
    get_model
    want=$(wanted_dropin)
    # nvidia.conf was the drop-in this repository used to stow, with a fixed index.
    if [ -L "$dropin_dir/nvidia.conf" ]; then rm -- "$dropin_dir/nvidia.conf"; fi
    if [ -n "$want" ]; then
        mkdir -p -- "$dropin_dir"
        printf '%s\n' "$want" >"$dropin"
        echo "whisrs: $(tail -n1 <<<"$want")"
    else
        rm -f -- "$dropin"
        rmdir -- "$dropin_dir" 2>/dev/null || true
        echo "whisrs: one gpu or none to choose from, no drop-in"
    fi
    systemctl --user daemon-reload
    pin_whisrs
    ;;
check)
    [ -s "$(model_path)" ] || exit 1
    pinned || exit 1
    [ ! -L "$dropin_dir/nvidia.conf" ] || exit 1
    want=$(wanted_dropin)
    if [ -n "$want" ]; then
        [ "$(cat -- "$dropin" 2>/dev/null)" = "$want" ]
    else
        [ ! -e "$dropin" ]
    fi
    ;;
*)
    echo "usage: ${0##*/} install | setup | check" >&2
    exit 2
    ;;
esac
