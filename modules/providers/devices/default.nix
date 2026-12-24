{
  lib,
  ...
}:
let
  inherit (lib) types;
in
{
  imports = [
    (lib.mkRenamedOptionModule
      [ "services" "udev" "packages" ]
      [ "providers" "devices" "udev" "packages" ]
    )
    (lib.mkRenamedOptionModule
      [ "services" "mdevd" "hotplugRules" ]
      [ "providers" "devices" "mdev" "rules" ]
    )
    (lib.mkRenamedOptionModule
      [ "services" "mdevd" "coldplugRules" ]
      [ "providers" "devices" "initrd" "mdev" "rules" ]
    )
  ];

  options.providers.devices = {
    backend = lib.mkOption {
      type = types.enum [ "none" ];
      default = "none";
      description = ''
        The selected module which should implement functionality for the {option}`providers.devices` contract.
      '';
    };
    settled = lib.mkOption {
      type = types.coercedTo types.str lib.singleton (types.listOf types.str);
      default = [ ];
      description = ''
        Finit condition(s) that become true once the device manager has finished processing the initial devices.
        Services that rely on device nodes existing wait on these.
      '';
    };

    family = lib.mkOption {
      type = types.nullOr (
        types.enum [
          "mdev"
          "udev"
        ]
      );
      default = null;
      description = ''
        Rule format for backend, or `null` if no backend is enabled.
      '';
    };

    supportedFeatures = {
      database = lib.mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether the `libudev` implementation exposes device properties assigned by rules.
        '';
      };

      queue = lib.mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether the `libudev` implementation provides the `udev_queue` API.

          Packages such as `lvm2` and `libndctl` call `udev_queue_*` functions
          to check whether the device manager is running and has finished
          processing events. They fail to build against implementations that
          lack these symbols, such as `libudev-zero`.

          Parts of the `udev_queue` API are deprecated upstream, but the
          functions these packages use are not.

          Modules use this to decide whether such packages can be built against
          {option}`providers.devices.libudev.package`.
        '';
      };
    };

    udev.packages = lib.mkOption {
      type = types.listOf types.path;
      default = [ ];
      apply = map lib.getBin;
      description = ''
        List of packages containing {command}`udev` rules.
        All files found in {file}`«pkg»/etc/udev/rules.d` and {file}`«pkg»/lib/udev/rules.d` will be included
        for backends with {option}`providers.devices.family` set to `udev`.
      '';
    };
    initrd.udev.packages = lib.mkOption {
      type = types.listOf types.path;
      default = [ ];
      apply = map lib.getBin;
      description = ''
        List of packages containing {command}`udev` rules to include in the initramfs.
        All files found in {file}`«pkg»/etc/udev/rules.d` and {file}`«pkg»/lib/udev/rules.d` will be included
        for backends with {option}`providers.devices.family` set to `udev`.
      '';
    };

    mdev.rules = lib.mkOption {
      type = types.lines;
      default = "";
      description = ''
        Rules in `mdev` format for backends with {option}`providers.devices.family` set to `mdev`.
      '';
    };
    initrd.mdev.rules = lib.mkOption {
      type = types.lines;
      default = "";
      description = ''
        Rules in `mdev` format for the initramfs, used by backends with
        {option}`providers.devices.family` set to `mdev`.
      '';
    };

    libudev = {
      package = lib.mkOption {
        type = types.nullOr types.package;
        default = null;
        description = ''
          The package to use for `libudev`.
          `null` keeps the `libudev` nixpkgs links by default (systemd's).
        '';
      };

      package32 = lib.mkOption {
        type = types.nullOr types.package;
        default = null;
        description = ''
          The 32-bit package to use for `libudev`, linked into 32-bit consumers
          such as the 32-bit ALSA plugins of pipewire.
          `null` keeps the `libudev` nixpkgs links by default (systemd's).
        '';
      };
    };
  };
}
