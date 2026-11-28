#!/usr/bin/env bash
# Entry point for the image build. Runs every numbered script in this
# directory in order. Add new build steps as NN-name.sh files.
set -euo pipefail

CTX=/ctx
export CTX IMAGE_VERSION="${IMAGE_VERSION:-dev}"

# Copy static files (system_files/usr/... -> /usr/..., etc.) into the image.
if [ -d "${CTX}/system_files" ]; then
    cp -a "${CTX}/system_files/." /
    rm -f /.gitkeep
fi

for script in "${CTX}"/build_files/[0-9][0-9]-*.sh; do
    echo "::group:: ${script##*/}"
    bash "${script}"
    echo "::endgroup::"
done
