{
  config,
  pkgs,
  lib,
  ...
}:
{
  options.providers.devices = {
    backend = lib.mkOption {
      type = lib.types.enum [ "eudev" ];
    };
  };

  config = lib.mkIf (config.providers.devices.backend == "eudev") {
    providers.devices = {
      family = "udev";
      initrd.udev = {
        packages = [
          (pkgs.runCommand "initrd-udev-rules" { } ''
            mkdir -p $out/etc/udev/rules.d
            for f in 60-cdrom_id 60-persistent-storage 75-net-description 80-drivers; do # 80-net-setup-link; do
              cp ${config.services.eudev.package}/var/lib/udev/rules.d/$f.rules $out/etc/udev/rules.d
            done
          '')
        ];
      };
      settled = "run/udevadm:5/success";
      supportedFeatures = {
        database = true;
        queue = true;
      };
    };
  };
}
