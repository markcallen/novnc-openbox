# Agent Guidelines for novnc-openbox-ansible Ansible Role

This document provides coding guidelines and commands for AI agents working on this Ansible role.

## Project Overview

This is an Ansible role that deploys a lightweight GUI desktop (Openbox + tint2) on Ubuntu/Debian, configures TigerVNC, and exposes it via noVNC over HTTPS through Nginx.

**Key Files:**
- `roles/novnc/tasks/main.yml` - Main task definitions
- `roles/novnc/handlers/main.yml` - Handler definitions
- `roles/novnc/meta/main.yml` - Role metadata
- `roles/novnc/templates/` - Jinja2 templates for services and configs
- `roles/novnc/defaults/main.yml` - Default variable values
- `site.yml` - Main playbook
- `playbook-example.yml` - Example playbook for users
- `README.md` - User-facing documentation

## Testing and Validation Commands

### Syntax Checking
```bash
# Check YAML syntax for all playbooks
ansible-playbook site.yml --syntax-check

# Lint the entire role
ansible-lint roles/novnc/tasks/main.yml

# Validate all YAML files
yamllint .
```

### Testing the Role
```bash
# Dry-run the role with a test playbook
ansible-playbook -i <hostname>, -u root playbook-example.yml --check

# Run against a specific host
ansible-playbook -i <hostname>, -u root site.yml

# Example with actual hostname
ansible-playbook -i 192.168.1.100, -u root site.yml

# Run with verbose output
ansible-playbook -i <hostname>, -u root site.yml -v
ansible-playbook -i <hostname>, -u root site.yml -vv   # more verbose
ansible-playbook -i <hostname>, -u root site.yml -vvv  # very verbose
```

**Note**: The comma after the hostname is required when using inline inventory.

### Manual Validation
```bash
# Check service status on remote server
sudo systemctl status vncserver@:1.service
sudo systemctl status novnc.service
sudo systemctl status nginx

# View logs on remote server
journalctl -u vncserver@:1.service -n 200 --no-pager
journalctl -u novnc.service -n 200 --no-pager
sudo tail -n 200 /var/log/nginx/error.log

# Restart services if needed
sudo systemctl restart vncserver@:1.service
sudo systemctl restart novnc.service
sudo systemctl restart nginx
```

## Code Style Guidelines

### YAML Formatting

**Indentation:**
- Use 2 spaces for indentation (no tabs)
- Maintain consistent indentation throughout files
- Lists should be indented with 2 spaces

**Structure:**
```yaml
---
- name: Descriptive task name in sentence case
  ansible.builtin.module_name:
    parameter: value
    another_parameter: "{{ variable }}"
  register: result_variable
  when: condition
```

### Naming Conventions

**Tasks:**
- Use descriptive, action-oriented names
- Start with a verb (Ensure, Create, Install, Configure, etc.)
- Use sentence case
- Example: `Create systemd unit for TigerVNC`

**Variables:**
- Use snake_case: `vnc_user`, `vnc_display`, `use_self_signed_tls`
- Be descriptive and clear
- Avoid abbreviations unless widely understood

**Registered Variables:**
- Use descriptive suffix: `_result`, `_out`
- Clearly indicate what data they contain

### Module Usage

**Always use Fully Qualified Collection Names (FQCN):**
```yaml
# Correct
- name: Install packages
  ansible.builtin.apt:
    name: openbox

# Incorrect
- name: Install packages
  apt:
    name: openbox
```

**Common modules to use:**
- `ansible.builtin.apt` - Package management
- `ansible.builtin.file` - File/directory operations
- `ansible.builtin.copy` - Copy files with content
- `ansible.builtin.template` - Template files with Jinja2
- `ansible.builtin.systemd` - Service management
- `ansible.builtin.shell` - Shell commands (use sparingly)
- `community.general.ufw` - Firewall management

### File Structure
```
.
├── ansible.cfg          # Ansible configuration
├── hosts.ini.example    # Inventory template
├── hosts.ini            # Actual inventory (gitignored)
├── site.yml             # Main playbook (uses role)
├── roles/
│   └── novnc/           # Main role directory
│       ├── defaults/
│       │   └── main.yml      # Default variables
│       ├── handlers/
│       │   └── main.yml      # Handlers (systemd reload, nginx reload)
│       ├── meta/
│       │   └── main.yml      # Role metadata
│       ├── tasks/
│       │   └── main.yml      # Main task list
│       └── templates/
│           ├── nginx-novnc.conf.j2      # Nginx config template
│           ├── novnc.service.j2         # noVNC systemd unit
│           └── vncserver.service.j2     # VNC systemd unit
├── AGENTS.md            # This file
└── README.md            # Documentation
```



### Variables

**Location**: Role defaults are in `roles/novnc/defaults/main.yml`. Override in playbook `vars:` section or in `group_vars/`.

**Current Variables**:
- `vnc_user`: Linux user for VNC session (default: `root`)
- `vnc_display`: Display number (default: `1`)
- `vnc_geometry`: Screen resolution (default: `"1280x720"`)
- `vnc_depth`: Color depth (default: `24`)
- `use_self_signed_tls`: Enable self-signed certificates (default: `true`)
- `use_letsencrypt`: Enable Let's Encrypt (default: `false`)
- `tls_domain`: Domain for Let's Encrypt (default: `"desktop.example.com"`)
- `letsencrypt_email`: Email for Let's Encrypt (default: `"you@example.com"`)

**Using Variables**:
- In strings: `"{{ variable_name }}"` (quoted)
- In module parameters: `{{ variable_name }}` (can be unquoted if entire value)
- Jinja2 conditionals in templates: `{% if condition %}...{% endif %}`

### Variables and Templating

**Quoting:**
- Quote variables in module parameters: `"{{ vnc_user }}"`
- Quote file modes: `"0700"` (prevent octal interpretation)
- Quote URLs and paths with special characters

**Best Practices:**
- Use variables for all user-configurable values
- Document required variables in README.md
- Use defaults/main.yml for default values

### Error Handling

**Idempotency**: Tasks must be idempotent (safe to run multiple times)
- Use `creates:` or `changed_when:` to prevent unnecessary changes
- Check for file existence before creating: `if [ ! -f path ]; then ... fi`

**Conditional Execution**:
```yaml
- name: Task name
  ansible.builtin.module:
    parameter: value
  when: use_letsencrypt | bool
```

**Blocks for Complex Conditionals**:
```yaml
- name: Section description
  when: condition
  block:
    - name: Task 1
      ansible.builtin.module: ...
    - name: Task 2
      ansible.builtin.module: ...
```

**No Explicit Error Handling**: Ansible fails fast by default. Use `ignore_errors: true` sparingly.

### File Permissions

**Always specify security-critical permissions:**
- VNC directories: `"0700"`
- VNC xstartup: `"0755"`
- Service files: `"0644"`
- Always specify owner and group for user files

**Example:**
```yaml
- name: Create .vnc directory
  ansible.builtin.file:
    path: "/home/{{ vnc_user }}/.vnc"
    state: directory
    owner: "{{ vnc_user }}"
    group: "{{ vnc_user }}"
    mode: "0700"
```

### Security Best Practices

**Service Security**:
- Bind VNC to localhost only (never expose port 5901)
- Use TLS for web access (self-signed or Let's Encrypt)
- Configure UFW firewall (SSH + HTTPS only)

**File Permissions**:
- Set restrictive permissions on sensitive files
- Always specify owner and group

**Secrets Management**:
- Consider using Ansible Vault for passwords
- Never commit sensitive data to version control

### Documentation

**Task Documentation:**
- Every task must have a descriptive `name` field
- Names should clearly indicate what the task does
- Include variable context in names when relevant

**Role Documentation:**
- Update README.md when adding new features
- Document all variables
- Provide complete example playbooks
- Explain role dependencies and prerequisites

## Making Changes

### Adding New Tasks
1. Add task in logical order within `roles/novnc/tasks/main.yml`
2. Use descriptive task names
3. Run syntax check: `ansible-playbook site.yml --syntax-check`
4. Test with `--check` mode first
5. Update README.md if adding user-facing variables or features

### Modifying Variables
1. Edit `roles/novnc/defaults/main.yml` for role defaults
2. Override in playbook `vars:` section or `group_vars/` as needed
3. Document in README.md if user-configurable
4. Use sensible defaults

### File Templates
Templates are in `roles/novnc/templates/` with `.j2` extension:
- Shell scripts: Include shebang (`#!/bin/sh` or `#!/bin/bash`)
- Systemd units: Follow systemd syntax (see `vncserver.service.j2`, `novnc.service.j2`)
- Nginx configs: Test with `nginx -t` after deployment (see `nginx-novnc.conf.j2`)
- Jinja2 templating: Use `{% if var %}...{% endif %}` for conditionals

## Common Patterns in This Project

### Creating Directories
```yaml
- name: Create directory name
  file:
    path: "/path/to/dir"
    state: directory
    owner: "{{ vnc_user }}"
    group: "{{ vnc_user }}"
    mode: "0755"
```

### Creating Files with Content
```yaml
- name: Create file description
  copy:
    dest: /path/to/file
    owner: user
    group: group
    mode: "0644"
    content: |
      file content here
```

### Systemd Services
```yaml
- name: Create systemd unit for service
  copy:
    dest: /etc/systemd/system/service.service
    mode: "0644"
    content: |
      [Unit]
      Description=Service description
      ...
```

### Service Management
```yaml
- name: Reload systemd
  systemd:
    daemon_reload: true

- name: Enable and start service
  systemd:
    name: service.service
    enabled: true
    state: restarted
```

## Common Patterns in This Project

### Creating Directories
```yaml
- name: Create directory name
  file:
    path: "/path/to/dir"
    state: directory
    owner: "{{ vnc_user }}"
    group: "{{ vnc_user }}"
    mode: "0755"
```

### Creating Files with Content
```yaml
- name: Create file description
  copy:
    dest: /path/to/file
    owner: user
    group: group
    mode: "0644"
    content: |
      file content here
```

### Systemd Services
```yaml
- name: Create systemd unit for service
  copy:
    dest: /etc/systemd/system/service.service
    mode: "0644"
    content: |
      [Unit]
      Description=Service description
      ...
```

### Service Management
```yaml
- name: Reload systemd
  systemd:
    daemon_reload: true

- name: Enable and start service
  systemd:
    name: service.service
    enabled: true
    state: restarted
```

## Related Documentation

- **README.md**: User-facing documentation and troubleshooting
- **ansible.cfg**: Ansible behavior configuration
- **hosts.ini.example**: Inventory template

## Installed agent rules

Created by Ballast. Do not edit this section.

Read and follow these rule files in `.codex/rules/` when they apply:

- `.codex/rules/common/local-dev-badges.md` — Rules for common/local-dev-badges
- `.codex/rules/common/local-dev-env.md` — Rules for common/local-dev-env
- `.codex/rules/common/local-dev-license.md` — Rules for common/local-dev-license
- `.codex/rules/common/local-dev-mcp.md` — Rules for common/local-dev-mcp
- `.codex/rules/common/docs.md` — Rules for common/docs
- `.codex/rules/common/cicd.md` — Rules for common/cicd
- `.codex/rules/common/observability.md` — Rules for common/observability
- `.codex/rules/common/publishing-libraries.md` — Rules for common/publishing-libraries
- `.codex/rules/common/publishing-sdks.md` — Rules for common/publishing-sdks
- `.codex/rules/common/publishing-apps.md` — Rules for common/publishing-apps
- `.codex/rules/ansible/ansible-linting.md` — Rules for ansible/linting
- `.codex/rules/ansible/ansible-logging.md` — Rules for ansible/logging
- `.codex/rules/ansible/ansible-testing.md` — Rules for ansible/testing
- `.codex/rules/terraform/terraform-linting.md` — Rules for terraform/linting
- `.codex/rules/terraform/terraform-logging.md` — Rules for terraform/logging
- `.codex/rules/terraform/terraform-testing.md` — Rules for terraform/testing
