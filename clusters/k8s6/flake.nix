{
  description = "Talos cluster k8s6";

  # Pin nixpkgs to a revision that ships the talosctl version this cluster
  # targets. Bump this rev (and `talosVersion` below) in lockstep when
  # upgrading Talos. Find a suitable rev with:
  #   nix flake metadata github:NixOS/nixpkgs/<channel>
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/70ce234312134a463ba7728e94da2486a1d237ac";

  # Shared monorepo library lives two levels up.
  inputs.monorepo.url = "path:../..";

  outputs = {
    self,
    nixpkgs,
    monorepo,
    ...
  }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
    };
  in {
    devShells.${system}.default = monorepo.lib.${system}.mkClusterShell {
      inherit pkgs;
      clusterName = "k8s6";
      talosVersion = "v1.13.8";
      metalLBRange = "10.5.200.0/24";
    };
  };
}
