{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.providers.devices = {
    backend = lib.mkOption {
      type = lib.types.enum [ "keventd" ];
    };
  };

  config = lib.mkIf (config.providers.devices.backend == "keventd") {
    providers.devices = {
      family = "udev";
      initrd.udev = {
        # minimal set of rules needed for initramfs
        packages = [
          (pkgs.runCommand "keventd-initrd-udev-rules" { } ''
            mkdir -p $out/etc/udev/rules.d
            for f in 60-block 60-persistent-storage 60-persistent-storage-tape 64-btrfs 80-drivers; do
              cp ${config.finit.package}/lib/udev/rules.d/$f.rules $out/etc/udev/rules.d
            done
          '')
        ];
      };
      conditions.settled = "task/keventd-settle/success";
      libudev.package = lib.mkDefault pkgs.libudev-zero;
      libudev.package32 = lib.mkDefault pkgs.pkgsi686Linux.libudev-zero;
    };
  };
}
