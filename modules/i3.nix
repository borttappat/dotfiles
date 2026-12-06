{ config, pkgs, lib, ... }:

with lib;

{

services.xserver.displayManager.startx.enable = true;
services.xserver.windowManager.i3.enable = true;
services.xserver.windowManager.i3.package = pkgs.i3;

environment.systemPackages = with pkgs; [
i3
i3lock-color
i3status
feh
rofi
polybar
# alacritty comes from packages.nix; listing it here too put it in
# systemPackages twice.
dunst
libnotify
arandr
lxappearance
pavucontrol
xrandr
xmodmap
xclip
xsettingsd
];

/*
services.picom = {
enable = true;
fade = true;
fadeDelta = 5;
fadeSteps = [0.028 0.03];
shadow = true;
shadowOffsets = [(-7) (-7)];
shadowOpacity = 0.7;
shadowRadius = 12;
activeOpacity = 0.95;
inactiveOpacity = 0.85;
backend = "glx";
vSync = true;
};
*/

}
