{
  lib,
  buildNpmPackage,
  importNpmLock,
  inputs,
}:
buildNpmPackage (finalAttrs: {
  pname = "nib-vscode";
  inherit (lib.importJSON "${finalAttrs.src}/package.json") version;

  src = "${inputs.nib}/editors/vscode";

  # Hashes come from upstream's lockfile, so input updates need no changes here
  npmDeps = importNpmLock {npmRoot = finalAttrs.src;};
  inherit (importNpmLock) npmConfigHook;

  # vsce's keytar would otherwise be compiled
  npmFlags = ["--ignore-scripts"];

  installPhase = ''
    runHook preInstall

    npm prune --omit=dev --ignore-scripts
    dest=$out/share/vscode/extensions/${finalAttrs.passthru.vscodeExtUniqueId}
    mkdir -p "$dest"
    cp -r ${finalAttrs.src}/package.json README.md out node_modules "$dest/"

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
