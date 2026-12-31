{ pkgs, self }:

let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;
  nixosSystem = import (pkgs.path + "/nixos/lib/eval-config.nix");

  baseModule = {
    system.stateVersion = "24.11";
    services.rustfs = {
      enable = true;
      package = self.packages.${system}.default;
      accessKeyFile = "/etc/rustfs-access-key";
      secretKeyFile = "/etc/rustfs-secret-key";
    };
  };

  evaluate = module:
    (nixosSystem {
      inherit system;
      modules = [ self.nixosModules.rustfs baseModule module ];
    }).config;

  legacyLocal = evaluate {
    services.rustfs.volumes = "/mnt/rustfs0,/mnt/rustfs1";
  };

  headless = evaluate {
    services.rustfs = {
      volumes = "/mnt/rustfs0";
      consoleEnable = false;
    };
  };
  headlessOn9001 = evaluate {
    services.rustfs = {
      volumes = "/mnt/rustfs0";
      consoleEnable = false;
      address = ":9001";
    };
  };
  custom = evaluate {
    services.rustfs = {
      volumes = "/mnt/rustfs0";
      consoleEnable = false;
      consoleAddress = "127.0.0.1:9191";
      extraEnvironmentVariables.RUSTFS_ADMIN_LEGACY_ON_S3 = "true";
    };
  };

  invalidMultiPool = evaluate {
    services.rustfs.pools = [
      { volumes = [ "/mnt/rustfs0" ]; }
      { volumes = [ "/mnt/rustfs1" "/mnt/rustfs2" ]; }
    ];
  };

  hasFailedAssertion = configuration: lib.any (entry: !entry.assertion) configuration.assertions;
  localEnvironment = legacyLocal.systemd.services.rustfs.environment;
  ok =
    localEnvironment.RUSTFS_VOLUMES == "/mnt/rustfs0 /mnt/rustfs1"
    && localEnvironment.RUSTFS_ADMIN_LEGACY_ON_S3 == "false"
    && localEnvironment.RUSTFS_CONSOLE_ADDRESS == ":9001"
    && localEnvironment.RUSTFS_CONSOLE_S3_ENDPOINT == "http://127.0.0.1:9000"
    && localEnvironment.RUSTFS_CONSOLE_STS_ENDPOINT == "http://127.0.0.1:9000"
    && localEnvironment.RUSTFS_CORS_ALLOWED_ORIGINS == "http://127.0.0.1:9001"
    && !(headless.systemd.services.rustfs.environment ? RUSTFS_CONSOLE_STS_ENDPOINT)
    && headless.systemd.services.rustfs.environment.RUSTFS_CONSOLE_ENABLE == "false"
    && headless.systemd.services.rustfs.environment.RUSTFS_CONSOLE_ADDRESS == "127.0.0.1:9001"
    && headless.systemd.services.rustfs.environment.RUSTFS_ADMIN_LEGACY_ON_S3 == "false"
    && headlessOn9001.systemd.services.rustfs.environment.RUSTFS_CONSOLE_ADDRESS == "127.0.0.1:9002"
    && custom.systemd.services.rustfs.environment.RUSTFS_CONSOLE_ADDRESS == "127.0.0.1:9191"
    && custom.systemd.services.rustfs.environment.RUSTFS_ADMIN_LEGACY_ON_S3 == "true"
    && hasFailedAssertion invalidMultiPool;
in
assert ok;
pkgs.runCommand "rustfs-module-options-test" { } ''
  touch $out
''
