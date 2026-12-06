#!/run/current-system/sw/bin/bash

eval "$(xdotool getmouselocation --shell)"

CURRENT_DISPLAY=$(xrandr --listmonitors | awk -v x="$X" -v y="$Y" '
$1 ~ /^[0-9]+:/ {
    split($3, pos, /[x+]/)
    split(pos[1], w, /\//)
    split(pos[2], h, /\//)
    if (x >= pos[3] && x < pos[3] + w[1] && y >= pos[4] && y < pos[4] + h[1]) {
        print w[1] "x" h[1]
        exit
    }
}')

MONITOR_NAME=$(xrandr --listmonitors | awk -v x="$X" -v y="$Y" '
$1 ~ /^[0-9]+:/ {
    split($3, pos, /[x+]/)
    split(pos[1], w, /\//)
    split(pos[2], h, /\//)
    if (x >= pos[3] && x < pos[3] + w[1] && y >= pos[4] && y < pos[4] + h[1]) {
        print $4
        exit
    }
}')

# Reuse centralized scaling logic (handles machine_overrides, exact matches, and arbitrary VM resolutions)
OVERRIDE_RESOLUTION="$CURRENT_DISPLAY" source "$HOME/dotfiles/scripts/bash/load-display-config.sh" >/dev/null

mkdir -p "$HOME/.config/rofi"
sed -e "s/\${ROFI_FONT}/$ROFI_FONT/g" \
    -e "s/\${ROFI_FONT_SIZE}/$ROFI_FONT_SIZE/g" \
    "$HOME/.config/rofi/config.rasi.template" > "$HOME/.config/rofi/config.rasi"

if [ -n "$MONITOR_NAME" ]; then
    exec rofi "$@" -config "$HOME/.config/rofi/config.rasi" -m "$MONITOR_NAME"
else
    exec rofi "$@" -config "$HOME/.config/rofi/config.rasi"
fi
