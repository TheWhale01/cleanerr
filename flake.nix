{
  description = "Torrent directory cleaner";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };
  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    flake-utils.lib.eachSystem supportedSystems (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        pythondeps = with pkgs.python3Packages; [
          transmission-rpc
        ];
      in
      {
        packages.default = pkgs.python3Packages.buildPythonApplication {
          pname = "cleanerr";
          version = "1.0.0";
          src = ./.;
          pyproject = true;
          build-system = with pkgs.python3Packages; [
            setuptools
            wheel
          ];
          dependencies = pythondeps;
          doCheck = false;
        };
        devShells.${pkgs.stdenv.hostPlatform.system}.default = pkgs.mkShell {
          packages = with pkgs; [
            basedpyright
            ruff
            python3
          ] ++ pythondeps;
          shellHook = ''
            echo "Python version: $(python3 --version)"
          '';
        };
      }
    )
    // {
      nixosModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.services.cleanerr;
          pkg = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        in
        {
          options.services.cleanerr = {
            enable = lib.mkEnableOption "Enable the cleanerr service.";
            schedule = lib.mkOption {
              type = lib.types.str;
              default = "daily";
              description = "When to run the service (systemd calendar format).";
            };
            downloadDir = lib.mkOption {
              type = lib.types.str;
              default = "~/Downloads";
              description = "Directory where your transmission downloads torrents.";
            };
            transmissionUrl = lib.mkOption {
              type = lib.types.str;
              default = "http://127.0.0.1:9091";
              description = "URL of the transmission instance.";
            };
            ignoredDirectories = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "List of directory names to ignore.";
            };
            environmentFile = lib.mkOption {
              type = lib.types.path;
              default = null;
              description = "Environment file to declare secrets like transmission username and password.";
            };
            user = lib.mkOption {
              type = lib.types.str;
              default = "cleanerr";
              description = "User to run the service.";
            };
            group = lib.mkOption {
              type = lib.types.str;
              default = "cleanerr";
              description = "Group to run the service.";
            };
          };
          config = lib.mkIf cfg.enable {
            users.users.${cfg.user} = {
              isSystemUser = true;
              group = "${cfg.group}";
              description = "Service user from cleanerr.";
            };
            users.groups.${cfg.group} = { };
            systemd.services.cleanerr = {
              description = "Torrent directory cleaner";
              wantedBy = [ "multi-user.target" ];
              startAt = cfg.schedule;
              script = "${pkg}/bin/cleanerr";
              serviceConfig = {
                Type = "oneshot";
                User = "${cfg.user}";
                Group = "${cfg.group}";
                EnvironmentFile = cfg.environmentFile;
                Environment = [
                  "DOWNLOAD_DIR=${cfg.downloadDir}"
                  "TRANSMISSION_URL=${cfg.transmissionUrl}"
		  "IGNORED_DIRECTORIES=${builtins.concatStringsSep ";" cfg.ignoredDirectories}"
                ];
                ProtectSystem = "full";
                ProtectHome = "read-only";
                PrivateTmp = true;
              };
            };
            systemd.services."cleanerr" = {
              after = [ "podman-transmission.service" ];
              requires = [ "podman-transmission.service" ];
            };
          };
        };
    };
}
