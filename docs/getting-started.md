# Getting Started

## Prerequisites

- Ansible 2.9 or newer
- Python 3.8 or newer on the controller
- Node.js 22 or newer for the Playwright smoke tooling
- Access to install Ansible Galaxy dependencies from [`requirements.yml`](../requirements.yml)
- An existing non-root account on the target host for `vnc_user`

If you use `nvm`, run:

```bash
nvm install
nvm use
```

## Install Dependencies

```bash
ansible-galaxy install -r requirements.yml
npm ci
```

## Create a Playbook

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

## Run the Role

```bash
ansible-playbook -i <hostname>, -u ubuntu playbook.yml
```

The comma after the hostname is required for inline inventory.

## Validate Before a Real Deployment

```bash
ansible-playbook -i localhost, site.yml --syntax-check
ansible-playbook -i localhost, playbook-example.yml --syntax-check
ansible-lint
yamllint .
```

Live validation is covered by the smoke workflow documented in
[Smoke testing](smoke-testing.md).
