# Executed by the NixOS oneshot service as root.
set -euo pipefail

# Called by ExecStopPost on both success and failure.
if [ "${1:-}" = resume ]; then
  if [ -e "${RUNTIME_DIRECTORY:?}/restart-openchamber" ]; then
    systemctl start --no-block openchamber.service
  fi
  exit 0
fi

: "${RESTIC_REPOSITORY:?Configure the backup repository first}"
: "${RESTIC_PASSWORD_FILE:?Configure the backup password file first}"
: "${OPENCHAMBER_STATE_DIR:?Missing state directory}"
: "${RUNTIME_DIRECTORY:?Missing systemd runtime directory}"

test -d "$OPENCHAMBER_STATE_DIR"
test -s "$RESTIC_PASSWORD_FILE"

# Check connectivity and credentials before interrupting any agents.
restic snapshots --latest 1 >/dev/null

case "$(systemctl show --property=ActiveState --value openchamber.service)" in
  active)
    # ExecStopPost restarts it, even if the backup command fails.
    touch "$RUNTIME_DIRECTORY/restart-openchamber"
    systemctl stop openchamber.service
    ;;
  inactive)
    ;;
  *)
    echo "OpenChamber is changing state or failed; skipping backup." >&2
    exit 1
    ;;
esac

# Stopping the process keeps session databases consistent.
restic backup "$OPENCHAMBER_STATE_DIR"
