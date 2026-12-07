# Writable CA trust bundle for proxying CLI tools (Burp, mitmproxy, lab CAs).
#
# Combines NixOS's system bundle (/etc/ssl/certs/ca-bundle.crt, which respects
# security.pki.caCertificateBlacklist) with any custom PEM certs placed in
# ~/.config/certs/extra/ via `ca-add`. User CLI tools (curl, Python/requests,
# Go/ffuf, Node, OpenSSL) read the combined bundle; NIX_SSL_CERT_FILE stays on
# the stock system bundle so Nix itself never trusts custom/proxy CAs.
{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  certDir = "/home/${username}/.config/certs";
  extraDir = "${certDir}/extra";
  bundlePath = "${certDir}/ca-bundle.pem";
  systemBundle = "/etc/ssl/certs/ca-bundle.crt";

  caRebuild = pkgs.writeShellScriptBin "ca-rebuild" ''
    set -eu
    ${pkgs.coreutils}/bin/mkdir -p "${extraDir}"
    tmp=$(${pkgs.coreutils}/bin/mktemp)
    ${pkgs.coreutils}/bin/cat "${systemBundle}" > "$tmp"
    shopt -s nullglob
    for pem in "${extraDir}"/*.pem; do
      printf '\n' >> "$tmp"
      ${pkgs.coreutils}/bin/cat "$pem" >> "$tmp"
    done
    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" "${bundlePath}"
  '';
in {
  environment.variables = {
    SSL_CERT_FILE = bundlePath;
    REQUESTS_CA_BUNDLE = bundlePath;
    CURL_CA_BUNDLE = bundlePath;
    NODE_EXTRA_CA_CERTS = bundlePath;
  };

  environment.systemPackages = [
    caRebuild

    # ca-add <cert.pem|cert.der> [name]: trust a custom CA (auto-converts DER,
    # e.g. Burp's cacert.der, to PEM) and rebuild the bundle.
    (pkgs.writeShellScriptBin "ca-add" ''
      set -eu
      if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
        echo "Usage: ca-add <cert.pem|cert.der> [name]" >&2
        echo "  e.g. ca-add ~/Downloads/cacert.der burp" >&2
        exit 1
      fi
      src=$1
      [ -f "$src" ] || { echo "ca-add: file not found: $src" >&2; exit 1; }
      base=$(basename "$src")
      name="''${2:-''${base%.*}}"
      printf '%s' "$name" | ${pkgs.gnugrep}/bin/grep -Eq '^[A-Za-z0-9._-]+$' \
        || { echo "ca-add: invalid cert name: $name" >&2; exit 1; }
      mkdir -p "${extraDir}"
      dest="${extraDir}/$name.pem"
      if ${pkgs.gnugrep}/bin/grep -q 'BEGIN CERTIFICATE' "$src"; then
        ${pkgs.openssl}/bin/openssl x509 -in "$src" -out "$dest"
      else
        ${pkgs.openssl}/bin/openssl x509 -inform DER -in "$src" -out "$dest"
      fi
      chmod 0644 "$dest"
      ${caRebuild}/bin/ca-rebuild
      echo "ca: added $name ($dest) and rebuilt ${bundlePath}"
    '')

    # ca-rm <name>: remove a custom CA and rebuild the bundle.
    (pkgs.writeShellScriptBin "ca-rm" ''
      set -eu
      [ "$#" -eq 1 ] || { echo "Usage: ca-rm <name>" >&2; exit 1; }
      name="''${1%.pem}"
      dest="${extraDir}/$name.pem"
      if [ ! -f "$dest" ]; then
        echo "ca-rm: not found: $name" >&2
        exit 1
      fi
      rm -f "$dest"
      ${caRebuild}/bin/ca-rebuild
      echo "ca: removed $name and rebuilt ${bundlePath}"
    '')

    # ca-list: list installed custom CAs with subject and expiry.
    (pkgs.writeShellScriptBin "ca-list" ''
      set -eu
      echo "# custom CAs in ${extraDir} (combined into ${bundlePath})"
      shopt -s nullglob
      files=("${extraDir}"/*.pem)
      if [ "''${#files[@]}" -eq 0 ]; then
        echo "(none)"
        exit 0
      fi
      for pem in "''${files[@]}"; do
        name=$(basename "$pem" .pem)
        info=$(${pkgs.openssl}/bin/openssl x509 -in "$pem" -noout -subject -enddate 2>/dev/null | tr '\n' ' ')
        printf '%-20s %s\n' "$name" "$info"
      done
    '')

    # ca-reset: drop all custom CAs and rebuild from the system bundle.
    (pkgs.writeShellScriptBin "ca-reset" ''
      set -eu
      rm -f "${extraDir}"/*.pem
      ${caRebuild}/bin/ca-rebuild
      echo "ca: cleared custom CAs and reset ${bundlePath}"
    '')
  ];

  # Seed directories and initial bundle on boot; ca-bundle-sync then refreshes
  # the base roots on every boot so security.pki updates/blacklists always apply.
  systemd.tmpfiles.rules = [
    "d ${certDir} 0755 ${username} users -"
    "d ${extraDir} 0755 ${username} users -"
    "C ${bundlePath} 0644 ${username} users - ${systemBundle}"
  ];

  systemd.services.ca-bundle-sync = {
    description = "Refresh writable user CA bundle from system roots + extra CAs";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" "systemd-tmpfiles-setup.service" ];
    unitConfig.ConditionPathIsDirectory = "/home/${username}";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = username;
      Group = "users";
      ExecStart = "${caRebuild}/bin/ca-rebuild";
    };
  };
}
