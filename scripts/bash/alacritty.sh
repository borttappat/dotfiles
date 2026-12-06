#!/run/current-system/sw/bin/bash
# Launches Alacritty using the live-reloaded ~/.config/alacritty/alacritty.toml
# on single-monitor / VM setups (so open terminals rescale automatically when
# VM resolution changes), or a per-monitor config on multi-monitor laptops with
# machine_overrides (e.g. zen).

CONFIG_FILE="$HOME/dotfiles/configs/display-config.json"
TEMPLATE_FILE="$HOME/.config/alacritty/alacritty.toml.template"
LIVE_CONFIG="$HOME/.config/alacritty/alacritty.toml"

HOSTNAME=$(hostnamectl hostname 2>/dev/null | cut -d'-' -f1 || hostname -s)
MACHINE_OVERRIDE="null"
if [ -f "$CONFIG_FILE" ]; then
    MACHINE_OVERRIDE=$(jq -r ".machine_overrides[\"$HOSTNAME\"] // null" "$CONFIG_FILE")
fi

# Standard / VM path: use live-reloaded ~/.config/alacritty/alacritty.toml so
# refresh-display-config.sh rescales every open terminal automatically.
if [ "$MACHINE_OVERRIDE" = "null" ] && [ -f "$LIVE_CONFIG" ]; then
    exec alacritty "$@"
fi

if [ ! -f "$CONFIG_FILE" ] || [ ! -f "$TEMPLATE_FILE" ]; then
    exec alacritty "$@"
fi

# Multi-monitor machine_override path: pick font/scale for the monitor under cursor
eval "$(xdotool getmouselocation --shell)"
CURRENT_RESOLUTION=$(xrandr --listmonitors | awk -v x="$X" -v y="$Y" '
$1 ~ /^[0-9]+:/ {
    split($3, pos, /[x+]/)
    split(pos[1], w, /\//)
    split(pos[2], h, /\//)
    if (x >= pos[3] && x < pos[3] + w[1] && y >= pos[4] && y < pos[4] + h[1]) {
        print w[1] "x" h[1]
    }
}')

EXTERNAL_MONITOR_PATTERNS=$(echo "$MACHINE_OVERRIDE" | jq -r '.external_monitor_resolutions // [] | join("|")')
IS_EXTERNAL=0
if [ -n "$EXTERNAL_MONITOR_PATTERNS" ] && echo "$CURRENT_RESOLUTION" | grep -qE "^(${EXTERNAL_MONITOR_PATTERNS})x"; then
    IS_EXTERNAL=1
fi

if [ "$IS_EXTERNAL" -eq 1 ]; then
    ALACRITTY_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r ".alacritty_font_size_external // .alacritty_font_size // null")
    ALACRITTY_SCALE_FACTOR=$(echo "$MACHINE_OVERRIDE" | jq -r ".alacritty_scale_factor_external // .alacritty_scale_factor // null")
else
    ALACRITTY_FONT_SIZE=$(echo "$MACHINE_OVERRIDE" | jq -r ".alacritty_font_size // null")
    ALACRITTY_SCALE_FACTOR=$(echo "$MACHINE_OVERRIDE" | jq -r ".alacritty_scale_factor // null")
fi

if [ "$ALACRITTY_FONT_SIZE" = "null" ]; then
    OVERRIDE_RESOLUTION="$CURRENT_RESOLUTION" source "$HOME/dotfiles/scripts/bash/load-display-config.sh" >/dev/null
fi
[ "$ALACRITTY_SCALE_FACTOR" = "null" ] && ALACRITTY_SCALE_FACTOR="1.0"
ALACRITTY_FONT=$(jq -r '.fonts[0]' "$CONFIG_FILE")
ALACRITTY_SCALE_FACTOR_LINE="WINIT_X11_SCALE_FACTOR = \"$ALACRITTY_SCALE_FACTOR\""

TEMP_CONFIG="/tmp/alacritty-${UID}-${CURRENT_RESOLUTION:-default}.toml"
sed -e "s/\${ALACRITTY_FONT_SIZE}/$ALACRITTY_FONT_SIZE/g" \
    -e "s/\${ALACRITTY_FONT}/$ALACRITTY_FONT/g" \
    -e "s/\${ALACRITTY_SCALE_FACTOR_LINE}/$ALACRITTY_SCALE_FACTOR_LINE/g" \
    "$TEMPLATE_FILE" > "$TEMP_CONFIG"

exec alacritty --config-file "$TEMP_CONFIG" "$@"
