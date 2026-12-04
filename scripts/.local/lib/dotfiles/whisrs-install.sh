#!/usr/bin/env bash
# Install whisrs for the gpus this machine has, and point it at the right one.
# Run by install-tools.sh through tools.toml's [whisrs]:
#
#   whisrs-install.sh install   build the aur's whisrs with the vulkan backend
#                               when there is a gpu, the cpu one when not
#   whisrs-install.sh setup     write the systemd drop-in that picks the gpu
#   whisrs-install.sh check     succeed when that drop-in is as setup writes it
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
    ;;
check)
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
