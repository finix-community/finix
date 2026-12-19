{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib) mkIf;

  cfg = config.services.mdevd;
in
{
  disabledModules = [ ./default-import-shim.nix ];

  imports = [
    ./providers.devices.nix
  ];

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

    # Old names, kept only so that setting them fails with a helpful assertion.
    hotplugRules = lib.mkOption {
      type = lib.types.nullOr lib.types.lines;
      default = null;
      visible = false;
    };

    coldplugRules = lib.mkOption {
      type = lib.types.nullOr lib.types.lines;
      default = null;
      visible = false;
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.hotplugRules == null;
        message = ''
          The option `services.mdevd.hotplugRules` has been moved to `providers.devices.mdev.rules`.
        '';
      }
      {
        assertion = cfg.coldplugRules == null;
        message = ''
          The option `services.mdevd.coldplugRules` has been moved to `providers.devices.initrd.mdev.rules`.
        '';
      }
    ];

    environment.etc."mdev.conf".text = config.providers.devices.mdev.rules;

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
          source = pkgs.writeText "mdev.conf" config.providers.devices.initrd.mdev.rules;
        }
      ];
    };

    providers.devices.backend = "mdevd";
  };
}
