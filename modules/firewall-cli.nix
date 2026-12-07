# Runtime firewall port helper + egress TCP MSS clamping.
#
# Opens temporary listener ports (reverse shells, smbserver, relay, C2) at
# runtime without rebuilding NixOS, isolated in a dedicated `pentest-fw` chain
# jumped to from `nixos-fw` (before `nixos-fw-log-refuse`). Rules are session
# scoped (cleared on firewall restart or reboot).
#
# Also enables egress TCP MSS clamping (--clamp-mss-to-pmtu) so TLS/SSH/SMB
# do not stall over VPNs or nested tunnels with smaller path MTUs.
{
  config,
  lib,
  pkgs,
  ...
}: let
  ipt = "${pkgs.iptables}/bin/iptables";
in {
  networking.firewall.extraCommands = ''
    # Dedicated chain for runtime pentest listener ports (before nixos-fw-log-refuse).
    ${ipt} -N pentest-fw 2>/dev/null || true
    ${ipt} -C nixos-fw -j pentest-fw 2>/dev/null || ${ipt} -A nixos-fw -j pentest-fw

    # Clamp TCP MSS to Path MTU on egress to avoid PMTUD blackholes over VPNs/tunnels.
    ${ipt} -t mangle -C POSTROUTING -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null \
      || ${ipt} -t mangle -A POSTROUTING -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
  '';

  networking.firewall.extraStopCommands = ''
    ${ipt} -F pentest-fw 2>/dev/null || true
    ${ipt} -X pentest-fw 2>/dev/null || true
    ${ipt} -t mangle -D POSTROUTING -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null || true
  '';

  environment.systemPackages = [
    # fw-open <port|start:end> [tcp|udp|both]: open temporary inbound port(s).
    (pkgs.writeShellScriptBin "fw-open" ''
      set -eu
      if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
        echo "Usage: fw-open <port|start:end> [tcp|udp|both]" >&2
        echo "  e.g. fw-open 9001" >&2
        echo "       fw-open 445 tcp" >&2
        echo "       fw-open 4440:4450 both" >&2
        exit 1
      fi
      port=$1
      proto="''${2:-tcp}"
      printf '%s' "$port" | ${pkgs.gnugrep}/bin/grep -Eq '^[0-9]+(:[0-9]+)?$' \
        || { echo "fw-open: invalid port/range: $port" >&2; exit 1; }
      case "$proto" in
        tcp|udp) protos="$proto" ;;
        both)    protos="tcp udp" ;;
        *)       echo "fw-open: protocol must be tcp, udp, or both" >&2; exit 1 ;;
      esac
      sudo ${ipt} -N pentest-fw 2>/dev/null || true
      sudo ${ipt} -C nixos-fw -j pentest-fw 2>/dev/null || sudo ${ipt} -I nixos-fw 1 -j pentest-fw
      for p in $protos; do
        if ! sudo ${ipt} -C pentest-fw -p "$p" --dport "$port" -j ACCEPT 2>/dev/null; then
          sudo ${ipt} -A pentest-fw -p "$p" --dport "$port" -j ACCEPT
        fi
        echo "fw: opened $port/$p"
      done
    '')

    # fw-close <port|start:end> [tcp|udp|both]: close temporary inbound port(s).
    (pkgs.writeShellScriptBin "fw-close" ''
      set -eu
      if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
        echo "Usage: fw-close <port|start:end> [tcp|udp|both]" >&2
        exit 1
      fi
      port=$1
      proto="''${2:-tcp}"
      printf '%s' "$port" | ${pkgs.gnugrep}/bin/grep -Eq '^[0-9]+(:[0-9]+)?$' \
        || { echo "fw-close: invalid port/range: $port" >&2; exit 1; }
      case "$proto" in
        tcp|udp) protos="$proto" ;;
        both)    protos="tcp udp" ;;
        *)       echo "fw-close: protocol must be tcp, udp, or both" >&2; exit 1 ;;
      esac
      for p in $protos; do
        if sudo ${ipt} -C pentest-fw -p "$p" --dport "$port" -j ACCEPT 2>/dev/null; then
          sudo ${ipt} -D pentest-fw -p "$p" --dport "$port" -j ACCEPT
          echo "fw: closed $port/$p"
        else
          echo "fw: $port/$p not open"
        fi
      done
    '')

    # fw-list: show runtime-opened pentest firewall rules.
    (pkgs.writeShellScriptBin "fw-list" ''
      set -eu
      sudo ${ipt} -L pentest-fw -n --line-numbers
    '')

    # fw-clear: drop all runtime-opened pentest firewall rules.
    (pkgs.writeShellScriptBin "fw-clear" ''
      set -eu
      sudo ${ipt} -F pentest-fw 2>/dev/null || true
      echo "fw: cleared runtime rules"
    '')
  ];
}
