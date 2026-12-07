# Installation and troubleshooting

> These instructions describe LocAlignR 0.4.0. Native installer validation was completed on Apple Silicon macOS and Windows x86-64; native Intel macOS and Linux runtime testing remains unconfirmed.

## Windows

Use the Windows x86-64 installer from [GitHub Releases](https://github.com/franciscolobo/LocAlignR/releases). Windows 10 version 1809 or later and Windows 11 are the intended targets. Internet access and sufficient local disk space are required. The installer runs without elevation, subject to local IT policy.

The installer creates `%LOCALAPPDATA%\LocAlignR\envs\localignr`, reuses Conda when available or installs private Miniforge under the application directory, installs `r-localignr-windows=0.4.0`, and provisions official BLAST+ 2.17.0 and DIAMOND 2.2.8 directly from upstream. The installer uses R 4.5, includes rsvg and png for graphical exports, and installs checksum-pinned CRAN DuckDB 2.0.1 separately from Conda. Taxonomy-aware Swiss-Prot provisioning is mandatory: choose a database parent outside the application directory (default `%LOCALAPPDATA%\LocAlignR-databases`). The installer verifies the curated archive checksum, prepares NCBI taxonomy mappings, builds and validates both indexes, and registers them. Existing custom databases are preserved; a repeat installation can create a new database destination. Close LocAlignR before installation or upgrade.

### Verify and launch

Open LocAlignR using its Start menu entry or optional desktop shortcut. The Diagnostics tab reports detected engine paths and versions. If installation fails, inspect the Inno Setup log in `%TEMP%` (look for `Setup Log ... .txt`).

To verify the downloaded installer checksum in PowerShell, from the extracted download directory:

```powershell
Get-FileHash -Algorithm SHA256 -Path .\LocAlignR-0.4.0-Windows-x86_64-Setup.exe
Get-Content .\SHA256SUMS.txt
```

Compare the hashes for the same filename. A checksum does not substitute for a trusted signature. The current installer is unsigned; on managed machines, request IT approval if SmartScreen blocks it. Do not disable security protections.

### Installation troubleshooting

If installation fails, keep the complete Setup log and identify the failing stage before retrying. The Windows installer sets a process-local initial BLAST LMDB mapping of 512 MiB for curated indexing, then restores the prior environment value. No manual environment configuration is normally required. Do not disable endpoint security or delete existing databases. Older dedicated runtimes containing Conda-managed BLAST or DuckDB may be rejected by the installer; preserve the registry and databases and consult the installation log before replacing a runtime.

### Uninstall

Close LocAlignR, then select LocAlignR in Windows Settings > Apps > Installed apps > Uninstall. Alternatively run `%LOCALAPPDATA%\LocAlignR\unins000.exe` if present. The uninstaller removes the dedicated runtime and offers to remove installer-owned private Miniforge. It preserves external Conda installations and separately stored databases and registry. Back up data before uninstalling.

## macOS

Use the macOS installer archive from GitHub Releases: `LocAlignR-0.4.0-macOS-arm64.zip` for Apple Silicon or `LocAlignR-0.4.0-macOS-x86_64.zip` for Intel. Extract it and open **LocAlignR Installer.app**; follow the Terminal prompts. The same script-based installer supports Apple Silicon and Intel and selects the appropriate Miniforge bootstrap when needed. It installs a named `localignr` Conda environment and can create a launcher in `~/Applications/LocAlignR.app`. Existing Conda is reused when detected. No administrator privileges are normally needed for user-local installation.

Verify the archive using `shasum -a 256 <archive-filename>` (replace the placeholder with the downloaded filename) and compare with the release checksum. The installer is not Developer ID signed or notarized; see the [README security instructions](../README.md#macos-security-warning). If a managed computer blocks the app, consult IT. For runtime errors, inspect the Terminal output and, if a launcher was created, `~/Library/Logs/LocAlignR/launcher.log`.

To uninstall a dedicated macOS runtime, close LocAlignR and confirm the environment is not shared, then run `conda env remove -n localignr`. Remove the LocAlignR launcher from `~/Applications` if desired. Preserve any databases, configuration and Conda installations you still need.

## Linux and manual macOS installation

Install [Miniforge](https://github.com/conda-forge/miniforge) if Conda is not available. Create a fresh named environment without changing global channel configuration:

```bash
conda create -n localignr -y --override-channels --strict-channel-priority \
  -c conda-forge -c bioconda -c franciscolobo \
  r-localignr=0.4.0
conda activate localignr
blastp -version
makeblastdb -version
diamond version
R -e 'LocAlignR::run_app()'
```

The package installs R, required R packages and alignment engines. The 0.4.0 package includes DBI and DuckDB for taxonomy support and rsvg and png for graphical exports. Do not install the two LocAlignR Conda variants in the same environment.

### Optional taxonomy-aware Swiss-Prot (macOS/Linux)

Swiss-Prot provisioning is optional on macOS and for manual Conda installations, but mandatory in the Windows installer. The macOS installer calls the shared provisioning script shipped with the installed R package. On Linux or for manual installation, use the same script from the activated environment:

```bash
Rscript --vanilla -e 'source(system.file("scripts/check_taxonomy_install.R", package="LocAlignR", mustWork=TRUE))'
PROVISION=$(Rscript --vanilla -e 'cat(system.file("scripts/provision_curated_taxonomy.R", package="LocAlignR", mustWork=TRUE))')
REGISTRY=$(Rscript --vanilla -e 'cat(file.path(tools::R_user_dir("LocAlignR","config"),"user_dbs.yml"))')
DB_ROOT="$HOME/LocAlignR-databases"
mkdir -p "$DB_ROOT"
Rscript --vanilla "$PROVISION" "$DB_ROOT" "$REGISTRY"
```

Close LocAlignR before provisioning. Choose a different parent folder if the versioned destination already exists. The shared backend uses the installed manifest, verifies the download, prepares or reuses NCBI taxonomy resources, creates both indexes and a shared composition database, and updates the registry only after validation. Existing database files are not removed. Skipping provisioning keeps existing registry entries; legacy non-taxonomy indexes remain usable.

For an existing taxonomy-aware registry that predates the persistent sidecars, explicitly prepare existing snapshots before preparing composition (no downloads or reindexing):

```bash
Rscript --vanilla "$(Rscript --vanilla -e 'cat(system.file("scripts/prepare_taxonomy_duckdb.R", package="LocAlignR", mustWork=TRUE))')"
Rscript --vanilla "$(Rscript --vanilla -e 'cat(system.file("scripts/prepare_taxonomy_composition.R", package="LocAlignR", mustWork=TRUE))')" "$REGISTRY"
```

Only run these migration commands if there are existing valid taxonomy snapshots and registered taxonomy-aware databases. They are not needed after fresh provisioning. Existing Conda environments may be upgraded using `conda install -n localignr --override-channels --strict-channel-priority -c conda-forge -c bioconda -c franciscolobo r-localignr=0.4.0` after closing the application. Back up the registry first.

## Tool discovery and configuration

LocAlignR checks `PATH` first. If a tool cannot be found there, it can use a corresponding environment variable: `LOCALIGN_BLASTP`, `LOCALIGN_BLASTN`, `LOCALIGN_BLASTX`, `LOCALIGN_TBLASTN`, `LOCALIGN_TBLASTX`, `LOCALIGN_MAKEBLASTDB` or `LOCALIGN_DIAMOND`. These are normally unnecessary.

The Diagnostics tab reports the detected paths. User preferences and the database registry reside in the platform-specific R user configuration directory. Obtain it in R with:

```r
tools::R_user_dir("LocAlignR", "config")
LocAlignR::localignr_log_file()
```

Review logs before sharing them. Use local registered databases for offline/private searches; selecting remote BLAST `nr` or `nt` sends queries to NCBI.
