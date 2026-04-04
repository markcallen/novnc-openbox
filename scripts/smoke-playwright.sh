#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/smoke-common.sh"

usage() {
  cat <<'EOF'
Usage:
  scripts/smoke-playwright.sh [options]

Options:
  --stack-name NAME        Smoke stack to test. Defaults to the single saved state file.
  --target MODE            auto, self-signed, or certbot. Default: auto
  --artifacts-dir PATH     Directory for Playwright screenshots. Default: .smoke-artifacts
  --aws-region REGION      AWS region override.
  -h, --help               Show this help.
EOF
}

smoke_parse_common_args "$@" || {
  usage
  exit 0
}

run_playwright_stage
