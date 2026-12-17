{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  home-manager,
  linuxModules,
  wallpapers,
  ...
}: let
  username = "awlsring";
  wallpaper = wallpapers.deer-sunset;

  # Ched's GTK2 widget style is not a Qt Quick module. Keep the override
  # local to the OpenCloud GUI and leave opencloudcmd unchanged.
  opencloud = pkgs.symlinkJoin {
    name = "opencloud-desktop-ched";
    paths = [pkgs.opencloud-desktop];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram "$out/bin/opencloud" \
        --unset QT_QPA_PLATFORMTHEME \
        --set QT_STYLE_OVERRIDE Fusion \
        --set QT_QUICK_CONTROLS_STYLE Fusion
    '';
  };
in {
  imports = [
    linuxModules.system
    home-manager.nixosModules.home-manager
    ./hardware-configuration.nix
    ./nas.nix
    # ./bluetooth.nix
    # ./bootloader.nix
    # ./display-manager.nix
    # ./fingerprint.nix
    # ./graphics.nix
    # ./hyprland.nix
    # ./location.nix
    # ./nix.nix
    # ./screen.nix
    # ./services.nix
    # ./sounds.nix
    ./sleep.nix
    # ./terminal.nix
    ./theme.nix
    # ./time.nix
    # ./user.nix
    # ./virtualization.nix
    # ./zen-kernel.nix
  ];

  fonts = {
    packages = with pkgs; [inter geist-font jetbrains-mono nerd-fonts.symbols-only];
    fontconfig.defaultFonts = {
      sansSerif = lib.mkForce ["Inter" "Symbols Nerd Font Mono"];
      serif = lib.mkForce ["DejaVu Serif"];
      monospace = lib.mkForce ["JetBrains Mono" "Symbols Nerd Font Mono"];
    };
  };

  security.tpm2.enable = true;
  # Sign in and manage tailnet preferences locally with the Tailscale CLI.
  services.tailscale.enable = true;

  # Only seed the setup wizard. The desktop client owns account and sync state.
  environment.systemPackages = [opencloud];
  environment.etc."OpenCloud/OpenCloud.conf".text = ''
    [Wizard]
    ServerUrl=https://drive.us-drig-1.drigs.org
  '';

  machine = {
    username = username;
    hostname = "ched";
    class = "laptop";
  };

  # Fn is handled by the embedded controller before events reach Hyprland.
  systemd.services.ched-keyboard = let
    keyboard = "${pkgs.python3}/bin/python3 ${./keyboard.py}";
  in {
    description = "Swap built-in Fn and left Alt on Ched";
    wantedBy = ["multi-user.target"];
    after = ["systemd-modules-load.service"];
    unitConfig.ConditionPathExists = "/sys/class/dmi/id/board_name";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecCondition = "${pkgs.gnugrep}/bin/grep -qx FRANMGCP07 /sys/class/dmi/id/board_name";
      ExecStart = "${keyboard} apply";
      ExecReload = "${keyboard} apply";
      ExecStop = "${keyboard} restore";
      Restart = "on-failure";
      RestartSec = "2s";
    };
  };

  # Hibernation can reset the EC while systemd restores the active oneshot.
  # Reload checks the matrix without first restoring the factory mapping.
  powerManagement.resumeCommands = ''
    if ${pkgs.systemd}/bin/systemctl is-active --quiet ched-keyboard.service; then
      ${pkgs.systemd}/bin/systemctl reload ched-keyboard.service
    fi
  '';

  environments.hyprland.enable = true;
  # Ched's Goodix 27c6:609c matches enrolled prints with native libfprint.
  services.fprintd.tod.enable = lib.mkForce false;
  # Hyprlock talks to fprintd directly while PAM handles passwords.
  security.pam.services.hyprlock.fprintAuth = false;
  # The desktop app requires the NixOS setgid wrapper for CLI integration.
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [username];
  };

  stylixed = {
    enable = false;
    wallpaper = wallpaper;
  };

  home-manager = {
    useUserPackages = true;
    extraSpecialArgs = {inherit inputs outputs username linuxModules wallpaper;};
    users.${username} = import ./home.nix;
    backupFileExtension = "hm-bak";
  };
}
