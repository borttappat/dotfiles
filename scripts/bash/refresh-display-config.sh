#!/run/current-system/sw/bin/bash
# Regenerates all resolution-dependent configs (i3, polybar, alacritty, rofi,
# dunst, Xft.dpi / xsettingsd) for the current active display resolution.
#
# Usage:
#   refresh-display-config.sh          # Full live refresh (reloads i3/polybar/dunst/wallpaper)
#   refresh-display-config.sh --init   # Startup mode from .xinitrc (before exec i3)

INIT_MODE=0
if [ "${1:-}" = "--init" ]; then
    INIT_MODE=1
fi

export DISPLAY="${DISPLAY:-:0}"

# Mod key: Alt inside a VM, Super on bare metal.
chassis=$(hostnamectl 2>/dev/null | grep "Icon name:" | cut -d ":" -f2 | xargs || true)
if systemd-detect-virt --vm --quiet 2>/dev/null || [[ "$chassis" =~ [vV][mM] ]]; then
    export MOD_KEY="Mod1"
else
    export MOD_KEY="Mod4"
fi

# Load display scaling config and apply Xft.dpi / xrandr --dpi / xsettingsd
DISPLAY_APPLY_DPI=1 source "$HOME/dotfiles/scripts/bash/load-display-config.sh"

# Ensure target directories exist
mkdir -p "$HOME/.config/i3" \
         "$HOME/.config/polybar" \
         "$HOME/.config/alacritty" \
         "$HOME/.config/rofi" \
         "$HOME/.config/dunst"

# Regenerate i3 config
if [ -f "$HOME/.config/i3/config.template" ]; then
    sed -e "s/\${MOD_KEY}/$MOD_KEY/g" \
        -e "s/\${I3_FONT}/$I3_FONT/g" \
        -e "s/\${I3_FONT_SIZE}/$I3_FONT_SIZE/g" \
        -e "s/\${I3_BORDER_THICKNESS_EXTERNAL}/$I3_BORDER_THICKNESS_EXTERNAL/g" \
        -e "s/\${I3_BORDER_THICKNESS}/$I3_BORDER_THICKNESS/g" \
        -e "s/\${GAPS_INNER_EXTERNAL}/$GAPS_INNER_EXTERNAL/g" \
        -e "s/\${GAPS_INNER}/$GAPS_INNER/g" \
        "$HOME/.config/i3/config.template" > "$HOME/.config/i3/config"
fi

# Regenerate polybar config (polybar-restart.sh also builds per-monitor configs)
if [ -f "$HOME/.config/polybar/config.ini.template" ]; then
    POLYBAR_NET_IFACE=$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')
    POLYBAR_NET_IFACE="${POLYBAR_NET_IFACE:-eth0}"
    sed -e "s/\${POLYBAR_FONT_SIZE}/$POLYBAR_FONT_SIZE/g" \
        -e "s/\${POLYBAR_FONT}/$POLYBAR_FONT/g" \
        -e "s/\${POLYBAR_HEIGHT}/$POLYBAR_HEIGHT/g" \
        -e "s/\${POLYBAR_LINE_SIZE}/$POLYBAR_LINE_SIZE/g" \
        -e "s/\${POLYBAR_NET_IFACE}/$POLYBAR_NET_IFACE/g" \
        "$HOME/.config/polybar/config.ini.template" > "$HOME/.config/polybar/config.ini"
fi

# Regenerate alacritty config (live_config_reload = true rescales open terminals)
if [ -f "$HOME/.config/alacritty/alacritty.toml.template" ]; then
    sed -e "s/\${ALACRITTY_FONT_SIZE}/$ALACRITTY_FONT_SIZE/g" \
        -e "s/\${ALACRITTY_FONT}/$ALACRITTY_FONT/g" \
        -e "s/\${ALACRITTY_SCALE_FACTOR_LINE}/$ALACRITTY_SCALE_FACTOR_LINE/g" \
        "$HOME/.config/alacritty/alacritty.toml.template" > "$HOME/.config/alacritty/alacritty.toml"
fi

# Regenerate rofi config
if [ -f "$HOME/.config/rofi/config.rasi.template" ]; then
    sed -e "s/\${ROFI_FONT}/$ROFI_FONT/g" \
        -e "s/\${ROFI_FONT_SIZE}/$ROFI_FONT_SIZE/g" \
        "$HOME/.config/rofi/config.rasi.template" > "$HOME/.config/rofi/config.rasi"
fi

# Regenerate dunst config, preserving pywal colors when available
if [ -f "$HOME/.cache/wal/dunstrc" ] && grep -q '###DUNST_WIDTH###' "$HOME/.cache/wal/dunstrc"; then
    sed -e "s/###DUNST_FONT###/$DUNST_FONT/g" \
        -e "s/###DUNST_FONT_SIZE###/$DUNST_FONT_SIZE/g" \
        -e "s/###DUNST_WIDTH###/$DUNST_WIDTH/g" \
        -e "s/###DUNST_HEIGHT###/$DUNST_HEIGHT/g" \
        -e "s/###DUNST_OFFSET_X###/$DUNST_OFFSET_X/g" \
        -e "s/###DUNST_OFFSET_Y###/$DUNST_OFFSET_Y/g" \
        -e "s/###DUNST_PADDING###/$DUNST_PADDING/g" \
        -e "s/###DUNST_FRAME_WIDTH###/$DUNST_FRAME_WIDTH/g" \
        -e "s/###DUNST_ICON_SIZE###/$DUNST_ICON_SIZE/g" \
        "$HOME/.cache/wal/dunstrc" > "$HOME/.config/dunst/dunstrc"
elif [ -f "$HOME/dotfiles/dunst/dunstrc.template" ]; then
    sed -e "s/\${DUNST_FONT}/$DUNST_FONT/g" \
        -e "s/\${DUNST_FONT_SIZE}/$DUNST_FONT_SIZE/g" \
        -e "s/\${DUNST_WIDTH}/$DUNST_WIDTH/g" \
        -e "s/\${DUNST_HEIGHT}/$DUNST_HEIGHT/g" \
        -e "s/\${DUNST_OFFSET_X}/$DUNST_OFFSET_X/g" \
        -e "s/\${DUNST_OFFSET_Y}/$DUNST_OFFSET_Y/g" \
        -e "s/\${DUNST_PADDING}/$DUNST_PADDING/g" \
        -e "s/\${DUNST_FRAME_WIDTH}/$DUNST_FRAME_WIDTH/g" \
        -e "s/\${DUNST_ICON_SIZE}/$DUNST_ICON_SIZE/g" \
        "$HOME/dotfiles/dunst/dunstrc.template" > "$HOME/.config/dunst/dunstrc"
fi

# Update Obsidian snippet only if the vault directory actually exists
if [ -d "$HOME/hack_the_world/.obsidian/snippets" ] && [ -f "$HOME/dotfiles/obsidian/font.css.template" ]; then
    sed -e "s/\${OBSIDIAN_FONT}/$OBSIDIAN_FONT/g" \
        -e "s/\${OBSIDIAN_FONT_SIZE}/$OBSIDIAN_FONT_SIZE/g" \
        -e "s/\${OBSIDIAN_HEADER_FONT_SIZE}/$OBSIDIAN_HEADER_FONT_SIZE/g" \
        "$HOME/dotfiles/obsidian/font.css.template" > "$HOME/hack_the_world/.obsidian/snippets/font.css"
fi

# In --init mode (.xinitrc before exec i3), stop here; i3/autostart start services next.
if [ "$INIT_MODE" -eq 1 ]; then
    exit 0
fi

# Reload i3 config (updates gaps, borders, fonts)
i3-msg reload >/dev/null 2>&1 || true

# Re-apply wallpaper so it fits the new resolution without black bars/clipping
if [ -x "$HOME/.fehbg" ]; then
    "$HOME/.fehbg" >/dev/null 2>&1 &
elif command -v wal >/dev/null 2>&1; then
    wal -Rnq >/dev/null 2>&1 &
fi

# Restart dunst to apply new scaled geometry
killall -q dunst 2>/dev/null || true
dunst >/dev/null 2>&1 &

# Restart polybar with freshly scaled per-monitor configs
"$HOME/dotfiles/scripts/bash/polybar-restart.sh" >/dev/null 2>&1 || true

# Notify once dunst is up
sleep 0.2
command -v notify-send >/dev/null 2>&1 && \
    notify-send "Display Scaled" "${DISPLAY_RESOLUTION} (${DISPLAY_SCALE}x, ${DISPLAY_DPI} DPI)" -t 2000 || true
