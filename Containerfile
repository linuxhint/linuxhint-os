# LinuxHint OS Desktop
# The whole operating system is defined by this file. CI builds it for
# x86_64 and aarch64 and publishes it to ghcr.io/linuxhint/linuxhint-os.

ARG FEDORA_VERSION=45

# Build context stage: lets build scripts be mounted during the build
# without being copied into the final image.
FROM scratch AS ctx
COPY build_files /build_files
COPY system_files /system_files
COPY cosign.pub /cosign.pub
COPY lh /lh

# Base: official Fedora Kinoite (KDE Plasma 6, Wayland), multi-arch.
# See docs/DECISIONS.md for why this base was chosen.
FROM quay.io/fedora/fedora-kinoite:${FEDORA_VERSION}

# Set by CI, e.g. "45.20261128.1". Shown by `lh status` later.
ARG IMAGE_VERSION=dev

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    IMAGE_VERSION="${IMAGE_VERSION}" /ctx/build_files/build.sh

# Fail the build if the image is not a valid bootable container.
RUN bootc container lint
