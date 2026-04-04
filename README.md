# novnc-openbox-ansible

[![CI](https://github.com/markcallen/novnc-openbox/actions/workflows/ci.yml/badge.svg)](https://github.com/markcallen/novnc-openbox/actions/workflows/ci.yml)
[![Release](https://github.com/markcallen/novnc-openbox/actions/workflows/release.yml/badge.svg)](https://github.com/markcallen/novnc-openbox/actions/workflows/release.yml)
[![License](https://img.shields.io/github/license/markcallen/novnc-openbox)](LICENSE)
[![GitHub Release](https://img.shields.io/github/v/release/markcallen/novnc-openbox)](https://github.com/markcallen/novnc-openbox/releases)

An Ansible role that installs a lightweight Openbox desktop, exposes it through
noVNC over HTTPS, and configures the host with Nginx, UFW, and optional
Let's Encrypt certificates.

## Features

- Browser-based desktop access over HTTPS
- TigerVNC bound to localhost instead of the public interface
- Openbox, tint2, and xterm for a minimal remote desktop
- Google Chrome or Firefox inside the desktop session
- Self-signed TLS on first boot with automatic Certbot promotion when prerequisites are met
- EC2 and Playwright smoke tooling for end-to-end validation

## Documentation

- [Documentation index](docs/README.md)
- [Getting started](docs/getting-started.md)
- [Architecture](docs/architecture.md)
- [Smoke test runbook](SMOKE_TEST.md)
- [Smoke testing](docs/smoke-testing.md)
- [Troubleshooting](docs/troubleshooting.md)

## Prerequisites

### Controller

- Ansible 2.9 or newer
- Python 3.8 or newer
- Node.js 22 or newer for the Playwright smoke tooling
- `nvm` recommended for matching the repo's Node version in `.nvmrc`

```bash
nvm install
nvm use
ansible-galaxy install -r requirements.yml
npm ci
```

### Target host

- Ubuntu or Debian with `apt`
- SSH access with privilege escalation
- An existing non-root account for `vnc_user`
- Public inbound access to ports 80 and 443 when Certbot or browser access is required

`vnc_user` defaults to `ubuntu` on Ubuntu hosts. Running the desktop session as
`root` is discouraged and the role logs a warning when you do it.

## Quick Start

Create a playbook:

```yaml
---
- name: Deploy Openbox + tint2 desktop over HTTPS (noVNC)
  hosts: all
  become: true
  vars:
    vnc_user: ubuntu
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

Run it:

```bash
ansible-playbook -i <hostname>, -u ubuntu playbook.yml
```

The comma after the hostname is required for inline inventory.

Open `https://<server-ip-or-hostname>/` when the run completes and enter the
configured VNC password in the noVNC UI.

## Variables

```yaml
vnc_user: ubuntu
vnc_display: 1
vnc_geometry: "1280x720"
vnc_depth: 24
vnc_password: "override-me"
openbox_desktops: 1
default_browser: chrome
firefox_profiles: []
smoke_test_marker_enabled: false
use_certbot: true
tls_domain: "desktop.example.com"
letsencrypt_email: "you@example.com"
```

`vnc_password` should always be overridden, ideally from Ansible Vault.

### TLS behavior

The role always creates a self-signed certificate first so Nginx can start.
When `use_certbot: true`, it then checks:

- whether `tls_domain` resolves successfully
- whether the resolved address is public
- whether `letsencrypt_email` is set, or can be derived from local `git config`

If those checks succeed, the role runs Certbot with the Nginx plugin and keeps
the resulting certificate at `/etc/letsencrypt/live/<tls-domain>/`.

## Examples

### Let's Encrypt

```yaml
---
- name: Deploy with Let's Encrypt
  hosts: all
  become: true
  vars:
    use_certbot: true
    tls_domain: "desktop.example.com"
    letsencrypt_email: "you@example.com"
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

### Firefox as the default browser

```yaml
---
- name: Deploy with Firefox
  hosts: all
  become: true
  vars:
    default_browser: firefox
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

### Custom resolution

```yaml
---
- name: Deploy with custom resolution
  hosts: all
  become: true
  vars:
    vnc_geometry: "1920x1080"
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

## Validation

Run the static checks before shipping changes:

```bash
ansible-playbook -i localhost, site.yml --syntax-check
ansible-playbook -i localhost, playbook-example.yml --syntax-check
ansible-lint
yamllint .
terraform fmt -check -recursive smoke/ec2
terraform -chdir=smoke/ec2 init -backend=false
terraform -chdir=smoke/ec2 validate
npm run lint:smoke
```

The repository also includes an end-to-end smoke path:

```bash
scripts/smoke-provision.sh --mode self-signed
scripts/smoke-initial-checks.sh --target self-signed
scripts/smoke-playwright.sh --target self-signed
scripts/smoke-destroy.sh
```

See [docs/smoke-testing.md](docs/smoke-testing.md) for the EC2, DNS, and
Playwright details, or use the prescriptive [SMOKE_TEST.md](SMOKE_TEST.md)
runbook for the full AWS CLI and browser workflow.

## Development Notes

- Use `.pre-commit-config.yaml` for local hooks covering YAML, Ansible, and Terraform checks.
- Terraform for the smoke environment is pinned via `.terraform-version`.
- CI runs the same Ansible, YAML, Terraform, and Node smoke-tooling validation in `.github/workflows/ci.yml`.

## Security Notes

- VNC listens on localhost only.
- UFW allows SSH plus the Nginx profile.
- Chrome installation is limited to `x86_64`; use Firefox elsewhere.
- The role writes the VNC password file non-interactively, so keep `vnc_password` in a secret store.

## License

MIT License - see [LICENSE](LICENSE) file for details.
