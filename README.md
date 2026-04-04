# novnc

Ansible role to:
- Install Openbox + tint2 lightweight desktop environment
- Configure TigerVNC server on display :1 (localhost only)
- Set up noVNC/websockify for browser access
- Configure Nginx reverse proxy with HTTPS
- Enable UFW firewall (SSH + HTTP + HTTPS)

## Features

- **Browser-based desktop access**: Access your remote desktop via HTTPS from any browser
- **Secure by default**: VNC bound to localhost, access only via HTTPS
- **Self-signed TLS or Let's Encrypt**: Works immediately with self-signed cert, easily switch to Let's Encrypt
- **Lightweight**: Openbox + tint2 minimal desktop environment
- **Web browsers included**: Google Chrome and Firefox pre-installed with configurable default
- **Configurable desktops**: Set the number of Openbox virtual desktops
- **Firewall configured**: UFW enabled with SSH, HTTP, and HTTPS allowed

## Prerequisites

The desktop session should run as an existing non-root Linux user via
`vnc_user`. On Ubuntu hosts, the default is `ubuntu`.

Running the VNC desktop as `root` is discouraged and should only be used when
strictly necessary.

If you use a custom account, create that user first and ensure it has sudo
access and a valid home directory.

One option is [markcallen/myuser](https://github.com/markcallen/myuser).

Create a playbook:

```
- name: Provision user
  hosts: all
  become: yes
  vars:
    ansible_python_interpreter: /usr/bin/python3
    user_name: marka
    ssh_key_url: "https://github.com/markcallen.keys"
  roles:
    - my-user-ansible
```

Then run it and create the user:
```
ansible-playbook -i <hostname>, -u ubuntu playbook.yml
```

## Variables

### Optional Variables

These have sensible defaults but can be overridden:

```yaml
vnc_user: ubuntu                  # Default on Ubuntu; override with another existing non-root user as needed
vnc_display: 1                    # Display number (default: 1)
vnc_geometry: "1280x720"          # Screen resolution (default: 1280x720)
vnc_depth: 24                     # Color depth (default: 24)
vnc_password: "override-me"       # Set this explicitly; role default is "changeme"
openbox_desktops: 1               # Number of virtual desktops (default: 1)
default_browser: chrome           # Default browser: chrome or firefox (default: chrome)
firefox_profiles: []              # Firefox role input; defaults to []
use_certbot: true                 # Try Let's Encrypt automatically, else keep self-signed cert
tls_domain: "desktop.example.com" # Optional; defaults to inventory_hostname if omitted
letsencrypt_email: "you@example.com"  # Optional; if omitted, role tries local git config
```

### TLS behavior

The role always creates a self-signed certificate first so Nginx can start
immediately.

When `use_certbot: true`, it then checks:
- whether `tls_domain` resolves successfully
- whether the resolved IP is publicly routable
- whether `letsencrypt_email` is set or can be read from local `git config`

If those checks pass, the role runs certbot with the Nginx plugin. If not, it
keeps the self-signed certificate in place.

## Example Playbooks

### Basic Usage

**Prerequisites:**

Ensure you have Ansible installed:

```bash
# Check your Ansible version
ansible --version

# Should be >= 2.9
# If needed, upgrade Ansible:
pip install --upgrade ansible
```

Install this role:

```bash
ansible-galaxy install git+https://github.com/markcallen/novnc-openbox-ansible.git
```

Install role dependencies:

```bash
ansible-galaxy install -r requirements.yml
```

This installs:
- collections: `community.general`, `ansible.utils`
- roles: `staticdev.firefox`

Create a playbook from `playbook-example.yml`:

```yaml
- name: Deploy Openbox + tint2 desktop over HTTPS (noVNC)
  hosts: all
  become: yes
  vars:
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

Run the playbook:

```bash
ansible-playbook -i <hostname>, -u ubuntu playbook.yml
```

**Note**: The comma after the hostname is required for inline inventory.

Example:

```bash
ansible-playbook -i 192.168.1.100, -u ubuntu playbook.yml
```

Set `vnc_password` explicitly. The role writes the VNC password file
non-interactively on the target host.

### Connect from your browser

Open `https://<server-ip-or-hostname>/` in your browser.

For self-signed TLS you will see a browser warning. Proceed anyway.

In the noVNC UI, connect (it defaults correctly) and enter the VNC password you set.

### With Let's Encrypt

If you have a domain pointing to your server, enable certbot for a valid
certificate:

```yaml
- name: Deploy with Let's Encrypt
  hosts: all
  become: yes
  vars:
    use_certbot: true
    tls_domain: "desktop.example.com"
    letsencrypt_email: "you@example.com"
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

**Prerequisites for certbot / Let's Encrypt:**
- Domain must point to your server
- Ports 80 and 443 must be reachable from the internet
- The target must resolve that domain to a public IP
- An email address must be available for certbot registration

### With Custom Resolution

```yaml
- name: Deploy with custom screen size
  hosts: all
  become: yes
  vars:
    vnc_geometry: "1920x1080"
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

### With Different User

```yaml
- name: Deploy with specific user
  hosts: all
  become: yes
  vars:
    vnc_user: ubuntu
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

The `vnc_user` account must already exist on the target host. Avoid `root`
unless you have a specific operational need for it.

### With Firefox as Default Browser

```yaml
- name: Deploy with Firefox as default
  hosts: all
  become: yes
  vars:
    default_browser: firefox
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

### With Multiple Virtual Desktops

```yaml
- name: Deploy with 4 virtual desktops
  hosts: all
  become: yes
  vars:
    openbox_desktops: 4
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

## Supported Platforms

- Ubuntu (all versions)
- Debian (all versions)

The role automatically installs required packages using apt.

## Requirements

### Controller Requirements (your machine)

- **Ansible >= 2.9** (recommended: >= 2.12 for best compatibility)
- Python 3.8 or higher
- Ansible Galaxy access to install dependencies from `requirements.yml`

To check and upgrade:
```bash
# Check versions
ansible --version
python3 --version

# Upgrade Ansible if needed
pip install --upgrade ansible
```

### Target Host Requirements

- Ubuntu or Debian-based system
- Python 3.6 or higher
- Internet connectivity (for downloading packages)
- `apt` package manager
- SSH access with privilege escalation (`become: yes`)
- An existing user account for `vnc_user`
- Open inbound ports 80 and 443 if you want browser access from outside the host

## Troubleshooting

### Check Service Status

```bash
# On the remote server
sudo systemctl status tigervncserver@:1.service
sudo systemctl status novnc.service
sudo systemctl status nginx
```

### View Logs

```bash
# VNC server logs
journalctl -u tigervncserver@:1.service -n 200 --no-pager

# noVNC logs
journalctl -u novnc.service -n 200 --no-pager

# Nginx logs
sudo tail -n 200 /var/log/nginx/error.log
```

### VNC Password Issues

The role does not prompt interactively. It writes the password from
`vnc_password`.

Recommended:
1. Store `vnc_password` in Ansible Vault
2. Pass it into the role as a variable

Example:
```yaml
- name: Deploy noVNC desktop
  hosts: all
  become: yes
  vars:
    vnc_password: "{{ vault_vnc_password }}"
  roles:
    - novnc
```

### Firewall Configuration

This role enables UFW and allows:
- SSH (port 22)
- HTTP (port 80)
- HTTPS (port 443)

If you already manage firewall rules, you may want to modify the UFW tasks in `roles/novnc/tasks/main.yml`.

## Development

### Running the Role Locally

When developing or testing this role from the source directory:

```bash
# Syntax check
ansible-playbook site.yml --syntax-check

# Lint the role
ansible-lint roles/novnc/tasks/main.yml

# Validate all YAML files
yamllint .

# Dry-run to see what would change
ansible-playbook -i <hostname>, -u ubuntu site.yml --check

# Run locally on your machine
ansible-playbook -i localhost, --connection=local site.yml
```

### Validation Commands

```bash
# Check playbook syntax
ansible-playbook site.yml --syntax-check

# Lint the role
ansible-lint roles/novnc/

# Validate YAML formatting
yamllint .
```

### EC2 Smoke Test

The repository includes a disposable smoke test that can:
- create an EC2 instance with Terraform
- run this role against it with Ansible
- run initial HTTPS checks with `curl`
- run a Playwright browser test that logs into noVNC and verifies the desktop renders

Files:
- `scripts/smoke-provision.sh`
- `scripts/smoke-initial-checks.sh`
- `scripts/smoke-playwright.sh`
- `scripts/smoke-destroy.sh`
- `scripts/smoke-ec2.sh` (compatibility wrapper for `provision` and `destroy`)
- `smoke/ec2/`
- `smoke/browser-smoke.mjs`
- `package.json`

Requirements:
- local `terraform`, `aws`, `ansible-playbook`, `ansible-galaxy`, `ssh`, `node`, and `npm`
- AWS credentials configured locally
- a default VPC in the target AWS region

The smoke scripts use the standard Ubuntu AMI login user by default:
- SSH / Ansible user: `ubuntu`
- VNC desktop user on Ubuntu hosts: `ubuntu`

If the AWS account does not have a default VPC in that region, create one with:

```bash
aws ec2 create-default-vpc --region us-east-1
```

Examples:

```bash
# Self-signed HTTPS smoke test
scripts/smoke-provision.sh \
  --mode self-signed

# Initial curl checks against the active smoke stack
scripts/smoke-initial-checks.sh \
  --target self-signed

# Playwright browser smoke against the active smoke stack
scripts/smoke-playwright.sh \
  --target self-signed

# Tear the stack down
scripts/smoke-destroy.sh
```

```bash
# Certbot smoke test
scripts/smoke-provision.sh \
  --mode certbot \
  --tls-domain example.com \
  --certbot-email you@example.com

# Run both modes sequentially on the same host
scripts/smoke-provision.sh \
  --mode both \
  --tls-domain example.com \
  --certbot-email you@example.com

# When provision used --mode both, pick the target explicitly
scripts/smoke-initial-checks.sh --target certbot
scripts/smoke-playwright.sh --target certbot
```

The script always generates a fresh local SSH keypair, imports the public key to
AWS as an EC2 key pair, and prints the resulting `ssh` command after
provisioning. Generated keys are stored under `.smoke-keys/`.

If `--ssh-cidr` is omitted, the provision script detects the caller's current
public IPv4 address and uses a `/32` SSH allow-list instead of opening SSH to
the internet.

The smoke workflow is single-stack only. If a state file already exists under
`.smoke-state/`, `provision` refuses to run until you destroy the existing
stack.

Certbot DNS behavior:
- if `--tls-domain` is omitted, the script uses `<public-ip>.sslip.io`
- if `--tls-domain example.com` is provided, the script checks for a matching
  public Route 53 hosted zone and creates a random hostname such as
  `novnc-smoke-20260404123000-12345.example.com`

The generated DNS record is stored in local smoke state and deleted during
`destroy`.

The Playwright stage installs the local npm dependency if needed, downloads
Chromium, opens the landing page, connects to noVNC, and verifies the smoke
desktop marker rendered in the VNC canvas. Screenshots are written under
`.smoke-artifacts/`.

Example GitHub Actions style flow:

```bash
scripts/smoke-provision.sh --mode self-signed
scripts/smoke-initial-checks.sh --target self-signed
scripts/smoke-playwright.sh --target self-signed
scripts/smoke-destroy.sh
```

## Security Notes

- **Use Let's Encrypt for production**: Self-signed certificates work but show browser warnings
- **VNC is localhost-only**: VNC port 5901 is only bound to localhost for security
- **Consider HTTP basic auth**: Add authentication to Nginx if the endpoint is publicly accessible
- **Set a real VNC password**: Override the default `vnc_password` and store it securely
- **UFW firewall enabled**: SSH, HTTP, and HTTPS are opened by default

## License

MIT
