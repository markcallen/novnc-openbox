#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage:
  scripts/smoke-ec2.sh provision [options]
  scripts/smoke-ec2.sh destroy [options]

Compatibility wrapper:
  provision    Runs scripts/smoke-provision.sh
  destroy      Runs scripts/smoke-destroy.sh
EOF
}

command_name="${1:-}"
if [[ -z "$command_name" ]]; then
  usage
  exit 1
fi
shift

case "$command_name" in
  provision)
    exec "$script_dir/smoke-provision.sh" "$@"
    ;;
  destroy)
    exec "$script_dir/smoke-destroy.sh" "$@"
    ;;
  -h|--help)
    usage
    ;;
  *)
    printf '[smoke] ERROR: Unknown command: %s\n' "$command_name" >&2
    exit 1
    ;;
esac
