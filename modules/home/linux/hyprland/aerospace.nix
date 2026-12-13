{
  config,
  lib,
  pkgs,
  ...
}: let
  numbers = map toString (lib.range 1 9);
  views = {
    D = "discord|discordcanary|webcord|vesktop";
    E = "thunderbird|org.mozilla.thunderbird|evolution|org.gnome.evolution|outlook";
    M = "spotify|audacious";
    S = "slack|com.slack.Slack";
    SMS = "signal|org.signal.Signal|kdeconnect-sms|org.kde.kdeconnect.sms";
  };
  names = numbers ++ builtins.attrNames views;
  target = name:
    if views ? ${name}
    then "name:${name}"
    else name;
  key = name:
    if name == "SMS"
    then "space"
    else name;
  directions = {
    h = "l";
    j = "d";
    k = "u";
    l = "r";
    left = "l";
    down = "d";
    up = "u";
    right = "r";
  };
  helper = pkgs.writeShellScript "aerospace" ''
    export PATH=${lib.makeBinPath [pkgs.hyprland]}
    exec ${pkgs.python3}/bin/python3 ${./aerospace.py} ${lib.escapeShellArg (builtins.toJSON names)} "$@"
  '';
  service =
    {
      ", escape" = "exec, hyprctl reload";
      ", f" = "togglefloating,";
      ", r" = "exec, ${helper} flatten";
      ", backspace" = "exec, ${helper} close-others";
    }
    // lib.mapAttrs' (k: dir: lib.nameValuePair "ALT SHIFT, ${k}" "exec, ${helper} join ${dir}") directions;
in {
  options.aerospace.enable = lib.mkEnableOption "AeroSpace shortcuts and workspaces in Hyprland";
  config = lib.mkIf config.aerospace.enable {
    wayland.windowManager.hyprland = {
      # Give floating windows a drag target without intercepting clicks inside apps.
      plugins = [pkgs.hyprlandPlugins.hyprbars];
      settings = {
        plugin.hyprbars = {
          bar_height = 26;
          bar_color = "rgb(363a4f)";
          "col.text" = "rgb(cad3f5)";
          bar_text_size = 11;
        };
        workspace = map (n: "${target n}, persistent:true") names;
        windowrule =
          lib.mapAttrsToList (name: apps: "match:class (?i)^(${apps})$, workspace name:${name} silent") views
          ++ [
            "match:float 0, hyprbars:no_bar on"
            "match:title ^(Picture-in-Picture|Firefox — Sharing Indicator)$, hyprbars:no_bar on"
            "match:class (?i)^(rofi|vicinae|xwaylandvideobridge|notification)$, hyprbars:no_bar on"

            # Keep the vault smaller than the desktop even after it saves a maximized size.
            "match:class (?i)^(1password|com[.]1password[.]1password)$, float on, size (monitor_w*0.75) (monitor_h*0.75), center on"
            # Finder, Calculator, System Settings and Activity Monitor equivalents.
            "match:class (?i)^(org[.]gnome[.]Nautilus|nautilus|nemo|thunar|dolphin|org[.]kde[.]dolphin)$, float on, center on"
            "match:class (?i)^(gnome-calculator|kcalc|org[.]kde[.]kcalc|org[.]gnome[.]Settings|gnome-control-center|systemsettings|org[.]kde[.]systemsettings)$, float on, center on"
            "match:class (?i)^(io[.]missioncenter[.]MissionCenter|missioncenter|org[.]gnome[.]SystemMonitor|gnome-system-monitor)$, float on, center on"
            # Utilities launched from the desktop control panel.
            "match:class (?i)^(nm-connection-editor|nwg-displays|overskride|io[.]github[.]kaii_lb[.]Overskride|localsend_app|org[.]localsend[.]localsend_app)$, float on, center on"
          ];
        bind =
          [
            "ALT, Return, exec, ghostty --gtk-single-instance=true"
            "ALT, q, killactive,"
            "ALT, f, togglefloating,"
            "ALT SHIFT, f, fullscreen, 0"
            "ALT, Tab, workspace, previous"
            "ALT, m, movewindow, mon:+1"
            "ALT, slash, layoutmsg, togglesplit"
            "ALT, comma, togglegroup,"
            "ALT, bracketleft, changegroupactive, b"
            "ALT, bracketright, changegroupactive, f"
            "ALT SHIFT, semicolon, submap, service"
          ]
          ++ lib.concatLists (lib.mapAttrsToList (k: dir: [
              "ALT, ${k}, movefocus, ${dir}"
              "ALT SHIFT, ${k}, movewindow, ${dir}"
            ])
            directions)
          ++ lib.concatMap (n: [
            "CTRL ALT, ${key n}, workspace, ${target n}"
            "CTRL ALT SHIFT, ${key n}, movetoworkspacesilent, ${target n}"
          ])
          names
          ++ lib.concatMap (arrow: let
            step =
              if arrow == "left"
              then "-1"
              else "1";
          in [
            "CTRL ALT, ${arrow}, exec, ${helper} cycle ${step}"
            "CTRL ALT SHIFT, ${arrow}, exec, ${helper} move ${step}"
          ]) ["left" "right"];
        binde = [
          "ALT, minus, exec, ${helper} resize -50"
          "ALT, equal, exec, ${helper} resize 50"
        ];
      };
      extraConfig = ''
        submap = service
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList (keys: action: ''
            bind = ${keys}, ${action}
            bind = ${keys}, submap, reset
          '')
          service)}
        submap = reset
      '';
    };

    systemd.user.services.aerospace-monitors = {
      Unit = {
        Description = "Place numbered and dedicated Hyprland workspaces on their displays";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session-pre.target"];
      };
      Service = {
        ExecStart = "${helper} monitors";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
