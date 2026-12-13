{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.environments.hyprland;
in {
  options.environments.hyprland = {
    enable = lib.mkEnableOption "Hyprland-based Wayland desktop environment";

    withUWSM = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to start Hyprland through uwsm for portal/session integration.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.hyprland = {
      enable = true;
      withUWSM = cfg.withUWSM;
    };

    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1";
    };

    programs.hyprlock.enable = true;
    services.upower.enable = true;
    services.gvfs.enable = true;
    services.udisks2.enable = true;
    programs.dconf.enable = true;
    services.logind.settings.Login = lib.mkIf (config.machine.class == "laptop") {
      HandleLidSwitch = "suspend";
      HandleLidSwitchDocked = "ignore";
      HandlePowerKey = "suspend";
    };
  };
}
