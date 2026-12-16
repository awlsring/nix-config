{panel}: {
  pkgs,
  lib,
  ...
}: let
  app = import ../../../pkgs/librepods.nix {inherit pkgs;};
  menu = pkgs.writeShellApplication {
    name = "waybar-airpods";
    runtimeInputs = [app pkgs.coreutils pkgs.jq];
    text = builtins.readFile ./airpods-menu.sh;
  };
  settings = pkgs.writeShellApplication {
    name = "airpods-settings";
    runtimeInputs = [app pkgs.hyprland pkgs.jq];
    text = ''
      if ! librepods-ctl settings; then
        exec librepods
      fi
      window=$(hyprctl clients -j | jq -r 'first(.[] | select(.initialTitle == "LibrePods") | .address) // empty')
      if [[ -n "$window" ]]; then
        hyprctl dispatch focuswindow "address:$window"
      fi
    '';
  };
in {
  home.packages = [app settings];
  systemd.user.services.librepods = {
    Unit = {
      Description = "LibrePods AirPods controls";
      PartOf = ["graphical-session.target"];
      After = ["dbus.service" "pipewire.service"];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${app}/bin/librepods --hide";
      NoNewPrivileges = true;
      UMask = "0077";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = ["graphical-session.target"];
  };
  wayland.windowManager.hyprland.settings.windowrule = [
    "match:initial_title ^LibrePods$, float on, center on"
  ];

  programs.waybar.settings.mainBar."custom/airpods" = {
    exec = lib.getExe menu;
    interval = 4;
    return-type = "json";
    hide-empty-text = true;
    tooltip = false;
    escape = true;
    on-click = "${lib.getExe panel} airpods";
    on-click-right = lib.getExe settings;
  };
  programs.waybar.style = lib.mkAfter ''
    #custom-airpods { color: #89b4fa; font-size: 17px; padding: 0 9px; }
    #custom-airpods:hover { color: #cdd6f4; }
    #custom-airpods.low { color: #f9b780; }
  '';
}
