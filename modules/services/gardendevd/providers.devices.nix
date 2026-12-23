{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.providers.devices = {
    backend = lib.mkOption {
      type = lib.types.enum [ "gardendevd" ];
    };
  };

  config = lib.mkIf (config.providers.devices.backend == "gardendevd") {
    providers.devices = {
      family = "udev";
      initrd.udev = {
        # minimal set of rules needed for initramfs
        packages = [
          (pkgs.runCommand "gardendevd-initrd-udev-rules" { } ''
            mkdir -p $out/etc/udev/rules.d
            for f in 60-block 60-persistent-storage 80-drivers; do
              cp ${config.services.gardendevd.package}/lib/udev/rules.d/$f.rules $out/etc/udev/rules.d
            done
          '')
        ];
      };
      settled = "run/gardendevctl:2/success";
      libudev.package = lib.mkDefault pkgs.libudev-garden;
      libudev.package32 = lib.mkDefault pkgs.pkgsi686Linux.libudev-garden;
      supportedFeatures = {
        database = true;
        queue = true;
      };
    };
  };
}
