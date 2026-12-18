{
  nixConfig = {
    extra-substituters = [
      "https://sparkles.cachix.org"
      "https://dlang-community.cachix.org"
      # Sparkles publishes its CI outputs here.
      "https://cache.sparkles.petar-kirov.dev"
    ];
    extra-trusted-public-keys = [
      "sparkles.cachix.org-1:CPQ+GG8UKQCNUyvCrgZj8p7P+7cYqpjmGAmUPlLwbZc="
      "dlang-community.cachix.org-1:eAX1RqX4PjTDPCAp/TvcZP+DYBco2nJBackkAJ2BsDQ="
      "cache.sparkles.petar-kirov.dev-1:pyBtPO/Mcyi5aJExiz7yfqnj9GLd65djkPwENpLFY00="
    ];
  };
  description = "WorkOS local development workspace";

  inputs = {
    sparkles.url = "github:PetarKirov/sparkles";
    nixpkgs.follows = "sparkles/nixpkgs";
    flake-parts.follows = "sparkles/flake-parts";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      perSystem =
        {
          pkgs,
          system,
          inputs',
          ...
        }:
        let
          toolchain = inputs'.sparkles.legacyPackages.d-toolchain;
          workos =
            pkgs.runCommand "workos"
              {
                nativeBuildInputs = toolchain.packages;
                inherit (toolchain) env;
              }
              ''
                mkdir -p "$out/bin"
                libs=${inputs.sparkles}/libs
                ldc2 -O2 -preview=in -preview=dip1000 -i=sparkles \
                  -I="$libs"/{core-cli,wired,reflection,base,test-attributes,fuzzy,build-primitives}/src \
                  -of="$out/bin/workos" ${./src}/*.d
              '';
          tools = with pkgs; [
            workos
            inputs'.sparkles.packages.ci
            inputs'.sparkles.packages.twoslash-extract
            nix
            git
            openssh
            gh
            glab
            jira-cli-go
            zellij
            fzf
            codex
            jq
            ripgrep
            fd
            poppler-utils
            tesseract
            curl
            sqlite
            (python3.withPackages (p: [
              p.pdfplumber
              p.openpyxl
            ]))
          ];
          withClaude = import inputs.nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg: pkgs.lib.getName pkg == "claude-code";
          };
          shell =
            extra:
            pkgs.mkShell {
              packages = tools ++ toolchain.packages ++ extra;
              shellHook = toolchain.shellExports;
              SPARKLES_SRC = "${inputs.sparkles}";
              # ci reads dependency files only below its designated source root.
              SPARKLES_DUB_SOURCES = "${inputs.sparkles}";
              SPARKLES_TWOSLASH_EXTRACT = pkgs.lib.getExe inputs'.sparkles.packages.twoslash-extract;
            };
        in
        {
          packages.default = workos;
          devShells.default = shell [ ];
          devShells.claude = shell [ withClaude.claude-code ];
        };
    };
}
