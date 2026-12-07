{
description = "Griefhounds NixOS configuration";

inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    
    nix-index-database.url = "github:Mic92/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
};

outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, ... }@inputs:
let
    # Single source of truth for the primary user. Referenced by every module
    # via specialArgs (inherit username) instead of a hardcoded "traum", so a
    # fresh install only needs this one line changed (nixsetup.sh's sed pass
    # still rewrites it, along with the dotfiles/scripts, at install time).
    username = "traum";

    # Overlay to make unstable packages available
    overlay-unstable = final: prev: {
        unstable = import nixpkgs-unstable {
            system = prev.stdenv.hostPlatform.system;
            config.allowUnfree = true;
        };
    };

    # pkgs for the on-demand pentest shells: unfree (burpsuite-pro, maltego)
    # and the unstable overlay (burpsuite-pro, metasploit) both required.
    pkgsShells = import nixpkgs {
        system = "x86_64-linux";
        config.allowUnfree = true;
        overlays = [ overlay-unstable ];
    };

    # On-demand pentest toolsets: exposed both as profile-installable bundles
    # (packages) for global availability across all shells, and as devShells
    # for single-shell isolation (see modules/shells).
    pentestToolsets = import ./modules/shells { pkgs = pkgsShells; };

in {
    # nix profile add ~/dotfiles#appsec | #netsec | #wifi | #forensics | #osint | #cracking
    packages.x86_64-linux = pentestToolsets.packages;

    # nix develop ~/dotfiles#appsec | #netsec | #wifi | #forensics | #osint |
    # #cracking | #bloodhound  (see modules/shells).
    devShells.x86_64-linux = pentestToolsets.devShells;

    nixosConfigurations = {

    # Pure VM guest: "just works" as a throwaway test/dev guest under VMware
    # or QEMU, no hosting duties, minimal footprint (no docker/forwarding,
    # no local DB/file-sync/remote-shell daemons - see modules/guest.nix).
    guest = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit username; };
        modules = [
            { nixpkgs.config.allowUnfree = true; }
            { nixpkgs.overlays = [ overlay-unstable ]; }

            # Base system configuration
            ./modules/configuration.nix
            ./modules/hwconf.nix
            ./modules/guest.nix

            # Core functionality modules
            ./modules/i3.nix
            ./modules/packages.nix
            ./modules/services.nix
            ./modules/users.nix
            ./modules/colors.nix
            ./modules/hosts.nix
            ./modules/audio.nix

            # Additional feature modules
            ./modules/pentesting.nix
            ./modules/krb5.nix
            ./modules/proxychains.nix
            ./modules/ssh-labs.nix
            ./modules/firewall-cli.nix
            ./modules/openssl-legacy.nix
            ./modules/smb.nix
            ./modules/ca-bundle.nix
            ./modules/pentest-helper.nix
            ./modules/firefox.nix
        ];
    };

    # Host+guest: hosts VMs/containers via virt.nix (docker/libvirt, so
    # ip_forward stays on - hosting needs it), while also carrying the
    # self-gating guest-agent stack (modules/guest-agents.nix) so this same
    # config behaves correctly if it's ever run nested inside a hypervisor
    # too, with no manual toggling either way.
    host = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit username; };
        modules = [
            { nixpkgs.config.allowUnfree = true; }
            { nixpkgs.overlays = [ overlay-unstable ]; }

            # Enable nix-index
            inputs.nix-index-database.nixosModules.nix-index

            # Base system configuration
            ./modules/configuration.nix
            ./modules/hwconf.nix
            ./modules/host.nix

            # Core functionality modules
            ./modules/i3.nix
            ./modules/packages.nix
            ./modules/services.nix
            ./modules/users.nix
            ./modules/colors.nix
            ./modules/hosts.nix
            ./modules/virt.nix
            ./modules/scripts.nix
            ./modules/audio.nix

            # Additional feature modules
            ./modules/pentesting.nix
            ./modules/krb5.nix
            ./modules/proxychains.nix
            ./modules/ssh-labs.nix
            ./modules/firewall-cli.nix
            ./modules/openssl-legacy.nix
            ./modules/smb.nix
            ./modules/ca-bundle.nix
            ./modules/pentest-helper.nix
            ./modules/dev.nix
            ./modules/steam.nix
        ];
    };
};
};
}
