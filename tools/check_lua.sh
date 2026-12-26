#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
stylua --config-path stylua.toml --check --verify --color Never -- main.lua src tests data/curated
luacheck --config .luacheckrc --codes --no-color -- main.lua src tests data/curated
