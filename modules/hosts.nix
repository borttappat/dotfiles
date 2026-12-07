#    __  __           __
#   / / / /___  _____/ /______
#  / /_/ / __ \/ ___/ __/ ___/
# / __  / /_/ (__  ) /_(__  )
#/_/ /_/\____/____/\__/____/
#
# Wildcard DNS (modules/targets.nix) + malleable runtime target management
# (target-add/rm/list/clear) via dnsmasq, matching Hydrix pentest VMs.
#
# - Declarative targets live in modules/targets.nix (domain + *.domain -> ip).
# - Runtime targets live in /var/lib/targets/targets.conf (no rebuild needed).
# - Bare hostnames and specific subdomain overrides live in networking.extraHosts
#   below (/etc/hosts takes priority over dnsmasq wildcards).

{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  targets = import ./targets.nix;
  dir = "/var/lib/targets";
  conf = "${dir}/targets.conf";
in {
  # Route local DNS through dnsmasq instead of systemd-resolved, and stop
  # NetworkManager from overwriting /etc/resolv.conf with DHCP nameservers.
  services.resolved.enable = lib.mkForce false;
  networking.networkmanager.dns = "none";
  networking.nameservers = lib.mkForce [ "127.0.0.1" ];

  services.dnsmasq = {
    enable = true;
    settings = {
      no-resolv = true;
      listen-address = "127.0.0.1";
      bind-interfaces = true;
      server = [ "8.8.8.8" "1.1.1.1" ];
      address = map (t: "/${t.domain}/${t.ip}") targets;
      # Writable runtime targets (target-add/rm/list/clear).
      conf-dir = "${dir},*.conf";
    };
  };

  networking.extraHosts = ''
    # GOAD - bare hostnames for Kerberos / NetBIOS and member-server FQDNs
    # whose IPs differ from their DC's wildcard zone in targets.nix.
    10.3.10.10  kingslanding
    10.3.10.11  winterfell
    10.3.10.12  meereen
    10.3.10.22  castelblack.north.sevenkingdoms.local castelblack
    10.3.10.23  braavos.essos.local braavos
  '';

  environment.systemPackages = [
    # target-add <ip> <domain>: resolve <domain> and *.<domain> to <ip>.
    (pkgs.writeShellScriptBin "target-add" ''
      set -eu
      [ "$#" -eq 2 ] || { echo "Usage: target-add <ip> <domain>" >&2; exit 1; }
      ip=$1; domain=$2
      printf '%s' "$ip" | ${pkgs.gnugrep}/bin/grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' \
        || { echo "target-add: invalid IPv4: $ip" >&2; exit 1; }
      mkdir -p "${dir}"; touch "${conf}"
      tmp=$(mktemp)
      ${pkgs.gnugrep}/bin/grep -Fv "address=/$domain/" "${conf}" > "$tmp" || true
      printf 'address=/%s/%s\n' "$domain" "$ip" >> "$tmp"
      chmod 0644 "$tmp"
      mv "$tmp" "${conf}"
      sudo systemctl restart dnsmasq
      echo "target: $domain (and *.$domain) -> $ip"
    '')

    # target-rm <domain>: drop a runtime target.
    (pkgs.writeShellScriptBin "target-rm" ''
      set -eu
      [ "$#" -eq 1 ] || { echo "Usage: target-rm <domain>" >&2; exit 1; }
      [ -f "${conf}" ] || { echo "No runtime targets."; exit 0; }
      tmp=$(mktemp)
      ${pkgs.gnugrep}/bin/grep -Fv "address=/$1/" "${conf}" > "$tmp" || true
      chmod 0644 "$tmp"
      mv "$tmp" "${conf}"
      sudo systemctl restart dnsmasq
      echo "removed: $1"
    '')

    # target-list: show runtime targets as "ip  domain".
    (pkgs.writeShellScriptBin "target-list" ''
      set -eu
      echo "# runtime targets (target-add); stable ones live in modules/targets.nix"
      if [ -s "${conf}" ]; then
        ${pkgs.gnused}/bin/sed -E 's#^address=/([^/]+)/(.+)$#\2\t\1#' "${conf}"
      else
        echo "(none)"
      fi
    '')

    # target-clear: drop all runtime targets.
    (pkgs.writeShellScriptBin "target-clear" ''
      set -eu
      : > "${conf}" 2>/dev/null || true
      sudo systemctl restart dnsmasq
      echo "cleared runtime targets"
    '')
  ];

  # Writable conf-dir dnsmasq includes above.
  systemd.tmpfiles.rules = [
    "d ${dir} 0755 ${username} users -"
    "f ${conf} 0644 ${username} users -"
  ];
}
