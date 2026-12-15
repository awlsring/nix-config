{lib, osConfig, pkgs, ...}: let
  picker = "${lib.getExe pkgs.fuzzel} --anchor=top-right --x-margin=12 --y-margin=6 --width=42 --lines=12 --minimal-lines --line-height=32 --horizontal-pad=14 --vertical-pad=10 --inner-pad=6 --background-color=181825ff --text-color=cdd6f4ff --prompt-color=89b4faff --selection-color=313244ff --selection-text-color=cdd6f4ff --border-color=45475aff --border-radius=10";
  bluetoothMenu = pkgs.writeShellApplication {
    name = "waybar-bluetooth";
    runtimeInputs = [pkgs.bluez pkgs.coreutils pkgs.libnotify pkgs.overskride];
    text = ''
      pick() { ${picker} --dmenu --index --prompt="Bluetooth  "; }
    '' + builtins.readFile ./bluetooth-menu.sh;
  };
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
  imports = [(import ./airpods.nix {inherit picker;})];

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
    height = lib.mkForce 32;
    fixed-center = true;
    modules-left = lib.mkForce [
      "custom/launcher"
      "hyprland/workspaces"
      "hyprland/window"
      "group/stats"
    ];
    modules-right = lib.mkForce (
      ["group/background"]
      ++ lib.optional osConfig.services.tailscale.enable "custom/tailscale"
      ++ ["custom/notifications" "pulseaudio" "custom/airpods" "bluetooth" "network" "battery"]
    );

    "hyprland/window" = {
      format = "{class}";
      max-length = 22;
      tooltip = false;
      separate-outputs = true;
      rewrite = {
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
    "group/stats" = drawer true ["custom/stats" "cpu" "memory" "disk"];
    "custom/stats" = {
      format = "";
      tooltip = false;
    };
    "group/background" = drawer false ["custom/tray-toggle" "tray"];
    "custom/tray-toggle" = {
      format = "";
      tooltip = false;
    };
    tray.icon-size = lib.mkForce 17;
    clock = {
      format = lib.mkForce "<span foreground='#b0b6ce'>{0:%a, %b %e}</span>  <span foreground='#55566e'>│</span>  {0:%H:%M}";
      tooltip = lib.mkForce true;
    };
    "custom/notifications".format = lib.mkForce "󰂚";
    pulseaudio = {
      format = lib.mkForce "{icon}";
      format-muted = lib.mkForce "󰖁";
      format-icons.default = lib.mkForce ["" "" ""];
      tooltip-format = "{desc} · {volume}%";
      tooltip-format-muted = "Muted · {volume}%";
    };
    bluetooth = {
      format = "";
      format-off = "󰂲";
      format-disabled = "󰂲";
      format-no-controller = "󰂲";
      format-connected = "󰂱";
      tooltip-format = "Bluetooth · {status}\nClick for devices · Right-click for settings";
      tooltip-format-connected = "Bluetooth · {num_connections} connected\n{device_enumerate}";
      tooltip-format-enumerate-connected = "{device_alias}";
      tooltip-format-enumerate-connected-battery = "{device_alias} · {device_battery_percentage}%";
      on-click = lib.getExe bluetoothMenu;
      on-click-right = "${pkgs.overskride}/bin/overskride";
    };
    network = {
      on-click = lib.mkForce (lib.getExe pkgs.networkmanager_dmenu);
      on-click-right = lib.mkForce "nm-connection-editor";
      format-wifi = lib.mkForce "";
      format-ethernet = lib.mkForce "󰀂";
      format-linked = lib.mkForce "󰖪";
      format-disconnected = lib.mkForce "󰖪";
      tooltip-format-wifi = "{essid} · {signalStrength}%";
      tooltip-format-disconnected = "Disconnected";
    };
    battery = {
      format-full = lib.mkForce "  {capacity}%";
      format = lib.mkForce "{icon}  {capacity}%";
    };
  };

  programs.waybar.style = lib.mkAfter ''
    * {
      font-family: "Inter", "Symbols Nerd Font Mono";
      font-weight: 600;
      opacity: 1;
    }
    window#waybar { background: #10101b; color: #e3e6fa; }
    #custom-launcher {
      padding: 0 14px;
      border-right: 1px solid #404054;
      margin: 4px 0;
      font-weight: 600;
    }
    #workspaces { padding-left: 12px; }
    #workspaces button.active {
      margin: 5px 0;
      padding: 0 7px;
      min-width: 13px;
      border-radius: 6px;
      background: #353653;
      color: #d1d5ff;
    }
    #window { margin: 0 4px 0 11px; font-size: 14px; }
    #custom-stats, #custom-tray-toggle, #custom-notifications, #bluetooth, #network, #pulseaudio {
      font-size: 16px;
      color: #cdd6f4;
      margin: 0;
      padding: 0 9px;
    }
    #cpu, #memory, #disk {
      font-size: 13px;
      color: #c0c6de;
      padding: 0 9px;
      margin: 0;
    }
    #clock { font-size: 14px; color: #e3e6fa; padding: 0; }
    #tray { margin: 0; padding: 0 5px; }
    #custom-tailscale {
      background-size: 15px 15px;
      font-size: 14px;
      padding: 0 14px 0 22px;
      margin: 6px 5px 6px 7px;
      border-right: 1px solid #404054;
    }
    #battery {
      font-size: 14px;
      margin: 6px 0 6px 5px;
      padding: 0 15px 0 14px;
      border-left: 1px solid #404054;
    }
    #bluetooth.off, #bluetooth.disabled { color: #a6adc8; }
    #bluetooth.connected { color: #89b4fa; }
    #battery.warning:not(.charging), #network.disconnected { color: #f38ba8; }
    #custom-stats:hover, #custom-tray-toggle:hover, #custom-notifications:hover,
    #bluetooth:hover, #network:hover, #pulseaudio:hover { color: #89b4fa; }
  '';
}
