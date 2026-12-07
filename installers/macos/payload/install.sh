#!/bin/zsh
set -euo pipefail

# ----------------------------
# LocAlignR macOS installer
# ----------------------------

APP_NAME="LocAlignR"

# Initialized after the conda environment is created (see
# initialize_user_config_paths()). Resolved via tools::R_user_dir() so this
# always matches exactly what inst/app/R/02_user_db_registry.R computes at
# runtime -- a previous version of this script hardcoded these paths
# (~/Library/Application Support/LocAlignR/config/user_dbs.yml), which
# silently diverged from the app's real config location
# (~/Library/Preferences/org.R-project.R/R/LocAlignR/user_dbs.yml) and
# caused the installer to write a file the app never read.
USER_CFG_DIR=""
USER_DB_YML=""

# Your conda channels (adjust once you publish)
# Keep this order: conda-forge first, then bioconda, then your channel, with strict priority.
CF="conda-forge"
BC="bioconda"
MYCHAN="franciscolobo"   # e.g. "localignr" or your org channel

# Package name in conda
PKG="r-localignr"

# Conda environment name
ENV_NAME="localignr"

# Miniforge bootstrap (when conda is missing)
MINIFORGE_VERSION="25.3.1-0"        # choose a version and keep it pinned
MINIFORGE_PREFIX="$HOME/miniforge3" # install location

# Fill these after you decide the exact installer build:
MINIFORGE_SHA256_ARM64="d9eabd1868030589a1d74017b8723b01cf81b5fec1b9da8021b6fa44be7bbeae"
MINIFORGE_SHA256_X86_64="6c09a3550bb65bdb6d3db6f6c2b890b987b57189f3b71c67a5af49943d2522e8"

# Version
APP_VERSION="0.4.0"

# Helpers
say() { print -r -- "$@"; }
die() { say "ERROR: $*"; exit 1; }

resolve_runtime_bin() {
  # args: command name
  local cmd="$1"
  local p=""

  # Prefer a real executable path, not a shell function alias
  p="$(whence -p "$cmd" 2>/dev/null || true)"
  if [[ -n "$p" && -x "$p" ]]; then
    printf '%s\n' "$p"
    return 0
  fi

  p="$(command -v "$cmd" 2>/dev/null || true)"
  if [[ -n "$p" && -x "$p" ]]; then
    printf '%s\n' "$p"
    return 0
  fi

  return 1
}

normalize_conda_bin() {
  local raw="$1"
  local p=""

  [[ -n "$raw" ]] || return 1

  if [[ "$raw" == */* && -x "$raw" ]]; then
    p="$raw"
  else
    p="$(resolve_runtime_bin "$raw" || true)"
  fi

  [[ -n "$p" && -x "$p" ]] || return 1

  p="$(cd "$(dirname "$p")" && pwd)/$(basename "$p")"
  printf '%s\n' "$p"
}

ask_yes_no() {
  local prompt="$1"
  local reply
  reply=$(osascript -e "button returned of (display dialog \"$prompt\" buttons {\"Skip\",\"Continue\"} default button \"Continue\")" 2>/dev/null || true)
  [[ "$reply" == "Continue" ]]
}

ask_choice() {
  # args: prompt, choices (comma-separated)
  local prompt="$1"
  local choices_csv="$2"
  osascript -e "choose from list {${choices_csv}} with prompt \"$prompt\" default items {item 1 of {${choices_csv}}}" 2>/dev/null || true
}

ask_folder() {
  osascript -e 'POSIX path of (choose folder with prompt "Choose a folder")' 2>/dev/null || true
}

require_continue() {
  local msg="$1"
  ask_yes_no "$msg" || exit 0
}

#dl_file() {
#  # args: url, outpath
#  local url="$1"
#  local out="$2"
#
#  if [[ "$url" == file://* ]]; then
#    local src="${url#file://}"
#    [[ -f "$src" ]] || die "Local file not found: $src"
#    cp -f "$src" "$out"
#  else
#    curl -fL "$url" -o "$out" || die "Download failed: $url"
#  fi
#}

download_file() {
    local url="$1"
    local output_file="$2"
    local curl_command

    # On macOS, prefer the system curl because it uses the macOS certificate
    # trust store. Conda's OpenSSL-based curl may fail on institutional networks
    # that insert a locally trusted certificate into the HTTPS chain.
    if [[ "$(uname -s)" == "Darwin" && -x "/usr/bin/curl" ]]; then
        curl_command="/usr/bin/curl"
    elif command -v curl >/dev/null 2>&1; then
        curl_command="$(command -v curl)"
    else
        echo "ERROR: curl is required but was not found." >&2
        return 1
    fi

    echo "  Fetching: $(basename "$output_file")"

    if ! "$curl_command" \
        --fail \
        --location \
        --show-error \
        --progress-bar \
        --output "$output_file" \
        "$url"
    then
        echo "ERROR: Download failed: $url" >&2
        rm -f "$output_file"
        return 1
    fi
}

verify_sha256() {
  # args: filepath, expected_sha256
  local fp="$1"
  local exp="$2"
  [[ -n "$exp" ]] || die "Missing expected sha256 for $fp"
  local got
  got="$(shasum -a 256 "$fp" | awk '{print $1}')"
  [[ "$got" == "$exp" ]] || die "SHA256 mismatch for $fp"
}

initialize_user_config_paths() {
  local resolved_dir

  resolved_dir="$(
    "$CONDA_BIN" run -n "$ENV_NAME" Rscript -e '
      cat(tools::R_user_dir("LocAlignR", which = "config"))
    '
  )" || die "Failed to resolve the LocAlignR configuration directory."

  [[ -n "$resolved_dir" ]] ||
    die "Resolved LocAlignR configuration directory is empty."

  USER_CFG_DIR="$resolved_dir"
  USER_DB_YML="${USER_CFG_DIR}/user_dbs.yml"

  mkdir -p "$USER_CFG_DIR" ||
    die "Failed to create configuration directory: $USER_CFG_DIR"

  say "LocAlignR configuration directory: $USER_CFG_DIR"
  say "Database registry: $USER_DB_YML"
}

create_gui_launcher() {
  local target_dir="$HOME/Applications"
  local app="$target_dir/LocAlignR.app"
  local contents="$app/Contents"
  local macos="$contents/MacOS"

  mkdir -p "$macos" || die "Failed to create ~/Applications."

  local app_version="$APP_VERSION"
  local install_bin=""

  install_bin="$(normalize_conda_bin "${CONDA_BIN:-}" || true)"
  [[ -n "$install_bin" && -x "$install_bin" ]] || die "Could not resolve installer conda/mamba executable."

  cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
  <dict>
    <key>CFBundleName</key>
    <string>LocAlignR</string>
    <key>CFBundleDisplayName</key>
    <string>LocAlignR</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.franciscolobo.localignr</string>
    <key>CFBundleVersion</key>
    <string>${app_version}</string>
    <key>CFBundleShortVersionString</key>
    <string>${app_version}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>LocAlignR</string>
    <key>LSMinimumSystemVersion</key>
    <string>10.15</string>
  </dict>
</plist>
PLIST

  cat > "$macos/LocAlignR" <<SH
#!/bin/zsh
set -uo pipefail

ENV_NAME="${ENV_NAME}"
INSTALL_BIN="${install_bin}"

LOG_DIR="\$HOME/Library/Logs/LocAlignR"
LOG_FILE="\$LOG_DIR/launcher.log"
mkdir -p "\$LOG_DIR" >/dev/null 2>&1 || true

log() {
  print -r -- "[\$(date '+%Y-%m-%d %H:%M:%S')] \$*" >> "\$LOG_FILE"
}

die_with_dialog() {
  local msg="\$1"
  log "ERROR: \$msg"
  osascript -e "display dialog \\"\$msg\\" buttons {\\"OK\\"} default button 1 with icon stop" >/dev/null 2>&1 || true
  exit 1
}

{
  print -r -- ""
  print -r -- "============================================================"
  print -r -- "[\$(date '+%Y-%m-%d %H:%M:%S')] Starting LocAlignR launcher"
} >> "\$LOG_FILE"

log "HOME=\$HOME"
log "PATH=\$PATH"
log "INSTALL_BIN=\$INSTALL_BIN"

CANDIDATES=(
  "\$INSTALL_BIN"
  "\$HOME/miniforge3/bin/conda"
  "\$HOME/miniconda3/bin/conda"
  "\$HOME/mambaforge/bin/conda"
  "\$HOME/miniforge3/bin/mamba"
  "\$HOME/miniconda3/bin/mamba"
  "\$HOME/mambaforge/bin/mamba"
  "\$HOME/miniforge3/bin/micromamba"
  "\$HOME/miniconda3/bin/micromamba"
  "\$HOME/mambaforge/bin/micromamba"
)

CONDA_BIN=""
for c in "\${CANDIDATES[@]}"; do
  if [[ -n "\$c" && -x "\$c" ]]; then
    CONDA_BIN="\$c"
    break
  fi
done

log "Selected runtime executable: \${CONDA_BIN:-<none>}"

if [[ -z "\$CONDA_BIN" || ! -x "\$CONDA_BIN" ]]; then
  die_with_dialog "LocAlignR could not find conda, mamba, or micromamba. Please re-run the LocAlignR installer.

Log file:
\$LOG_FILE"
fi

ENV_CHECK_OUT="\$( "\$CONDA_BIN" run -n "\$ENV_NAME" R -q -e '1' 2>&1 )"
ENV_CHECK_STATUS=\$?
log "Environment check exit status: \$ENV_CHECK_STATUS"
if [[ -n "\$ENV_CHECK_OUT" ]]; then
  print -r -- "\$ENV_CHECK_OUT" >> "\$LOG_FILE"
fi
if [[ \$ENV_CHECK_STATUS -ne 0 ]]; then
  die_with_dialog "LocAlignR environment '\$ENV_NAME' was not found or is broken. Please re-run the LocAlignR installer.

Log file:
\$LOG_FILE"
fi

PKG_CHECK_OUT="\$( "\$CONDA_BIN" run -n "\$ENV_NAME" R -q -e 'packageVersion("LocAlignR")' 2>&1 )"
PKG_CHECK_STATUS=\$?
log "Package check exit status: \$PKG_CHECK_STATUS"
if [[ -n "\$PKG_CHECK_OUT" ]]; then
  print -r -- "\$PKG_CHECK_OUT" >> "\$LOG_FILE"
fi
if [[ \$PKG_CHECK_STATUS -ne 0 ]]; then
  die_with_dialog "LocAlignR is not installed in the conda environment '\$ENV_NAME'. Please re-run the LocAlignR installer.

Log file:
\$LOG_FILE"
fi

osascript -e 'display dialog "Starting LocAlignR.\n\nA browser window will open in a few seconds.\n\nIf startup fails, please send the launcher log in ~/Library/Logs/LocAlignR/launcher.log." buttons {"OK"} default button 1' >/dev/null 2>&1 || true

log "Launching application"
"\$CONDA_BIN" run -n "\$ENV_NAME" R -q -e 'LocAlignR::run_app()' >> "\$LOG_FILE" 2>&1
LAUNCH_STATUS=\$?

log "Launch command exit status: \$LAUNCH_STATUS"

if [[ \$LAUNCH_STATUS -ne 0 ]]; then
  die_with_dialog "LocAlignR failed during launch.

Please send this log file:
\$LOG_FILE"
fi

exit 0
SH

  chmod +x "$macos/LocAlignR" || die "Failed to make launcher executable."
  touch "$app"
  say "Created GUI launcher: $app"
}

# ----------------------------
# Step 0: intro
# ----------------------------
require_continue "This installer will set up LocAlignR on your Mac.

Steps:
1) Install micromamba/conda if needed
2) Create a conda environment and install LocAlignR
3) Optionally download curated databases, then automatically format and register them

Continue?"

# ----------------------------
# Step 1: conda availability
# ----------------------------
say "== Step 1/4: Checking for conda/micromamba =="

CONDA_BIN=""

if resolve_runtime_bin micromamba >/dev/null 2>&1; then
  CONDA_BIN="$(resolve_runtime_bin micromamba)"
elif resolve_runtime_bin mamba >/dev/null 2>&1; then
  CONDA_BIN="$(resolve_runtime_bin mamba)"
elif resolve_runtime_bin conda >/dev/null 2>&1; then
  CONDA_BIN="$(resolve_runtime_bin conda)"
fi

if [[ -z "$CONDA_BIN" ]]; then
  require_continue "No conda/mamba found.

Install Miniforge (conda-forge based) now? It will be installed to:
${MINIFORGE_PREFIX}"

  ARCH="$(uname -m)"
  case "$ARCH" in
    arm64)   MF_ARCH="arm64";  MF_SHA="$MINIFORGE_SHA256_ARM64" ;;
    x86_64)  MF_ARCH="x86_64"; MF_SHA="$MINIFORGE_SHA256_X86_64" ;;
    *) die "Unsupported architecture: $ARCH" ;;
  esac

  MF_NAME="Miniforge3-${MINIFORGE_VERSION}-MacOSX-${MF_ARCH}.sh"
  MF_URL="https://github.com/conda-forge/miniforge/releases/download/${MINIFORGE_VERSION}/${MF_NAME}"
  MF_TMP="$(mktemp -t miniforge.XXXXXX).sh"

  say "Downloading: ${MF_NAME}"
  download_file "$MF_URL" "$MF_TMP" || die "Failed to download Miniforge."

  if [[ "$MF_SHA" == REPLACE_WITH_SHA256* ]]; then
    die "Miniforge SHA256 is not set. Update MINIFORGE_SHA256_* for ${MF_NAME}."
  fi

  GOT_SHA="$(shasum -a 256 "$MF_TMP" | awk '{print $1}')"
  [[ "$GOT_SHA" == "$MF_SHA" ]] || die "SHA256 mismatch for Miniforge installer."

  chmod +x "$MF_TMP"
  say "Installing Miniforge to: ${MINIFORGE_PREFIX}"
  bash "$MF_TMP" -b -p "$MINIFORGE_PREFIX" || die "Miniforge install failed."
  rm -f "$MF_TMP"

  CONDA_BIN="${MINIFORGE_PREFIX}/bin/conda"
  [[ -x "$CONDA_BIN" ]] || die "conda not found after Miniforge install."

  say "Installed conda: $("$CONDA_BIN" --version)"
else
  say "Found runtime executable: $CONDA_BIN"
fi

CONDA_BIN="$(normalize_conda_bin "$CONDA_BIN")" || die "Failed to resolve conda/mamba executable path."
say "Using runtime executable: $CONDA_BIN"

# ----------------------------
# Step 2: create env + install LocAlignR
# ----------------------------
say "== Step 2/4: Installing LocAlignR into a conda environment =="

require_continue "LocAlignR will be installed into conda environment: ${ENV_NAME}

Continue?"

# Strict, reproducible channel behavior: use override-channels.
# Also ensure correct channel ordering for solvability (conda-forge first is typical for R stacks).
# Reuse an existing environment without recreating it. Fail if its presence
# cannot be determined; never remove an existing environment automatically.
ENV_LIST="$("$CONDA_BIN" env list)" || die "Cannot list environments."
ACTION=create
if printf '%s\n' "$ENV_LIST" | awk -v n="$ENV_NAME" '$1 == n {found=1} END {exit !found}'; then
  ACTION=install
fi
"$CONDA_BIN" "$ACTION" -y -n "$ENV_NAME" \
  --override-channels --strict-channel-priority -c "$CF" -c "$BC" -c "$MYCHAN" \
  "$PKG=$APP_VERSION" || die "Conda environment installation failed."

"$CONDA_BIN" run -n "$ENV_NAME" Rscript --vanilla -e '
  stopifnot(as.character(packageVersion("LocAlignR")) == commandArgs(TRUE)[1])
  p <- system.file("scripts/check_taxonomy_install.R", package="LocAlignR", mustWork=TRUE)
  source(p)
  source(system.file("scripts/check_graphics_install.R", package="LocAlignR", mustWork=TRUE))
' "$APP_VERSION" || die "Installed taxonomy or graphics runtime check failed."

initialize_user_config_paths

# Optional curated provisioning uses only the installed package's manifest and
# backend, not the obsolete installer-specific manifest or formatting routines.
say "== Step 3/4: Optional taxonomy-aware Swiss-Prot =="
if ask_yes_no "Download and index taxonomy-aware Swiss-Prot now? Existing database files will be preserved. Choose a new parent folder if this database version already exists."; then
  DB_DIR=$(ask_folder)
  if [[ -n "$DB_DIR" ]]; then
    PROVISION_SCRIPT="$("$CONDA_BIN" run -n "$ENV_NAME" Rscript --vanilla -e 'cat(system.file("scripts/provision_curated_taxonomy.R", package="LocAlignR", mustWork=TRUE))')" || die "Missing installed provisioning script."
    "$CONDA_BIN" run -n "$ENV_NAME" Rscript --vanilla "$PROVISION_SCRIPT" "$DB_DIR" "$USER_DB_YML" || die "Curated provisioning failed; inspect the log before retrying in a new folder."
  else
    say "No folder selected; curated provisioning skipped."
  fi
else
  say "Curated database setup skipped; existing registry preserved."
fi

# ----------------------------
# Step 4: optionally create launcher app
# ----------------------------
say "== Step 4/4: create LocAlignR launcher app =="

if ask_yes_no "Would you like to create a LocAlignR launcher app in ~/Applications (double-click to run)?"; then
  create_gui_launcher
fi


# ----------------------------
# Final: optionally launch LocAlignR now (GUI)
# ----------------------------
if ask_yes_no "Installation steps completed.

Would you like to launch LocAlignR now?"; then
  say "Launching LocAlignR (GUI)..."

  LAUNCHER_APP="$HOME/Applications/LocAlignR.app"

  # If the launcher does not exist, offer to create it now
  if [[ ! -d "$LAUNCHER_APP" ]]; then
    if ask_yes_no "LocAlignR launcher app was not found in ~/Applications.

Create it now?"; then
      create_gui_launcher
    else
      die "Launcher app not found. Re-run installer and create the launcher, or run LocAlignR from Terminal."
    fi
  fi

  # Launch via Finder (non-blocking, no terminal required)
  open "$LAUNCHER_APP" >/dev/null 2>&1 || die "Failed to open: $LAUNCHER_APP"

else
  say ""
  say "Done. To run LocAlignR later:"
  say "  Double-click: ~/Applications/LocAlignR.app"
  say "  Or (Terminal): $CONDA_BIN run -n ${ENV_NAME} R -q -e 'LocAlignR::run_app()'"
  say ""
fi
