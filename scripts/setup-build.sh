#!/usr/bin/env bash
# Fetch AGL and create a Raspberry Pi 5 build directory with meta-camaro added.
#
# Usage:  scripts/setup-build.sh [AGL_BRANCH]
#   AGL_BRANCH  AGL release branch (e.g. the latest stable code name, lowercase).
#               List them with:
#               git ls-remote --heads https://gerrit.automotivelinux.org/gerrit/AGL/AGL-repo
#
# Then:   cd agl && source meta-agl/scripts/aglsetup.sh -m raspberrypi5 -b build-rpi5 agl-demo agl-devel
#         bitbake agl-ivi-demo-flutter      (see docs/build.md)
set -euo pipefail

AGL_BRANCH="${1:-${AGL_BRANCH:-}}"
if [[ -z "$AGL_BRANCH" ]]; then
    echo "Give an AGL branch, e.g.: $0 <release-codename>" >&2
    echo "Available branches:" >&2
    git ls-remote --heads https://gerrit.automotivelinux.org/gerrit/AGL/AGL-repo | sed 's#.*refs/heads/#  #' >&2
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AGL_DIR="$REPO_ROOT/agl"

command -v repo >/dev/null || {
    echo "The 'repo' tool is missing. Install it:" >&2
    echo "  mkdir -p ~/bin && curl -o ~/bin/repo https://storage.googleapis.com/git-repo-downloads/repo && chmod +x ~/bin/repo" >&2
    exit 1
}

mkdir -p "$AGL_DIR"
cd "$AGL_DIR"
if [[ ! -d .repo ]]; then
    repo init -b "$AGL_BRANCH" -u https://gerrit.automotivelinux.org/gerrit/AGL/AGL-repo
fi
repo sync -j"$(nproc)"

# Point the build at meta-camaro
ln -sfn "$REPO_ROOT/meta-camaro" "$AGL_DIR/meta-camaro"

cat <<MSG

AGL ($AGL_BRANCH) is in $AGL_DIR. Next:

  cd $AGL_DIR
  source meta-agl/scripts/aglsetup.sh -m raspberrypi5 -b build-rpi5 agl-demo agl-devel
  bitbake-layers add-layer ../meta-camaro
  cat $REPO_ROOT/conf/local.conf.append >> conf/local.conf
  bitbake agl-ivi-demo-flutter

MSG
