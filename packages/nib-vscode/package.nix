{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage (finalAttrs: {
  pname = "nib-vscode";
  version = "0.1.0-unstable-2026-12-29";

  src = fetchFromGitHub {
    owner = "manic-systems";
    repo = "nib";
    rev = "40ff5aa02bc99da986bdfddbb3b9435e524523cf";
    hash = "sha256-DGjKdBecDTS30nb7tbRZsNtIOZSAi0E75ICd7hSbJvk=";
  };
  sourceRoot = "${finalAttrs.src.name}/editors/vscode";

  npmDepsHash = "sha256-Gya24Svw5USukif1U0ekgyrSQNrdFUP5hk2xdY0kMGw=";

  # vsce's keytar would otherwise be compiled
  npmFlags = ["--ignore-scripts"];

  installPhase = ''
    runHook preInstall

    npm prune --omit=dev --ignore-scripts
    dest=$out/share/vscode/extensions/${finalAttrs.passthru.vscodeExtUniqueId}
    mkdir -p "$dest"
    cp -r package.json README.md out node_modules "$dest/"

    runHook postInstall
  '';

  # Read by home-manager to generate extensions.json
  passthru = {
    vscodeExtPublisher = "manic-systems";
    vscodeExtName = "nib";
    vscodeExtUniqueId = "manic-systems.nib";
  };

  meta = {
    description = "VS Code client for the nib Nix language server";
    homepage = "https://github.com/manic-systems/nib";
    license = lib.licenses.eupl12;
    maintainers = with lib.maintainers; [mistyttm];
  };
})
