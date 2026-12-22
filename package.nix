{
  pkgs,
  craneLib,
  devChecks,
}:
let
  manifest = builtins.fromTOML (builtins.readFile ./Cargo.toml);
  common = {
    strictDeps = true;
    cargoExtraArgs = "--locked";
    pname = manifest.package.name;
    inherit (manifest.package) version;
    meta.mainProgram = manifest.package.name;
    src = pkgs.lib.fileset.toSource {
      root = ./.;
      fileset = pkgs.lib.fileset.unions [
        ./Cargo.toml
        ./Cargo.lock
        ./tests
        ./src
        ./config.example.yaml
      ];
    };
    nativeBuildInputs = with pkgs; [
      cmake
      git
      go
      perl
      pkg-config
      rustPlatform.bindgenHook
      makeWrapper
    ];
    buildInputs = [
      pkgs.sqlite
      pkgs.zstd
    ];
    env.SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  };
  args = common // {
    doInstallCargoArtifacts = false;
    cargoArtifacts = craneLib.buildDepsOnly (common // { doCheck = false; });
  };
  checkArgs = devChecks common;
  package = craneLib.buildPackage (
    args
    // {
      doCheck = false;
      passthru.checks = {
        format = craneLib.cargoFmt { inherit (common) src pname version; };
        clippy = craneLib.cargoClippy (
          checkArgs // { cargoClippyExtraArgs = "--all-targets -- -D warnings"; }
        );
        tests = craneLib.cargoTest checkArgs;
      };
      postInstall = ''
        wrapProgram "$out/bin/bilibili-live-helper" --set SSL_CERT_FILE "$SSL_CERT_FILE"
      '';
    }
  );
in
package
