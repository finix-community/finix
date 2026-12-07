{
  config,
  pkgs
}:
let
  cfg = config.services.caddy;
  inherit (lib)
  mkEnableOption
  mkPackageOption
  mkIf
  mkOption
  ;
in
{
  options.services.caddy = {
    enable = mkEnableOption "Caddy web server";
    package = mkPackageOption pkgs "caddy";

    user = mkOption {
      type = lib.types.str;
      default = "caddy";
      description = "User under which Caddy runs.";
    };

    dataDir = mkOption {
      type = lib.types.path;
      default = "/var/lib/caddy";
      description = "Caddy data directory";
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    users.users.${cfg.user} = mkIf (cfg.user == "caddy") {
      isSystemUser = true;
      group = cfg.group;
      home = cfg.dataDir;
      createHome = true;
    };

    users.groups.${cfg.group} = mkIf (cfg.group == "caddy") { };

    environment.etc."caddy/Caddyfile".source = configFile;

    finit.services.caddy = {
      description = "Caddy web server";
      runlevel = "2345";

      command = ''
        ${cfg.package}/bin/caddy run \
          --config /etc/caddy/Caddyfile \
          ${adapter}
      '';

      user = cfg.user;
      group = cfg.group;

      path = with pkgs; [
        coreutils
        iproute2
      ];

      environment = [
        "XDG_DATA_HOME=${cfg.dataDir}"
        "XDG_CONFIG_HOME=${cfg.dataDir}"
      ];
    };
  };
}
