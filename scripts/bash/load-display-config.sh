#!/usr/bin/env bash
# Computes display scaling variables for the active X11 display resolution.
# Supports machine_overrides (e.g. bare-metal laptops), exact resolution_defaults,
# and dynamic proportional scaling for arbitrary VM window resolutions.
#
# Meant to be sourced. Set DISPLAY_APPLY_DPI=1 before sourcing to also update
# Xft.dpi (xrdb), xrandr --dpi, and xsettingsd (live GTK/Firefox/Qt scaling).

CONFIG_FILE="$HOME/dotfiles/configs/display-config.json"
HOSTNAME=$(hostnamectl hostname 2>/dev/null | cut -d'-' -f1 || hostname -s)

if [ ! -f "$CONFIG_FILE" ]; then
    echo "Config file not found: $CONFIG_FILE" >&2
    return 1 2>/dev/null || exit 1
fi

# Detect active resolution reliably:
# 1) Primary monitor (+*) from xrandr --listmonitors
# 2) First active monitor from xrandr --listmonitors (VM virtual outputs often lack '*')
# 3) First connected output with an active mode from xrandr --query
detect_active_resolution() {
    local res=""
    res=$(xrandr --listmonitors 2>/dev/null | awk '
        /\+\*/ {
            gsub(/\/[0-9]+/, "", $3)
            if (match($3, /[0-9]+x[0-9]+/)) {
                print substr($3, RSTART, RLENGTH)
                exit
            }
        }')
    if [ -z "$res" ]; then
        res=$(xrandr --listmonitors 2>/dev/null | awk '
            $1 ~ /^[0-9]+:/ {
                gsub(/\/[0-9]+/, "", $3)
                if (match($3, /[0-9]+x[0-9]+/)) {
                    print substr($3, RSTART, RLENGTH)
                    exit
                }
            }')
    fi
    if [ -z "$res" ]; then
        res=$(xrandr --query 2>/dev/null | awk '
            / connected / {
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) {
                        sub(/\+.*/, "", $i)
                        print $i
                        exit
                    }
                }
            }')
    fi
    printf '%s' "${res:-1920x1080}"
}

CURRENT_RESOLUTION="${OVERRIDE_RESOLUTION:-$(detect_active_resolution)}"

# Compute DPI and scale factor from resolution height (works for arbitrary VM window sizes)
compute_scale_from_res() {
    local w="$1" h="$2"
    awk -v w="$w" -v h="$h" 'BEGIN {
        if (h <= 1250)      { s = 1.00; dpi = 96;  cur = 24 }
        else if (h <= 1600) { s = 1.25; dpi = 120; cur = 30 }
        else if (h <= 1950) { s = 1.50; dpi = 144; cur = 36 }
        else if (h <= 2500) { s = 2.00; dpi = 192; cur = 48 }
        else                { s = 2.50; dpi = 240; cur = 60 }
        printf "%.2f %d %d\n", s, dpi, cur
    }'
}

MACHINE_OVERRIDE=$(jq -r ".machine_overrides[\"$HOSTNAME\"] // null" "$CONFIG_FILE")
EXTERNAL_MONITOR=0
FORCED_DPI="null"
FORCED_GDK_SCALE="null"

if [ "$MACHINE_OVERRIDE" != "null" ]; then
    FORCED_RES=$(echo "$MACHINE_OVERRIDE" | jq -r '.force_resolution // "null"')
    FORCED_DPI=$(echo "$MACHINE_OVERRIDE" | jq -r '.dpi // "null"')
    FORCED_GDK_SCALE=$(echo "$MACHINE_OVERRIDE" | jq -r '.gdk_scale // "null"')

    EXTERNAL_MONITOR_PATTERNS=$(echo "$MACHINE_OVERRIDE" | jq -r '.external_monitor_resolutions // [] | join("|")')
    if [ -n "$EXTERNAL_MONITOR_PATTERNS" ] && xrandr --listmonitors 2>/dev/null | grep -qE "(${EXTERNAL_MONITOR_PATTERNS}/)"; then
        EXTERNAL_MONITOR=1
    fi

    if [ "$FORCED_RES" != "null" ] && [ -z "${OVERRIDE_RESOLUTION:-}" ]; then
        CURRENT_RESOLUTION="$FORCED_RES"
        INTERNAL_DISPLAY=$(xrandr 2>/dev/null | grep "eDP" | cut -d' ' -f1 | head -n1)
        if [ -n "$INTERNAL_DISPLAY" ]; then
            if [ "$FORCED_DPI" != "null" ]; then
                xrandr --output "$INTERNAL_DISPLAY" --mode "$FORCED_RES" --dpi "$FORCED_DPI" 2>/dev/null || true
            else
                xrandr --output "$INTERNAL_DISPLAY" --mode "$FORCED_RES" 2>/dev/null || true
            fi
        fi
    fi

    if [ "$FORCED_GDK_SCALE" != "null" ]; then
        export GDK_SCALE="$FORCED_GDK_SCALE"
        export QT_AUTO_SCREEN_SCALE_FACTOR=1
    fi

    if [ "$EXTERNAL_MONITOR" -eq 1 ]; then
        export POLYBAR_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_font_size_external // .polybar_font_size // null')
        export POLYBAR_HEIGHT=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_height_external // .polybar_height // null')
        export POLYBAR_LINE_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_line_size_external // .polybar_line_size // null')
        export ALACRITTY_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.alacritty_font_size_external // .alacritty_font_size // null')
        export I3_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_font_size_external // .i3_font_size // null')
        export I3_BORDER_THICKNESS=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_border_thickness // null')
        export I3_BORDER_THICKNESS_EXTERNAL=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_border_thickness_external // .i3_border_thickness // null')
        export GAPS_INNER=$(echo "$MACHINE_OVERRIDE" | jq -r '.gaps_inner // null')
        export GAPS_INNER_EXTERNAL=$(echo "$MACHINE_OVERRIDE" | jq -r '.gaps_inner_external // .gaps_inner // null')
        export ROFI_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.rofi_font_size_external // .rofi_font_size // null')
        export ALACRITTY_SCALE_FACTOR=$(echo "$MACHINE_OVERRIDE" | jq -r '.alacritty_scale_factor_external // .alacritty_scale_factor // null')
        export DUNST_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_font_size_external // .dunst_font_size // null')
        export DUNST_WIDTH=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_width_external // .dunst_width // null')
        export DUNST_HEIGHT=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_height_external // .dunst_height // null')
        export DUNST_OFFSET_X=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_offset_x_external // .dunst_offset_x // null')
        export DUNST_OFFSET_Y=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_offset_y_external // .dunst_offset_y // null')
        export DUNST_PADDING=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_padding_external // .dunst_padding // null')
        export DUNST_FRAME_WIDTH=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_frame_width_external // .dunst_frame_width // null')
        export DUNST_ICON_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_icon_size_external // .dunst_icon_size // null')
    else
        export POLYBAR_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_font_size // null')
        export POLYBAR_HEIGHT=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_height // null')
        export POLYBAR_LINE_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.polybar_line_size // null')
        export ALACRITTY_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.alacritty_font_size // null')
        export I3_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_font_size // null')
        export I3_BORDER_THICKNESS=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_border_thickness // null')
        export I3_BORDER_THICKNESS_EXTERNAL=$(echo "$MACHINE_OVERRIDE" | jq -r '.i3_border_thickness // null')
        export GAPS_INNER=$(echo "$MACHINE_OVERRIDE" | jq -r '.gaps_inner // null')
        export GAPS_INNER_EXTERNAL=$(echo "$MACHINE_OVERRIDE" | jq -r '.gaps_inner // null')
        export ROFI_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.rofi_font_size // null')
        export ALACRITTY_SCALE_FACTOR=$(echo "$MACHINE_OVERRIDE" | jq -r '.alacritty_scale_factor // null')
        export DUNST_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_font_size // null')
        export DUNST_WIDTH=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_width // null')
        export DUNST_HEIGHT=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_height // null')
        export DUNST_OFFSET_X=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_offset_x // null')
        export DUNST_OFFSET_Y=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_offset_y // null')
        export DUNST_PADDING=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_padding // null')
        export DUNST_FRAME_WIDTH=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_frame_width // null')
        export DUNST_ICON_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r '.dunst_icon_size // null')
    fi
else
    export POLYBAR_FONT_SIZE="null"
    export POLYBAR_HEIGHT="null"
    export POLYBAR_LINE_SIZE="null"
    export ALACRITTY_FONT_SIZE="null"
    export I3_FONT_SIZE="null"
    export I3_BORDER_THICKNESS="null"
    export I3_BORDER_THICKNESS_EXTERNAL="null"
    export GAPS_INNER="null"
    export GAPS_INNER_EXTERNAL="null"
    export ROFI_FONT_SIZE="null"
    export ALACRITTY_SCALE_FACTOR="null"
    export DUNST_FONT_SIZE="null"
    export DUNST_WIDTH="null"
    export DUNST_HEIGHT="null"
    export DUNST_OFFSET_X="null"
    export DUNST_OFFSET_Y="null"
    export DUNST_PADDING="null"
    export DUNST_FRAME_WIDTH="null"
    export DUNST_ICON_SIZE="null"
fi

DISPLAY_WIDTH="${CURRENT_RESOLUTION%x*}"
DISPLAY_HEIGHT="${CURRENT_RESOLUTION#*x}"
if ! [[ "$DISPLAY_WIDTH" =~ ^[0-9]+$ ]] || ! [[ "$DISPLAY_HEIGHT" =~ ^[0-9]+$ ]]; then
    DISPLAY_WIDTH=1920
    DISPLAY_HEIGHT=1080
    CURRENT_RESOLUTION="1920x1080"
fi
export DISPLAY_WIDTH DISPLAY_HEIGHT

read -r DISPLAY_SCALE DISPLAY_DPI XCURSOR_SIZE <<< "$(compute_scale_from_res "$DISPLAY_WIDTH" "$DISPLAY_HEIGHT")"
if [ "$FORCED_DPI" != "null" ]; then
    DISPLAY_DPI="$FORCED_DPI"
fi
export DISPLAY_SCALE DISPLAY_DPI XCURSOR_SIZE

RES_DEFAULTS=$(jq -r ".resolution_defaults[\"$CURRENT_RESOLUTION\"] // null" "$CONFIG_FILE")

# For arbitrary VM window sizes (e.g. 2544x1368, 3024x1864, 3840x2080), match
# the nearest height bucket in display-config.json so toggling between windowed
# and fullscreen never causes jarring font/bar size jumps.
if [ "$RES_DEFAULTS" = "null" ]; then
    if [ "$DISPLAY_HEIGHT" -le 1150 ]; then
        _bucket="1920x1080"
    elif [ "$DISPLAY_HEIGHT" -le 1250 ]; then
        _bucket="1920x1200"
    elif [ "$DISPLAY_HEIGHT" -le 1600 ]; then
        _bucket="2560x1440"
    elif [ "$DISPLAY_HEIGHT" -le 1950 ]; then
        _bucket="2880x1800"
    else
        _bucket="3840x2160"
    fi
    RES_DEFAULTS=$(jq -r ".resolution_defaults[\"$_bucket\"]" "$CONFIG_FILE")
fi

[ "$POLYBAR_FONT_SIZE" = "null" ] && export POLYBAR_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.polybar_font_size')
[ "$POLYBAR_HEIGHT" = "null" ] && export POLYBAR_HEIGHT=$(echo "$RES_DEFAULTS" | jq -r '.polybar_height')
[ "$POLYBAR_LINE_SIZE" = "null" ] && export POLYBAR_LINE_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.polybar_line_size')
[ "$ALACRITTY_FONT_SIZE" = "null" ] && export ALACRITTY_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.alacritty_font_size')
[ "$I3_FONT_SIZE" = "null" ] && export I3_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.i3_font_size')
[ "$I3_BORDER_THICKNESS" = "null" ] && export I3_BORDER_THICKNESS=$(echo "$RES_DEFAULTS" | jq -r '.i3_border_thickness')
[ "$I3_BORDER_THICKNESS_EXTERNAL" = "null" ] && export I3_BORDER_THICKNESS_EXTERNAL=$(echo "$RES_DEFAULTS" | jq -r '.i3_border_thickness')
[ "$GAPS_INNER" = "null" ] && export GAPS_INNER=$(echo "$RES_DEFAULTS" | jq -r '.gaps_inner')
[ "$GAPS_INNER_EXTERNAL" = "null" ] && export GAPS_INNER_EXTERNAL=$(echo "$RES_DEFAULTS" | jq -r '.gaps_inner')
[ "$ROFI_FONT_SIZE" = "null" ] && export ROFI_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.rofi_font_size')
# Dunst renders text with Pango (which scales with Xft.dpi), so keep font size
# at base 10 to avoid double-scaling while pixel geometry scales with resolution.
[ "$DUNST_FONT_SIZE" = "null" ] && export DUNST_FONT_SIZE=10
[ "$DUNST_WIDTH" = "null" ] && export DUNST_WIDTH=$(echo "$RES_DEFAULTS" | jq -r '.dunst_width')
[ "$DUNST_HEIGHT" = "null" ] && export DUNST_HEIGHT=$(echo "$RES_DEFAULTS" | jq -r '.dunst_height')
[ "$DUNST_OFFSET_X" = "null" ] && export DUNST_OFFSET_X=$(echo "$RES_DEFAULTS" | jq -r '.dunst_offset_x')
[ "$DUNST_OFFSET_Y" = "null" ] && export DUNST_OFFSET_Y=$(echo "$RES_DEFAULTS" | jq -r '.dunst_offset_y')
[ "$DUNST_PADDING" = "null" ] && export DUNST_PADDING=$(echo "$RES_DEFAULTS" | jq -r '.dunst_padding')
[ "$DUNST_FRAME_WIDTH" = "null" ] && export DUNST_FRAME_WIDTH=$(echo "$RES_DEFAULTS" | jq -r '.dunst_frame_width')
[ "$DUNST_ICON_SIZE" = "null" ] && export DUNST_ICON_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.dunst_icon_size')
export OBSIDIAN_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.obsidian_font_size // 12')
export OBSIDIAN_HEADER_FONT_SIZE=$(echo "$RES_DEFAULTS" | jq -r '.obsidian_header_font_size // 24')

# Keep small VM windows (< 1280x800) compact so bars/gaps don't crowd the screen
if [ "$MACHINE_OVERRIDE" = "null" ] && { [ "$DISPLAY_WIDTH" -lt 1280 ] || [ "$DISPLAY_HEIGHT" -lt 800 ]; }; then
    export POLYBAR_HEIGHT=24
    export GAPS_INNER=4
    export GAPS_INNER_EXTERNAL=4
    export ALACRITTY_FONT_SIZE=10
fi

export EXTERNAL_MONITOR
export DISPLAY_RESOLUTION="$CURRENT_RESOLUTION"
export DISPLAY_FONTS=$(jq -r '.fonts | join(",")' "$CONFIG_FILE")
export POLYBAR_FONT=$(jq -r '.fonts[0]' "$CONFIG_FILE")
export ALACRITTY_FONT="$POLYBAR_FONT"
export I3_FONT="$POLYBAR_FONT"
export ROFI_FONT="$POLYBAR_FONT"
export DUNST_FONT="CozetteVector"
export OBSIDIAN_FONT=$(jq -r '.obsidian_font // "Iosevka"' "$CONFIG_FILE")

# Keep Alacritty on WINIT_X11_SCALE_FACTOR = "1.0" unless machine_overrides sets
# a custom scale factor: this prevents double-scaling against Xft.dpi while letting
# live_config_reload rescale already-open terminals via ALACRITTY_FONT_SIZE.
if [ "$ALACRITTY_SCALE_FACTOR" = "null" ]; then
    export ALACRITTY_SCALE_FACTOR="1.0"
fi
export ALACRITTY_SCALE_FACTOR_LINE="WINIT_X11_SCALE_FACTOR = \"$ALACRITTY_SCALE_FACTOR\""

# Apply X11 DPI and live XSETTINGS (scales GTK3/Firefox/Qt/Electron on the fly)
apply_display_dpi() {
    if command -v xrdb >/dev/null 2>&1; then
        printf 'Xft.dpi: %s\nXcursor.size: %s\n' "$DISPLAY_DPI" "$XCURSOR_SIZE" | xrdb -merge 2>/dev/null || true
    fi

    if command -v xrandr >/dev/null 2>&1; then
        xrandr --dpi "$DISPLAY_DPI" 2>/dev/null || true
    fi

    # xsettingsd pushes DPI changes immediately to running GTK3/Firefox/Electron apps
    if command -v xsettingsd >/dev/null 2>&1; then
        local xsettings_dir="$HOME/.config/xsettingsd"
        local xsettings_conf="$xsettings_dir/xsettingsd.conf"
        mkdir -p "$xsettings_dir"
        cat > "$xsettings_conf" << EOF
Xft/DPI $((DISPLAY_DPI * 1024))
Xft/Antialias 1
Xft/Hinting 1
Xft/HintStyle "hintslight"
Gtk/CursorThemeSize $XCURSOR_SIZE
Net/ThemeName "Adwaita-dark"
EOF
        if pgrep -u "$UID" -x xsettingsd >/dev/null 2>&1; then
            pkill -HUP -u "$UID" -x xsettingsd 2>/dev/null || true
        else
            xsettingsd -c "$xsettings_conf" >/dev/null 2>&1 &
        fi
    fi
}

if [ "${DISPLAY_APPLY_DPI:-0}" = "1" ]; then
    apply_display_dpi
fi

echo "Loaded config for $HOSTNAME @ $DISPLAY_RESOLUTION (${DISPLAY_SCALE}x, ${DISPLAY_DPI} DPI): polybar=${POLYBAR_FONT_SIZE}/${POLYBAR_HEIGHT} alacritty=${ALACRITTY_FONT_SIZE} i3=${I3_FONT_SIZE} gaps=${GAPS_INNER} font=${POLYBAR_FONT} external=${EXTERNAL_MONITOR}"
