{
  config,
  lib,
  pkgs,
  ...
}: {
  home.activation.initMonitorLayout = lib.hm.dag.entryAfter ["writeBoundary"] ''
    layout="${config.xdg.configHome}/hypr/monitors.conf"
    if [[ ! -e "$layout" ]]; then
      run touch "$layout"
    fi
  '';
  home.packages = [pkgs.nwg-displays];
  # Keep automatic placement until a layout is saved through nwg-displays.
  wayland.windowManager.hyprland = {
    settings.monitor = [",preferred,auto,auto"];
    extraConfig = ''
      source = ~/.config/hypr/monitors.conf
    '';
  };
}
