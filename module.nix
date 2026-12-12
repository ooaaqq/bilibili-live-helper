{ package, healthProbe }:
{ lib, config, ... }:
let
  cfg = config.services.bilibili-live-helper;
in
{
  options.services.bilibili-live-helper = {
    enable = lib.mkEnableOption "the Bilibili live task runner";

    configFile = lib.mkOption {
      type = lib.types.path;
      description = "The public Bilibili Live Helper YAML configuration.";
    };

    healthProbe = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = healthProbe;
    };
    healthPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "/healthz";
    };
    healthPort = lib.mkOption {
      type = lib.types.port;
      default = 22365;
    };
    accessKeyPath = lib.mkOption { type = lib.types.str; };
    lefTokenPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
  };
  config = lib.mkIf cfg.enable {
    environment.etc."bilibili-live-helper/config.yaml".source = cfg.configFile;

    systemd.services.bilibili-live-helper = {
      description = "Bilibili Live Helper";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [
        "network-online.target"
      ];
      serviceConfig = {
        Type = "exec";
        LoadCredential = [
          "access_key:${cfg.accessKeyPath}"
        ]
        ++ lib.optional (cfg.lefTokenPath != null) "lef:${cfg.lefTokenPath}";
        Environment = [
          "BILIBILI_LIVE_HELPER_CONFIG=/etc/bilibili-live-helper/config.yaml"
          "BILIBILI_LIVE_HELPER_ACCESS_KEY_FILE=%d/access_key"
          "BILIBILI_LIVE_HELPER_DATABASE=/var/lib/bilibili-live-helper/state.sqlite"
          "BILIBILI_LIVE_HELPER_HEALTH_PORT=${toString cfg.healthPort}"
        ]
        ++ lib.optional (cfg.lefTokenPath != null) "BILIBILI_LIVE_HELPER_LEF_TOKEN_FILE=%d/lef";
        ExecStart = "${package}/bin/bilibili-live-helper run";
        DynamicUser = true;
        StateDirectory = "bilibili-live-helper";
        StateDirectoryMode = "0700";
        UMask = "0077";
        Restart = "on-failure";
        RestartSec = "30s";
        TimeoutStopSec = "30s";
        MemoryMax = "256M";
        CapabilityBoundingSet = "";
        LockPersonality = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectSystem = "strict";
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
      };
    };

  };
}
