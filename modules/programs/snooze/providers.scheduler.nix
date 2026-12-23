{ config, lib, ... }:
let
  cfg = config.providers.scheduler;
in
{
  options.providers.scheduler = {
    backend = lib.mkOption {
      type = lib.types.enum [ "snooze" ];
    };
  };

  config = lib.mkIf (cfg.backend == "snooze") {
    providers.scheduler.supportedFeatures = {
      user = true;
      persistent = true;
      randomDelay = true;
    };

    programs.snooze.tasks = lib.mapAttrs (
      _: task:
      let
        schedule =
          if task.interval == "minutely" then
            {
              hour = "*";
              minute = "*";
            }
          else if task.interval == "5m" then
            {
              hour = "*";
              minute = "/5";
            }
          else if task.interval == "15m" then
            {
              hour = "*";
              minute = "/15";
            }
          else if task.interval == "30m" then
            {
              hour = "*";
              minute = "/30";
            }
          else if task.interval == "hourly" then
            { hour = "*"; }
          else if task.interval == "daily" then
            { }
          else if task.interval == "weekly" then
            { weekday = "0"; }
          else if task.interval == "monthly" then
            { day = "1"; }
          else
            throw "Unsupported snooze interval: ${task.interval}";

        slack =
          if task.interval == "minutely" then
            "60"
          else if task.interval == "5m" then
            "5m"
          else if task.interval == "15m" then
            "15m"
          else if task.interval == "30m" then
            "30m"
          else if task.interval == "hourly" then
            "1h"
          else if task.interval == "daily" then
            "1d"
          else if task.interval == "weekly" then
            "7d"
          else if task.interval == "monthly" then
            "28d"
          else
            throw "Unsupported snooze interval: ${task.interval}";

        # snooze accepts any jitter duration, so spread runs over a good part of the interval,
        # at most a quarter of it so a delayed run never reaches the next scheduled time
        jitter =
          if task.interval == "minutely" then
            "15"
          else if task.interval == "5m" then
            "1m"
          else if task.interval == "15m" then
            "3m"
          else if task.interval == "30m" then
            "5m"
          else if task.interval == "hourly" then
            "15m"
          else if task.interval == "daily" then
            "6h"
          else if task.interval == "weekly" then
            "1d"
          else if task.interval == "monthly" then
            "7d"
          else
            throw "Unsupported snooze interval: ${task.interval}";
      in
      {
        inherit (task) user command;
        inherit schedule slack;

        timeFile = lib.mkIf (!task.persistent) null;
        jitter = lib.mkIf task.randomDelay jitter;
      }
    ) cfg.tasks;
  };
}
