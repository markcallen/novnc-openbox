# novnc

Ansible role to:
- Install Openbox + tint2 lightweight desktop environment
- Configure TigerVNC server on display :1 (localhost only)
- Set up noVNC/websockify for browser access
- Configure Nginx reverse proxy with HTTPS
- Enable UFW firewall (SSH + HTTPS only)

## Features

- **Browser-based desktop access**: Access your remote desktop via HTTPS from any browser
- **Secure by default**: VNC bound to localhost, access only via HTTPS
- **Self-signed TLS or Let's Encrypt**: Works immediately with self-signed cert, easily switch to Let's Encrypt
- **Lightweight**: Openbox + tint2 minimal desktop environment
- **Web browsers included**: Google Chrome and Firefox pre-installed with configurable default
- **Configurable desktops**: Set the number of Openbox virtual desktops
- **Firewall configured**: UFW enabled with only SSH and HTTPS allowed

## Prerequisites

Install a non-user that you want to login as.  It requires sudo.

Use [markcallen/myuser](https://github.com/markcallen/myuser)

Create a playbook.yaml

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

Then run it and create the user
```
ansible-playbook -i <hostname>, -u root playbook.yml
```

## Variables

### Optional Variables

These have sensible defaults but can be overridden:

```yaml
vnc_user: root                    # User that owns the VNC session (default: root)
vnc_display: 1                    # Display number (default: 1)
vnc_geometry: "1280x720"          # Screen resolution (default: 1280x720)
vnc_depth: 24                     # Color depth (default: 24)
openbox_desktops: 1               # Number of virtual desktops (default: 1)
default_browser: chrome           # Default browser: chrome or firefox (default: chrome)
use_self_signed_tls: true         # Use self-signed certificate (default: true)
use_letsencrypt: false            # Use Let's Encrypt (default: false)
tls_domain: "desktop.example.com" # Domain for Let's Encrypt (default: desktop.example.com)
letsencrypt_email: "you@example.com"  # Email for Let's Encrypt (default: you@example.com)
```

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

Create a playbook from `playbook-example.yml`:

```yaml
- name: Deploy Openbox + tint2 desktop over HTTPS (noVNC)
  hosts: all
  become: yes
  roles:
    - novnc
```

Run the playbook:

```bash
ansible-playbook -i <hostname>, -u root playbook.yml
```

**Note**: The comma after the hostname is required for inline inventory.

Example:

```bash
ansible-playbook -i 192.168.1.100, -u root playbook.yml
```

First run: it will prompt for the **VNC password** on the remote host (interactive).

### Connect from your browser

Open `https://<server-ip-or-hostname>/` in your browser.

For self-signed TLS you will see a browser warning. Proceed anyway.

In the noVNC UI, connect (it defaults correctly) and enter the VNC password you set.

### With Let's Encrypt

If you have a domain pointing to your server, use Let's Encrypt for a valid certificate:

```yaml
- name: Deploy with Let's Encrypt
  hosts: all
  become: yes
  vars:
    use_self_signed_tls: false
    use_letsencrypt: true
    tls_domain: "desktop.example.com"
    letsencrypt_email: "you@example.com"
  roles:
    - novnc
```

**Prerequisites for Let's Encrypt:**
- Domain must point to your server
- Ports 80 and 443 must be reachable from the internet

### With Custom Resolution

```yaml
- name: Deploy with custom screen size
  hosts: all
  become: yes
  vars:
    vnc_geometry: "1920x1080"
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
  roles:
    - novnc
```

### With Firefox as Default Browser

```yaml
- name: Deploy with Firefox as default
  hosts: all
  become: yes
  vars:
    default_browser: firefox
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

## Troubleshooting

### Check Service Status

```bash
# On the remote server
sudo systemctl status vncserver@:1.service
sudo systemctl status novnc.service
sudo systemctl status nginx
```

### View Logs

```bash
# VNC server logs
journalctl -u vncserver@:1.service -n 200 --no-pager

# noVNC logs
journalctl -u novnc.service -n 200 --no-pager

# Nginx logs
sudo tail -n 200 /var/log/nginx/error.log
```

### VNC Password Issues

The first run will prompt for a VNC password interactively. If you need non-interactive setup:

1. Create a password file using Ansible Vault
2. Modify the "Ensure VNC password is set" task in `roles/novnc/tasks/main.yml`

Example:
```yaml
- name: Set VNC password (non-interactive)
  become_user: "{{ vnc_user }}"
  ansible.builtin.shell: |
    set -e
    umask 077
    mkdir -p "$HOME/.vnc"
    echo "{{ vnc_password }}" | vncpasswd -f > "$HOME/.vnc/passwd"
  args:
    executable: /bin/bash
```

### Firewall Configuration

This role enables UFW and allows:
- SSH (port 22)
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
ansible-playbook -i <hostname>, -u root site.yml --check

# Run locally on your machine
ansible-playbook -i localhost, --connection=local site.yml
```

### Validation Commands

```bash
# Check YAML syntax for role tasks
ansible-playbook roles/novnc/tasks/main.yml --syntax-check

# Lint the role
ansible-lint roles/novnc/

# Validate YAML formatting
yamllint .
```

## Security Notes

- **Use Let's Encrypt for production**: Self-signed certificates work but show browser warnings
- **VNC is localhost-only**: VNC port 5901 is only bound to localhost for security
- **Consider HTTP basic auth**: Add authentication to Nginx if the endpoint is publicly accessible
- **UFW firewall enabled**: Only SSH and HTTPS ports are open by default

## License

MIT
