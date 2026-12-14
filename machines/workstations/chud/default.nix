{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  home-manager,
  darwinModules,
  wallpapers,
  ...
}: let
  username = "awlsring";
in {
  imports = [
    darwinModules.system
    home-manager.darwinModules.home-manager
  ];

  machine = {
    username = username;
    hostname = "chud";
    class = "desktop";
  };

  brew = {
    enable = true;
    apps = {
      extras = ["godot" "codex" "claude-code" "claude" "codex-app" "notion" "opencloud"];
      masExtras = {
        "Tailscale" = 1475387142;
        "Xcode" = 497799835;
        "Final Cut Pro" = 424389933;
      };
    };
  };

  # Qt serializes Wizard/ServerUrl as a dotted key in the system plist.
  system.defaults.CustomSystemPreferences."/Library/Preferences/eu.opencloud.desktop"."Wizard.ServerUrl" =
    "https://drive.us-drig-1.drigs.org";
  environment.etc."resolver/drive.us-drig-1.drigs.org".text = "nameserver 10.10.10.10\n";

  aerospace.enable = true;

  stylixed = {
    enable = true;
    wallpaper = wallpapers.forest;
  };

  home-manager = {
    useUserPackages = true;
    extraSpecialArgs = {inherit inputs outputs username darwinModules;};
    users.${username} = import ./home.nix;
  };
}
