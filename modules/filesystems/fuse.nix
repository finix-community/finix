{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.boot.supportedFilesystems.fuse;
  cfgInitrd = config.boot.initrd.supportedFilesystems.fuse;
in
{
  options =
    let
      fuseEnable = default: description: {
        supportedFilesystems.fuse.enable = lib.mkOption {
          type = lib.types.bool;
          inherit default description;
        };
      };
    in
    {
      boot =
        (fuseEnable true ''
          Whether to enable support for the `fuse` filesystem.
        '')
        // {
          initrd = fuseEnable false ''
            Whether to enable support for the `fuse` filesystem in the initial ramdisk.
          '';
        };
    };

  config = lib.mkIf (cfg.enable || cfgInitrd.enable) {

    boot =
      let
        modsIf = v: lib.mkIf v [ "fuse" ];
      in
      {
        kernelModules = modsIf cfg.enable;
        initrd.kernelModules = modsIf cfgInitrd.enable;
      };

    security.wrappers =
      let
        mkSetuidRoot = source: {
          setuid = true;
          owner = "root";
          group = "root";
          inherit source;
        };
      in
      {
        fusermount3 = mkSetuidRoot "${pkgs.fuse3}/bin/fusermount3";
      };

    providers.devices.mdev.rules = ''
      fuse 0:0 666
    '';
  };
}
