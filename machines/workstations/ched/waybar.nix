{lib, osConfig, pkgs, ...}: let
  picker = import ../../../modules/home/linux/hyprland/picker.nix {inherit pkgs lib;};
  design = import ./design.nix {inherit lib;};
  inherit (design) barHeight;
  panel = import ./panel.nix {inherit pkgs;};
  status = mode: "${panel}/bin/panel-status ${mode}";
  popup = mode: {
    on-click = "${lib.getExe panel} ${mode}";
    tooltip = false;
  };
  hover = pkgs.runCommand "waybar-panel-hover.so" {
    nativeBuildInputs = [pkgs.stdenv.cc pkgs.pkg-config];
    buildInputs = [pkgs.gtk3];
  } ''
    cc -shared -fPIC -Wall -Werror -o "$out" ${./panel-hover.c} \
      -I${pkgs.waybar.src}/resources/custom_modules/cffi_example \
      '-DPANEL="${lib.getExe panel}"' $(pkg-config --cflags --libs gtk+-3.0)
  '';
  drawer = leftToRight: modules: {
    inherit modules;
    orientation = "horizontal";
    drawer = {
      click-to-reveal = false;
      transition-duration = 180;
      transition-left-to-right = leftToRight;
    };
  };
in {
  imports = [(import ./airpods.nix {inherit panel;})];

  systemd.user.services.ched-activity = {
    Unit = {
      Description = "Transient activity indicator";
      PartOf = ["graphical-session.target"];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${panel}/bin/ched-activity";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  # Keep a dismissed popup from fading over the next one.
  wayland.windowManager.hyprland.settings.layerrule = [
    "match:namespace ^ched-activity$, no_anim on"
    "match:namespace ^waybar-panel$, no_anim on"
    "match:namespace ^swaync-control-center$, no_anim on"
    "match:namespace ^swaync-control-center$, dim_around off"
  ];

  services.network-manager-applet.enable = true;
  xsession.preferStatusNotifierItems = true;
  # UWSM also reads the package's XDG autostart entry. Let systemd own the applet.
  xdg.configFile."autostart/nm-applet.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=NetworkManager Applet
    Hidden=true
  '';

  # Keep the picker accessible even when the applet's tray drawer is closed.
  xdg.configFile."networkmanager-dmenu/config.ini".text = ''
    [dmenu]
    dmenu_command = ${picker}
    prompt = Wi-Fi
    active_chars = ✓
    compact = True
    format = {name}  {sec}  {bars}

    [dmenu_passphrase]
    obscure = True

    [editor]
    terminal = ghostty
    gui_if_available = True
    gui = nm-connection-editor
  '';

  programs.waybar.settings.mainBar = {
    height = lib.mkForce barHeight;
    fixed-center = true;
    modules-left = lib.mkForce [
      "custom/launcher"
      "hyprland/workspaces"
      "hyprland/window"
      "custom/playing"
    ];
    modules-center = lib.mkForce ["custom/weather" "clock"];
    modules-right = lib.mkForce (
      ["cffi/panel-hover" "custom/privacy" "group/background"]
      ++ lib.optional osConfig.services.tailscale.enable "custom/tailscale"
      ++ ["custom/notifications" "pulseaudio" "custom/airpods" "bluetooth" "network" "custom/stats" "custom/control" "battery"]
    );

    "cffi/panel-hover".module_path = toString hover;
    "hyprland/window" = {
      format = "{class}";
      max-length = 22;
      tooltip = false;
      separate-outputs = true;
      rewrite = {
        "^io[.]github[.]kaii_lb[.]Overskride$" = "Bluetooth";
        "^(me[.]kavishdevar[.])?librepods$" = "AirPods";
        "^nm-connection-editor$" = "Wi-Fi";
        "^pavucontrol$" = "Sound";
        "^firefox$" = "Firefox";
        "^com[.]mitchellh[.]ghostty$" = "Ghostty";
        "^brave-app[.]fastmail[.]com__-Default$" = "Fastmail";
        "^brave-browser$" = "Brave";
        "^com[.]anthropic[.]Claude$" = "Claude";
        "^Chatgpt$" = "ChatGPT";
        "^hermes$" = "Hermes";
        "^discord$" = "Discord";
        "^1password$" = "1Password";
        "^kitty$" = "Kitty";
        "^org[.]gnome[.]Nautilus$" = "Files";
        "^io[.]missioncenter[.]MissionCenter$" = "Mission Center";
        "^code$" = "VS Code";
        "^slack$" = "Slack";
        "^spotify$" = "Spotify";
        "^obsidian$" = "Obsidian";
      };
    };
    "custom/stats" = popup "monitor" // {
      format = "";
      on-click-right = "missioncenter";
    };
    "custom/playing" = popup "playing" // {
      exec = status "playing";
      interval = 2;
      return-type = "json";
      hide-empty-text = true;
      on-click-right = "playerctl play-pause";
    };
    "custom/weather" = popup "weather" // {
      exec = status "weather";
      interval = 300;
      signal = 9;
      return-type = "json";
    };
    "custom/control" = popup "control" // {
      exec = status "control";
      interval = 5;
      signal = 10;
      return-type = "json";
      on-click-right = "wlogout";
    };
    "custom/privacy" = {
      exec = status "privacy";
      return-type = "json";
      restart-interval = 2;
      hide-empty-text = true;
      on-click = "pavucontrol";
      exec-on-event = false;
    };
    "group/background" = drawer false ["custom/tray-toggle" "tray"];
    "custom/tray-toggle" = {
      format = "";
      tooltip = false;
    };
    tray.icon-size = lib.mkForce 17;
    clock = {
      format = lib.mkForce "<span foreground='#b0b6ce'>{0:%a, %b %e}</span>  <span foreground='#55566e'>│</span>  {0:%H:%M}";
      tooltip = lib.mkForce false;
      on-click = "${lib.getExe panel} calendar";
      on-click-right = "gnome-calendar";
    };
    "custom/notifications" = {
      format = lib.mkForce "󰂚";
      tooltip = false;
    };
    "custom/tailscale" = lib.mkIf osConfig.services.tailscale.enable {
      tooltip = false;
      on-click = lib.mkForce "${lib.getExe panel} tailscale";
    };
    pulseaudio = {
      tooltip = lib.mkForce false;
      on-click = lib.mkForce "${lib.getExe panel} volume";
      on-click-right = "pavucontrol";
      format = lib.mkForce "{icon}";
      format-muted = lib.mkForce "󰖁";
      format-icons.default = lib.mkForce ["" "" ""];
      tooltip-format = "{desc} · {volume}%";
      tooltip-format-muted = "Muted · {volume}%";
    };
    bluetooth = {
      tooltip = lib.mkForce false;
      format = "";
      format-off = "󰂲";
      format-disabled = "󰂲";
      format-no-controller = "󰂲";
      format-connected = "󰂱";
      tooltip-format = "Bluetooth · {status}\nClick to scan · Right-click for settings";
      tooltip-format-connected = "Bluetooth · {num_connections} connected\n{device_enumerate}";
      tooltip-format-enumerate-connected = "{device_alias}";
      tooltip-format-enumerate-connected-battery = "{device_alias} · {device_battery_percentage}%";
      on-click = "${lib.getExe panel} bluetooth";
      on-click-right = "${pkgs.overskride}/bin/overskride";
    };
    network = {
      tooltip = lib.mkForce false;
      on-click = lib.mkForce "${lib.getExe panel} wifi";
      on-click-middle = lib.getExe pkgs.networkmanager_dmenu;
      on-click-right = lib.mkForce "nm-connection-editor";
      format-wifi = lib.mkForce "";
      format-ethernet = lib.mkForce "󰀂";
      format-linked = lib.mkForce "󰖪";
      format-disconnected = lib.mkForce "󰖪";
      tooltip-format-wifi = "{essid} · {signalStrength}%";
      tooltip-format-disconnected = "Disconnected";
    };
    battery = {
      tooltip = lib.mkForce false;
      on-click = "${lib.getExe panel} battery";
      format-full = lib.mkForce "  {capacity}%";
      format = lib.mkForce "{icon}  {capacity}%";
    };
  };

  programs.waybar.style = lib.mkAfter (design.css ''
    * {
      font-family: "@font@", "@icons@";
      font-weight: 600;
      opacity: 1;
    }
    window#waybar { background: #@base@; color: #@text@; border-bottom: 1px solid #292e40; }
    #custom-launcher {
      padding: 0 14px;
      border-right: 1px solid #353b51;
      margin: 4px 0;
      font-weight: 600;
    }
    #workspaces { padding-left: 12px; }
    #workspaces button.active {
      margin: 6px 0;
      padding: 0 7px;
      min-width: 13px;
      border-radius: 6px;
      background: #2b3854;
      color: #c7daff;
    }
    #window { margin: 0 4px 0 11px; font-size: 14px; }
    #custom-stats, #custom-tray-toggle, #custom-notifications, #bluetooth, #network, #pulseaudio {
      font-size: 16px;
      color: #cdd6f4;
      margin: 0;
      padding: 0 9px;
    }
    #custom-playing, #custom-control, #custom-weather, #custom-privacy {
      margin: 4px 0;
      padding: 0 9px;
      border-radius: 9px;
      font-size: 16px;
      color: #cdd6f4;
    }
    #custom-weather { font-size: 14px; color: #@blue@; margin-right: 5px; }
    #custom-control.awake, #custom-playing { color: #@mint@; }
    #custom-weather.stale { color: #939db9; }
    #custom-playing:hover, #custom-weather:hover, #custom-control:hover { background-color: #2b3854; }
    #clock { font-size: 14px; color: #@text@; padding: 0; }
    #tray { margin: 0; padding: 0 5px; }
    #custom-tailscale {
      background-size: 15px 15px;
      font-size: 14px;
      padding: 0 14px 0 22px;
      margin: 6px 5px 6px 7px;
      border-right: 1px solid #353b51;
    }
    #battery {
      font-size: 14px;
      margin: 6px 0 6px 5px;
      padding: 0 15px 0 14px;
      border-left: 1px solid #353b51;
    }
    tooltip {
      background: #@surface@;
      border: 1px solid #@line@;
      border-radius: @smallRadius@px;
    }
    tooltip label { font-size: 13px; padding: 8px 10px; color: #@text@; font-weight: 500; }
    #custom-notifications, #bluetooth, #network, #pulseaudio, #custom-airpods {
      margin: 4px 0;
      border-radius: 9px;
      min-width: 17px;
      transition: background-color 150ms ease;
    }
    #custom-notifications:hover, #bluetooth:hover, #network:hover, #pulseaudio:hover, #custom-airpods:hover {
      background-color: #2b3854;
    }
    #custom-stats, #custom-tray-toggle { color: #939db9; }
    #battery:hover { background-color: #2b3854; border-radius: 0 9px 9px 0; }
    #battery.charging { color: #@mint@; }
    #bluetooth.off, #bluetooth.disabled { color: #a6adc8; }
    #bluetooth.connected { color: #89b4fa; }
    #battery.warning:not(.charging), #network.disconnected { color: #f38ba8; }
    #custom-stats:hover, #custom-tray-toggle:hover, #custom-notifications:hover,
    #bluetooth:hover, #network:hover, #pulseaudio:hover { color: #89b4fa; }
  '');
}
