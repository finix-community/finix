{
  config,
  lib,
  ...
}:
{
  options = {
    boot.initrd.supportedFilesystems.virtiofs.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable support for the `virtiofs` filesystem in the initial ramdisk.";
    };
    boot.supportedFilesystems.virtiofs.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable support for the `virtiofs` filesystem.";
    };
  };

  config =
    let
      modsIf = v: lib.mkIf v [ "virtiofs" ];
    in
    {
      boot.kernelModules = modsIf config.boot.supportedFilesystems.virtiofs.enable;
      boot.initrd.kernelModules = modsIf config.boot.initrd.supportedFilesystems.virtiofs.enable;
    };
}
