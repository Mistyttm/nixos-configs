{...}: {
  flake-file.inputs.git-hooks-nix = {
    url = "github:cachix/git-hooks.nix";
    group = "tooling";
  };

  perSystem = {pkgs, ...}: {
    formatter = pkgs.alejandra;

    pre-commit = {
      # tack-generated resolver
      settings.excludes = ["^\\.tack/"];
      settings.hooks = {
        deadnix = {
          enable = true;
          package = pkgs.deadnix;
          settings = {
            edit = true;
          };
        };
        commitizen = {
          enable = true;
          # nixpkgs has deprecated 3; commitizen caps it below 2.
          package = pkgs.commitizen.overridePythonAttrs (old: {
            pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["deprecated"];
            # Newer pytest-regressions looks snapshots up by parameter ID.
            preCheck =
              (old.preCheck or "")
              + ''
                pushd tests/commands/test_changelog_command
                ln -s test_breaking_change_content_v1_beta_*_nfooter_content_.md test_breaking_change_content_v1_beta_commit_message0_.md
                ln -s test_breaking_change_content_v1_beta_*_nbody_content_*.md test_breaking_change_content_v1_beta_commit_message1_.md
                popd
              '';
          });
        };
        alejandra = {
          enable = true;
          package = pkgs.alejandra;
        };
      };
    };
  };
}
