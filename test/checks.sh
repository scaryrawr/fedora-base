#!/usr/bin/env bash
# Runs inside the image as the non-root user: docker run -i --user vscode IMAGE bash -s < test/checks.sh
# shellcheck disable=SC2329 # check functions are invoked indirectly

failed=0

# The script itself arrives on stdin, so checks must not be able to read it.
check() {
    local name=$1
    shift
    if "$@" </dev/null >/dev/null 2>&1; then
        echo "ok   ${name}"
    else
        echo "FAIL ${name}"
        failed=1
    fi
}

os_release_matches() {
    # shellcheck disable=SC1091
    . /etc/os-release
    [ "${ID}" = fedora ] && [ "${VERSION_ID}" = "${EXPECT_FEDORA}" ]
}

locale_is_utf8() {
    [ "${LANG}" = en_US.UTF-8 ] && [ "$(locale charmap 2>&1)" = UTF-8 ] && [ -z "$(locale 2>&1 >/dev/null)" ]
}

git_commits() {
    local repo
    repo=$(mktemp -d)
    git -C "${repo}" init -q &&
        git -C "${repo}" -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m test &&
        git -C "${repo}" log --oneline | grep -q test
}

check "fedora ${EXPECT_FEDORA}" os_release_matches
check "user is vscode 1000:1000" test "$(id -un):$(id -u):$(id -g)" = vscode:1000:1000
check "default shell is bash" test "$(getent passwd "$(id -un)" | cut -d: -f7)" = /bin/bash
check "home .config owned by user" test -O "${HOME}/.config"
check "passwordless sudo" sudo -n true
check "UTF-8 locale" locale_is_utf8
check "libstdc++ for the VS Code server" bash -c 'ldconfig -p | grep -q "libstdc++.so.6"'
check "libatomic for the official Node.js binaries" bash -c 'ldconfig -p | grep -q "libatomic.so.1"'
check "git can commit" git_commits

for cmd in git gh ssh ssh-agent gpg curl wget jq less ps ip lsof rsync zsh nano vi unzip zip xz tar gzip which man; do
    check "has ${cmd}" command -v "${cmd}"
done

for page in ls bash tar sudo git-commit; do
    check "man ${page}" man -w "${page}"
done

check "dnf install as vscode via sudo" sudo dnf -y install --setopt=install_weak_deps=False tree

exit "${failed}"
