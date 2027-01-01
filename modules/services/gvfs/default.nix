{
  modules,
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.gvfs;

  udev = config.providers.devices.libudev.package;
in
{
  imports = [ modules.udisks2 ];

  options.services.gvfs = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [gvfs](https://gitlab.gnome.org/GNOME/gvfs) as a `dbus` service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.gvfs.override (
        {
          # requires a device manager that can read udev rules
          udevSupport = config.providers.devices.family == "udev";
          udisks = config.services.udisks2.package;
          polkit = config.services.polkit.package or pkgs.polkit;
        }
        // lib.optionalAttrs (udev != null && config.providers.devices.supportedFeatures.queue) {
          # tests fail on libudev implementation that doesn't depend on libc
          libgudev = (pkgs.libgudev.override { inherit udev; }).overrideAttrs {
            doCheck = false;
          };
        }
      );
      defaultText = lib.literalExpression "pkgs.gvfs";
      description = ''
        The package to use for `gvfs`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    services.dbus.packages = [ cfg.package ];
    providers.devices.udev.packages = [ pkgs.libmtp.out ];
    services.udisks2.enable = true;

    # needed for unwrapped applications
    security.pam.environment = {
      GIO_EXTRA_MODULES.default = "${cfg.package}/lib/gio/modules";
    };
  };
}
