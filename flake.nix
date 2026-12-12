{
  description = "bilibili-live-helper";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable-small";

  inputs.crane.url = "github:ipetkov/crane/v0.24.0";
  outputs =
    { crane, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      healthProbe = pkgs.writeShellScript "vigil-live-helper-probe" ''
        set -o pipefail
        degraded=$(
          ${pkgs.lib.getExe pkgs.curl} -fsS --max-time 5 "$1" |
          ${pkgs.lib.getExe pkgs.jq} -r 'select(.ok == true and (.degraded | type) == "boolean") | .degraded'
        ) || exit 2
        case "$degraded" in
          false) exit 0 ;;
          true) exit 1 ;;
          *) exit 2 ;;
        esac
      '';
      package = import ./package.nix {
        inherit pkgs;
        craneLib = crane.mkLib pkgs;
      };
    in
    {
      packages.${system}.default = package;
      nixosModules.default = import ./module.nix { inherit package healthProbe; };
      checks.${system} = package.checks // {
        inherit package;
        probe = pkgs.runCommand "health-probe-tests" { } ''
          check() {
            echo "$1" > fixture
            result=0
            ${healthProbe} "file://$PWD/fixture" || result=$?
            test "$result" = "$2"
          }
          check '{"ok":true,"degraded":false}' 0
          check '{"ok":true,"degraded":true}' 1
          check '{"ok":false,"degraded":false}' 2
          check '{}' 2
          check invalid 2
          touch "$out"
        '';
      };
      devShells.${system}.default = pkgs.mkShell {
        inputsFrom = [ package ];
        packages = with pkgs; [
          cargo
          rustc
          rustfmt
          clippy
          nixfmt
        ];

      };
      formatter.${system} = pkgs.writeShellApplication {
        name = "format-bilibili-live-helper";
        runtimeInputs = with pkgs; [
          cargo
          nixfmt
          rustfmt
        ];
        text = ''
          nixfmt flake.nix package.nix module.nix
          cargo fmt
        '';
      };
    };
}
