ARG FEDORA_VERSION=45
FROM quay.io/fedora/fedora:${FEDORA_VERSION}

ARG USERNAME=vscode
ARG USER_UID=1000
ARG USER_GID=${USER_UID}

# The stock image only ships the minimal C.UTF-8 langpack.
ENV LANG=en_US.UTF-8

# Fedora's container image sets tsflags=nodocs, so packages already in the base (coreutils, bash, sudo, ...)
# have no man pages. Dropping the flag only helps new installs, so the base packages that ship man pages
# are reinstalled at the end.
# Weak dependencies are skipped because they pull in systemd-networkd/resolved/udev, dbus and python3.
RUN set -eux; \
    sed -i '/^tsflags=nodocs/d' /etc/dnf/dnf.conf; \
    base_docs="$(rpm -qa --qf '%{NAME}\n' | while read -r pkg; do rpm -qd "$pkg" | grep -q '^/usr/share/man/' && echo "$pkg"; done || true)"; \
    dnf -y upgrade --refresh; \
    dnf -y install --setopt=install_weak_deps=False \
        bash-completion \
        ca-certificates \
        curl \
        diffutils \
        findutils \
        git \
        glibc-langpack-en \
        gawk \
        gh \
        gnupg2 \
        grep \
        gzip \
        hostname \
        htop \
        iproute \
        jq \
        krb5-libs \
        less \
        libatomic \
        libicu \
        libstdc++ \
        lsof \
        man-db \
        man-pages \
        nano \
        ncdu \
        net-tools \
        openssh-clients \
        openssl-libs \
        passwd \
        procps-ng \
        psmisc \
        rsync \
        sed \
        shadow-utils \
        strace \
        sudo \
        tar \
        tzdata \
        unzip \
        util-linux \
        vim-minimal \
        wget \
        which \
        xz \
        zip \
        zlib-ng-compat \
        zsh; \
    dnf -y reinstall --setopt=install_weak_deps=False ${base_docs}; \
    dnf clean all; \
    rm -rf /var/cache/libdnf5 /var/cache/dnf /var/log/dnf5.log* /var/log/hawkey.log

# ~/.config is created up front so bind mounts into it (gh, git credentials) are not left root-owned.
RUN set -eux; \
    groupadd --gid "${USER_GID}" "${USERNAME}"; \
    useradd --uid "${USER_UID}" --gid "${USER_GID}" --create-home --shell /bin/bash "${USERNAME}"; \
    install -d -o "${USERNAME}" -g "${USERNAME}" "/home/${USERNAME}/.config"; \
    echo "${USERNAME} ALL=(root) NOPASSWD:ALL" > "/etc/sudoers.d/${USERNAME}"; \
    chmod 0440 "/etc/sudoers.d/${USERNAME}"; \
    visudo -cf "/etc/sudoers.d/${USERNAME}"

# Lets `"image": "ghcr.io/.../fedora-base:45"` default to the non-root user without extra devcontainer.json settings.
LABEL devcontainer.metadata="[{\"remoteUser\":\"${USERNAME}\"}]"
