# CTF / HTB target registry
#
# Format: { ip = "A.B.C.D"; domain = "target.htb"; }
#
# Adding one entry makes ALL subdomains resolve automatically:
#   kobold.htb, admin.kobold.htb, links.kobold.htb, ...
#
# dnsmasq wildcard (address=) takes lower priority than /etc/hosts,
# so specific overrides in modules/hosts.nix (networking.extraHosts) still win.
#
# For temporary/engagement targets without rebuilding, use:
#   target-add <ip> <domain> | target-rm <domain> | target-list | target-clear
#
[
  # ── HackTheBox ─────────────────────────────────────────────────────────────
  { ip = "10.129.104.153"; domain = "management.htb"; }
  { ip = "10.129.234.54";  domain = "nexus.htb"; }
  { ip = "10.129.240.39";  domain = "unika.htb"; }
  { ip = "10.129.72.251";  domain = "thetoppers.htb"; }
  { ip = "10.129.20.110";  domain = "ignition.htb"; }
  { ip = "10.10.11.233";   domain = "analytical.htb"; }
  { ip = "10.10.11.227";   domain = "keeper.htb"; }
  { ip = "10.10.11.219";   domain = "pilgrimage.htb"; }
  { ip = "10.10.11.221";   domain = "2million.htb"; }
  { ip = "10.10.11.189";   domain = "precious.htb"; }
  { ip = "10.10.11.242";   domain = "devvortex.htb"; }
  { ip = "10.10.11.252";   domain = "bizness.htb"; }
  { ip = "10.10.11.130";   domain = "goodgames.htb"; }
  { ip = "10.10.11.18";    domain = "usage.htb"; }
  { ip = "10.10.11.249";   domain = "crafty.htb"; }
  { ip = "10.10.11.116";   domain = "validation.htb"; }
  { ip = "10.10.10.150";   domain = "curling.htb"; }
  { ip = "10.10.10.37";    domain = "blocky.htb"; }
  { ip = "10.10.11.11";    domain = "board.htb"; }
  { ip = "10.10.11.19";    domain = "blurry.htb"; }
  { ip = "10.10.10.11";    domain = "arctic.htb"; }
  { ip = "10.10.11.7";     domain = "wifinetic.htb"; }
  { ip = "10.10.10.14";    domain = "grandpa.htb"; }
  { ip = "10.10.11.20";    domain = "editorial.htb"; }
  { ip = "10.10.11.23";    domain = "permx.htb"; }
  { ip = "10.10.10.117";   domain = "irked.htb"; }
  { ip = "10.10.11.25";    domain = "greenhorn.htb"; }
  { ip = "10.10.11.32";    domain = "sightless.htb"; }
  { ip = "10.10.11.196";   domain = "stocker.htb"; }
  { ip = "10.10.11.44";    domain = "alert.htb"; }
  { ip = "10.10.11.47";    domain = "linkvortex.htb"; }
  { ip = "10.10.11.51";    domain = "sequel.htb"; }
  { ip = "10.10.11.48";    domain = "underpass.htb"; }
  { ip = "10.10.11.41";    domain = "certified.htb"; }
  { ip = "10.10.10.239";   domain = "love.htb"; }
  { ip = "10.10.11.57";    domain = "cypher.htb"; }
  { ip = "10.10.11.59";    domain = "strutted.htb"; }
  { ip = "10.10.11.61";    domain = "haze.htb"; }
  { ip = "10.10.10.110";   domain = "craft.htb"; }
  { ip = "10.129.23.203";  domain = "kobold.htb"; }

  # ── InlaneFreight ──────────────────────────────────────────────────────────
  { ip = "10.129.157.242"; domain = "inlanefreight.htb"; }
  { ip = "10.129.219.41";  domain = "inlanefreight.local"; }

  # ── GOAD — Game of Active Directory (zone-level wildcards) ─────────────────
  # Bare hostnames & member-server overrides live in modules/hosts.nix
  { ip = "10.3.10.10";     domain = "sevenkingdoms.local"; }
  { ip = "10.3.10.11";     domain = "north.sevenkingdoms.local"; }
  { ip = "10.3.10.12";     domain = "essos.local"; }
]
