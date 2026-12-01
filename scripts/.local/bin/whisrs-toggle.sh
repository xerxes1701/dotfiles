#!/usr/bin/env bash
# Start or stop a whisrs dictation, starting the whisrs daemon first when it is
# down, and stop the daemon again once no key has toggled it for a while.
#
# whisrsd keeps its whisper model in the RTX 4060's VRAM (~0.7 GB) for as long
# as it runs and has no idle unload of its own, and that alone keeps the dGPU
# from powering down. So whisrs.service is not enabled at login: niri's F14
# binds call this instead of `whisrs toggle`, and every call re-arms a transient
# systemd timer that runs `whisrs-toggle.sh --idle-stop` after WHISRS_IDLE
# (a systemd time span, default 10min). The daemon loads the model before it
# listens, so `whisrs status` answering means the model is ready.
#
# --idle-stop waits while a dictation is still recording or transcribing; a
# key press in the meantime re-arms the timer, which stops that wait too.
#
# --stop shuts the daemon down at once, dropping a dictation in progress, and
# disarms the timer.
#
# Usage: whisrs-toggle.sh [whisrs toggle options, e.g. -l de]
#        whisrs-toggle.sh --idle-stop | --stop
set -uo pipefail

idle=${WHISRS_IDLE:-10min}
unit=whisrs-idle-stop
self=$(realpath "${BASH_SOURCE[0]}")

state() { whisrs status 2>/dev/null | head -n1; }

if [ "${1:-}" = --stop ]; then
    exec systemctl --user stop whisrs.service "$unit.timer" "$unit.service"
fi

if [ "${1:-}" = --idle-stop ]; then
    while s=$(state) && [ -n "$s" ] && [ "$s" != idle ]; do sleep 30; done
    exec systemctl --user stop whisrs.service
fi

if [ -z "$(state)" ]; then
    systemctl --user start whisrs.service
    for _ in $(seq 100); do
        [ -n "$(state)" ] && break
        sleep 0.1
    done
    if [ -z "$(state)" ]; then
        notify-send -a whisrs 'whisrs' 'The daemon did not come up, see journalctl --user -u whisrs'
        exit 1
    fi
fi

systemctl --user stop "$unit.timer" "$unit.service" 2>/dev/null
systemd-run --user --quiet --collect --unit="$unit" --on-active="$idle" "$self" --idle-stop

exec whisrs toggle "$@"
