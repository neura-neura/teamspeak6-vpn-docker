#!/usr/bin/env sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    exec sudo "$0" "$@"
  fi
  echo "Please run this installer as root." >&2
  exit 1
fi

case "$0" in
  */*) SOURCE_REL_DIR=${0%/*} ;;
  *) SOURCE_REL_DIR=. ;;
esac

SOURCE_DIR=$(CDPATH= cd -- "$SOURCE_REL_DIR" && pwd)
ENV_FILE="$SOURCE_DIR/.env"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing .env." >&2
  echo "Create it first: cp .env.example .env" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

SERVICE_NAME="${SERVICE_NAME:-teamspeak6-server}"
INSTALL_DIR="${INSTALL_DIR:-/opt/teamspeak6-server}"

: "${TS_HOST_IP:?Set TS_HOST_IP in .env}"

case "$SERVICE_NAME" in
  *[!A-Za-z0-9_.@-]*|'')
    echo "SERVICE_NAME may only contain letters, numbers, underscore, dot, at-sign, and dash." >&2
    exit 1
    ;;
esac

case "$INSTALL_DIR" in
  /*) ;;
  *)
    echo "INSTALL_DIR must be an absolute path." >&2
    exit 1
    ;;
esac

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is not installed or not in PATH." >&2
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "Docker Compose v2 is required. The command 'docker compose' is not available." >&2
  exit 1
fi

DOCKER_BIN=$(command -v docker)
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"

echo "Installing TeamSpeak 6 Server project into $INSTALL_DIR"
mkdir -p "$INSTALL_DIR"

copy_file() {
  src="$1"
  dst="$2"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    return 0
  fi
  cp "$src" "$dst"
}

copy_file "$SOURCE_DIR/compose.yaml" "$INSTALL_DIR/compose.yaml"
copy_file "$SOURCE_DIR/wait-for-ip.sh" "$INSTALL_DIR/wait-for-ip.sh"
copy_file "$ENV_FILE" "$INSTALL_DIR/.env"
chmod 0755 "$INSTALL_DIR/wait-for-ip.sh"

cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=TeamSpeak 6 Server (Docker Compose, waits for configured host IP)
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=$INSTALL_DIR
EnvironmentFile=$INSTALL_DIR/.env
TimeoutStartSec=600
TimeoutStopSec=120
Restart=on-failure
RestartSec=15
ExecStartPre=$INSTALL_DIR/wait-for-ip.sh
ExecStart=$DOCKER_BIN compose --env-file $INSTALL_DIR/.env -f $INSTALL_DIR/compose.yaml up -d --remove-orphans
ExecStop=$DOCKER_BIN compose --env-file $INSTALL_DIR/.env -f $INSTALL_DIR/compose.yaml down

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable "$SERVICE_NAME.service"

echo "Pulling the TeamSpeak image..."
"$DOCKER_BIN" compose --env-file "$INSTALL_DIR/.env" -f "$INSTALL_DIR/compose.yaml" pull

echo "Starting $SERVICE_NAME.service..."
systemctl restart "$SERVICE_NAME.service"

echo
systemctl --no-pager --full status "$SERVICE_NAME.service" | sed -n '1,80p'

echo
echo "Installed successfully."
echo "Check logs with:"
echo "  docker logs -f ${TS_CONTAINER_NAME:-teamspeak6-server}"
echo
echo "Connect your TeamSpeak client to:"
echo "  ${TS_HOST_IP}:${TS_VOICE_PORT:-9987}"
