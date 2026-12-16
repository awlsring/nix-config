{
  config,
  lib,
  pkgs,
  wallpaper,
  ...
}: let
  d = import ./design.nix {inherit lib;};
  rgba = color: alpha: "rgba(${d.rgb color}, ${alpha})";
  battery = pkgs.writeShellScript "lock-battery" ''
    for bat in /sys/class/power_supply/BAT*; do
      [[ -r "$bat/capacity" ]] || continue
      state=$(<"$bat/status")
      printf '%s%%  ·  %s' "$(<"$bat/capacity")" "$state"
      break
    done
  '';
  caption = text: size: position: valign: {
    inherit text position valign;
    halign = "center";
    font_family = d.font;
    font_size = size;
    color = "rgb(${d.text})";
    shadow_passes = 2;
  };
  # wlogout takes logical pixel margins. Fit one row to the focused output.
  power = pkgs.writeShellApplication {
    name = "wlogout";
    runtimeInputs = [pkgs.hyprland pkgs.jq];
    text = ''
      read -r width height < <(hyprctl monitors -j | jq -r '
        .[] | select(.focused) |
        .scale as $scale | (if .transform % 2 == 1 then [.height,.width] else [.width,.height] end)
        | map(. / $scale | floor) | @tsv')
      x=$((width > 680 ? (width - 680) / 2 : 10))
      y=$((height > 160 ? (height - 136) / 2 : 10))
      exec ${pkgs.wlogout}/bin/wlogout -n -b 5 -c ${toString d.gap} -L "$x" -R "$x" -T "$y" -B "$y" "$@"
    '';
  };
in {
  systemd.user.services.avizo.Unit.X-Restart-Triggers = [config.xdg.configFile."avizo/config.ini".source];
  services.avizo.settings.default = {
    time = 1.1;
    width = 244;
    height = 104;
    padding = 14;
    y-offset = 0.89;
    border-radius = d.radius;
    border-width = 1;
    block-height = 6;
    block-spacing = 1;
    block-count = 36;
    fade-in = 0.09;
    fade-out = d.motion / 1000.0;
    background = rgba d.surface "0.95";
    border-color = rgba d.line "1.0";
    bar-fg-color = rgba d.mint "1.0";
    bar-bg-color = rgba d.line "1.0";
  };
  programs.hyprlock.settings = {
    # Preserve the existing PAM and fingerprint configuration.
    background = lib.mkForce [
      {
        path = toString wallpaper;
        blur_passes = 3;
        blur_size = 8;
        brightness = 0.55;
        color = "rgb(${d.base})";
      }
    ];
    shape = lib.mkForce [];
    label = lib.mkForce [
      ((caption "$TIME" 88 "0, -80" "top") // {font_family = "${d.font} SemiBold";})
      (caption "cmd[update:60000] date '+%A, %B %-d'" 18 "0, -226" "top")
      (caption "cmd[update:30000] ${battery}" 12 "0, 36" "bottom")
      ((caption "$FPRINTPROMPT" 13 "0, 165" "bottom") // {color = "rgb(${d.mint})";})
    ];
    input-field = lib.mkForce [
      {
        size = "300, 50";
        halign = "center";
        valign = "bottom";
        position = "0, 94";
        rounding = d.radius;
        outline_thickness = 1;
        dots_spacing = 0.35;
        font_family = d.font;
        font_color = "rgb(${d.text})";
        outer_color = "rgb(${d.line})";
        inner_color = "rgba(${d.surface}ee)";
        check_color = "rgb(${d.mint})";
        fail_color = "rgb(${d.coral})";
        capslock_color = "rgb(${d.amber})";
        bothlock_color = "rgb(${d.amber})";
        fade_on_empty = false;
        placeholder_text = "Password";
      }
    ];
  };
  programs.wlogout = {
    package = power;
    style =
      d.css ''
        window { background: rgba(8, 10, 18, 0.58); }
        button {
          background: #@surface@ center 34% / 36px no-repeat;
          color: #@text@;
          font: 600 14px "@font@";
          border: 1px solid #@line@;
          border-radius: @radius@px;
          margin: 3px;
          padding: 0 0 15px;
          box-shadow: none;
          outline: none;
          transition: background-color @motion@ms, border-color @motion@ms;
        }
        button:hover, button:focus { background-color: #@hover@; border-color: #@mint@; }
        #shutdown:hover, #shutdown:focus { border-color: #@coral@; color: #@coral@; }
      ''
      + lib.concatMapStringsSep "\n" (
        item: "#${item.label} { background-image: url('${pkgs.wlogout}/share/wlogout/icons/${item.label}.png'); }"
      )
      config.programs.wlogout.layout;
  };
  programs.vicinae = {
    settings = {
      theme.dark.name = "ched";
      theme.light.name = "ched";
      font.normal = {
        family = d.font;
        size = 11;
      };
      launcher_window = {
        opacity = 0.98;
        compact_mode.enabled = true;
        client_side_decorations = {
          rounding = d.radius;
          shadow_size = d.shadow;
        };
      };
    };
    themes.ched = {
      meta = {
        name = "Ched";
        description = "Midnight surfaces with mint and blue accents";
        variant = "dark";
        inherits = "vicinae-dark";
      };
      colors = {
        core = {
          accent = "#${d.mint}";
          accent_foreground = "#${d.base}";
          background = "#${d.surface}";
          secondary_background = "#${d.raised}";
          foreground = "#${d.text}";
          border = "#${d.line}";
        };
        text = {
          muted = "#${d.muted}";
          danger = "#${d.coral}";
          success = "#${d.mint}";
        };
        list.item.selection = {
          background = "#${d.hover}";
          foreground = "#${d.text}";
        };
        input.border_focus = "#${d.blue}";
      };
    };
  };
  wayland.windowManager.hyprland.settings = {
    general."col.active_border" = lib.mkForce "rgb(${d.mint}) rgb(${d.blue}) 45deg";
    decoration = {
      rounding = lib.mkForce d.smallRadius;
      shadow = {
        range = lib.mkForce d.shadow;
        color = lib.mkForce "rgba(080a1266)";
        offset = lib.mkForce "0 5";
      };
    };
    plugin.hyprbars = {
      bar_color = lib.mkForce "rgb(${d.raised})";
      "col.text" = lib.mkForce "rgb(${d.text})";
      bar_height = lib.mkForce 30;
      bar_text_size = lib.mkForce 12;
    };
    animations.animation = lib.mkForce [
      "windowsIn, 1, 2, easeOutCubic, popin 96%"
      "windowsOut, 1, 1.5, fluent_decel, popin 98%"
      "windowsMove, 1, 2, fluent_decel"
      "fade, 1, 1.6, fade_curve"
      "border, 1, 2, easeOutCubic"
      "workspaces, 1, 2.5, easeOutCubic, slidefade 12%"
    ];
  };
}
