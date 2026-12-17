{
  config,
  lib,
  pkgs,
  ...
}: let
  # Change profiles on AC transitions only, preserving manual changes otherwise.
  profile = pkgs.writeShellScript "framework-power-profile" ''
    set -eu
    previous=""
    while read -r online < /sys/class/power_supply/ACAD/online; do
      if [[ "$online" != "$previous" ]]; then
        if [[ "$online" = 1 ]]; then mode=balanced; else mode=power-saver; fi
        ${pkgs.power-profiles-daemon}/bin/powerprofilesctl set "$mode"
        previous=$online
      fi
      ${pkgs.coreutils}/bin/sleep 15
    done
  '';
in {
  programs.wlogout = {
    enable = true;
    layout = [
      {
        label = "lock";
        action = "hyprlock";
        text = "Lock";
        keybind = "l";
      }
      {
        label = "suspend";
        action = if config.frameworkDesktop.enable then "systemctl sleep" else "systemctl suspend";
        text = "Sleep";
        keybind = "s";
      }
      {
        label = "logout";
        action = "uwsm stop || hyprctl dispatch exit";
        text = "Log out";
        keybind = "e";
      }
      {
        label = "reboot";
        action = "systemctl reboot";
        text = "Restart";
        keybind = "r";
      }
      {
        label = "shutdown";
        action = "systemctl poweroff";
        text = "Shut down";
        keybind = "p";
      }
    ];
  };
  systemd.user.services.framework-power-profile = lib.mkIf config.frameworkDesktop.enable {
    Unit = {
      Description = "Set the Framework power profile on charger changes";
      PartOf = ["graphical-session.target"];
    };
    Service = {
      ExecStart = profile;
      Restart = "on-failure";
      RestartSec = 30;
    };
    Install.WantedBy = ["graphical-session.target"];
  };
}
