# Malleable Kerberos config for engagement work.
#
# NixOS's security.krb5 would own /etc/krb5.conf as a read-only store symlink,
# so the realm/KDC could not be retargeted mid-engagement without a rebuild.
# Instead KRB5_CONFIG points every krb5-aware tool (kinit, klist, impacket,
# netexec, ...) at a writable file in the user's home, seeded once with a
# pentest-friendly default. Change realm/KDC with krb5-set, or edit it directly;
# no rebuild needed.
{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  krbDir = "/home/${username}/.config/krb5";
  krbPath = "${krbDir}/krb5.conf";

  # Seed written to the store, copied into place if the home file is absent, and
  # restored by krb5-reset. Values are deliberately AD-attack friendly:
  # rdns off (avoid reverse-lookup realm surprises), forwardable on, no DNS
  # realm/KDC discovery (point it straight at the target DC).
  defaultConf = pkgs.writeText "krb5.conf.default" ''
    [libdefaults]
        default_realm = EXAMPLE.LOCAL
        dns_lookup_realm = false
        dns_lookup_kdc = false
        rdns = false
        forwardable = true
        ticket_lifetime = 24h
        renew_lifetime = 7d
        default_ccache_name = FILE:/tmp/krb5cc_%{uid}

    [realms]
        EXAMPLE.LOCAL = {
            kdc = 10.0.0.1
            admin_server = 10.0.0.1
        }

    [domain_realm]
        .example.local = EXAMPLE.LOCAL
        example.local = EXAMPLE.LOCAL
  '';
in {
  # Every krb5-aware tool reads the writable home file.
  environment.variables.KRB5_CONFIG = krbPath;

  environment.systemPackages = [
    pkgs.krb5 # kinit/klist/kdestroy

    # krb5-set <REALM> <KDC_IP> [DOMAIN]: point the config at a target domain by
    # substituting into the seeded default. DOMAIN defaults to the lowercased
    # realm. Realm is always uppercased.
    (pkgs.writeShellScriptBin "krb5-set" ''
      set -eu
      conf="''${KRB5_CONFIG:-${krbPath}}"
      if [ "$#" -lt 2 ]; then
        echo "Usage: krb5-set <REALM> <KDC_IP> [DOMAIN]" >&2
        echo "  e.g. krb5-set CORP.LOCAL 10.3.10.10" >&2
        exit 1
      fi
      realm=$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')
      kdc="$2"
      domain=$(printf '%s' "''${3:-$realm}" | tr '[:upper:]' '[:lower:]')
      mkdir -p "$(dirname "$conf")"
      ${pkgs.gnused}/bin/sed \
        -e "s/EXAMPLE\.LOCAL/$realm/g" \
        -e "s/10\.0\.0\.1/$kdc/g" \
        -e "s/example\.local/$domain/g" \
        ${defaultConf} > "$conf"
      chmod 0644 "$conf"
      echo "krb5.conf -> realm $realm, kdc $kdc, domain $domain ($conf)"
    '')

    # krb5-edit: open the writable config in $EDITOR.
    (pkgs.writeShellScriptBin "krb5-edit" ''
      exec "''${EDITOR:-vim}" "''${KRB5_CONFIG:-${krbPath}}"
    '')

    # krb5-show: print the active config.
    (pkgs.writeShellScriptBin "krb5-show" ''
      cat "''${KRB5_CONFIG:-${krbPath}}"
    '')

    # krb5-reset: restore the seeded default.
    (pkgs.writeShellScriptBin "krb5-reset" ''
      conf="''${KRB5_CONFIG:-${krbPath}}"
      mkdir -p "$(dirname "$conf")"
      cp -f ${defaultConf} "$conf"
      chmod 0644 "$conf"
      echo "krb5.conf reset to default ($conf)"
    '')
  ];

  # Seed the writable file on first boot (copy only if absent). tmpfiles, not an
  # activation script, so it runs after /home is mounted.
  systemd.tmpfiles.rules = [
    "d ${krbDir} 0755 ${username} users -"
    "C ${krbPath} 0644 ${username} users - ${defaultConf}"
  ];
}
