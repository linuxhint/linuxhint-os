# LinuxHint OS dev commands. Run `just` to list them.
#
# This Mac is too small to build disk images locally (see docs/DECISIONS.md),
# so the everyday loop is the ci-* recipes: GitHub Actions builds, you download.
# The local recipes work on any machine with a rootful podman machine and
# roughly 40 GB of free disk.

image := "ghcr.io/linuxhint/linuxhint-os"
repo := "linuxhint/linuxhint-os"
bib := "quay.io/centos-bootc/bootc-image-builder:latest"
fedora := "45"

[private]
default:
    @just --list

# ---------- CI loop (recommended on this Mac) ----------

# Build the current branch in CI, plus an aarch64 qcow2 test disk
ci-qcow2:
    gh workflow run build.yml --repo {{ repo }} --ref "$(git branch --show-current)" -f qcow2=true
    @echo "Started. Watch with: just ci-watch"

# Watch the newest CI run
ci-watch:
    gh run watch --repo {{ repo }} "$(gh run list --repo {{ repo }} --limit 1 --json databaseId --jq '.[0].databaseId')"

# Download the newest qcow2 artifact into output/
ci-download:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p output
    run="$(gh run list --repo {{ repo }} --status success --limit 20 --json databaseId --jq '.[].databaseId' | while read -r id; do
        if gh api "repos/{{ repo }}/actions/runs/${id}/artifacts" --jq '.artifacts[].name' | grep -q qcow2; then echo "${id}"; break; fi
    done)"
    [ -n "${run}" ] || { echo "No successful run with a qcow2 artifact found. Run: just ci-qcow2"; exit 1; }
    echo "Downloading qcow2 from run ${run} (several GB)..."
    gh run download "${run}" --repo {{ repo }} --pattern '*qcow2*' --dir output
    find output -name '*.qcow2' -exec ls -lh {} +

# ---------- Local builds (needs a bigger machine) ----------

# Build the image locally
build tag="local":
    podman build --pull=newer --build-arg FEDORA_VERSION={{ fedora }} -t {{ image }}:{{ tag }} .

# Build a qcow2 from the local image (user comes from config.local.toml)
qcow2 tag="local":
    #!/usr/bin/env bash
    set -euo pipefail
    [ -f config.local.toml ] || { echo "Create config.local.toml first (see config.local.toml.example)"; exit 1; }
    mkdir -p output
    cat disk_config/qcow2.toml config.local.toml > output/config.toml
    podman run --rm --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "$PWD/output/config.toml:/config.toml:ro" \
        -v "$PWD/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        {{ bib }} --type qcow2 --rootfs btrfs --use-librepo=True {{ image }}:{{ tag }}
    rm -f output/config.toml

# Build an installer ISO from the local image
iso tag="local":
    mkdir -p output
    podman run --rm --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v "$PWD/disk_config/iso.toml:/config.toml:ro" \
        -v "$PWD/output:/output" \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        {{ bib }} --type anaconda-iso --rootfs btrfs --use-librepo=True {{ image }}:{{ tag }}

# Lint shell scripts and CI workflows (run before pushing)
lint:
    shellcheck build_files/*.sh system_files/usr/libexec/linuxhint/* system_files/usr/lib/greenboot/check/*/*.sh lh/lh lh/shell/linuxhint.sh lh/completions/lh.bash
    actionlint -shellcheck= .github/workflows/*.yml
    python3 -m py_compile tests/smoke.py ci/prune.py

# Remove build output (only the output/ folder in this repo)
clean:
    rm -rf ./output
