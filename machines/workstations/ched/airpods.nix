{picker}: {
  pkgs,
  lib,
  ...
}: let
  inherit (import ../../../pkgs/airpods-helper.nix {inherit pkgs;}) app tools;
  # Leave this file writable so changes in the settings window persist.
  initConfig = pkgs.writeShellScript "airpods-init" ''
    dir="''${XDG_CONFIG_HOME:-$HOME/.config}/airpods-helper"
    if [[ ! -e "$dir/config.toml" ]]; then
      ${pkgs.coreutils}/bin/mkdir -p "$dir"
      set -C
      printf '[ear_detection]\npause_media = true\nresume_media = true\n\n[mic]\nenabled = false\n' > "$dir/config.toml"
    fi
  '';
  menu = pkgs.writeShellApplication {
    name = "waybar-airpods";
    runtimeInputs = [tools pkgs.coreutils pkgs.jq pkgs.libnotify];
    text =
      ''
        pick() { ${picker} --dmenu --index --prompt="AirPods  "; }
      ''
      + builtins.readFile ./airpods-menu.sh;
  };
  settings = pkgs.writeShellApplication {
    name = "airpods-settings";
    runtimeInputs = [pkgs.hyprland pkgs.jq];
    text = ''
      # Reuse the settings window when it is already open on another workspace.
      window=$(hyprctl clients -j | jq -r 'first(.[] | select(.initialTitle == "AirPods Helper") | .address) // empty')
      if [[ -n "$window" ]]; then
        exec hyprctl dispatch focuswindow "address:$window"
      fi
      exec ${app}/bin/airpods-app
    '';
  };
in {
  home.packages = [tools app settings];
  systemd.user.services.airpods-daemon = {
    Unit = {
      Description = "AirPods Helper";
      PartOf = ["graphical-session.target"];
      After = ["dbus.service" "pipewire.service"];
    };
    Service = {
      Type = "dbus";
      BusName = "org.costa.AirPods";
      ExecStartPre = initConfig;
      ExecStart = "${tools}/bin/airpods-daemon";
      Environment = [
        "PATH=${lib.makeBinPath [pkgs.pipewire pkgs.wireplumber pkgs.pulseaudio pkgs.coreutils]}"
        "LD_LIBRARY_PATH=${lib.makeLibraryPath [pkgs.fdk_aac]}"
      ];
      NoNewPrivileges = true;
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  xdg.desktopEntries.airpods-helper = {
    name = "AirPods Helper";
    exec = lib.getExe settings;
    icon = "airpods-helper";
    categories = ["AudioVideo" "Audio" "Settings"];
  };
  wayland.windowManager.hyprland.settings.windowrule = [
    "match:initial_title ^AirPods Helper$, float on, center on"
  ];

  programs.waybar.settings.mainBar."custom/airpods" = {
    exec = "${lib.getExe menu} status";
    interval = 4;
    return-type = "json";
    hide-empty-text = true;
    escape = true;
    on-click = "${lib.getExe menu} menu";
    on-click-right = lib.getExe settings;
  };
  programs.waybar.style = lib.mkAfter ''
    #custom-airpods { color: #89b4fa; font-size: 17px; padding: 0 9px; }
    #custom-airpods:hover { color: #cdd6f4; }
    #custom-airpods.low { color: #f9b780; }
  '';
}
