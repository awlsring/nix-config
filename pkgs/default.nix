{
  pkgs ? import <nixpkgs> {},
  system ? pkgs.stdenv.hostPlatform.system,
  ...
}:
{
  # Nix scripts
  nix-rebuild = pkgs.callPackage ./nix-rebuild {};
}
// (
  if system == "x86_64-linux"
  then {
    # Keep Ched's CLI bootstrappable independently of the system rebuild.
    codex-bin = pkgs.stdenvNoCC.mkDerivation rec {
      pname = "codex-bin";
      version = "0.177.4";
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@openai/codex/-/codex-${version}-linux-x64.tgz";
        hash = "sha256-WeGjnCb++nncdXqqoL3LVBbWiwyyfw+BC2P2U8NwkYI=";
      };

      dontStrip = true;
      installPhase = ''
        runHook preInstall
        mkdir -p "$out"
        cp -r vendor/x86_64-unknown-linux-musl/. "$out/"
        runHook postInstall
      '';

      doInstallCheck = true;
      installCheckPhase = ''
        "$out/bin/codex" --version | grep -Fx "codex-cli ${version}"
      '';
      meta.mainProgram = "codex";
    };
  }
  else {}
)
