#!/bin/sh
# Install the Otracker ntfy bridge as a systemd user service.
#
# Interactive:
#   ./scripts/setup-ntfy.sh
#
# Non-interactive:
#   OTRACKER_URL=http://127.0.0.1:49374 \
#   OTRACKER_PASSWORD='service-password' \
#   NTFY_TOPIC='otracker-...' \
#   ./scripts/setup-ntfy.sh
#
# OTRACKER_URL must be the shared OpenCode service (`opencode service status`),
# not a separate `opencode serve` process, or PC-started session events are missed.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/otracker"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ENV_FILE="$CONFIG_DIR/ntfy.env"
UNIT_FILE="$UNIT_DIR/otracker-notify.service"
NODE_BIN="${NODE_BIN:-$(readlink -f "$(command -v node || true)" 2>/dev/null || true)}"

if [ -z "$NODE_BIN" ]; then
    echo "node was not found. Install Node 18 or newer first." >&2
    exit 1
fi

URL="${OTRACKER_URL:-}"
PASS="${OTRACKER_PASSWORD:-}"
TOPIC="${NTFY_TOPIC:-}"

# Keep the URL and topic from a previous run so the only question is the
# password.
if [ -f "$ENV_FILE" ]; then
    SAVED_URL="$(sed -n 's/^OTRACKER_URL=//p' "$ENV_FILE" | head -n 1)"
    SAVED_TOPIC="$(sed -n 's/^NTFY_TOPIC=//p' "$ENV_FILE" | head -n 1)"
    URL="${URL:-$SAVED_URL}"
    TOPIC="${TOPIC:-$SAVED_TOPIC}"
fi

if [ -z "$URL" ]; then
    printf 'OpenCode service URL [http://127.0.0.1:4096]: '
    read -r URL
fi

URL="${URL:-http://127.0.0.1:4096}"


if [ -z "$PASS" ]; then
    printf 'Server password: '
    stty -echo
    read -r PASS
    stty echo
    printf '\n'
fi

if [ -z "$PASS" ]; then
    echo "A server password is required." >&2
    exit 1
fi

if [ -z "$TOPIC" ]; then
    TOPIC="otracker-$(od -An -tx1 -N12 /dev/urandom | tr -d ' \n')"
fi

mkdir -p "$CONFIG_DIR" "$UNIT_DIR"
umask 077

case "$PASS" in
    *\'* | *\"* | *' '*)
        echo "This password contains quotes or spaces. Edit $ENV_FILE after this script and quote the value." >&2
        ;;
esac

cat > "$ENV_FILE" <<EOF
OTRACKER_URL=$URL
OTRACKER_PASSWORD=$PASS
NTFY_TOPIC=$TOPIC
EOF
chmod 600 "$ENV_FILE"

cat > "$UNIT_FILE" <<EOF
[Unit]
Description=Otracker ntfy bridge
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=$ENV_FILE
WorkingDirectory=$ROOT
ExecStart=$NODE_BIN $ROOT/tools/otracker.mjs notify
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now otracker-notify.service

printf '\nntfy topic: %s\n' "$TOPIC"
printf 'Subscribe:  https://ntfy.sh/%s\n' "$TOPIC"
printf 'Logs:       journalctl --user -u otracker-notify -f\n'
