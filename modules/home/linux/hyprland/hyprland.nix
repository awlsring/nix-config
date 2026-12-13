{pkgs, ...}: {
  home.packages = with pkgs; [
    grimblast
    grim
    slurp
    swappy
    wf-recorder
    wl-clipboard
    playerctl
    hyprpicker
    libnotify
    networkmanagerapplet
    nautilus
    mission-center
    localsend
    glib
    wayland
    direnv
    jq
    psmisc
    nerd-fonts.jetbrains-mono
  ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "inode/directory" = ["org.gnome.Nautilus.desktop"];
      "x-scheme-handler/http" = ["firefox.desktop"];
      "x-scheme-handler/https" = ["firefox.desktop"];
    };
  };

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "hyprlang";
    package = null;
    portalPackage = null;
    xwayland.enable = true;
    systemd.enable = false;
  };
}
