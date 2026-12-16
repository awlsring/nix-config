{
  inputs,
  lib,
  linuxModules,
  pkgs,
  wallpaper,
  ...
}: let
  design = import ./design.nix {inherit lib;};
  fastmailIcon = pkgs.fetchurl {
    url = "https://app.fastmail.com/static/favicons/FM-App-Icon-512.png";
    hash = "sha256-RfU3lzJdgjWFhcsWTiVPpNs96Zb/eKGx32UQ0bNH0U8=";
  };
  fastmail = pkgs.writeShellScriptBin "fastmail" ''
    exec ${lib.getExe pkgs.brave} --class=Fastmail --no-first-run --no-default-browser-check \
      --user-data-dir="''${XDG_DATA_HOME:-$HOME/.local/share}/fastmail-brave" \
      --app=https://app.fastmail.com/
  '';
in {
  imports = [linuxModules.home ./waybar.nix ./appearance.nix];

  workspaceOverview.package = pkgs.writeShellScriptBin "workspace-overview" ''
    exec ${pkgs.quickshell}/bin/qs --no-duplicate --path ${pkgs.writeText "overview.qml" (design.css (builtins.readFile ./overview.qml))}
  '';

  dev.email = "contact@matthewrawlings.com";
  dev.pkgs = [pkgs.codex-bin pkgs.doppler pkgs.openssl.bin];
  home.packages =
    (import ../../../pkgs/ai-desktop.nix {inherit pkgs;})
    ++ [
      inputs.hermes.packages.x86_64-linux.minimal.hermesDesktop
      pkgs.slack
      pkgs.gnome-calendar
      fastmail
    ];
  xdg.desktopEntries.fastmail = {
    name = "Fastmail";
    genericName = "Email";
    exec = "${fastmail}/bin/fastmail";
    icon = toString fastmailIcon;
    categories = ["Network" "Email"];
    settings.StartupWMClass = "brave-app.fastmail.com__-Default";
  };
  wayland.windowManager.hyprland.settings.windowrule = [
    "match:class ^brave-app[.]fastmail[.]com__-Default$, workspace name:E silent"
  ];

  frameworkDesktop.enable = true;
  gtk = {
    enable = true;
    font = {
      package = pkgs.inter;
      name = design.font;
      size = 11;
    };
  };
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    font-name = "${design.font} 11";
    monospace-font-name = "JetBrains Mono 11";
  };
  services.swaync.package = pkgs.swaynotificationcenter.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./swaync-hover.patch];
  });
  services.swaync.settings = {
    widgets = lib.mkForce [
      "title" "dnd" "notifications"
    ];
    widget-config.title = {
      text = "󰂚   Notifications";
      button-text = "Clear all";
    };
    control-center-width = 396;
    control-center-margin-top = 10;
    control-center-margin-right = 12;
    control-center-margin-bottom = 12;
  };
  services.swaync.style = ''
    @import url("file://${pkgs.swaynotificationcenter}/etc/xdg/swaync/style.css");
    ${design.css (builtins.readFile ./notifications.css)}
  '';
  wayland.windowManager.hyprland.settings.plugin.hyprbars.bar_text_font = "${design.font} Medium";
  # Route pointer events to the hovered window while retaining click-to-focus.
  wayland.windowManager.hyprland.settings.input.follow_mouse = lib.mkForce 2;
  wayland.windowManager.hyprland.settings.input.touchpad = {
    natural_scroll = lib.mkForce false;
    scroll_factor = 0.8;
    tap-to-click = false;
    tap-and-drag = false;
  };

  # ACAD reports charger changes once. Ignore duplicate port events and
  # routine battery transitions near full charge, but keep power warnings.
  services.swaync.settings.notification-visibility = {
    battery-state = {
      state = "ignored";
      app-name = "^poweralertd$";
      summary = "^Power status: (FRANGWA|BAT1)";
      body = "^Battery (charging|discharging|fully charged|pending charge|pending discharge)";
    };
    usb-c-power = {
      state = "ignored";
      app-name = "^poweralertd$";
      summary = "^Power status: ucsi-source-psy-USBC";
      body = "^Power supply (online|offline)$";
    };
  };

  # linux modules
  apps.enable = true;
  gaming.enable = true;
  aerospace.enable = true;

  # unix modules
  tools.enable = true;
  shell.zsh.enable = true;
  terminal.ghostty.enable = true;
  terminal.kitty.enable = true;
  programs.kitty.font.name = "Geist Mono";
  xdg.configFile."ghostty/config.ghostty".text = ''
    font-family = Geist Mono
  '';
  neovim.enable = true;
  tmux.enable = true;
}
