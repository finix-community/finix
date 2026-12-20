{
  config,
  pkgs,
  lib,
  ...
}:
{
  options.providers.devices = {
    backend = lib.mkOption {
      type = lib.types.enum [ "udev" ];
    };
  };

  config = lib.mkIf (config.providers.devices.backend == "udev") {
    providers.devices = {
      family = "udev";
      initrd.udev = {
        packages = [
          (pkgs.runCommand "initrd-udev-rules" { } ''
            mkdir -p $out/etc/udev/rules.d
            for f in 60-cdrom_id 60-persistent-storage 75-net-description 80-drivers; do # 80-net-setup-link; do
              cp ${config.services.udev.package}/var/lib/udev/rules.d/$f.rules $out/etc/udev/rules.d
            done
          '')
        ];
      };
      settled = "run/udevadm:5/success";
      supportedFeatures.database = true;
    };
  };
}
