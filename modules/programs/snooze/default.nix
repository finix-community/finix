{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.programs.snooze;

  pathOrStr = with lib.types; coercedTo path (x: "${x}") str;
  program =
    lib.types.coercedTo (
      lib.types.package
      // {
        # require mainProgram for this conversion
        check = v: v.type or null == "derivation" && v ? meta.mainProgram;
      }
    ) lib.getExe pathOrStr
    // {
      description = "main program, path or command";
      descriptionClass = "conjunction";
    };
in
{
  imports = [
    ./providers.scheduler.nix
  ];

  options.programs.snooze = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable `snooze`.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.snooze;
      defaultText = lib.literalExpression "pkgs.snooze";
      description = ''
        The package to use for `snooze`.
      '';
    };

    tasks = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, name, ... }:
          {
            options = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = ''
                  Whether to enable this task.
                '';
              };

              description = lib.mkOption {
                type = lib.types.str;
                default = "snooze: ${name}";
                description = ''
                  A short description of this task, shown by `initctl`.
                '';
              };

              script = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = ''
                  Shell commands to run at the scheduled time. When set, this takes precedence over
                  {option}`command`.
                '';
              };

              command = lib.mkOption {
                type = program;
                description = ''
                  The command to run at the scheduled time.
                '';
              };

              user = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                description = ''
                  The user this task runs as. When `null` the task runs as `root`.
                '';
              };

              timeFile = lib.mkOption {
                type = with lib.types; nullOr str;
                default =
                  if config.user != null then
                    "/var/cache/snooze/${config.user}/${name}"
                  else
                    "/var/cache/snooze/root/${name}";
                defaultText = lib.literalExpression ''"/var/cache/snooze/''${user}/''${name}"'';
                description = ''
                  A file whose modification time records the last run of this task. It is touched
                  whenever the task finishes, whether it succeeded or failed, but not when the task
                  is interrupted by a signal, e.g. on shutdown.

                  On start, `snooze` looks for the first matching time since that modification time,
                  so a run missed while the machine was off happens as soon as possible. A missing
                  file counts as never having run.

                  Set to `null` to only ever run at the next matching time.
                '';
              };

              timeWait = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                example = "1h";
                description = ''
                  The minimum time between two runs, measured from the modification time of
                  {option}`timeFile`.

                  Seconds by default, or use an `m`, `h` or `d` suffix for minutes, hours or days.
                '';
              };

              randomDelay = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                example = "5m";
                description = ''
                  Start looking for the next matching time a random amount of up to this duration
                  later. A value larger than the gap between two matching times skips runs, use
                  {option}`jitter` to delay a run without skipping any.

                  Seconds by default, or use an `m`, `h` or `d` suffix for minutes, hours or days.
                '';
              };

              jitter = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                example = "30";
                description = ''
                  Once the scheduled time is reached, wait a random amount of up to this duration
                  before running.

                  Seconds by default, or use an `m`, `h` or `d` suffix for minutes, hours or days.
                '';
              };

              slack = lib.mkOption {
                type = lib.types.str;
                default = "60";
                example = "1d";
                description = ''
                  How late a run may start and still count. Combined with {option}`timeFile` this
                  decides how far back a missed run is caught up, e.g. a daily task with a slack of
                  `1d` catches up on any run missed within the last day.

                  Seconds by default, or use an `m`, `h` or `d` suffix for minutes, hours or days.
                '';
              };

              schedule = {
                second = lib.mkOption {
                  type = lib.types.str;
                  default = "0";
                  description = ''
                    The seconds (`0`-`59`) at which to run. See {manpage}`snooze(1)` for the pattern
                    syntax.
                  '';
                };

                minute = lib.mkOption {
                  type = lib.types.str;
                  default = "0";
                  example = "/15";
                  description = ''
                    The minutes (`0`-`59`) at which to run. See {manpage}`snooze(1)` for the pattern
                    syntax.
                  '';
                };

                hour = lib.mkOption {
                  type = lib.types.str;
                  default = "0";
                  example = "9-17";
                  description = ''
                    The hours (`0`-`23`) at which to run. See {manpage}`snooze(1)` for the pattern
                    syntax.
                  '';
                };

                day = lib.mkOption {
                  type = lib.types.str;
                  default = "*";
                  example = "1,15";
                  description = ''
                    The days of the month (`1`-`31`) on which to run. See {manpage}`snooze(1)` for
                    the pattern syntax.
                  '';
                };

                weekday = lib.mkOption {
                  type = lib.types.str;
                  default = "*";
                  example = "1-5";
                  description = ''
                    The days of the week (`0`-`7`, sunday is both `0` and `7`) on which to run. Unlike
                    cron, this must match together with {option}`day`, not instead of it. See
                    {manpage}`snooze(1)` for the pattern syntax.
                  '';
                };

                month = lib.mkOption {
                  type = lib.types.str;
                  default = "*";
                  example = "1,7";
                  description = ''
                    The months (`1`-`12`) in which to run. See {manpage}`snooze(1)` for the pattern
                    syntax.
                  '';
                };

                dayOfYear = lib.mkOption {
                  type = lib.types.str;
                  default = "*";
                  description = ''
                    The days of the year (`1`-`366`) on which to run. See {manpage}`snooze(1)` for the
                    pattern syntax.
                  '';
                };

                weekOfYear = lib.mkOption {
                  type = lib.types.str;
                  default = "*";
                  description = ''
                    The ISO weeks of the year (`1`-`53`) in which to run. See {manpage}`snooze(1)` for
                    the pattern syntax.
                  '';
                };
              };
            };

            config = {
              command = lib.mkIf (config.script != "") (lib.mkForce config.script);
            };
          }
        )
      );
      default = { };
      description = ''
        A set of tasks to run on a schedule. Each task is a `finit` service which runs `snooze`,
        waits for the next matching time, runs the task and is then restarted. All patterns must
        match for a task to run. See {manpage}`snooze(1)` for additional details.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];

    finit.services = lib.mapAttrs (
      name: task:
      let
        touch = lib.getExe' config.programs.coreutils.package "touch";

        # the timefile is touched whenever the task finishes, successfully or not, so a
        # failing task waits for its next scheduled time instead of being retried forever.
        # a task interrupted by a signal leaves the timefile alone and is caught up later
        script = pkgs.writeScript "snooze-task.sh" ''
          #!/bin/sh
          set -eu
          ${lib.optionalString (task.timeFile != null) ''
            timefile=${lib.escapeShellArg task.timeFile}
            trap '${touch} "$timefile"' EXIT
          ''}
          ${task.command}
        '';
      in
      {
        inherit (task) user description;
        command = lib.concatStringsSep " " [
          (lib.getExe cfg.package)
          # snooze takes short options, each followed by its argument, e.g. `-H 0`
          (lib.cli.toCommandLineShell
            (optionName: {
              option = "-${optionName}";
              sep = null;
              explicitBool = false;
            })
            {
              S = task.schedule.second;
              M = task.schedule.minute;
              H = task.schedule.hour;
              d = task.schedule.day;
              w = task.schedule.weekday;
              m = task.schedule.month;
              D = task.schedule.dayOfYear;
              W = task.schedule.weekOfYear;
              s = task.slack;
              R = task.randomDelay;
              J = task.jitter;
              T = task.timeWait;
              t = task.timeFile;
            }
          )
          "--"
          script
        ];
        respawn = true;
        log = { };
      }
      // lib.optionalAttrs (task.timeFile != null) {
        cache-dir = if task.user != null then "snooze/${task.user}" else "snooze/root";
        cache-dir-mode = "0700";
      }
    ) (lib.filterAttrs (_: task: task.enable) cfg.tasks);

    # this module supplies an implementation for `providers.scheduler`
    providers.scheduler.backend = "snooze";
  };
}
