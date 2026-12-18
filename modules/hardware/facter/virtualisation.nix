{
  lib,
  config,
  ...
}:
let
  facterLib = import ./lib.nix lib;

  inherit (config.hardware.facter) report;
in
{
  options.hardware.facter.detected.virtualisation = {
    none.enable = lib.mkOption {
      type = lib.types.bool;
      default = report.virtualisation or null == "none";
      internal = true;
      visible = false;
      defaultText = "Enabled based on hardware report.";
      description = "Whether to enable the Facter Virtualisation None module.";
    };
  };

  config = lib.mkIf config.hardware.facter.enable {
    boot.kernelModules =
      lib.optional (facterLib.hasCPUFeature "vmx" report) "kvm-intel"
      ++ lib.optional (facterLib.hasCPUFeature "svm" report) "kvm-amd";
  };
}
