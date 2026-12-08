#!/bin/sh
set -e

fail() {
    echo "[ERROR] $1" >&2
    [ -n "$2" ] && echo "        $2" >&2
    exit 1
}

# Work from the add-on's root, wherever the script was called from
cd "$(dirname "$0")/.."

# 1. git must exist and we must be inside a repo
command -v git >/dev/null 2>&1 || fail "git is not installed."

git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || fail "DCKit is not inside a git repository." \
            "If you installed DCKit from a zip you don't need this script. It is only for contributors, who should clone the repo instead."

# 2. This folder must be the ROOT of its own repo. If DCKit is a plain copy
#    inside another project, git would resolve to that parent repo and we
#    would change its hooks by mistake. --show-prefix is empty only at a root.
if [ -n "$(git rev-parse --show-prefix)" ]; then
    fail "DCKit is not the root of its own git repository." \
         "If you installed DCKit from a zip or copied it into your project, you don't need this script. Hooks were NOT installed. To contribute, clone the DCKit repo (or use it as a submodule)."
fi

# 3. The hook we point to must exist
[ -f scripts/hooks/pre-commit ] \
    || fail "scripts/hooks/pre-commit not found." \
            "Your checkout may be incomplete or on an old branch."

# 4. Don't silently override a different hooks path someone already set
CURRENT="$(git config --local --get core.hooksPath || true)"
if [ -n "$CURRENT" ] && [ "$CURRENT" != "scripts/hooks" ]; then
    fail "core.hooksPath is already set to '$CURRENT' in this repo." \
         "Not overriding it. Unset it with 'git config --unset core.hooksPath' if you want DCKit's hooks."
fi

# 5. Make sure hooks are executable (a missing mode bit makes git skip them)
chmod +x scripts/hooks/* 2>/dev/null || true

git config core.hooksPath scripts/hooks

echo "[SUCCESS] DCKit Git hooks installed."

# 6. Warn, don't fail, if the formatter is missing
if ! command -v gdscript-formatter >/dev/null 2>&1; then
    echo "[WARN] gdscript-formatter is not installed. Commits will be blocked until you install it:"
    echo "       winget install GDQuest.GDScript.Formatter   (Windows)"
    echo "       scoop install extras/gdscript-formatter     (Windows)"
    echo "       https://github.com/GDQuest/GDScript-formatter/releases"
fi