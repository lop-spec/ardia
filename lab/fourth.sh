set -uo pipefail
timeout 1800 bash lab/gnome.sh 4; echo "STEP gnome-run $?"
