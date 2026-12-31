#!/usr/bin/env bash
# Isolated language servers, pytest and a debugpy breakpoint on a small project.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export LUMEN_TEST_DIR="${LUMEN_TEST_DIR:-$here/../.tests/integration}"
source "$here/env.sh"
cd "$LUMEN_ROOT"
export LUMEN_SELFTEST=1
export VIRTUAL_ENV="$LUMEN_SBX/venv"
if [ ! -x "$VIRTUAL_ENV/bin/python" ]; then python3 -m venv "$VIRTUAL_ENV"; fi
export PATH="$VIRTUAL_ENV/bin:$PATH"
python -m pip install -q pytest debugpy
mkdir -p "$XDG_STATE_HOME/lumen/lumen"
printf '%s\n' '{"enabled":["vue","go","rust","python","test","dap"]}' > "$XDG_STATE_HOME/lumen/lumen/packs.json"
# Check the selected packs against the exact published or candidate commits.
export LUMEN_CANDIDATE="${LUMEN_CANDIDATE:-$LUMEN_ROOT/lumen-lock.json}"
cp "$LUMEN_CANDIDATE" "$XDG_CONFIG_HOME/lumen/lazy-lock.json"
nvim --headless "+Lazy! restore" +qa
LUMEN_LOCK_SUBSET=1 nvim --headless -c 'luafile scripts/check-lock.lua'
nvim --headless -c "lua require('nvim-treesitter').install({'typescript','vue','go','rust','python'}):wait(180000)" +qa
nvim --headless -c 'luafile scripts/integration-tools.lua'
nvim --headless -c 'luafile tests/integration.lua'
