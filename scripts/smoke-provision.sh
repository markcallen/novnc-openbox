#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/smoke-common.sh"

usage() {
  cat <<'EOF'
Usage:
  scripts/smoke-provision.sh [options]

Options:
  --mode MODE              self-signed, certbot, or both. Default: self-signed
  --stack-name NAME        Terraform workspace / smoke stack name. Optional.
  --aws-region REGION      AWS region. Default: AWS_REGION, AWS_DEFAULT_REGION, or us-east-1
  --ssh-key-dir PATH       Directory for generated SSH keys. Default: .smoke-keys under the repo root
  --ansible-user USER      SSH user for the AMI. Default: ubuntu
  --instance-type TYPE     EC2 instance type. Default: t3.small
  --ssh-cidr CIDR          CIDR allowed for SSH. Default: detected public IP/32
  --http-cidr CIDR         CIDR allowed for HTTP. Default: 0.0.0.0/0
  --https-cidr CIDR        CIDR allowed for HTTPS. Default: 0.0.0.0/0
  --name-prefix PREFIX     AWS resource name prefix. Default: novnc-smoke
  --vnc-password VALUE     VNC password to configure. Default: SmokePassw0rd!
  --certbot-email EMAIL    Email for certbot. Required for certbot mode unless git config provides one.
  --tls-domain DOMAIN      Base domain for certbot. Creates a random hostname in the matching public Route 53 zone.
  --skip-galaxy-install    Skip ansible-galaxy install -r requirements.yml
  -h, --help               Show this help.
EOF
}

smoke_parse_common_args "$@" || {
  usage
  exit 0
}

run_provision
