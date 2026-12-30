#!/usr/bin/env bash
# Piped into a running Cua desktop container as uid 1000.
# shellcheck disable=SC2329 # Check functions are invoked indirectly.
failed=0

check() {
    local name=$1
    shift
    if "$@" </dev/null >/dev/null 2>&1; then
        echo "ok   $name"
    else
        echo "FAIL $name"
        failed=1
    fi
}

os_release_matches() {
    # shellcheck disable=SC1091
    . /etc/os-release
    [ "$ID" = fedora ] && [ "$VERSION_ID" = "$EXPECT_FEDORA" ]
}

daemon_is_unprivileged() {
    local uid
    uid=$(ps -C cua-spacesd -o uid= | sort -u | xargs)
    # Root volume helper plus unprivileged daemon; no other users.
    [ "$uid" = '0 1000' ]
}

token_not_inherited() {
    local pid
    pid=$(pgrep -u 1000 -x openbox)
    test -r "/proc/$pid/environ" &&
        ! tr '\0' '\n' <"/proc/$pid/environ" | grep -qE '^CUA_(ENV_TOKEN|SPACESD_TOKEN|GUESTD_TOKEN)='
}

window_manager_responds() {
    xprop -root _NET_SUPPORTING_WM_CHECK | grep -q 'window id #'
}

check "fedora $EXPECT_FEDORA" os_release_matches
check 'user is cua 1000:1000' test "$(id -un):$(id -u):$(id -g)" = cua:1000:1000
check 'UTF-8 locale' bash -c 'test "$LANG" = en_US.UTF-8 && test "$(locale charmap)" = UTF-8'
for directory in .config .local .local/state .local/share; do
    check "user owns $directory" test -O "$HOME/$directory"
done
for cmd in cua-spacesd Xvfb openbox xcompmgr xterm xdotool xprop xclip xauth pactl pipewire wireplumber ffmpeg git curl fc-match; do
    check "has $cmd" command -v "$cmd"
done
check 'full daemon runs without missing libraries' cua-spacesd --version
check 'daemon is unprivileged, volume helper is root' daemon_is_unprivileged
check 'volume helper socket exists' test -S /run/cua/volume.sock
check 'token file ownership and mode' test "$(stat -c '%U:%G:%a' /run/cua/env-token)" = root:cua:640
check 'desktop does not inherit token environment' token_not_inherited
check 'X11 desktop is 1440x1000' test "$(xdotool getdisplaygeometry)" = '1440 1000'
check 'window manager responds' window_manager_responds
check 'accessibility bus activates' env DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/cua-session-bus" \
    dbus-send --session --print-reply --dest=org.a11y.Bus /org/a11y/bus org.a11y.Bus.GetAddress
check 'virtual playback device' test "$(pactl get-default-sink)" = cua_desktop
check 'virtual microphone' test "$(pactl get-default-source)" = cua_mic
check 'daemon license preserved' test -s /usr/share/licenses/cua-spacesd/LICENSE
check 'daemon third-party notices preserved' test -s /usr/share/licenses/cua-spacesd/THIRD_PARTY_NOTICES.md
exit "$failed"
