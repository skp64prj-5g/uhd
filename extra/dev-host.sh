#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$SRC_ROOT/host/build"
CMAKE_FLAGS=(
  -DCMAKE_BUILD_TYPE=Release
  -DPYTHON_EXECUTABLE=/usr/bin/python3
  -DRUNTIME_PYTHON_EXECUTABLE=/usr/bin/python3
)

usage() {
  cat <<EOF
Usage: $(basename "$0") <command>

Commands:
  configure   Run CMake in $BUILD_DIR
  build       Compile only
  install     Install to /usr/local (needs root)
  all         configure + build + install
  rebuild     clean + configure + build + install
  clean       Remove build dir
  status      Print built version + ldconfig summary

Repo root: $SRC_ROOT
Build dir: $BUILD_DIR
EOF
  exit 1
}

cmd_configure() {
  mkdir -p "$BUILD_DIR"
  cd "$BUILD_DIR"
  cmake .. "${CMAKE_FLAGS[@]}"
}

cmd_build() {
  [[ -d "$BUILD_DIR" ]] || { echo "Build dir missing, run configure first"; exit 1; }
  make -C "$BUILD_DIR" -j"$(nproc)"
}

cmd_install() {
  [[ -f "$BUILD_DIR/Makefile" ]] || { echo "Nothing to install, run build first"; exit 1; }
  sudo make -C "$BUILD_DIR" install
  # Ensure Python can find the locally-installed uhd module when
  # /usr/local/lib/python3.X/site-packages is not on sys.path by default.
  local pyver
  pyver="$(/usr/bin/python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
  local pth_dir="/usr/local/lib/python${pyver}/dist-packages"
  local pth_file="${pth_dir}/uhd-local.pth"
  local site_dir="/usr/local/lib/python${pyver}/site-packages"
  if [[ -d "$site_dir" ]] && [[ ! -f "$pth_file" ]]; then
    echo "Configuring Python path: $site_dir -> $pth_file"
    echo "$site_dir" | sudo tee "$pth_file" >/dev/null
  fi
}

cmd_clean() {
  rm -rf "$BUILD_DIR"
  echo "Cleaned $BUILD_DIR"
}

cmd_status() {
  echo "== CMake build dir =="
  ls -d "$BUILD_DIR" 2>/dev/null || echo "missing"
  if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
    grep -E '^CMAKE_BUILD_TYPE:|^CMAKE_INSTALL_PREFIX:|^UHD_RELEASE_MODE:' \
      "$BUILD_DIR/CMakeCache.txt" || true
    /usr/local/bin/uhd_config_info --version 2>/dev/null || true
  fi
  echo -e "\n== Installed libuhd =="
  ldconfig -p | grep -i libuhd || true
}

case "${1:-}" in
  configure)  cmd_configure ;;
  build)      cmd_build ;;
  install)    cmd_install ;;
  all)        cmd_configure; cmd_build; cmd_install ;;
  rebuild)    cmd_clean; cmd_configure; cmd_build; cmd_install ;;
  clean)      cmd_clean ;;
  status)     cmd_status ;;
  *)          usage ;;
esac
