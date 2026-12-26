{
  pkgs,
  craneLib,
  rustDeps,
}:
let
  manifest = builtins.fromTOML (builtins.readFile ./Cargo.toml);
  fs = pkgs.lib.fileset;
  sources = fs.unions [
    ./Cargo.toml
    ./Cargo.lock
    ./src
  ];
  common = {
    strictDeps = true;
    cargoExtraArgs = "--locked";
    pname = manifest.package.name;
    inherit (manifest.package) version;
    meta.mainProgram = manifest.package.name;
    src = fs.toSource {
      root = ./.;
      fileset = sources;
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
  deps = rustDeps { inherit common; };
  checkArgs = deps.checkArgs // {
    src = fs.toSource {
      root = ./.;
      fileset = fs.unions [
        sources
        ./tests
        ./config.example.yaml
      ];
    };
  };
  package = craneLib.buildPackage (
    deps.releaseArgs
    // {
      postInstall = ''
        wrapProgram "$out/bin/bilibili-live-helper" --set SSL_CERT_FILE "$SSL_CERT_FILE"
      '';
    }
  );
in
{
  inherit (deps) cache;
  packages.default = package;
  nixosModules.default = import ./module.nix { inherit package; };
  checks = {
    format = craneLib.cargoFmt { inherit (checkArgs) src pname version; };
    clippy = craneLib.cargoClippy (
      checkArgs // { cargoClippyExtraArgs = "--all-targets -- -D warnings"; }
    );
    tests = craneLib.cargoTest checkArgs;
  };
  devShells.default = craneLib.devShell {
    inputsFrom = [ package ];
    packages = [ pkgs.nixfmt ];
  };
}
