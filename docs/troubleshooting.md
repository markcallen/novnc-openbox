# Troubleshooting

## Certbot Did Not Replace the Self-Signed Certificate

Check the role debug output for the computed DNS and certbot viability values.
The role will keep the self-signed certificate when:

- `use_certbot` is false
- `tls_domain` does not resolve
- the resolved address is private or loopback
- no email address is available for Certbot registration

## VNC Service Does Not Start

Inspect the target host:

```bash
sudo systemctl status tigervncserver@:1.service
journalctl -u tigervncserver@:1.service -n 200 --no-pager
```

Make sure `vnc_user` exists and has a writable home directory.

## noVNC Loads but the Desktop Session Is Blank

Inspect the session startup script and noVNC service:

```bash
sudo systemctl status novnc.service
journalctl -u novnc.service -n 200 --no-pager
sudo -u <vnc_user> cat /home/<vnc_user>/.vnc/xstartup
```

For `root`, use `/root/.vnc/xstartup`.

## Browser Choice Fails

Google Chrome is only installed by the role on `x86_64` hosts. For other
architectures, set `default_browser: firefox`.
