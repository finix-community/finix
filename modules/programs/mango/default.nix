{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.programs.mango;

  sessionFile = pkgs.writeTextDir "share/wayland-sessions/mango.desktop" ''
    [Desktop Entry]
    Encoding=UTF-8
    Name=Mango
    DesktopNames=mango;wlroots
    Comment=mango WM
    Exec=${pkgs.dbus}/bin/dbus-run-session -- ${lib.getExe cfg.package}
    Icon=mango
    Type=Application
  '';

  mango' = pkgs.mango or pkgs.mangowc;

  libinput = pkgs.libinput.override (
    lib.optionalAttrs (config.programs.libudev.package != null) {
      udev = config.programs.libudev.package;
      wacomSupport = false;
    }
  );
in
{
  imports = [
    (lib.mkRenamedOptionModule [ "programs" "mangowc" ] [ "programs" "mango" ])
  ];

  options.programs.mango = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [mango](${pkgs.mango.meta.homepage}).
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = mango'.override (
        o:
        let
          wlrootsAttr = lib.head (lib.filter (lib.hasPrefix "wlroots") (lib.attrNames o));
        in
        {
          inherit libinput;
          ${wlrootsAttr} = o.${wlrootsAttr}.override { inherit libinput; };
        }
      );
      defaultText = lib.literalExpression "pkgs.mango";
      description = ''
        The package to use for `mango`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package

      # override wayland session with one that includes absolute paths + dbus-run-session invocation
      (lib.hiPrio sessionFile)
    ];
  };
}
