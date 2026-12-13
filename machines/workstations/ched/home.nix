{
  inputs,
  lib,
  linuxModules,
  pkgs,
  wallpaper,
  ...
}: {
  imports = [linuxModules.home];

  dev.email = "contact@matthewrawlings.com";
  dev.pkgs = [pkgs.codex-bin];
  home.packages =
    (import ../../../pkgs/ai-desktop.nix {inherit pkgs;})
    ++ [
      inputs.hermes.packages.x86_64-linux.minimal.hermesDesktop
      pkgs.slack
    ];
  frameworkDesktop.enable = true;
  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
  wayland.windowManager.hyprland.settings.input.touchpad.natural_scroll = lib.mkForce false;

  # linux modules
  apps.enable = true;
  gaming.enable = true;
  aerospace.enable = true;

  # unix modules
  tools.enable = true;
  shell.zsh.enable = true;
  terminal.ghostty.enable = true;
  terminal.kitty.enable = true;
  neovim.enable = true;
  tmux.enable = true;
}
