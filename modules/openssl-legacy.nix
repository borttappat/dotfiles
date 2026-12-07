# Malleable OpenSSL 3 config for hitting legacy lab/enterprise targets.
#
# OPENSSL_CONF points at a writable ~/.config/openssl/openssl.cnf seeded with
# safe modern defaults (so normal TLS security is untouched). Toggle legacy
# mode (OpenSSL legacy provider for MD4/RC4 + SECLEVEL=0 / TLS 1.0+ / unsafe
# renegotiation) across all shells with `openssl-legacy on|off`, or scope it
# to a single command with `tls-legacy <cmd...>`.
{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  confDir = "/home/${username}/.config/openssl";
  confPath = "${confDir}/openssl.cnf";

  defaultConf = pkgs.writeText "openssl.cnf.default" ''
    # mode: default (modern OpenSSL 3)
    openssl_conf = openssl_init

    [openssl_init]
    providers = provider_sect

    [provider_sect]
    default = default_sect

    [default_sect]
    activate = 1

    [req]
    distinguished_name = req_distinguished_name

    [req_distinguished_name]
  '';

  legacyConf = pkgs.writeText "openssl.cnf.legacy" ''
    # mode: legacy (MD4/RC4 provider + TLSv1 + SECLEVEL=0 + UnsafeLegacyRenegotiation)
    openssl_conf = openssl_init

    [openssl_init]
    providers = provider_sect
    ssl_conf = ssl_sect

    [provider_sect]
    default = default_sect
    legacy = legacy_sect

    [default_sect]
    activate = 1

    [legacy_sect]
    activate = 1

    [ssl_sect]
    system_default = system_default_sect

    [system_default_sect]
    MinProtocol = TLSv1
    CipherString = DEFAULT:@SECLEVEL=0
    Options = UnsafeLegacyRenegotiation

    [req]
    distinguished_name = req_distinguished_name

    [req_distinguished_name]
  '';
in {
  environment.variables.OPENSSL_CONF = confPath;

  environment.systemPackages = [
    # openssl-legacy [on|off|status|edit]: toggle or edit writable OpenSSL config.
    (pkgs.writeShellScriptBin "openssl-legacy" ''
      set -eu
      conf="''${OPENSSL_CONF:-${confPath}}"
      cmd="''${1:-status}"
      case "$cmd" in
        on)
          mkdir -p "$(dirname "$conf")"
          cp -f ${legacyConf} "$conf"
          chmod 0644 "$conf"
          echo "openssl-legacy: ON (legacy provider + TLSv1 + SECLEVEL=0 -> $conf)"
          ;;
        off|reset)
          mkdir -p "$(dirname "$conf")"
          cp -f ${defaultConf} "$conf"
          chmod 0644 "$conf"
          echo "openssl-legacy: OFF (modern defaults -> $conf)"
          ;;
        status)
          if [ ! -f "$conf" ]; then
            echo "openssl-legacy: missing ($conf)"
          elif ${pkgs.gnugrep}/bin/grep -q '^# mode: legacy' "$conf"; then
            echo "openssl-legacy: ON ($conf)"
          elif ${pkgs.gnugrep}/bin/grep -q '^# mode: default' "$conf"; then
            echo "openssl-legacy: OFF ($conf)"
          else
            echo "openssl-legacy: CUSTOM ($conf)"
          fi
          ;;
        edit)
          exec "''${EDITOR:-vim}" "$conf"
          ;;
        *)
          echo "Usage: openssl-legacy [on|off|status|edit]" >&2
          exit 1
          ;;
      esac
    '')

    # tls-legacy <cmd...>: run a single command with legacy TLS/ciphers enabled.
    (pkgs.writeShellScriptBin "tls-legacy" ''
      set -eu
      [ "$#" -ge 1 ] || { echo "Usage: tls-legacy <command> [args...]" >&2; exit 1; }
      OPENSSL_CONF=${legacyConf} exec "$@"
    '')
  ];

  systemd.tmpfiles.rules = [
    "d ${confDir} 0755 ${username} users -"
    "C ${confPath} 0644 ${username} users - ${defaultConf}"
  ];
}
