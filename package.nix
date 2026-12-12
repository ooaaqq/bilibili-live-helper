{ pkgs, craneLib }:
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
    nativeCheckInputs = [
      pkgs.clippy
      pkgs.rustfmt
    ];
    preCheck = ''
      cargo fmt --all --check
      cargo clippy --offline --locked --release --all-targets -- -D warnings
    '';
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
  package = craneLib.buildPackage (
    common
    // {
      cargoArtifacts = craneLib.buildDepsOnly (builtins.removeAttrs common [ "preCheck" ]);
      postInstall = ''
        wrapProgram "$out/bin/bilibili-live-helper" --set SSL_CERT_FILE "$SSL_CERT_FILE"
      '';
    }
  );
in
package
