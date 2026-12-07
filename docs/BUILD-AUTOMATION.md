# Build automation

LocAlignR distributes two Conda packages containing the same R application: `r-localignr` for macOS/Linux (with Conda-managed alignment engines) and `r-localignr-windows` for the Windows installer (engines downloaded directly from upstream). Do not install both in one environment.

## Standard package

For version 0.4.0 the standard package was built manually with `conda-build recipe --no-anaconda-upload --override-channels -c conda-forge -c bioconda -c franciscolobo`. The local script `scripts/build-and-upload.sh` is an alternative workflow; review its configuration before using it. See its `--help` for supported arguments. For a same-version update, bump the build number and first build/test without uploading:

```bash
bash scripts/build-and-upload.sh --bump-build --skip-upload
```

Review the reported archive and validation output. Use `--skip-build --package-path /absolute/path/to/archive` to validate and upload that exact archive when ready. Keep `DESCRIPTION` and both recipe versions synchronized. Inspect the actual package name, version and build number; never overwrite a published archive. Credentials should be kept outside Git (e.g. interactive Anaconda.org login or an authorized API token in the ignored `.env` file). Do not disable TLS verification.

The legacy `.github/workflows/build-conda.yml` is retained for manual use only; its automatic tag trigger has been removed and uploads default to disabled. Its older runner and build-tool configuration has not been revalidated; use the tested local script for releases until the legacy workflow is modernized.

## Windows package and installer

See [Windows BUILD.md](../installers/windows/BUILD.md). The manual **Build Windows Installer** GitHub Actions workflow compiles the committed installer source and produces a downloadable artifact and checksum. It does not publish to Anaconda.org or GitHub Releases.

## macOS installer

On macOS, run `zsh installers/macos/build_installer.sh` from the repository root. It creates the script-based installer app and the two ZIP filenames in `installers/macos/dist/`. Both ZIPs package the same script-based app; its bootstrap selects the target architecture at installation time. The installer pins the standard Conda package to the version in its payload; the builder checks that this matches DESCRIPTION. Archive names derive from DESCRIPTION. Verify the installed version during release testing.

## Validate local packages before upload

Use the indexed local build channel and install by package name and version in a fresh environment. Passing a local archive directly to `conda create` may bypass dependency resolution. Check that `Rscript` comes from the test environment, load LocAlignR and source `system.file("scripts/check_graphics_install.R", package="LocAlignR", mustWork=TRUE)` from R. Test the Windows package separately; its macOS smoke test does not establish native Windows compatibility. Upload only the validated artifacts, without overwriting existing builds.

## Release procedure

Review the version, license and dependencies; validate the Conda archives; compile both desktop installers; verify checksums; test installation and uninstallation; create a draft GitHub release with the validated artifacts and release notes. Publish only after reviewing the exact downloadable files. Keep GitHub Actions artifacts separately until publication because they expire.
