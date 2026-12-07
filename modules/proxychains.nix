# Malleable proxychains config for pivoting.
#
# PROXYCHAINS_CONF_FILE points proxychains at a writable ~/.config/proxychains.conf,
# seeded once with a sane default. Edit it directly or with proxychains-edit; no
# rebuild needed to change the proxy chain.
{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  confPath = "/home/${username}/.config/proxychains.conf";

  defaultConf = pkgs.writeText "proxychains.conf" ''
    # proxychains-ng config. strict_chain = use every proxy in order; swap to
    # dynamic_chain to skip dead ones. proxy_dns resolves names through the chain.
    strict_chain
    proxy_dns
    remote_dns_subnet 224
    tcp_read_time_out 15000
    tcp_connect_time_out 8000

    [ProxyList]
    # add one proxy per line: socks5/socks4/http  host  port  [user pass]
    socks5 127.0.0.1 1080
  '';
in {
  environment.systemPackages = [
    pkgs.proxychains-ng

    (pkgs.writeShellScriptBin "proxychains-edit" ''
      exec "''${EDITOR:-vim}" "''${PROXYCHAINS_CONF_FILE:-${confPath}}"
    '')
  ];

  environment.variables.PROXYCHAINS_CONF_FILE = confPath;

  programs.fish.shellAliases = {
    px = "proxychains4";
  };

  # Seed the writable config if absent (tmpfiles, after /home mounts).
  systemd.tmpfiles.rules = [
    "d /home/${username}/.config 0755 ${username} users -"
    "C ${confPath} 0644 ${username} users - ${defaultConf}"
  ];
}
