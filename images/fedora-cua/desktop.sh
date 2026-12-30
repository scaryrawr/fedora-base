#!/bin/bash
# Container entrypoint, not a host desktop installer. Root only supervises;
# desktop applications and the command daemon run as uid 1000.
set -euo pipefail

export DISPLAY=:1 XAUTHORITY=/home/cua/.Xauthority XDG_RUNTIME_DIR=/run/user/1000
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/cua-session-bus"
export XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=OPENBOX LIBGL_ALWAYS_SOFTWARE=1

if [[ $(id -u) != 0 || ! -f /etc/cua-desktop-image || ! -x /usr/local/bin/cua-spacesd ]]; then
    echo 'This entrypoint requires the disposable Fedora Cua desktop image.' >&2
    exit 1
fi

install -d -m 0755 /run/dbus /run/cua
if [[ ! -s /etc/machine-id ]]; then dbus-uuidgen > /etc/machine-id; fi
install -d -o cua -g cua -m 0700 "$XDG_RUNTIME_DIR"
log_dir=/home/cua/.local/state/cua-desktop
install -d -o cua -g cua /home/cua/.config /home/cua/.local \
    /home/cua/.local/state /home/cua/.local/share "$log_dir"
# Only remove our known stale sockets, before any child has started.
for socket in /run/dbus/system_bus_socket "$XDG_RUNTIME_DIR/cua-session-bus"; do
    if [[ -S $socket ]]; then rm -- "$socket"; fi
done

# Cua owns the token. Never print it or let desktop applications inherit it.
token_file=/run/cua/env-token
if [[ -n ${CUA_ENV_TOKEN:-} ]]; then
    (umask 077; printf '%s' "$CUA_ENV_TOKEN" > "$token_file")
fi
if [[ ! -s $token_file ]]; then
    echo 'Cua must supply CUA_ENV_TOKEN or /run/cua/env-token before startup.' >&2
    exit 1
fi
chown root:cua "$token_file"
chmod 0640 "$token_file"
unset CUA_ENV_TOKEN CUA_SPACESD_TOKEN CUA_GUESTD_TOKEN
unset CUA_ENV_NO_DRIVER CUA_ENV_NO_DESKTOP AT_SPI_BUS_ADDRESS WAYLAND_DISPLAY

# RPM-created seats must not falsely advertise logind in a container.
if [[ -d /run/systemd/seats && ! -d /run/systemd/system ]]; then rmdir /run/systemd/seats; fi
if [[ ! -f $XAUTHORITY ]]; then
    runuser -u cua -- xauth -f "$XAUTHORITY" add :1 . "$(mcookie)"
fi

pids=()
service_names=()
# shellcheck disable=SC2329 # Invoked by the EXIT trap.
cleanup() {
    trap - EXIT INT TERM
    for pid in "${pids[@]}"; do kill -- "-$pid" 2>/dev/null || true; done
    wait || true
}
trap cleanup EXIT
trap 'exit 0' INT TERM

start() {
    local name=$1
    shift
    setsid "$@" >"$log_dir/$name.log" 2>&1 &
    pids+=("$!")
    service_names+=("$name")
}

ready() {
    local attempt
    for ((attempt=0; attempt<100; attempt++)); do
        if "$@" >/dev/null 2>&1; then return; fi
        sleep 0.1
    done
    echo "Startup prerequisite failed: $*. See $log_dir" >&2
    exit 1
}

start system-bus dbus-daemon --system --nofork --nopidfile
ready test -S /run/dbus/system_bus_socket
# gVisor cannot elevate the desktop user with setuid/sudo. Restrict the
# privileged volume helper to uid 1000; keep the command daemon unprivileged.
start volume-helper /usr/local/bin/cua-spacesd volume-helper --allow-uid 1000
ready test -S /run/cua/volume.sock
start session-bus runuser -u cua -- dbus-daemon --session --nofork --address="$DBUS_SESSION_BUS_ADDRESS"
ready test -S "$XDG_RUNTIME_DIR/cua-session-bus"
runuser -u cua -- dbus-send --session --print-reply --dest=org.a11y.Bus \
    /org/a11y/bus org.a11y.Bus.GetAddress >"$log_dir/accessibility.log"
start xvfb runuser -u cua -- Xvfb :1 -screen 0 1440x1000x24 -nolisten tcp -auth "$XAUTHORITY" -s 0
ready runuser -u cua -- xdotool getdisplaygeometry
start openbox runuser -u cua -- openbox
start compositor runuser -u cua -- xcompmgr -a
start pipewire runuser -u cua -- pipewire
ready test -S "$XDG_RUNTIME_DIR/pipewire-0"
start wireplumber runuser -u cua -- wireplumber
start pipewire-pulse runuser -u cua -- pipewire-pulse
ready runuser -u cua -- pactl info
runuser -u cua -- pactl load-module module-null-sink sink_name=cua_desktop >"$log_dir/audio-devices.log"
runuser -u cua -- pactl load-module module-null-sink sink_name=cua_mic_in >>"$log_dir/audio-devices.log"
runuser -u cua -- pactl load-module module-remap-source master=cua_mic_in.monitor source_name=cua_mic >>"$log_dir/audio-devices.log"
runuser -u cua -- pactl set-default-sink cua_desktop
runuser -u cua -- pactl set-default-source cua_mic

start desktop runuser -u cua -- /usr/local/bin/cua-spacesd --listen 0.0.0.0:3211 --token-file "$token_file"
printf '%s\n' "Cua desktop started. Logs: $log_dir"
# A dead required service must stop the container, not masquerade as healthy.
exited_pid=
status=0
wait -n -p exited_pid "${pids[@]}" || status=$?
for index in "${!pids[@]}"; do
    if [[ ${pids[$index]} == "$exited_pid" ]]; then
        echo "Required service ${service_names[$index]} exited with status $status. See $log_dir/${service_names[$index]}.log" >&2
        break
    fi
done
exit 1
