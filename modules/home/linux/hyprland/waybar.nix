{
  config,
  pkgs,
  lib,
  inputs,
  osConfig,
  ...
}: let
  tailscaleEnabled = osConfig.services.tailscale.enable;
  picker = import ./picker.nix {inherit pkgs lib;};
  tailnet = pkgs.writeShellApplication {
    name = "waybar-tailnet";
    runtimeInputs = [osConfig.services.tailscale.package pkgs.jq pkgs.libnotify];
    text = ''
      pick() { ${picker} --dmenu --index --prompt="Tailscale  "; }
    '' + builtins.readFile ./tailnet.sh;
  };
  tailscaleIcon = pkgs.writeText "tailscale.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18" fill="#89b4fa">
      <g opacity=".42">
        <circle cx="3" cy="3" r="2.4"/><circle cx="9" cy="3" r="2.4"/><circle cx="15" cy="3" r="2.4"/>
        <circle cx="3" cy="15" r="2.4"/><circle cx="15" cy="15" r="2.4"/>
      </g>
      <circle cx="3" cy="9" r="2.4"/><circle cx="9" cy="9" r="2.4"/><circle cx="15" cy="9" r="2.4"/>
      <circle cx="9" cy="15" r="2.4"/>
    </svg>
  '';
  custom = {
    font = "JetBrainsMono Nerd Font";
    font_size = "15px";
    font_weight = "bold";
    text_color = "#cdd6f4";
    secondary_accent = "89b4fa";
    tertiary_accent = "f5f5f5";
    background = "11111B";
    opacity = "0.98";
  };
in {
  # config = lib.mkIf config.hyprland.enable {
    # Waybar Configuration
    programs.waybar.enable = true;
    programs.waybar.systemd.enable = true;
    programs.waybar.package = pkgs.waybar.overrideAttrs (oa: {
      mesonFlags = (oa.mesonFlags or []) ++ ["-Dexperimental=true"];
    });
    programs.waybar.style = ''

      * {
          border: none;
          border-radius: 0px;
          padding: 0;
          margin: 0;
          min-height: 0px;
          font-family: ${custom.font};
          font-weight: ${custom.font_weight};
          opacity: ${custom.opacity};
      }

      window#waybar {
          background: rgba(17, 17, 27, 0.92);
      }

      #workspaces {
          font-size: 14px;
          padding-left: 15px;

      }
      #workspaces button {
          color: ${custom.text_color};
          padding-left:  6px;
          padding-right: 6px;
      }
      ${lib.optionalString config.aerospace.enable ''
        /* Waybar keeps persistent workspaces visible even with active-only. */
        #workspaces button:not(.active),
        #workspaces button:not(.active) label {
            font-size: 0;
            min-width: 0;
            padding: 0;
            opacity: 0;
        }
      ''}
      #workspaces button.empty {
          color: #6c7086;
      }
      #workspaces button.active {
          color: #b4befe;
      }

      #tray, #pulseaudio, #network, #cpu, #memory, #disk, #clock, #battery {
          font-size: ${custom.font_size};
          color: ${custom.text_color};
      }

      #cpu {
          padding-left: 15px;
          padding-right: 9px;
          margin-left: 7px;
      }
      #memory {
          padding-left: 9px;
          padding-right: 9px;
      }
      #disk {
          padding-left: 9px;
          padding-right: 15px;
      }

      #tray {
          padding: 0 20px;
          margin-left: 7px;
      }

      #pulseaudio {
          padding-left: 15px;
          padding-right: 9px;
          margin-left: 7px;
      }
      #battery {
          padding-left: 9px;
          padding-right: 9px;
      }
      #custom-tailscale {
          background-image: url("file://${tailscaleIcon}");
          background-size: 17px 17px;
          background-repeat: no-repeat;
          background-position: left center;
          margin-left: 7px;
          padding: 0 8px 0 23px;
          font-size: 13px;
          color: #89b4fa;
      }
      #custom-tailscale.offline { color: #a6adc8; }
      #custom-tailscale:hover { color: #cdd6f4; }

      #network {
          padding-left: 9px;
          padding-right: 15px;
      }

      #clock {
          padding-left: 9px;
          padding-right: 15px;
      }

      #custom-launcher {
          font-size: 20px;
          color: #b4befe;
          font-weight: ${custom.font_weight};
          padding-left: 10px;
          padding-right: 15px;
      }
    '';
    programs.waybar.settings.mainBar = {
      position = "top";
      layer = "top";
      height = 5;
      margin-top = 0;
      margin-bottom = 0;
      margin-left = 0;
      margin-right = 0;
      modules-left = [
        "custom/launcher"
        "hyprland/workspaces"
      ];
      modules-center = [
        "clock"
      ];
      modules-right = [
        "tray"
        "cpu"
        "memory"
        "disk"
        "pulseaudio"
        "battery"
        "custom/notifications"
      ] ++ lib.optional tailscaleEnabled "custom/tailscale" ++ [
        "network"
      ];
      "custom/tailscale" = lib.mkIf tailscaleEnabled {
        exec = "${lib.getExe tailnet} status";
        return-type = "json";
        interval = 5;
        escape = true;
        on-click = "${lib.getExe tailnet} menu";
        exec-on-event = true;
      };
      clock = {
        calendar = {
          format = {today = "<span color='#b4befe'><b><u>{}</u></b></span>";};
        };
        format = " {:%H:%M}";
        tooltip = "true";
        tooltip-format = "<big>{:%Y %B}</big>\n<tt><small>{calendar}</small></tt>";
        format-alt = " {:%d/%m}";
      };
      "hyprland/workspaces" = if config.aerospace.enable then {
        active-only = true;
        format = "{name}";
        on-click = "activate";
        disable-scroll = true;
        sort-by = "name";
      } else {
        active-only = false;
        disable-scroll = true;
        format = "{icon}";
        on-click = "activate";
        format-icons = {
          "1" = "󰈹";
          "2" = "";
          "3" = "󰘙";
          "4" = "󰙯";
          "5" = "";
          "6" = "";
          urgent = "";
          default = "";
          sort-by-number = true;
        };
        persistent-workspaces = {
          "1" = [];
          "2" = [];
          "3" = [];
          "4" = [];
          "5" = [];
        };
      };
      memory = {
        format = "󰟜 {}%";
        format-alt = "󰟜 {used} GiB"; # 
        interval = 2;
      };
      cpu = {
        format = "  {usage}%";
        format-alt = "  {avg_frequency} GHz";
        interval = 2;
      };
      disk = {
        # path = "/";
        format = "󰋊 {percentage_used}%";
        interval = 60;
      };
      network = {
        on-click = "nm-connection-editor";
        on-click-right = "overskride";
        format-wifi = "  {signalStrength}%";
        format-ethernet = "󰀂 ";
        tooltip-format = "Connected to {essid} {ifname} via {gwaddr}";
        format-linked = "{ifname} (No IP)";
        format-disconnected = "󰖪 ";
      };
      tray = {
        icon-size = 20;
        spacing = 8;
      };
      pulseaudio = {
        format = "{icon} {volume}%";
        format-muted = "󰖁  {volume}%";
        format-icons = {
          default = [" "];
        };
        scroll-step = 5;
        on-click = "pavucontrol";
      };
      "custom/notifications" = {
        format = "  󰂚  ";
        on-click = "swaync-client -t -sw";
        on-click-right = "swaync-client -d -sw";
        tooltip-format = "Notifications · Right click for Do Not Disturb";
      };
      battery = {
        format = "{icon} {capacity}%";
        format-icons = [" " " " " " " " " "];
        format-charging = " {capacity}%";
        format-full = " {capacity}%";
        format-warning = " {capacity}%";
        interval = 5;
        states = {
          warning = 20;
        };
        format-time = "{H}h{M}m";
        tooltip = true;
        tooltip-format = "{time}";
      };
      "custom/launcher" = {
        format = "";
        on-click = "vicinae toggle";
        on-click-right = "wlogout";
        tooltip = "false";
      };
    };
  # };
}
