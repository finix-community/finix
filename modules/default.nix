let
  programModules = builtins.mapAttrs (dir: _: ./programs/${dir}) (
    builtins.removeAttrs (builtins.readDir ./programs) [
      "README.md"

      # required modules - included by default
      "coreutils"
      "modprobe"
      "resolvconf"
      "sh"
      "shadow"

      # deprecated, remove at some point
      "openresolv"
    ]
  );

  serviceModules = builtins.mapAttrs (dir: _: ./services/${dir}) (
    builtins.removeAttrs (builtins.readDir ./services) [
      "README.md"

      # required modules - included by default
      "dbus"
      "elogind"
      "seatd"
      "sessiond"
    ]
  );

  providerModules = builtins.map (value: ./providers/${value}) (
    builtins.attrNames (builtins.removeAttrs (builtins.readDir ./providers) [ "README.md" ])
  );

  profileModules = builtins.map (value: ./profiles/${value}) (
    builtins.attrNames (builtins.removeAttrs (builtins.readDir ./profiles) [ "README.md" ])
  );
in
{
  default = {
    imports = [
      ./boot
      ./environment
      ./filesystems
      ./finit
      ./fonts
      ./hardware
      ./i18n
      ./image
      ./lib
      ./misc
      ./networking
      ./nixos
      ./nixpkgs
      ./programs/coreutils
      ./programs/modprobe
      ./programs/plymouth/default-import-shim.nix
      ./programs/resolvconf
      ./programs/sh
      ./programs/shadow
      ./security
      ./services/dbus
      ./services/elogind
      ./services/gardendevd/default-import-shim.nix
      ./services/keventd/default-import-shim.nix
      ./services/udev/default-import-shim.nix
      ./services/mdevd/default-import-shim.nix
      ./services/seatd
      ./services/sessiond
      ./system/activation
      ./system/activation/specialisation.nix
      ./system/activation/switchable-system.nix
      ./system/nixos-compat.nix
      ./time
      ./users
      ./virtualisation/build-vm.nix
      ./xdg
    ]
    ++ providerModules
    ++ profileModules;
  };
}
// programModules
// serviceModules
// {
  # virtualisation

  android = ./virtualisation/android.nix;
}
