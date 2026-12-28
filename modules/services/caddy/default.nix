{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.services.caddy;
  inherit (lib)
  mkIf
  mkOption
  ;

  caddyFile =
      let
        Caddyfile = pkgs.writeTextDir "Caddyfile" cfg.settings;

        Caddyfile-formatted = pkgs.runCommand "Caddyfile-formatted" { } ''
          mkdir -p $out
          cp --no-preserve=mode ${Caddyfile}/Caddyfile $out/Caddyfile
          ${lib.getExe cfg.package} fmt --overwrite $out/Caddyfile
        '';
      in
      "${Caddyfile-formatted}/Caddyfile";
in
{
  options.services.caddy = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable [caddy](${pkgs.caddy.meta.homepage}) as a system service.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.caddy;
      defaultText = lib.literalExpression "pkgs.caddy";
      description = ''
        The package to use for `caddy`.
      '';
    };

    dataDir = mkOption {
      type = lib.types.path;
      default = "/var/lib/caddy";
      description = ''
        The directory used to store all `caddy` data.

        ::: {.note}
        If left as the default value this directory will automatically be created on
        service activation, otherwise you are responsible for ensuring the directory exists
        with appropriate ownership and permissions before the `caddy` service starts.
        :::
      '';
    };

    user = mkOption {
      type = lib.types.str;
      default = ''
        User account under which `caddy` runs.

        ::: {.note}
        If left as the default value this user will automatically be created
        on system activation, otherwise you are responsible for
        ensuring the user exists before the `caddy` service starts.
        :::
      '';
    };

    group = mkOption {
      type = lib.types.str;
      default = "caddy";
      description = ''
        Group account under which `caddy` runs.

        ::: {.note}
        If left as the default value this group will automatically be created
        on system activation, otherwise you are responsible for
        ensuring the user exists before the `caddy` service starts.
        :::
      '';
    };

    settings = mkOption {
      type = lib.types.str;
      default = { };
      description = ''
        `caddy` configuration. See [upstream documentation](https://caddyserver.com/docs/)
        for additional details.
      '';
    };

    adapter = mkOption {
      type = lib.types.enum [
        "caddy"
        "json"
      ];
      default = "caddy";
      description = ''
        Adapter used by caddy to parse `services.caddy.settings`.
      '';
    };

    allowPriviledgedPorts = mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to allow the `caddy` service to bind to priviledged ports.
      '';
    };
  };

  config = mkIf cfg.enable {
    environment = {
      etc."caddy/Caddyfile".source = caddyFile;
      systemPackages = [ cfg.package ];
    };

    finit.services.caddy = {
      description = "Caddy web server";
      command = ''
        ${lib.getExe cfg.package} run \
          --adapter ${cfg.adapter} \
          --config /etc/caddy/Caddyfile \
      '';
      reload = ''
        ${lib.getExe cfg.package} reload \
          --adapter ${cfg.adapter} \
          --config /etc/caddy/Caddyfile \
      '';

      conditions = [
        "service/syslogd/ready"
        "task/tmpfiles-setup/success"
        "net/route/default"
       ];

      notify = "systemd";
      user = cfg.user;
      group = cfg.group;
      log = { };
    }
    // lib.optionalAttrs (cfg.allowPriviledgedPorts == true) {
      capabilities = [ "^cap_net_bind_service" ];
    }
    // lib.optionalAttrs (cfg.dataDir == "/var/lib/caddy") {
      state-dir = "caddy";
      state-dir-mode = "0750";
    };

    users.users = lib.optionalAttrs (cfg.user == "caddy") {
      caddy = {
        inherit (cfg) group;
        home = cfg.dataDir;
        uid = config.ids.uids.caddy;
      };
    };

    users.groups = lib.optionalAttrs (cfg.group == "caddy") {
      caddy.gid = config.ids.gids.sonarr;
    };
  };
}
