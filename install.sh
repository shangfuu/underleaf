#!/usr/bin/env bash
# Wrapper delegating to the self-contained skill installer.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/skills/underleaf/scripts/install.sh" "$@"
