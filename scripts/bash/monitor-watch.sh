#!/run/current-system/sw/bin/bash
# Watches for VM / XRandR display changes and dynamically rescales the desktop:
#   1. Listens for kernel DRM hotplug/change uevents via `udevadm monitor` so
#      VMware (vmwgfx), QEMU (virtio-gpu/qxl/SPICE), and VirtualBox window
#      resizes are caught immediately — even when vmwgfx names the dynamic mode
#      literally "preferred" instead of "WxH".
#   2. Also checks `xrandr --verbose` every 2s as a fallback for manual
#      xrandr/arandr changes (which don't emit kernel DRM uevents).
#   3. Applies `xrandr --output <out> --preferred` (or `--auto`) on virtual
#      outputs and runs refresh-display-config.sh whenever active geometry changes.
#
# Singleton via PID lockfile so i3 restarts never spawn duplicates.
set -u

export DISPLAY="${DISPLAY:-:0}"
LOGFILE="/tmp/monitor-watch.log"

PIDFILE="/tmp/monitor-watch-${UID}.pid"
if [ -f "$PIDFILE" ]; then
    old_pid=$(cat "$PIDFILE" 2>/dev/null || true)
    if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
        exit 0
    fi
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"; kill $(jobs -p) 2>/dev/null || true' EXIT

log() {
    printf '%s: %s\n' "$(date '+%H:%M:%S')" "$*" >> "$LOGFILE"
}

IS_VM=0
if systemd-detect-virt --vm --quiet 2>/dev/null; then
    IS_VM=1
fi

# Return "<output>=<WxH+X+Y>" for every connected active output.
get_active_geometry() {
    xrandr --query 2>/dev/null | awk '
        / connected/ {
            out = $1
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) {
                    print out "=" $i
                    break
                }
            }
        }
    '
}

# Parse `xrandr --verbose` so we get actual pixel dimensions (WxH) of BOTH the
# active mode and the preferred (+preferred) mode — even when vmwgfx names the
# preferred mode literally "preferred" instead of "2560x1440".
# Emits: "<output>:<active_WxH>:<preferred_WxH>"
get_display_state() {
    xrandr --verbose 2>/dev/null | awk '
        function flush_out() {
            if (out != "") print out ":" active ":" pref
        }
        /^[A-Za-z0-9_.-]+ (connected|disconnected)/ {
            flush_out()
            if ($2 == "connected") {
                out = $1
                active = ""
                pref = ""
                for (i = 3; i <= NF; i++) {
                    if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) {
                        active = $i
                        sub(/\+.*/, "", active)
                    }
                }
            } else {
                out = ""
            }
            want_pref_dim = 0
            next
        }
        out != "" && /\+preferred/ {
            # Next two lines contain "h: width  XXXX ..." and "v: height YYYY ..."
            want_pref_dim = 1
            pw = ""
            ph = ""
            next
        }
        out != "" && want_pref_dim && /^[[:space:]]+h:[[:space:]]+width[[:space:]]+[0-9]+/ {
            for (i = 1; i <= NF; i++) {
                if ($i == "width") { pw = $(i+1); break }
            }
            next
        }
        out != "" && want_pref_dim && /^[[:space:]]+v:[[:space:]]+height[[:space:]]+[0-9]+/ {
            for (i = 1; i <= NF; i++) {
                if ($i == "height") { ph = $(i+1); break }
            }
            if (pw != "" && ph != "" && pref == "") {
                pref = pw "x" ph
            }
            want_pref_dim = 0
            next
        }
        END {
            flush_out()
        }
    '
}

apply_vm_preferred_modes() {
    local force="${1:-0}"
    local state
    state=$(get_display_state)
    while IFS=: read -r out active pref; do
        [ -z "$out" ] && continue
        if [ "$IS_VM" -eq 1 ] || [[ "$out" =~ ^(Virtual|qxl|VirtIO|VGA) ]]; then
            if [ "$force" -eq 1 ] || { [ -n "$pref" ] && [ "$active" != "$pref" ]; }; then
                log "Applying preferred mode on $out (active=${active:-none} -> pref=${pref:-auto})"
                xrandr --output "$out" --preferred 2>>"$LOGFILE" || \
                    xrandr --output "$out" --auto 2>>"$LOGFILE" || true
            fi
        fi
    done <<< "$state"
}

handle_possible_change() {
    local force_probe="${1:-0}"

    apply_vm_preferred_modes "$force_probe"

    local cur_geom
    cur_geom=$(get_active_geometry)
    if [ -n "$cur_geom" ] && [ "$cur_geom" != "$last_geom" ]; then
        log "Geometry changed: ${last_geom//$'\n'/ } -> ${cur_geom//$'\n'/ }"
        "$HOME/dotfiles/scripts/bash/refresh-display-config.sh" >>"$LOGFILE" 2>&1 || true
        last_geom="$cur_geom"
    fi
    last_state=$(get_display_state)
}

log "Started monitor-watch.sh (IS_VM=$IS_VM, DISPLAY=$DISPLAY)"
last_geom=$(get_active_geometry)
last_state=$(get_display_state)

# Trigger one sync right away in case the VM window was resized during X startup
handle_possible_change 0

# Event-driven DRM uevent watcher with 2s fallback timeout for manual xrandr changes
if command -v udevadm >/dev/null 2>&1; then
    while true; do
        if IFS= read -r -t 2 line; then
            if [[ "$line" == *"change"* && "$line" == *"drm"* ]]; then
                # Drain any burst of events while user is dragging the VM window border
                while IFS= read -r -t 0.3 _; do :; done
                log "DRM uevent change detected"
                handle_possible_change 1
            fi
        else
            # Timeout (2s): check for preferred-mode or manual xrandr geometry changes
            cur_state=$(get_display_state)
            cur_geom=$(get_active_geometry)
            if [ -n "$cur_state" ] && { [ "$cur_state" != "$last_state" ] || [ "$cur_geom" != "$last_geom" ]; }; then
                sleep 0.25
                handle_possible_change 0
            fi
        fi
    done < <(udevadm monitor --udev --subsystem-match=drm 2>/dev/null)
else
    while true; do
        cur_state=$(get_display_state)
        cur_geom=$(get_active_geometry)
        if [ -n "$cur_state" ] && { [ "$cur_state" != "$last_state" ] || [ "$cur_geom" != "$last_geom" ]; }; then
            sleep 0.25
            handle_possible_change 0
        fi
        sleep 1
    done
fi
