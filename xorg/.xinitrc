#!/run/current-system/sw/bin/bash
unclutter -grab &
wal -Rn &

find "$HOME" -maxdepth 1 -name ".serverauth.*" -type f -mtime +2 -delete 2>/dev/null

# Virtual-display (VM) guest agent startup and initial mode sync.
# Start the matching guest session agent so host window resizes & clipboard
# work under bare startx + i3 (displayManager.sessionCommands doesn't run here).
VIRT=$(systemd-detect-virt --vm 2>/dev/null || true)
case "$VIRT" in
    vmware)
        if [ -x /run/wrappers/bin/vmware-user-suid-wrapper ]; then
            /run/wrappers/bin/vmware-user-suid-wrapper &
        elif command -v vmware-user-suid-wrapper >/dev/null 2>&1; then
            vmware-user-suid-wrapper &
        fi
        ;;
    qemu|kvm)
        if command -v spice-vdagent >/dev/null 2>&1 && ! pgrep -u "$UID" -x spice-vdagent >/dev/null 2>&1; then
            spice-vdagent -x 2>/dev/null &
        fi
        ;;
esac

# Apply preferred mode on any connected virtual display output
for VM_DISPLAY in $(xrandr --query 2>/dev/null | grep -E "^(Virtual|qxl|VirtIO|VGA).* connected" | cut -d' ' -f1); do
    xrandr --output "$VM_DISPLAY" --auto 2>/dev/null || true
done

sleep 0.3

# Generate all scaled configs (i3, polybar, alacritty, rofi, dunst) and apply
# Xft.dpi / xrandr --dpi / xsettingsd for the active display resolution.
"$HOME/dotfiles/scripts/bash/refresh-display-config.sh" --init

exec i3
