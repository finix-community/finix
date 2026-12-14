{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.dnsmasq;

  format = pkgs.formats.keyValue {
    listsAsDuplicateKeys = true;
    mkKeyValue =
      name: value: if value == true then name else lib.generators.mkKeyValueDefault { } "=" name value;
  };

  generate =
    name: value:
    format.generate name (
      lib.filterAttrs (_: v: v != [ ]) (
        lib.mapAttrs (_: v: lib.filter (item: item != false) (lib.toList v)) value
      )
    );

  interfaces = lib.filter lib.isString (
    lib.optionals (cfg.settings ? interface) (lib.toList cfg.settings.interface)
  );
in
{
  options.services.dnsmasq = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [dnsmasq](${pkgs.dnsmasq.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.dnsmasq;
      defaultText = lib.literalExpression "pkgs.dnsmasq";
      description = ''
        The package to use for `dnsmasq`.
      '';
    };

    settings = lib.mkOption {
      inherit (format) type;
      default = { };
      description = ''
        `dnsmasq` configuration. See [upstream documentation](${pkgs.dnsmasq.meta.homepage})
        for additional details.

        List values are written as repeated directives, boolean `true` values
        are written as bare directives and boolean `false` values are omitted.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.dnsmasq.settings.dhcp-leasefile = lib.mkDefault "/var/lib/dnsmasq/dnsmasq.leases";

    environment.systemPackages = [ cfg.package ];
    environment.etc."dnsmasq.conf".source = generate "dnsmasq.conf" cfg.settings;

    finit.services.dnsmasq = {
      description = "dnsmasq dns and dhcp server";
      conditions = [
        "service/syslogd/ready"
      ]
      ++ map (interface: "net/${interface}/up") interfaces;
      command = "${lib.getExe' cfg.package "dnsmasq"} --no-daemon --conf-file=/etc/dnsmasq.conf";
      state-dir = "dnsmasq";
      state-dir-mode = "0755";

      reload-triggers = [
        config.environment.etc."dnsmasq.conf".source
      ];
    };
  };
}
