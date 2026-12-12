{
  description = "bilibili-live-helper";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable-small";

  inputs.crane.url = "github:ipetkov/crane/v0.24.0";
  outputs =
    { crane, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      package = import ./package.nix {
        inherit pkgs;
        craneLib = crane.mkLib pkgs;
      };
    in
    {
      packages.${system}.default = package;
      nixosModules.default = import ./module.nix { inherit package; };
      checks.${system} = package.checks // {
        inherit package;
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
