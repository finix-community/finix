{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.udisks2;

  format = pkgs.formats.ini {
    listToValue = lib.concatMapStringsSep "," (lib.generators.mkValueStringDefault { });
  };

  udev = config.providers.devices.libudev.package;
  libatasmart = pkgs.libatasmart.override { inherit udev; };
  lvm2 = pkgs.lvm2.override { inherit udev; };
in
{
  options.services.udisks2 = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [udisks2](${pkgs.udisks2.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.udisks2.override (
        {
          polkit = config.services.polkit.package or pkgs.polkit;
        }
        // lib.optionalAttrs (udev != null && config.providers.devices.supportedFeatures.queue) {
          # libgudev tests depend on umockdev loaded with LD_PRELOAD to fake some libc
          # operations like open. This is libc dependent and would fail if libudev implementation
          # didn't depend on libc for those operations
          libgudev = (pkgs.libgudev.override { inherit udev; }).overrideAttrs { doCheck = false; };
          libblockdev = pkgs.libblockdev.override {
            inherit
              udev
              libatasmart
              lvm2
              ;
            libndctl = pkgs.libndctl.override { inherit udev; };
            cryptsetup = pkgs.cryptsetup.override { inherit lvm2; };
          };
          inherit libatasmart;
        }
      );
      defaultText = lib.literalExpression "pkgs.udisks2";
      description = ''
        The package to use for `udisks2`.
      '';
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable debug logging.
      '';
    };

    settings = lib.mkOption {
      inherit (format) type;

      default = { };
      description = ''
        `udisks2` configuration. See {manpage}`udisks2.conf(5)`
        for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.udisks2.settings = {
      udisks2 = {
        modules = [ "*" ];
        modules_load_preference = "ondemand";
      };
      defaults = {
        encryption = "luks2";
      };
    };

    environment.systemPackages = [ cfg.package ];
    environment.etc."udisks2/udisks2.conf".source = format.generate "udisks2.conf" cfg.settings;

    services.dbus.enable = true;
    services.dbus.packages = [ cfg.package ];
    providers.devices.udev.packages = [ cfg.package ];

    finit.services.udisks2 = {
      description = "disk manager";
      command = "${cfg.package}/libexec/udisks2/udisksd" + lib.optionalString cfg.debug " --debug";
      conditions = [
        "service/dbus/ready"
      ]
      ++ lib.optionals config.services.polkit.enable [ "service/polkit/ready" ];
      log = { };
    };
  };
}
