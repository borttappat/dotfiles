# Malleable Samba client config for legacy SMBv1 / NT1 targets.
#
# Samba CLI tools (smbclient, rpcclient, net, smbcacls) read /etc/samba/smb.conf
# by default. Symlinking it to a writable ~/.config/samba/smb.conf seeded with
# safe modern defaults lets `smb-legacy on|off` toggle SMBv1 (NT1) and legacy
# NTLM auth on the fly without a rebuild.
{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  confDir = "/home/${username}/.config/samba";
  confPath = "${confDir}/smb.conf";

  defaultConf = pkgs.writeText "smb.conf.default" ''
    # mode: default (modern SMB2/SMB3 client defaults)
    [global]
        client min protocol = SMB2_02
        client max protocol = SMB3
  '';

  legacyConf = pkgs.writeText "smb.conf.legacy" ''
    # mode: legacy (SMBv1 / NT1 + legacy NTLM auth for older lab boxes)
    [global]
        client min protocol = NT1
        client max protocol = SMB3
        client ntlmv2 auth = no
        client lanman auth = yes
        client use spnego = yes
  '';
in {
  environment.systemPackages = [
    # smb-legacy [on|off|status|edit]: toggle or edit writable Samba client config.
    (pkgs.writeShellScriptBin "smb-legacy" ''
      set -eu
      conf="${confPath}"
      cmd="''${1:-status}"
      case "$cmd" in
        on)
          mkdir -p "$(dirname "$conf")"
          cp -f ${legacyConf} "$conf"
          chmod 0644 "$conf"
          echo "smb-legacy: ON (NT1 / SMBv1 + legacy auth -> $conf)"
          ;;
        off|reset)
          mkdir -p "$(dirname "$conf")"
          cp -f ${defaultConf} "$conf"
          chmod 0644 "$conf"
          echo "smb-legacy: OFF (SMB2/SMB3 defaults -> $conf)"
          ;;
        status)
          if [ ! -f "$conf" ]; then
            echo "smb-legacy: missing ($conf)"
          elif ${pkgs.gnugrep}/bin/grep -q '^# mode: legacy' "$conf"; then
            echo "smb-legacy: ON ($conf)"
          elif ${pkgs.gnugrep}/bin/grep -q '^# mode: default' "$conf"; then
            echo "smb-legacy: OFF ($conf)"
          else
            echo "smb-legacy: CUSTOM ($conf)"
          fi
          ;;
        edit)
          exec "''${EDITOR:-vim}" "$conf"
          ;;
        *)
          echo "Usage: smb-legacy [on|off|status|edit]" >&2
          exit 1
          ;;
      esac
    '')
  ];

  systemd.tmpfiles.rules = [
    "d ${confDir} 0755 ${username} users -"
    "C ${confPath} 0644 ${username} users - ${defaultConf}"
    "d /etc/samba 0755 root root -"
    "L+ /etc/samba/smb.conf - - - - ${confPath}"
  ];
}
