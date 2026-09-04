machine:
  network:
    hostname: ${WK0_HOSTNAME}
    nameservers:
      - ${NETWORK_DNS}
    interfaces:
      - deviceSelector:
          physical: true
        addresses:
          - ${WK0_IP}/${NETWORK_CIDR}
        routes:
          # On-link route to the gateway. See cp.yaml.tpl for full rationale:
          # required when the gateway is not in the node's subnet; harmless
          # when it is. Talos treats a route with no `gateway` as scope=link.
          - network: ${NETWORK_GATEWAY}/32
          - network: 0.0.0.0/0
            gateway: ${NETWORK_GATEWAY}
  kubelet:
    # Bind the user-volume mountpoint (see UserVolumeConfig below) from the
    # host into the kubelet container at the same path so
    # rancher/local-path-provisioner helper pods (hostPath-backed) see real
    # host filesystem state. rshared propagation is the standard "this is a
    # real host mount" idiom; it lets any sub-mounts the provisioner might
    # create later propagate in both directions between host and kubelet
    # container. The path must match the nodePathMap entry in
    # tools/cluster/local-path-provisioner/kustomization.yaml.
    extraMounts:
      - destination: /var/mnt/local-path-provisioner
        type: bind
        source: /var/mnt/local-path-provisioner
        options:
          - bind
          - rshared
          - rw
  install:
    disk: /dev/sda
---
# Provision the worker's second disk (scsi1 -> /dev/sdb, attached by
# tools/infra) as a Talos user volume backing local-path-provisioner PVs.
# Talos partitions the disk on apply (no reboot needed for a blank disk) and
# mounts it at /var/mnt/local-path-provisioner — keeping PVC data off the
# 30GB OS disk, whose EPHEMERAL partition otherwise absorbs all PV writes
# and trips the kubelet's disk-pressure eviction threshold.
#
# Ordering on existing clusters: apply this machine config BEFORE
# re-installing local-path-provisioner with the matching nodePathMap path,
# or new PVs would land on a mountpoint that does not exist yet.
apiVersion: v1alpha1
kind: UserVolumeConfig
name: local-path-provisioner
provisioning:
  diskSelector:
    # The OS disk (sda) is excluded by !system_disk; the CD-ROM drives are
    # ata transport. This leaves exactly the storage disk (sdb).
    match: disk.transport == "virtio" && !system_disk
  minSize: 100GB
  grow: true # take the whole disk
filesystem:
  type: xfs
