#!/usr/bin/env bash

# Foundry artifacts repository paths
hatch_conda_path="repositories/ri.transforms-addons-bundle..artifacts.bundle/contents/isolated/conda/"
hatch_pypi_path="repositories/ri.transforms-addons-bundle..artifacts.bundle/contents/release/pypi/simple/"
hatch_foundry="hatch-foundry"

resolve_artifacts_base() {
    if [ -n "${FOUNDRY_ARTIFACTS_URL:-}" ]; then
        printf '%s' "$FOUNDRY_ARTIFACTS_URL"
        return 0
    fi

    local url token host encoded_token
    url=$(git config --get remote.origin.url)
    token=$(echo "$url" | sed -n 's|.*://[^:]*:\([^@]*\)@.*|\1|p')
    host=$(echo "$url" | sed -n 's|.*://[^@]*@\([^/]*\)/.*|\1|p')

    if [ -z "$token" ]; then
        echo "Error: no token found in git remote URL" >&2
        return 1
    fi
    if [ -z "$host" ]; then
        echo "Error: no host found in git remote URL" >&2
        return 1
    fi

    encoded_token=$(printf '%s' "$token" | python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(urllib.parse.unquote(sys.stdin.read()), safe=""))') || return $?
    printf '%s' "https://:${encoded_token}@${host}/artifacts/api"
}

install_with_hawk() {
    local artifacts_base="$1"
    local hawk_command="${HAWK_PATH:-${2:-hawk}}"

    if [ -e .venv ] && [ ! -d .venv/conda-meta ]; then
        # A previous uv setup adds the bundled Hawk to PATH. Reuse that venv rather than converting it to Conda.
        if [ ! -x .venv/bin/python ] || [ ! -x .venv/bin/hatch ] || [ ! -f .venv/bin/activate ]; then
            echo "Error: the existing .venv is incomplete. Use uv to finish setup, or rename .venv before using Hawk." >&2
            return 1
        fi
        source .venv/bin/activate
        return $?
    fi

    "$hawk_command" install \
        --quiet \
        --prefix .venv \
        --pip-environment-manager uv \
        --conda-dependencies "python=3.12" \
        --conda-channels "ri.transforms-addons-bundle..artifacts.bundle==${artifacts_base}/${hatch_conda_path}" \
        --pip-dependencies "${hatch_foundry}" \
        --pip-channels \
            "ri.transforms-addons-bundle..artifacts.bundle==${artifacts_base}/${hatch_pypi_path}" || return $?
    local activation
    activation=$("$hawk_command" activate --prefix .venv) || return $?
    eval "$activation"
}

install_with_uv() {
    local artifacts_base="$1"

    if [ ! -d ".venv" ]; then
        uv venv --python 3.12 .venv || return $?
    fi
    uv pip install \
        --python .venv/bin/python \
        --default-index "${artifacts_base}/${hatch_pypi_path}" \
        --index-strategy unsafe-best-match \
        "${hatch_foundry}" || return $?
    source .venv/bin/activate
}

# Creating the default hatch env writes this lockfile locally while CI commits an identical one on a new repository's
# first run, so the untracked local copy would block the pull. Ignoring it locally lets git overwrite it.
exclude_default_lockfile() {
    local pattern="/lockfiles/default-linux-x86_64.lock"
    local exclude_file
    exclude_file=$(git rev-parse --git-path info/exclude 2>/dev/null) || return 0
    grep -qxF "$pattern" "$exclude_file" 2>/dev/null && return 0
    mkdir -p "$(dirname "$exclude_file")" && echo "$pattern" >> "$exclude_file"
}

main() {
    exclude_default_lockfile

    echo "INFO: fetching the Foundry hatch plugin"

    if [ -n "${HAWK_PATH:-}" ] && [ ! -x "$HAWK_PATH" ]; then
        echo "Error: HAWK_PATH does not point to an executable Hawk binary." >&2
        return 1
    fi

    local artifacts_base
    artifacts_base=$(resolve_artifacts_base) || return $?

    if [ -n "${FOUNDRY_ARTIFACTS_URL:-}" ]; then
        # CI / Foundry environment — always use hawk for conda + pip
        install_with_hawk "$artifacts_base"
    elif [ -n "${HAWK_PATH:-}" ] || command -v hawk &> /dev/null; then
        install_with_hawk "$artifacts_base"
    elif [ -d .venv/conda-meta ] && [ -x .venv/bin/hawk ]; then
        # Reuse a Hawk-created environment even in a new shell without Hawk on PATH.
        install_with_hawk "$artifacts_base" "$(pwd)/.venv/bin/hawk"
    elif command -v uv &> /dev/null; then
        install_with_uv "$artifacts_base"
    else
        echo "Error: neither uv nor hawk is installed." >&2
        echo "  Install uv with: curl -LsSf https://astral.sh/uv/install.sh | sh" >&2
        return 1
    fi
}

main "$@"
_rc=$?
if [[ "${BASH_SOURCE[0]}" != "${0}" ]]; then
    return "$_rc" 2>/dev/null
else
    exit "$_rc"
fi
