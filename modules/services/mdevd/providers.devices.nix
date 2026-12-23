{
  config,
  lib,
  pkgs,
  ...
}:
let
  gidOf = name: toString config.ids.gids.${name};

  # Rules for the special standalone devices to be created at boot.
  specialRules =
    let
      tty = gidOf "tty";
    in
    ''
      null      0:0 666
      zero      0:0 666
      full      0:0 666
      random    0:0 444
      urandom   0:0 444
      hwrandom  0:0 444

      ptmx        0:${tty} 666
      pty.*       0:${tty} 660
      tty         0:${tty} 666
      tty[0-9]+   0:${tty} 660

      vcsa[0-9]*  0:${tty} 660
      ttyS[0-9]*  0:${gidOf "uucp"} 660

      snd/.*      0:${gidOf "audio"} 660

      dri/.*      0:${gidOf "video"} 660
      video[0-9]+ 0:${gidOf "video"} 660
    '';

  # Insert modules for devices with a modalias.
  # Use @ prefix to run via /bin/sh on add events.
  modaliasRule = ''-$MODALIAS=.* 0:0 660 @${lib.getExe' pkgs.kmod "modprobe"} -q "$MODALIAS"'';

  # We need symlinks in /dev/disk/{by-id,by-label,by-uuid,by-partlabel,by-partuuid}
  # so we run this script for block device events.
  # Requires blkid from util-linux be on $PATH.
  #
  # Note: The by-id symlinks just use the device name as a placeholder.
  # Real unique IDs would require querying device serial numbers, etc.
  devDiskScript = pkgs.writeScript "mdevd-disk.sh" ''
    #!/bin/sh
    case "$ACTION" in
      add)
        # Create by-id symlink (using device name as placeholder ID)
        mkdir -p /dev/disk/by-id
        ln -sf "../../$MDEV" "/dev/disk/by-id/$MDEV"

        # Create by-label, by-uuid, by-partlabel and by-partuuid symlinks from blkid output
        blkid --output export "/dev/$MDEV" 2>/dev/null | while IFS='=' read -r key value; do
          case "$key" in
            LABEL)
              mkdir -p /dev/disk/by-label
              ln -sf "../../$MDEV" "/dev/disk/by-label/$value"
              ;;
            UUID)
              mkdir -p /dev/disk/by-uuid
              ln -sf "../../$MDEV" "/dev/disk/by-uuid/$value"
              ;;
            PARTLABEL)
              mkdir -p /dev/disk/by-partlabel
              ln -sf "../../$MDEV" "/dev/disk/by-partlabel/$value"
              ;;
            PARTUUID)
              mkdir -p /dev/disk/by-partuuid
              ln -sf "../../$MDEV" "/dev/disk/by-partuuid/$value"
              ;;
          esac
        done
        ;;
      remove)
        # Remove symlinks pointing to this device.
        # We scan directories instead of calling blkid since the device may already be gone.
        #
        # Guard against a fast remove+add reorder
        for dir in /dev/disk/by-id /dev/disk/by-label /dev/disk/by-uuid /dev/disk/by-partlabel /dev/disk/by-partuuid; do
          [ -d "$dir" ] || continue
          for link in "$dir"/*; do
            [ -L "$link" ] || continue
            target=$(readlink "$link")
            case "$target" in
             "../../$MDEV")
                [ -e "/dev/$MDEV" ] && continue
                rm -f "$link"
                ;;
            esac
          done
        done
        ;;
    esac
  '';

  # Use * prefix to run via /bin/sh on any action (add/remove).
  devDiskRule = "-SUBSYSTEM=block;.* 0:${gidOf "disk"} 660 *${devDiskScript}";
in
{
  options.providers.devices = {
    backend = lib.mkOption {
      type = lib.types.enum [ "mdevd" ];
    };
  };

  config = lib.mkIf (config.providers.devices.backend == "mdevd") {
    providers.devices = {
      family = "mdev";
      conditions.settled = "run/coldplug/success";
      mdev.rules = lib.mkMerge [
        # fallthrough rules at the top
        (lib.mkOrder 250 modaliasRule)
        (lib.mkBefore devDiskRule)
        specialRules
      ];
      initrd.mdev.rules = lib.concatLines [
        modaliasRule
        specialRules
        devDiskRule
      ];
      libudev.package = lib.mkDefault pkgs.libudev-zero;
      libudev.package32 = lib.mkDefault pkgs.pkgsi686Linux.libudev-zero;
    };

    boot.initrd.contents = [
      {
        source = devDiskScript;
        target = "/etc/mdevd-disk.sh";
      }
    ];
  };
}
