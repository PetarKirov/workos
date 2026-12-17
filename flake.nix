{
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
        { pkgs, system, ... }:
        let
          workos = pkgs.runCommand "workos" { nativeBuildInputs = [ pkgs.ldc ]; } ''
            mkdir -p "$out/bin"
            src=${inputs.sparkles}/libs/build-primitives/src
            ldc2 -O2 -preview=in -preview=dip1000 -I="$src" -of="$out/bin/workos" \
              ${./src/workos.d} "$src/sparkles/build_primitives/git_env.d"
          '';
          tools = with pkgs; [
            workos
            git
            openssh
            gh
            glab
            jira-cli-go
            zellij
            codex
            jq
            ripgrep
            fd
            poppler-utils
            tesseract
            curl
            sqlite
            ldc
            (python3.withPackages (p: [
              p.pdfplumber
              p.openpyxl
            ]))
          ];
          withClaude = import inputs.nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg: pkgs.lib.getName pkg == "claude-code";
          };
          shell = extra: pkgs.mkShell {
            packages = tools ++ extra;
            SPARKLES_SRC = "${inputs.sparkles}";
          };
        in
        {
          packages.default = workos;
          devShells.default = shell [ ];
          devShells.claude = shell [ withClaude.claude-code ];
        };
    };
}
