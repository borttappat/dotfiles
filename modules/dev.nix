{ config, pkgs, lib, ... }:

{
  
environment.systemPackages = with pkgs; [
    python3
    python3Packages.flask
    python3Packages.pip
    python3Packages.flask-cors
    python3Packages.flask-socketio

    nodejs
    git
    #vscode
    curl
    wget
];

networking.firewall = {
    allowedTCPPorts = [ 
        5000  # Flask backend
        5173  # Vue.js development server (default port)
    ];
};

}
