# Documentation

This repository ships an Ansible role that provisions Openbox, TigerVNC,
noVNC, Nginx, and optional Let's Encrypt TLS on Debian and Ubuntu hosts.

## Guides

- [Getting started](getting-started.md): Fastest path to install dependencies and run the role.
- [Architecture](architecture.md): Component layout and request flow for the deployed desktop stack.
- [Smoke testing](smoke-testing.md): End-to-end validation using the EC2 and Playwright smoke scripts.
- [Troubleshooting](troubleshooting.md): Common operational failures and what to inspect first.

## Validation Commands

```bash
ansible-playbook -i localhost, site.yml --syntax-check
ansible-playbook -i localhost, playbook-example.yml --syntax-check
ansible-lint
yamllint .
terraform -chdir=smoke/ec2 init -backend=false
terraform -chdir=smoke/ec2 validate
terraform fmt -check -recursive smoke/ec2
```
