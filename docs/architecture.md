# Architecture

The role installs a lightweight desktop stack on the target host and publishes
it through HTTPS.

```mermaid
flowchart LR
  Browser[Browser] -->|HTTPS 443| Nginx[Nginx]
  Nginx -->|Proxy /websockify| noVNC[noVNC web client + websockify]
  noVNC -->|localhost VNC| TigerVNC[TigerVNC server]
  TigerVNC --> Openbox[Openbox + tint2 + xterm session]
  Certbot[Certbot] --> Nginx
  UFW[UFW] --> Nginx
```

## Request Flow

1. The browser loads the noVNC frontend from Nginx over HTTPS.
2. noVNC uses websockify to bridge WebSocket traffic to the local TigerVNC server.
3. TigerVNC starts an Openbox session with tint2 and xterm via `~/.vnc/xstartup`.
4. Certbot replaces the self-signed certificate when `use_certbot` is enabled and DNS plus email prerequisites are met.

## Configuration Notes

- VNC is kept on localhost and is not exposed directly on the network.
- Nginx is the public entrypoint.
- UFW only opens SSH, HTTP, and HTTPS.
- The role can use either Google Chrome or Firefox as the default browser inside the desktop session.
