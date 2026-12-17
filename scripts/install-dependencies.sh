#!/usr/bin/env bash
set -euo pipefail

sudo apt-get update
sudo apt-get install -y --no-install-recommends \
  build-essential clang flex bison g++ gawk gcc-multilib g++-multilib \
  gettext git libncurses-dev libssl-dev python3-setuptools python3-pyelftools \
  python3-dev rsync swig unzip zlib1g-dev file wget curl zstd libelf-dev \
  bc ccache autoconf automake patch perl tar xz-utils
