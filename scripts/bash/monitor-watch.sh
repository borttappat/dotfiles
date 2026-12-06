#!/run/current-system/sw/bin/bash
# Watches for VM / XRandR display changes and dynamically rescales the desktop:
#   1. When a VM host resizes the guest window, the virtual output's preferred
#      mode (+) updates in xrandr — this script runs `xrandr --output <out> --auto`
#      so the framebuffer adopts the new host window size.
#   2. Whenever the active display geometry changes (from host resize, arandr,
#      xrandr, or monitor hotplug), runs refresh-display-config.sh to rescale
#      Xft.dpi / xsettingsd (GTK, Firefox, Qt), Alacritty (live reload), i3,
#      Polybar, Rofi, Dunst, and wallpaper.
#
# Singleton via PID lockfile so i3 restarts never spawn duplicates.
set -u

export DISPLAY="${DISPLAY:-:0}"

PIDFILE="/tmp/monitor-watch-${UID}.pid"
if [ -f "$PIDFILE" ]; then
    old_pid=$(cat "$PIDFILE" 2>/dev/null || true)
    if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
        exit 0
    fi
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

# Return "<output>:<active_mode>:<preferred_mode>" lines for all connected outputs
get_display_state() {
    xrandr --query 2>/dev/null | awk '
        / connected/ {
            out = $1
            active = ""
            pref = ""
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) {
                    active = $i
                    sub(/\+.*/, "", active)
                }
            }
            in_out = 1
            next
        }
        in_out && /^[[:space:]]+[0-9]+x[0-9]+/ {
            mode = $1
            if ($0 ~ /\+/ && pref == "") pref = mode
            if ($0 ~ /\*/ && active == "") active = mode
            next
        }
        in_out && /^[^[:space:]]/ {
            print out ":" active ":" pref
            in_out = 0
        }
        END {
            if (in_out) print out ":" active ":" pref
        }
    '
}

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

last_state=""
last_geom=$(get_active_geometry)

while true; do
    cur_state=$(get_display_state)
    if [ -n "$cur_state" ] && [ "$cur_state" != "$last_state" ]; then
        # Apply preferred mode on any virtual (VM) output whose preferred mode differs from active
        while IFS=: read -r out active pref; do
            [ -z "$out" ] && continue
            if [[ "$out" =~ ^(Virtual|qxl|VirtIO|VGA) ]]; then
                if [ -n "$pref" ] && [ "$active" != "$pref" ]; then
                    xrandr --output "$out" --auto 2>/dev/null || true
                fi
            fi
        done <<< "$cur_state"

        # Brief debounce so dragging a VM window border doesn't spam reloads mid-drag
        sleep 0.3

        # Re-check in case another resize arrived during debounce
        cur_state=$(get_display_state)
        while IFS=: read -r out active pref; do
            [ -z "$out" ] && continue
            if [[ "$out" =~ ^(Virtual|qxl|VirtIO|VGA) ]]; then
                if [ -n "$pref" ] && [ "$active" != "$pref" ]; then
                    xrandr --output "$out" --auto 2>/dev/null || true
                fi
            fi
        done <<< "$cur_state"

        cur_geom=$(get_active_geometry)
        if [ -n "$cur_geom" ] && [ "$cur_geom" != "$last_geom" ]; then
            "$HOME/dotfiles/scripts/bash/refresh-display-config.sh" >/dev/null 2>&1 || true
            last_geom="$cur_geom"
        fi
        last_state=$(get_display_state)
    fi
    sleep 1
done
