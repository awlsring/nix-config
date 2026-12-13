{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.frameworkDesktop;
  brightness = "${pkgs.brightnessctl}/bin/brightnessctl";
  keyboard = "${brightness} --device=framework_laptop::kbd_backlight";
in {
  options.frameworkDesktop.enable = lib.mkEnableOption "Framework laptop controls and idle policy";
  config = {
    services.hypridle = {
      enable = true;
      settings = {
        general = {
          lock_cmd = "pidof hyprlock || hyprlock";
          before_sleep_cmd = "loginctl lock-sessions";
          after_sleep_cmd = "hyprctl dispatch dpms on";
        };
        listener =
          lib.optional cfg.enable {
            timeout = 150;
            on-timeout = "${brightness} -s set 10% && ${keyboard} -s set 0";
            on-resume = "${brightness} -r; ${keyboard} -r";
          }
          ++ [
            {
              timeout = 300;
              on-timeout = "pidof hyprlock || hyprlock";
            }
            {
              timeout = 380;
              on-timeout = "hyprctl dispatch dpms off";
              on-resume = "hyprctl dispatch dpms on";
            }
          ]
          ++ lib.optionals cfg.enable [
            {
              timeout = 600;
              on-timeout = "grep -qx 0 /sys/class/power_supply/ACAD/online && systemctl suspend";
            }
            {
              timeout = 1800;
              on-timeout = "systemctl suspend";
            }
          ];
      };
    };
  };
}
