# TeamSpeak 6 VPN Docker Starter

Run a self-hosted TeamSpeak 6 Server with Docker Compose, bound to a VPN address such as ZeroTier, Tailscale, WireGuard, or any other private interface.

This project adds one important missing piece for VPN-bound servers: a systemd service that waits until the VPN IP exists before starting Docker Compose. Without that wait, Docker can fail after a reboot with errors like `cannot assign requested address`.

## What This Installs

- A TeamSpeak 6 Server container using the official Docker image.
- A persistent Docker volume for TeamSpeak data.
- A systemd service that starts the server automatically after reboot.
- A startup guard that waits for your VPN/private IP before binding ports.

The default ports are:

- `9987/udp` for TeamSpeak voice.
- `30033/tcp` for TeamSpeak file transfer.

## Requirements

- A Linux server with systemd.
- Docker Engine.
- Docker Compose v2, available as `docker compose`.
- A VPN/private IP already configured on the server.

This was designed for VPN-only TeamSpeak hosting. It works well with ZeroTier, but it is not ZeroTier-specific.

## Quick Start

Clone the repository on your server:

```bash
git clone https://github.com/neura-neura/teamspeak6-vpn-docker.git
cd teamspeak6-vpn-docker
```

Create your local config:

```bash
cp .env.example .env
nano .env
```

Set `TS_HOST_IP` to the IP address that belongs to the server's VPN interface:

```env
TS_HOST_IP=10.147.17.42
```

Install and start the service:

```bash
sudo ./install.sh
```

Connect from the TeamSpeak client to:

```text
10.147.17.42
```

Replace that IP with your own `TS_HOST_IP`.

## Configuration

Edit `.env` before running `install.sh`.

```env
SERVICE_NAME=teamspeak6-server
INSTALL_DIR=/opt/teamspeak6-server
COMPOSE_PROJECT_NAME=teamspeak6-vpn-docker

TS_HOST_IP=10.147.17.42
TS_VOICE_PORT=9987
TS_FILE_TRANSFER_PORT=30033

TS_IMAGE=teamspeaksystems/teamspeak6-server:latest
TS_CONTAINER_NAME=teamspeak6-server
TS_DATA_VOLUME=teamspeak6-data

WAIT_TIMEOUT_SECONDS=300
WAIT_INTERVAL_SECONDS=2
```

Important notes:

- `TS_HOST_IP` must be an IP address that exists on the server, not on your client machine.
- Use the VPN/private IP if you only want TeamSpeak reachable through the VPN.
- Use `0.0.0.0` only if you intentionally want to bind on all interfaces.
- Do not commit your `.env`; it is intentionally ignored by git.

## After Installing

Check the service:

```bash
systemctl status teamspeak6-server.service
```

Check the container:

```bash
cd /opt/teamspeak6-server
docker compose ps
```

Watch logs:

```bash
docker logs -f teamspeak6-server
```

The first startup prints important TeamSpeak admin credentials and the initial privilege key. Save that key somewhere private.

## Reboot Behavior

The generated systemd service does this after every boot:

1. Waits for Docker.
2. Waits until `TS_HOST_IP` appears on a local network interface.
3. Runs `docker compose up -d`.

This prevents the common reboot failure where Docker starts before the VPN interface is ready.

If the VPN takes longer than `WAIT_TIMEOUT_SECONDS`, systemd retries the service every 15 seconds instead of giving up permanently.

## Updating TeamSpeak

Pull the latest image and recreate the container:

```bash
cd /opt/teamspeak6-server
docker compose pull
sudo systemctl restart teamspeak6-server.service
```

Your data stays in the Docker volume configured by `TS_DATA_VOLUME`.

## Troubleshooting

If the service does not start, check:

```bash
journalctl -u teamspeak6-server.service -b --no-pager
```

If Docker says it cannot bind the address, verify that the IP exists on the server:

```bash
ip -brief addr
```

If TeamSpeak starts but the client cannot connect:

- Make sure your client is connected to the same VPN.
- Make sure `TS_HOST_IP` is reachable from the client.
- Make sure UDP traffic is allowed on `TS_VOICE_PORT`.
- Give the server 20-60 seconds after boot, especially on slow machines.

## Uninstall

Stop and disable the systemd service:

```bash
sudo systemctl disable --now teamspeak6-server.service
sudo rm -f /etc/systemd/system/teamspeak6-server.service
sudo systemctl daemon-reload
```

Remove the container while keeping data:

```bash
cd /opt/teamspeak6-server
docker compose down
```

Remove the data volume only if you want to permanently delete the TeamSpeak server data:

```bash
docker volume rm teamspeak6-data
```

## References

- Official TeamSpeak 6 Server repository: https://github.com/teamspeak/teamspeak6-server
- Official Docker image used by the upstream README: `teamspeaksystems/teamspeak6-server:latest`
