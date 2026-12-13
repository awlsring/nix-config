# Repackage the publishers' amd64 Debian builds, retaining their URL handlers,
# icons and bundled helpers. Keep the user-namespace sandbox enabled.
{pkgs}: let
  package = {
    pname,
    version,
    repository,
    sha256,
  }:
    pkgs.stdenvNoCC.mkDerivation {
      inherit pname version;
      src = pkgs.fetchurl {
        url = "${repository}/pool/main/c/${pname}/${pname}_${version}_amd64.deb";
        inherit sha256;
      };
      nativeBuildInputs = with pkgs; [dpkg autoPatchelfHook makeWrapper];
      buildInputs = with pkgs; [
        stdenv.cc.cc.lib
        alsa-lib
        atk
        at-spi2-core
        cairo
        cups
        dbus
        expat
        glib
        gtk3
        libdrm
        libglvnd
        libnotify
        libsecret
        libseccomp
        libcap_ng
        libusb1
        libxkbcommon
        mesa
        nspr
        nss
        openssl
        pango
        pipewire
        systemd
        tpm2-tss
        util-linux
        libx11
        libxcb
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxrandr
        libxtst
        libxkbfile
        libxshmfence
        libxscrnsaver
        libxi
        libxrender
      ];
      runtimeDependencies = with pkgs; [libGL wayland libsecret libxkbcommon];
      dontStrip = true;
      dontWrapQtApps = true;
      # Nix store paths cannot carry setuid bits. Chromium uses user namespaces.
      unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -xf - --exclude=./usr/lib/claude-desktop/chrome-sandbox";
      installPhase = ''
        mkdir -p "$out"
        cp -r usr/{bin,share,lib} "$out/"
        # Use GTK on this desktop. The optional Qt theme shims link two Qt versions.
        rm -f "$out/lib/${pname}"/libqt{5,6}_shim.so
        wrapProgram "$out/bin/${pname}" --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.coreutils pkgs.xdg-utils pkgs.glib]}
      '';
      meta = {
        platforms = ["x86_64-linux"];
        mainProgram = pname;
        license = pkgs.lib.licenses.unfree;
      };
    };
in [
  (package {
    pname = "chatgpt";
    version = "26.1209.41427";
    repository = "https://persistent.oaistatic.com/codex-app-prod/linux/deb";
    sha256 = "f5b16493f6d9e5c5553ef8896b33df0e26f8101162660b7598280be5c9f82950";
  })
  (package {
    pname = "claude-desktop";
    version = "19.9903.1";
    repository = "https://downloads.claude.ai/claude-desktop/apt/stable";
    sha256 = "8b615bee7356063648abccaf8e8213bfd0bea095f57fb25415d0ab207a333ae3";
  })
]
