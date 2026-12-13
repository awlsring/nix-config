{
  config,
  lib,
  pkgs,
  wallpaper,
  ...
}: let
  sessionService = description: command: {
    Unit = {
      Description = description;
      PartOf = ["graphical-session.target"];
    };
    Service = {
      ExecStart = command;
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = ["graphical-session.target"];
  };
in {
  services = {
    swaync = {
      enable = true;
      settings = {
        widgets =
          ["buttons-grid" "volume"]
          ++ lib.optional config.frameworkDesktop.enable "backlight"
          ++ ["mpris" "dnd" "title" "notifications"];
        widget-config = {
          buttons-grid = {
            buttons-per-row = 3;
            actions = [
              {
                label = "Network";
                command = "nm-connection-editor";
              }
              {
                label = "Bluetooth";
                command = "overskride";
              }
              {
                label = "Displays";
                command = "nwg-displays";
              }
              {
                label = "Sound";
                command = "pavucontrol";
              }
              {
                label = "Share";
                command = "localsend_app";
              }
              {
                label = "Power";
                command = "wlogout";
              }
            ];
          };
          volume.show-per-app = true;
          backlight = lib.mkIf config.frameworkDesktop.enable {
            device = "amdgpu_bl1";
            min = 1;
          };
          title.clear-all-button = true;
        };
      };
    };
    avizo.enable = true;
    udiskie = {
      enable = true;
      tray = "auto";
      notify = true;
    };
    hyprpaper = {
      enable = true;
      settings.wallpaper = [
        {
          monitor = "";
          path = "${wallpaper}";
          fit_mode = "cover";
        }
      ];
    };
    hyprsunset = {
      enable = true;
      settings.profile = [
        {
          time = "07:00";
          identity = true;
        }
        {
          time = "21:00";
          temperature = 4500;
        }
      ];
    };
  };

  systemd.user.services = {
    clipboard-persist =
      sessionService "Keep Wayland clipboard contents after application exit"
      "${pkgs.wl-clip-persist}/bin/wl-clip-persist --clipboard both";
    battery-alerts = sessionService "Notify on battery events" "${pkgs.poweralertd}/bin/poweralertd";
  };

  # UWSM imports the environment and starts graphical-session.target.
  wayland.windowManager.hyprland.settings.exec-once = [
    "hyprlock"
    "[workspace 1 silent] firefox"
    "[workspace 2 silent] ghostty --gtk-single-instance=true"
  ];
}
