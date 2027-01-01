{
  lib,
  stdenv,
  buildNpmPackage,
  fetchFromGitHub,
  autoPatchelfHook,
  bun,
  makeBinaryWrapper,
  nix-update-script,
}:
buildNpmPackage (finalAttrs: {
  pname = "tweets-2-bsky";
  version = "2.1.0-unstable-2026-12-17";

  src = fetchFromGitHub {
    owner = "j4ckxyz";
    repo = "tweets-2-bsky";
    rev = "79acf8d2f19350db1abab6cb1945f55285b1d22f";
    hash = "sha256-uauKtI8XSowMLKJuCcbhpNAhQ32CnLs+f6Bh5o+yOAc=";
  };

  npmDepsHash = "sha256-3/fG512fXP6aKMDOxnHyStnOLKkYgeic3r2/JpACzQo=";
  npmRebuildFlags = ["--ignore-scripts"];
  # Skips the prebuild script, which runs `bun upgrade`.
  npmBuildFlags = ["--ignore-scripts"];

  nativeBuildInputs = [
    autoPatchelfHook
    makeBinaryWrapper
  ];

  # sharp's prebuilt libvips
  buildInputs = [(lib.getLib stdenv.cc.cc)];
  autoPatchelfIgnoreMissingDeps = ["libc.musl-*"];

  # update.sh is left out, which disables the dashboard's self-updater.
  installPhase = ''
    runHook preInstall

    npm prune --omit=dev --no-save --ignore-scripts

    app=$out/lib/tweets-2-bsky
    mkdir -p $app/web
    cp -R package.json dist public node_modules $app/
    cp -R web/dist $app/web/dist

    makeWrapper ${lib.getExe bun} $out/bin/tweets-2-bsky \
      --set-default NODE_ENV production \
      --add-flags $app/dist/index.js
    makeWrapper ${lib.getExe bun} $out/bin/tweets-2-bsky-cli \
      --set-default NODE_ENV production \
      --add-flags $app/dist/cli.js

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script {extraArgs = ["--flake" "--version=branch"];};

  meta = {
    description = "Crossposts from Twitter/X to Bluesky, with a web dashboard";
    homepage = "https://github.com/j4ckxyz/tweets-2-bsky";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [mistyttm];
    platforms = ["x86_64-linux"];
    mainProgram = finalAttrs.pname;
  };
})
