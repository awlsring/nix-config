{
  inputs,
  osConfig,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  options.apps = {
    enable = lib.mkEnableOption "enables desktop apps";
  };

  config = lib.mkIf config.apps.enable {
    home.packages = with pkgs;
      [
        discord
        obsidian
        spotify
        firefox
        brave
        vscode
        # vscodium
      ]
      ++ lib.optional (!osConfig.programs._1password-gui.enable) pkgs._1password-gui;
  };
}
