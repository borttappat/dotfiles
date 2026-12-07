# SSH convenience for lab/RFC1918 targets.
#
# Throwaway targets on private ranges churn host keys and would otherwise clutter
# known_hosts or block on changed keys. This relaxes host-key checking for
# RFC1918 addresses only (10/8, 172.16/12, 192.168/16); public hosts keep normal,
# strict checking. programs.ssh.extraConfig is prepended before the Host *
# defaults, so this match wins.
{ ... }: {
  programs.ssh.extraConfig = ''
    Match host "10.*,192.168.*,172.1[6-9].*,172.2[0-9].*,172.3[01].*"
        StrictHostKeyChecking no
        UserKnownHostsFile /dev/null
        GlobalKnownHostsFile /dev/null
        LogLevel ERROR
  '';
}
