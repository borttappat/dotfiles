#!/run/current-system/sw/bin/bash

AUTOSTART_LOG="/tmp/autostart.log"
echo "$(date): ========== Autostart.sh invoked ==========" >> "$AUTOSTART_LOG"

# Give displays a moment to stabilize
sleep 0.5

INTERNAL_DISPLAY=$(xrandr --query 2>/dev/null | grep "eDP" | grep " connected" | cut -d' ' -f1)
EXTERNAL_DISPLAYS=$(xrandr --query 2>/dev/null | grep " connected" | grep -E "(DP-|HDMI-)" | cut -d' ' -f1)

echo "$(date): Internal: $INTERNAL_DISPLAY, External: $EXTERNAL_DISPLAYS" >> "$AUTOSTART_LOG"

if [ -n "$INTERNAL_DISPLAY" ] && [ -n "$EXTERNAL_DISPLAYS" ]; then
    echo "$(date): Configuring display layout: external monitors above internal" >> "$AUTOSTART_LOG"
    for external in $EXTERNAL_DISPLAYS; do
        xrandr --output "$external" --auto --above "$INTERNAL_DISPLAY"
        echo "$(date): Positioned $external above $INTERNAL_DISPLAY" >> "$AUTOSTART_LOG"
    done

    sleep 0.5
    wal -Rnq 2>/dev/null || true
    [ -x "$HOME/.fehbg" ] && "$HOME/.fehbg" &
fi

# Launch polybar on all connected monitors using centralized scaling logic
"$HOME/dotfiles/scripts/bash/polybar-restart.sh"

echo "$(date): Autostart completed" >> "$AUTOSTART_LOG"
