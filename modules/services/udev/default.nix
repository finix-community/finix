{ lib, ... }: {
  disabledModules = [ ./default-import-shim.nix ];

  imports = [
    ../eudev
  ]
  # super annoying, we're already renaming `services.udev.packages` to `providers.devices.udev.packages`
  ++ map (opt: lib.mkRenamedOptionModule [ "services" "udev" opt ] [ "services" "eudev" opt ]) [
    "enable"
    "package"
    "debug"
    "path"
  ];
}
