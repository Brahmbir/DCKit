#!/bin/sh
set -e

cd "$(dirname "$0")/.."

git config core.hooksPath scripts/hooks

echo "[SUCCESS] DCKit Git hooks installed."