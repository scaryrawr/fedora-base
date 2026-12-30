# check=skip=InvalidDefaultArgInFrom
# The root Dockerfile owns the Fedora version. Require it as a build argument so
# a bare build cannot silently select a different Fedora; CI passes the root value.
ARG FEDORA_VERSION
FROM quay.io/fedora/fedora:${FEDORA_VERSION}

ARG TARGETARCH
ARG CUA_SPACESD_VERSION=0.28.3
LABEL ai.cua.spacesd="true" \
      ai.cua.spacesd.version="${CUA_SPACESD_VERSION}"

ENV LANG=en_US.UTF-8 \
    DISPLAY=:1 \
    XAUTHORITY=/home/cua/.Xauthority \
    XDG_RUNTIME_DIR=/run/user/1000

# nocaps permits installation under gVisor. No host devices or session files
# are needed. Keep language runtimes and project-specific tooling in derivatives.
RUN set -eux; \
    dnf -y --setopt=tsflags=nocaps upgrade --refresh; \
    dnf -y install --setopt=install_weak_deps=False --setopt=tsflags=nocaps \
        at-spi2-core ca-certificates curl dbus-daemon dbus-tools \
        default-fonts-core-sans ffmpeg-free fontconfig fuse3 git-core \
        glibc-langpack-en mesa-dri-drivers openbox pipewire \
        pipewire-pulseaudio procps-ng pulseaudio-utils shadow-utils tar \
        util-linux wireplumber xclip xcompmgr xdotool \
        xorg-x11-server-Xvfb xorg-x11-xauth xprop xterm; \
    dnf clean all; \
    rm -rf /var/cache/libdnf5 /var/cache/dnf /var/log/dnf5.log* /var/log/hawkey.log; \
    useradd --create-home --uid 1000 --user-group --shell /bin/bash cua

# Full desktop-enabled daemon, pinned per architecture. Keep notices with it.
RUN set -eu; \
    case "${TARGETARCH:-$(uname -m)}" in \
      arm64|aarch64) arch=aarch64; sha=479a988e9f6a9c01aed24b589f0ad602f47c1a775fb9c91078195f1cd5b821f7 ;; \
      amd64|x86_64) arch=x86_64; sha=a3173c2fd7ddbb1b12518ad4a3eafc6099e883b28f92d2407cb2b08c89d1e7d6 ;; \
      *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl -fsSL --retry 3 "https://github.com/trycua/cua/releases/download/cua-spacesd-v${CUA_SPACESD_VERSION}/cua-spacesd-linux-${arch}.tar.gz" -o /var/tmp/spacesd.tar.gz; \
    printf '%s  %s\n' "$sha" /var/tmp/spacesd.tar.gz | sha256sum -c -; \
    tar -xzf /var/tmp/spacesd.tar.gz -C /usr/local/bin cua-spacesd; \
    install -d /usr/share/licenses/cua-spacesd; \
    tar -xzf /var/tmp/spacesd.tar.gz -C /usr/share/licenses/cua-spacesd LICENSE THIRD_PARTY_NOTICES.md; \
    rm /var/tmp/spacesd.tar.gz

COPY desktop.sh /usr/local/bin/cua-desktop
RUN chmod 0755 /usr/local/bin/cua-desktop \
    && touch /etc/cua-desktop-image \
    && truncate -s 0 /etc/machine-id \
    && rm -f /var/lib/dbus/machine-id

EXPOSE 3211 3212/udp
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/cua-desktop"]
