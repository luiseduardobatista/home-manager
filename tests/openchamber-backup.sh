#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/modules/system/openchamber-backup.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/state" "$tmp/run"

export PATH="$tmp/bin:$PATH"
export RESTIC_REPOSITORY="test-only"
export RESTIC_PASSWORD_FILE="$tmp/password"
export OPENCHAMBER_STATE_DIR="$tmp/state"
export RUNTIME_DIRECTORY="$tmp/run"
export CALLS="$tmp/calls"
printf 'test-only\n' > "$RESTIC_PASSWORD_FILE"

cat > "$tmp/bin/restic" <<'EOF'
#!/usr/bin/env bash
echo "restic $1" >> "$CALLS"
case "$1" in
  snapshots) [ "${FAIL_CHECK:-0}" = 0 ] ;;
  backup) [ "${FAIL_BACKUP:-0}" = 0 ] ;;
  *) exit 99 ;;
esac
EOF
cat > "$tmp/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
echo "systemctl $1" >> "$CALLS"
case "$1" in
  show) echo "$SERVICE_STATE" ;;
  stop) [ "${FAIL_STOP:-0}" = 0 ] ;;
  start) ;;
  *) exit 99 ;;
esac
EOF
chmod +x "$tmp/bin/"*

run_case() {
  local name="$1" expected="$2" expected_calls="$3"
  shift 3
  : > "$CALLS"
  rm -f "$RUNTIME_DIRECTORY/restart-openchamber"

  local result=0
  env "$@" bash "$script" || result=$?
  [ "$result" = "$expected" ]
  bash "$script" resume
  if [ "$(cat "$CALLS")" != "$expected_calls" ]; then
    echo "Unexpected calls in $name" >&2
    cat "$CALLS" >&2
    exit 1
  fi
  echo "PASS: $name"
}

run_case active 0 $'restic snapshots\nsystemctl show\nsystemctl stop\nrestic backup\nsystemctl start' SERVICE_STATE=active
run_case inactive 0 $'restic snapshots\nsystemctl show\nrestic backup' SERVICE_STATE=inactive
run_case inaccessible-repository 1 'restic snapshots' FAIL_CHECK=1 SERVICE_STATE=active
run_case failed-backup 1 $'restic snapshots\nsystemctl show\nsystemctl stop\nrestic backup\nsystemctl start' FAIL_BACKUP=1 SERVICE_STATE=active
run_case failed-stop 1 $'restic snapshots\nsystemctl show\nsystemctl stop\nsystemctl start' FAIL_STOP=1 SERVICE_STATE=active
run_case transitioning 1 $'restic snapshots\nsystemctl show' SERVICE_STATE=activating
run_case missing-repository 1 '' RESTIC_REPOSITORY= SERVICE_STATE=active
