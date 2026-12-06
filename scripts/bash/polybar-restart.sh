#!/run/current-system/sw/bin/bash

LOCKFILE="/tmp/polybar-restart.lock"
LOGFILE="/tmp/polybar-restart.log"

echo "$(date): Polybar restart called" >> "$LOGFILE"

# Check if already running (with proper locking)
if ! mkdir "$LOCKFILE" 2>/dev/null; then
    echo "$(date): Already running, exiting" >> "$LOGFILE"
    exit 0
fi

# Ensure lockfile is removed on exit
trap "rmdir '$LOCKFILE' 2>/dev/null" EXIT

echo "$(date): Killing existing polybar instances" >> "$LOGFILE"
killall -q polybar 2>/dev/null || true

# Wait for them to die (max 2 seconds)
for _ in {1..20}; do
    pgrep -u "$UID" -x polybar >/dev/null || break
    sleep 0.1
done

sleep 0.2

# Detect active default-route network interface (works for VM eth0/ens33/enp1s0 and bare-metal wlo1)
POLYBAR_NET_IFACE=$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')
POLYBAR_NET_IFACE="${POLYBAR_NET_IFACE:-eth0}"

MONITORS=$(xrandr --query 2>/dev/null | grep " connected" | cut -d' ' -f1)
echo "$(date): Launching polybar on: $MONITORS (net=$POLYBAR_NET_IFACE)" >> "$LOGFILE"

HOSTNAME=$(hostnamectl hostname 2>/dev/null | cut -d'-' -f1 || hostname -s)

for monitor in $MONITORS; do
    # Get this monitor's active resolution
    MONITOR_RES=$(xrandr --query 2>/dev/null | grep "^${monitor} connected" | grep -oP '\d{3,5}x\d{3,5}' | head -n1)
    echo "$(date): Monitor $monitor resolution: $MONITOR_RES" >> "$LOGFILE"

    # Compute scaled settings for this monitor's exact resolution
    OVERRIDE_RESOLUTION="$MONITOR_RES" source "$HOME/dotfiles/scripts/bash/load-display-config.sh" >/dev/null

    MONITOR_POLYBAR_FONT_SIZE="$POLYBAR_FONT_SIZE"
    MONITOR_POLYBAR_HEIGHT="$POLYBAR_HEIGHT"
    MONITOR_POLYBAR_LINE_SIZE="$POLYBAR_LINE_SIZE"

    # Bare-metal zen dual-monitor override
    if [ "$HOSTNAME" = "zen" ]; then
        EXTERNAL_MONITOR_PATTERNS=$(jq -r '.machine_overrides.zen.external_monitor_resolutions // [] | join("|")' "$HOME/dotfiles/configs/display-config.json")
        if echo "$MONITOR_RES" | grep -qE "^(${EXTERNAL_MONITOR_PATTERNS})x"; then
            MONITOR_POLYBAR_FONT_SIZE=$(jq -r '.machine_overrides.zen.polybar_font_size_external // .machine_overrides.zen.polybar_font_size' "$HOME/dotfiles/configs/display-config.json")
            MONITOR_POLYBAR_HEIGHT=$(jq -r '.machine_overrides.zen.polybar_height_external // .machine_overrides.zen.polybar_height' "$HOME/dotfiles/configs/display-config.json")
            MONITOR_POLYBAR_LINE_SIZE=$(jq -r '.machine_overrides.zen.polybar_line_size_external // .machine_overrides.zen.polybar_line_size' "$HOME/dotfiles/configs/display-config.json")
        else
            MONITOR_POLYBAR_FONT_SIZE=$(jq -r '.machine_overrides.zen.polybar_font_size' "$HOME/dotfiles/configs/display-config.json")
            MONITOR_POLYBAR_HEIGHT=$(jq -r '.machine_overrides.zen.polybar_height' "$HOME/dotfiles/configs/display-config.json")
            MONITOR_POLYBAR_LINE_SIZE=$(jq -r '.machine_overrides.zen.polybar_line_size' "$HOME/dotfiles/configs/display-config.json")
        fi
    fi

    echo "$(date): Monitor $monitor using: font=$MONITOR_POLYBAR_FONT_SIZE height=$MONITOR_POLYBAR_HEIGHT line=$MONITOR_POLYBAR_LINE_SIZE" >> "$LOGFILE"

    MONITOR_CONFIG="/tmp/polybar-${monitor}.ini"
    sed -e "s/\${POLYBAR_FONT_SIZE}/$MONITOR_POLYBAR_FONT_SIZE/g" \
        -e "s/\${POLYBAR_FONT}/$POLYBAR_FONT/g" \
        -e "s/\${POLYBAR_HEIGHT}/$MONITOR_POLYBAR_HEIGHT/g" \
        -e "s/\${POLYBAR_LINE_SIZE}/$MONITOR_POLYBAR_LINE_SIZE/g" \
        -e "s/\${POLYBAR_NET_IFACE}/$POLYBAR_NET_IFACE/g" \
        "$HOME/.config/polybar/config.ini.template" > "$MONITOR_CONFIG"

    echo "$(date): Launching polybar on $monitor with config $MONITOR_CONFIG" >> "$LOGFILE"
    MONITOR="$monitor" polybar -q --config="$MONITOR_CONFIG" main >> "$LOGFILE" 2>&1 &
done

echo "$(date): Polybar restart complete" >> "$LOGFILE"
