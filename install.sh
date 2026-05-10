#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
install_dir="${1:-${IME_SWITCHER_INSTALL_DIR:-"$HOME/.local/bin"}}"
binary_name="${IME_SWITCHER_BINARY_NAME:-ime-switcher}"

if [[ "$install_dir" == "~" ]]; then
  install_dir="$HOME"
elif [[ "$install_dir" == "~/"* ]]; then
  install_dir="$HOME/${install_dir#"~/"}"
fi

if [[ ! -d "$install_dir" ]]; then
  printf 'Install directory does not exist: %s\n' "$install_dir" >&2
  exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
  printf 'swift command was not found.\n' >&2
  exit 1
fi

swift build -c release --package-path "$script_dir"

install -m 0755 \
  "$script_dir/.build/release/ime-switcher" \
  "$install_dir/$binary_name"

printf 'Installed: %s\n' "$install_dir/$binary_name"
