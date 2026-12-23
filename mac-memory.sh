#!/usr/bin/env bash
set -euo pipefail
export PROOF_NO_FRONT=1 PROOF_SETTLE=1000 QUIT_APPS=n7,patched QUIT_KINDS=empty:0 QUIT_MEMORY=3 QUIT_MEMORY_WAIT=300000
exec bash mac-proof.sh "${1:?}" "Page storage couldn't be opened, trying again" n7:20,patched:20,n7:20,patched:20
