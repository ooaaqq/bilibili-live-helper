{ pkgs }:
let
  manifest = builtins.fromTOML (builtins.readFile ./Cargo.toml);
in
pkgs.rustPlatform.buildRustPackage (final: {
  pname = manifest.package.name;
  inherit (manifest.package) version;
  meta.mainProgram = final.pname;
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
  cargoLock.lockFile = ./Cargo.lock;
  nativeCheckInputs = [
    pkgs.clippy
    pkgs.rustfmt
  ];
  preCheck = ''
    cargo fmt --all --check
    cargo clippy --offline --locked --release --target ${pkgs.stdenv.hostPlatform.rust.rustcTarget} --all-targets -- -D warnings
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
  buildInputs = [ pkgs.sqlite pkgs.zstd ];
  env.SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  postInstall = ''
    wrapProgram "$out/bin/bilibili-live-helper" --set SSL_CERT_FILE "$SSL_CERT_FILE"
  '';
})
