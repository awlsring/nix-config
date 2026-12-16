{pkgs}:
# The pinned Qt frontend provides listening controls. Extend its local CLI
# with a status query so Waybar never needs a second Bluetooth connection.
pkgs.librepods.overrideAttrs (_: {
  version = "0.2.0-unstable-89356c0";
  src = pkgs.fetchFromGitHub {
    owner = "librepods-org";
    repo = "librepods";
    rev = "89356c08cea3db0b6b54792d9329d09a87cc85fa";
    hash = "sha256-R84mSviNoDAh5uQhUKBnsOf850E8fCHvDlWKWCBtZF4=";
  };
  # The global gtk2 style is not a Qt Quick module.
  qtWrapperArgs = [
    "--unset" "QT_QPA_PLATFORMTHEME"
    "--set" "QT_STYLE_OVERRIDE" "Fusion"
    "--set" "QT_QUICK_CONTROLS_STYLE" "Material"
    "--set" "QT_QUICK_CONTROLS_MATERIAL_THEME" "Dark"
  ];
  patches = [./librepods-waybar.patch ./librepods-audio.patch];
})
