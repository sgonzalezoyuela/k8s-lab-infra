{
  description = "Talos cluster k8s4";

  # Pin nixpkgs at a revision that ships the talosctl matching `talosVersion`
  # below (this one: talosctl 1.14.7, kubectl 1.37.3). Bump the rev and the
  # pins in lockstep when upgrading; see tools/docs/INIT-CLUSTER.md,
  # "Upgrading Talos and Kubernetes in place".
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/aa994752b26810444f71141fd14eb427c0748824";

  # The shared monorepo library lives two levels up. Using `path:` keeps the
  # dependency local without copying lock state. If `tools/` is later split into
  # its own repo, change this to a `github:` URL.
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
      clusterName = "k8s4";
      talosVersion = "v1.14.7";
      metalLBRange = "10.4.200.0/24";
      kubernetesVersion = "1.37.4";
      # Repo schematic (tools/talos/schematic.yaml) on the metal installer,
      # as installed on the nodes. Keep the tag equal to talosVersion.
      talosInstallerImage = "factory.talos.dev/metal-installer/53513e54bb39202f35694412577a6bc53d484744d35a126e5d42ef34785c0d83:v1.14.7";
      # talosConfigContract stays at its default (v1.13.0): the cluster was
      # created with the v1alpha1 machine-config layout and keeps it.
    };
  };
}
