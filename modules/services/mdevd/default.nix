{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib)
    mkIf
    mkOption
    types
    ;

  gidOf = name: toString config.ids.gids.${name};

  cfg = config.services.mdevd;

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
  options.services.mdevd = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [mdevd](${pkgs.mdevd.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.mdevd;
      defaultText = lib.literalExpression "pkgs.mdevd";
      description = ''
        The package to use for `mdevd`.
      '';
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable debug logging.
      '';
    };

    nlgroups = lib.mkOption {
      type = with lib.types; nullOr ints.unsigned;
      default = null;
      description = ''
        After `mdevd` has handled the uevents for hotplugged devices, rebroadcast them to the netlink groups identified
        by the mask {option}`nlgroups`.

        ::: {.note}
        A value of `4` will make the daemon rebroadcast kernel uevents to `libudev-zero`.
        :::
      '';
    };

    rules = mkOption {
      type = types.lines;
      description = ''
        Rules for the `mdevd` daemon of the booted system, written to {file}`/etc/mdev.conf`.
      '';
    };

    initrd.rules = mkOption {
      type = types.lines;
      description = ''
        Rules for the `mdevd` daemon in the initramfs, written to {file}`/etc/mdev.conf`
      '';
    };

    hotplugRules = mkOption {
      type = types.nullOr types.lines;
      default = null;
      visible = false;
    };

    coldplugRules = mkOption {
      type = types.nullOr types.lines;
      default = null;
      visible = false;
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.hotplugRules == null;
        message = ''
          The option `services.mdevd.hotplugRules` has been renamed to `services.mdevd.rules`.
        '';
      }
      {
        assertion = cfg.coldplugRules == null;
        message = ''
          The option `services.mdevd.coldplugRules` has been renamed to `services.mdevd.initrd.rules`.
        '';
      }
    ];

    # Populate with boot rules.
    services.mdevd = {
      rules = lib.mkMerge [
        # fallthrough rules at the top
        (lib.mkOrder 250 modaliasRule)
        (lib.mkBefore devDiskRule)
        specialRules
      ];
      initrd.rules = lib.concatLines [
        modaliasRule
        specialRules
        devDiskRule
      ];
    };

    environment.etc."mdev.conf".text = config.services.mdevd.rules;

    finit.services.mdevd = {
      description = "device event daemon (mdevd)";
      command =
        "${cfg.package}/bin/mdevd -D %n -F /run/current-system/firmware -f ${
          config.environment.etc."mdev.conf".source
        }"
        + lib.optionalString (cfg.nlgroups != null) " -O ${toString cfg.nlgroups}"
        + lib.optionalString cfg.debug " -v 3";
      runlevel = "S12345789";
      cgroup.init = { };
      notify = "s6";
      log = { };

      # TODO: now we're hijacking `env` and no one else can use it...
      path = [
        config.programs.coreutils.package
        pkgs.execline
        pkgs.util-linux
      ];
    };

    finit.run.coldplug = {
      description = "cold plugging system";
      command = "${cfg.package}/bin/mdevd-coldplug" + lib.optionalString cfg.debug " -v 3";
      runlevel = "S";
      conditions = "service/mdevd/ready";
      cgroup.init = { };
      log = { };
    };

    system.switch.inhibitors.device-manager = "mdevd";

    # build out the default initramfs image
    boot.initrd = {
      path = [
        config.services.mdevd.package
        pkgs.execline
        pkgs.util-linux
      ];

      finit.services.mdevd = {
        command = "mdevd -D %n -O 2";
        notify = "s6";
      };

      finit.run.coldplug = {
        command = "mdevd-coldplug -O 2";
        conditions = "service/mdevd/ready";
        priority = 300;
      };

      contents = [
        {
          target = "/etc/mdev.conf";
          source = pkgs.writeText "mdev.conf" config.services.mdevd.initrd.rules;
        }
        {
          source = devDiskScript;
          target = "/etc/mdevd-disk.sh";
        }
      ];
    };
  };
}
