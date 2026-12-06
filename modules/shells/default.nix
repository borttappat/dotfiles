# On-demand pentesting toolsets.
#
# These used to live in modules/pentesting.nix as system-wide packages, which
# bloated every build and the closure. They are now exposed as both:
#
#   1) Profile packages (global across ALL open/new shells + rofi):
#        nix profile add ~/dotfiles#netsec       (or just `netsec` / `tools load netsec`)
#        nix profile remove netsec               (or `netsec off` / `tools unload netsec`)
#        tools list | tools clear | tools upgrade
#
#   2) Isolated devShells (single shell only):
#        nix develop ~/dotfiles#appsec | #netsec | #wifi | #forensics | #osint | #cracking | #bloodhound
#
# Only evergreen recon basics (nmap, tcpdump, dig, ...) stay in the system via
# modules/pentesting.nix. `pkgs` here is built in flake.nix with allowUnfree and
# the unstable overlay, so burpsuite-pro / metasploit / maltego resolve.
{ pkgs }:

let
  # Package lists (single source of truth for both profile bundles and devShells).
  toolsets = {
    # Web application security.
    appsec = with pkgs; [
      (unstable.burpsuite.override { iconName = "pro"; })
      zap             # web application scanner
      nikto           # website vulnerability scanner
      dirb            # web content scanner
      whatweb         # web scanning tool
      gobuster        # web directory scanner
      monsoon         # HTTP enumerator
      feroxbuster     # dirbuster-alike tool
      dalfox          # XSS scanner
      sqlmap          # SQL injection tool
      wpscan          # WordPress vulnerability scanner
      wprecon         # WordPress vulnerability scanner
      wafw00f         # firewall fingerprinting tool
      wfuzz           # web fuzzing tool
      ffuf            # web fuzzer
      mitmproxy       # man-in-the-middle proxy
      # mitmproxy2swagger's upstream expression forgets the aioquic_1_2 override
      # that pkgs.mitmproxy applies for aioquic >= 1.3 in nixpkgs 26.11.
      (mitmproxy2swagger.override {
        python3 = python3.override {
          packageOverrides = final: prev: { aioquic = final.aioquic_1_2; };
        };
      })
      updog           # replacement for Python's SimpleHTTPServer
    ];

    # Network + Active Directory.
    netsec = with pkgs; [
      # AD / Windows
      python3Packages.impacket
      python3Packages.bloodyad
      python3Packages.roadrecon     # Azure AD recon
      netexec                       # crackmapexec successor
      certipy                       # AD CS abuse
      kerbrute                      # kerberos bruteforce utility
      responder                     # LLMNR/NBT-NS poisoner
      openldap
      ldapdomaindump
      bloodhound-py
      autobloody                    # automatically exploit AD privesc paths
      silenthound                   # lightweight AD enumeration
      adalanche                     # AD ACL visualizer and explorer
      evil-winrm                    # WinRM shell generator
      mimikatz
      powersploit
      go365                         # Office365 enumeration tool
      pysqlrecon                    # offensive MSSQL toolkit
      pkgsCross.mingw-msvcrt-x86_64.buildPackages.gcc  # cross-compile Windows exploits

      # SMB / NetBIOS / RPC
      enum4linux-ng
      smbmap
      samba
      nbtscan
      nbtscanner
      rpcbind
      nfs-utils

      # SNMP
      snmpcheck
      net-snmp
      braa
      onesixtyone

      # DNS enumeration
      dnsrecon
      dnsx
      dnsenum
      fierce

      # Scanning / sniffing / pivoting
      rustscan                      # nmap-alike written in rust
      fping
      wireshark
      tshark
      termshark
      chisel                        # network pivoting tool
      corkscrew                     # tunnel through HTTP proxies
      snicat
      bettercap                     # swiss army knife mitm tool
      websploit                     # MITM framework
      firewalk                      # ACL scanner
      ssh-audit
      swaks                         # SMTP test tool
      freerdp                       # RDP tool
      python3Packages.pyftpdlib     # ftp library for python
      oath-toolkit                  # OTP helpers

      # Exploitation / DB clients
      unstable.metasploit
      exploitdb                     # searchsploit
      redis
      mariadb
      sqsh                          # mssql/mysql client
      freetds
      ghost                         # Android exploitation framework
    ];

    # Wireless.
    wifi = with pkgs; [
      aircrack-ng
      airgeddon                     # all-in-one wireless attack tool
      wifite2                       # TUI wifi attack software
      bully                         # WPA/WPA2 recovery from WPS
      cowpatty                      # offline WPA/WPA2 dictionary attack
      reaverwps                     # wifi brute-forcing tool
      reaverwps-t6x
      pixiewps                      # offline WPS brute-forcing
      hcxdumptool                   # packet capture from wlan devices
      hcxtools
      hostapd-mana                  # rogue access point tool
      linux-router                  # wifi hotspot/proxy in one command
      dbmonster                     # wifi-strength scanner
    ];

    # Forensics, stego, and reverse engineering.
    forensics = with pkgs; [
      # Forensics / recovery
      foremost
      binwalk
      testdisk
      aeskeyfind                    # find AES keys in a memory image
      # Stego
      exiftool
      steghide
      stegseek
      stegsolve
      zsteg
      outguess
      pngcheck
      # Reverse engineering
      ghidra
      avalonia-ilspy                # decompile .NET assemblies
      upx                           # executable packer
    ];

    # OSINT / recon.
    osint = with pkgs; [
      theharvester                  # OSINT recon tool
      maltego                       # OSINT recon tool
      sherlock                      # OSINT username tracker
      uncover                       # shodan-ish exposed-host scanner
      subfinder                     # subdomain discovery
      amass                         # subdomain discovery
      trufflehog                    # find credentials
    ];

    # Password / hash cracking and wordlists.
    cracking = with pkgs; [
      hashcat
      ocl-icd                       # OpenCL loader for hashcat
      opencl-headers
      zlib
      john                          # john the ripper
      ophcrack-cli                  # rainbow-table cracker
      hydra-cli
      thc-hydra                     # network logon cracker
      medusa                        # ftp brute-forcer
      crowbar                       # brute-forcing tool
      hash-identifier
      hashid
      # Wordlist generation / manipulation
      crunch
      cewl
      rsmangler
      username-anarchy
      creds                         # default-credential search
    ];
  };

  # Profile-installable bundle (nix profile add ~/dotfiles#<name>) so tools are
  # immediately available across all open/new shells and rofi via ~/.nix-profile/bin.
  # Restricting pathsToLink to binaries + desktop entries avoids cross-toolset
  # file collisions when loading multiple bundles (e.g. appsec + netsec) at once.
  mkPentestBundle = name: packages:
    pkgs.buildEnv {
      name = "pentest-${name}";
      paths = packages;
      extraOutputsToInstall = [ "bin" ];
      pathsToLink = [
        "/bin"
        "/share/applications"
        "/share/icons"
        "/share/pixmaps"
      ];
      ignoreCollisions = true;
    };

  # Isolated single-shell devShell (nix develop ~/dotfiles#<name>).
  mkPentestShell = name: packages:
    pkgs.mkShellNoCC {
      buildInputs = packages;
      shellHook = ''
        echo ""
        echo "  [${name}] toolset loaded (this shell only) - exit to unload."
        echo "  Tip: run '${name}' or 'tools load ${name}' to load globally across all shells."
        echo ""
      '';
    };
in
{
  packages = pkgs.lib.mapAttrs mkPentestBundle toolsets;

  devShells = (pkgs.lib.mapAttrs mkPentestShell toolsets) // {
    # BloodHound CE + local PostgreSQL server (runs in foreground)
    bloodhound = (import ../bloodhound.nix { inherit pkgs; }).devShells.bloodhound;
  };
}
