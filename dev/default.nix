{ inputs, ... }:
{
  imports = [
    inputs.nix-unit.modules.flake.default
    inputs.treefmt-nix.flakeModule
  ];

  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    {
      treefmt.imports = [ ./treefmt.nix ];
      devShells.default = pkgs.callPackage ./shell.nix {
        treefmtShell = config.treefmt.build.devShell;
      };
      checks = import ./checks.nix { inherit pkgs; };
      nix-unit = {
        package = pkgs.nix-unit;
        inputs = builtins.intersectAttrs (import ../flake.nix).inputs inputs;
        allowNetwork = true;
        enableSystemAgnostic = false;
        tests = {
          unit = import ../tests/unit { inherit (inputs) nixpkgs; };
          integration = import ../tests/integration {
            inherit (inputs) flake-parts nixpkgs self;
            inherit system;
          };
        };
      };
    };
}
