{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.services.keventd;
in
{
  disabledModules = [ ./default-import-shim.nix ];

  imports = [
    ./providers.devices.nix
  ];

  options.services.keventd = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [keventd](${pkgs.finit.meta.homepage}) as a system service.
      '';
    };

    debug = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable debug logging.
      '';
    };

    extraArgs = lib.mkOption {
      type = with lib.types; listOf str;
      default = [ ];
      description = ''
        Additional arguments to pass to `keventd`.
      '';
    };

    path = lib.mkOption {
      type = with lib.types; listOf path;
      default = [ ];
      description = ''
        Packages added to the {env}`PATH` environment variable when
        executing programs from Udev rules.

        coreutils, gnu{sed,grep}, util-linux
        automatically included.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.keventd.extraArgs = [
      "-c"
      (if cfg.debug then "-d" else "-n")
    ];

    services.keventd.path = [
      config.programs.coreutils.package
      pkgs.gnugrep
      pkgs.gnused
      pkgs.kmod
      pkgs.util-linux
    ];

    # contribute finit's bundled rules to the udev packages list.
    providers.devices.udev.packages = [ config.finit.package ];

    environment.etc."udev/rules.d".source =
      pkgs.runCommand "keventd-rules"
        {
          __structuredAttrs = true;
          preferLocalBuild = true;
          allowSubstitutes = false;
          packages = lib.unique config.providers.devices.udev.packages;
        }
        ''
          mkdir -p $out
          shopt -s nullglob

          for i in "''${packages[@]}"; do
            echo "Adding rules for package $i"
            for j in $i/{etc,lib,var/lib}/udev/rules.d/*; do
              echo "Copying $j to $out/$(basename $j)"
              cat $j > $out/$(basename $j)
            done
          done

          for i in $out/*.rules; do
            substituteInPlace $i \
              --replace-quiet \"/sbin/modprobe \"${lib.getExe' pkgs.kmod "modprobe"} \
              --replace-quiet \"/sbin/mdadm \"${pkgs.mdadm}/sbin/mdadm \
              --replace-quiet \"/sbin/blkid \"${pkgs.util-linux}/sbin/blkid \
              --replace-quiet \"/bin/mount \"${pkgs.util-linux}/bin/mount \
              --replace-quiet /usr/bin/readlink ${lib.getExe' config.programs.coreutils.package "readlink"} \
              --replace-quiet /usr/bin/cat ${lib.getExe' config.programs.coreutils.package "cat"} \
              --replace-quiet /usr/bin/basename ${lib.getExe' config.programs.coreutils.package "basename"} 2>/dev/null
          done
        '';

    finit.services.keventd = {
      inherit (cfg) path;

      description = "device event daemon (keventd)";
      command = "${config.finit.package}/libexec/finit/keventd " + lib.escapeShellArgs cfg.extraArgs;
      runlevel = "S12345789";
      cgroup.init = { };
      notify = "pid";
      log = { };

      reload-triggers = [
        config.environment.etc."udev/rules.d".source
      ];
    };

    finit.run.keventd-settle = {
      description = "waiting for keventd to settle";
      command = "${config.finit.package}/libexec/finit/keventd -S";
      runlevel = "S";
      conditions = "service/keventd/ready";
      log = { };
      cgroup.init = { };
      priority = 1;
    };

    system.switch.inhibitors.device-manager = "keventd";

    # build out the default initramfs image
    boot.initrd = {
      finit.services.keventd = {
        command = "${config.finit.package}/libexec/finit/keventd -n -c";
        notify = "pid";
      };

      finit.run.keventd-settle = {
        description = "waiting for keventd to settle";
        command = "${config.finit.package}/libexec/finit/keventd -S";
        conditions = "service/keventd/ready";
        priority = 250;
      };

      contents = [
        {
          target = "/etc/udev/rules.d";
          source = pkgs.runCommand "initrd-udev-rules" { } ''
            mkdir -p $out
            find -L ${toString config.providers.devices.initrd.udev.packages} -path '*/udev/rules.d/*.rules' -exec cp -f -t $out {} \;
          '';
        }
      ];
    };

    providers.devices.backend = "keventd";
  };
}
