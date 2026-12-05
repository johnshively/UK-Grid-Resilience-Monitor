#!/bin/bash

# DO NOT MODIFY OR DELETE THIS FILE.
#
# ANY CHANGES MAY RESULT IN SERIOUS DAMAGE
# TO THE TECHNICAL INFRASTRUCTURE AND LOSS OF DATA!
#
# ACCESS TO OR USE OF PALANTIR FOUNDRY IS SUBJECT
# TO PALANTIR'S TECHNICAL SPECIFICATIONS AVAILABLE
# IN THE DOCUMENTATION. THIS WARNING CONSTITUTES AN
# ADDITION TO THOSE TECHNICAL SPECIFICATIONS AND
# NON-COMPLIANCE MAY CONSTITUTE A VIOLATION OF
# THE FOUNDRY LICENSE AGREEMENT.

set -euo pipefail
unset SUDO_UID SUDO_GID SUDO_USER

if [[ -n "${SSL_CERT_FILE:-}" ]]; then
    export REQUESTS_CA_BUNDLE="$SSL_CERT_FILE"
fi

# Enable compute mesh if discovery env var is present
if [[ -n "${FOUNDRY_SERVICE_DISCOVERY_V2:-}" ]]; then
    export MAESTRO_ENABLE_SERVICE_DISCOVERY=true
fi

export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/.cache/hatch-foundry-env/bin:$PATH"

export FORCE_COLOR="1"
export PYREFLY_COLOR="always"

##############################################################################
# Utilities
##############################################################################

install_hatch_foundry_env() {
  local repository_rid="ri.transforms-addons-bundle..artifacts.bundle"
  local asset_file="hatch-foundry-env-py312-linux-amd64.tar.gz"
  local env_prefix="$HOME/.cache/hatch-foundry-env"
  local archive_path="/tmp/$asset_file"

  if [[ -f "$env_prefix/.relocated" ]]; then
    echo "hatch-foundry environment already present at $env_prefix"
    return 0
  fi

  if [[ -z "${JOB_TOKEN:-}" ]]; then
    echo "ERROR: JOB_TOKEN environment variable is not set" >&2
    return 1
  fi
  if [[ -z "${artifactsUri:-}" ]]; then
    echo "ERROR: artifactsUri environment variable is not set" >&2
    return 1
  fi

  echo "Downloading hatch-foundry environment..."

  REPOSITORY_RID="$repository_rid" ASSET_FILE="$asset_file" ARCHIVE_PATH="$archive_path" \
    python3 - <<'PYTHON'
import os
import sys
import traceback
import urllib.error
import urllib.request

base_url = os.environ["artifactsUri"].rstrip("/")
token = os.environ["JOB_TOKEN"]
rid = os.environ["REPOSITORY_RID"]
asset_file = os.environ["ASSET_FILE"]
output = os.environ["ARCHIVE_PATH"]

url = f"{base_url}/repositories/{rid}/contents/release/files/{asset_file}"

req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
try:
    with urllib.request.urlopen(req) as resp, open(output, "wb") as f:
        while True:
            chunk = resp.read(65536)
            if not chunk:
                break
            f.write(chunk)
except urllib.error.HTTPError as e:
    traceback.print_exc()
    sys.exit(f"HTTP {e.code} {e.reason}")
except Exception as e:
    traceback.print_exc()
    sys.exit(f"Download failed: {e}")
PYTHON

  if [[ ! -s "$archive_path" ]]; then
    echo "ERROR: Download failed or produced empty file" >&2
    return 1
  fi

  rm -rf "$env_prefix"
  mkdir -p "$env_prefix"
  tar -xzf "$archive_path" -C "$env_prefix"

  "$env_prefix/bin/hawk-unpack"
  touch "$env_prefix/.relocated"
  rm -f "$archive_path"

  echo ""
  echo "Tools installed"
  $env_prefix/bin/hawk --version
  $env_prefix/bin/maestro --version
  $env_prefix/bin/hatch --version
  cat "$env_prefix/hawk.lock" | grep "hatch-foundry"
}

# Commit changed lockfiles and the shrinkwrap together via Jemma's patch
# mechanism. Only existing files are included; local runs are skipped.
# A subshell keeps the temporary Git index and cleanup trap local to this call.
commit_lockfiles_and_shrinkwrap() (
  if [ -z "${JEMMA_PATCH_DIR:-}" ]; then
    echo "JEMMA_PATCH_DIR not set; skipping patch creation."
    return 0
  fi

  local files=()
  local file
  for file in lockfiles/*.lock transforms-shrinkwrap.yml; do
    if [ -f "$file" ]; then
      files+=("$file")
    fi
  done
  if [ "${#files[@]}" -eq 0 ]; then
    return 0
  fi

  local patch_work_dir
  patch_work_dir=$(mktemp -d)
  trap 'rm -rf "$patch_work_dir"' EXIT

  # Compare against HEAD without modifying the checkout's index or including
  # unrelated staged changes. Force-add handles generated files ignored by Git.
  export GIT_INDEX_FILE="$patch_work_dir/index"
  git read-tree HEAD
  git add -f -- "${files[@]}"
  git diff --cached --binary HEAD -- "${files[@]}" > "$patch_work_dir/generated-files.patch"

  if [ ! -s "$patch_work_dir/generated-files.patch" ]; then
    echo "Lockfiles and shrinkwrap unchanged, no patch needed."
    return 0
  fi

  mv "$patch_work_dir/generated-files.patch" "$JEMMA_PATCH_DIR/generated-files.patch"
  cat > "$JEMMA_PATCH_DIR/generated-files.changelog" << 'CHANGELOGEOF'
title: "Update lockfiles and transforms shrinkwrap [skip ci]"
message: "Refresh generated lockfiles and transforms-shrinkwrap.yml from CI."
CHANGELOGEOF

  echo "Patch written to $JEMMA_PATCH_DIR/generated-files.patch"
)
