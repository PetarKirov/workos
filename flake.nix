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
          tools = with pkgs; [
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
          devShells.default = shell [ ];
          devShells.claude = shell [ withClaude.claude-code ];
        };
    };
}
