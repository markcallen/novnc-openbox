#!/usr/bin/env bash
set -euo pipefail

smoke_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$smoke_lib_dir/../.." && pwd)"
tf_dir="$repo_root/smoke/ec2"
state_dir="$repo_root/.smoke-state"

mode="self-signed"
target_mode="auto"
stack_name=""
aws_region="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
aws_key_name=""
ssh_private_key=""
ssh_key_dir="$repo_root/.smoke-keys"
ansible_user="ubuntu"
instance_type="t3.small"
ssh_cidr=""
http_cidr=""
https_cidr=""
name_prefix="novnc-smoke"
vnc_password="SmokePassw0rd!"
certbot_email=""
tls_domain=""
skip_galaxy_install="false"
route53_zone_id=""
generated_tls_domain=""
public_ip=""
public_dns=""
state_file=""
artifacts_dir="$repo_root/.smoke-artifacts"
playwright_script="$repo_root/smoke/browser-smoke.mjs"

log() {
  printf '[smoke] %s\n' "$*"
}

die() {
  printf '[smoke] ERROR: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

require_option_value() {
  local flag="$1"
  local value="${2-}"

  [[ -n "$value" ]] || die "Missing value for $flag"
}

normalize_domain() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/\.$//'
}

resolve_public_ssh_cidr() {
  local public_ip

  require_cmd curl
  public_ip="$(curl -fsSL --connect-timeout 10 --max-time 20 https://checkip.amazonaws.com 2>/dev/null | tr -d '[:space:]')"
  [[ "$public_ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "Unable to detect a public IPv4 address for SSH. Provide --ssh-cidr explicitly."
  printf '%s/32\n' "$public_ip"
}

smoke_parse_common_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --mode)
        require_option_value "$1" "${2-}"
        mode="$2"
        shift 2
        ;;
      --target)
        require_option_value "$1" "${2-}"
        target_mode="$2"
        shift 2
        ;;
      --stack-name)
        require_option_value "$1" "${2-}"
        stack_name="$2"
        shift 2
        ;;
      --aws-region)
        require_option_value "$1" "${2-}"
        aws_region="$2"
        shift 2
        ;;
      --ssh-key-dir)
        require_option_value "$1" "${2-}"
        ssh_key_dir="$2"
        shift 2
        ;;
      --ansible-user)
        require_option_value "$1" "${2-}"
        ansible_user="$2"
        shift 2
        ;;
      --instance-type)
        require_option_value "$1" "${2-}"
        instance_type="$2"
        shift 2
        ;;
      --ssh-cidr)
        require_option_value "$1" "${2-}"
        ssh_cidr="$2"
        shift 2
        ;;
      --http-cidr)
        require_option_value "$1" "${2-}"
        http_cidr="$2"
        shift 2
        ;;
      --https-cidr)
        require_option_value "$1" "${2-}"
        https_cidr="$2"
        shift 2
        ;;
      --name-prefix)
        require_option_value "$1" "${2-}"
        name_prefix="$2"
        shift 2
        ;;
      --vnc-password)
        require_option_value "$1" "${2-}"
        vnc_password="$2"
        shift 2
        ;;
      --certbot-email)
        require_option_value "$1" "${2-}"
        certbot_email="$2"
        shift 2
        ;;
      --tls-domain)
        require_option_value "$1" "${2-}"
        tls_domain="$2"
        shift 2
        ;;
      --skip-galaxy-install)
        skip_galaxy_install="true"
        shift
        ;;
      --artifacts-dir)
        require_option_value "$1" "${2-}"
        artifacts_dir="$2"
        shift 2
        ;;
      -h|--help)
        return 1
        ;;
      *)
        die "Unknown argument: $1"
        ;;
    esac
  done
}

smoke_validate_mode() {
  case "$mode" in
    self-signed|certbot|both)
      ;;
    *)
      die "--mode must be one of: self-signed, certbot, both"
      ;;
  esac
}

smoke_validate_target_mode() {
  case "$target_mode" in
    auto|self-signed|certbot)
      ;;
    *)
      die "--target must be one of: auto, self-signed, certbot"
      ;;
  esac
}

smoke_require_base_tools() {
  require_cmd terraform
  require_cmd aws
}

smoke_require_provision_tools() {
  require_cmd ansible-playbook
  require_cmd ansible-galaxy
  require_cmd ssh
  require_cmd ssh-keygen
}

smoke_require_curl_tools() {
  require_cmd curl
}

smoke_require_playwright_tools() {
  require_cmd node
  require_cmd npm
}

resolve_single_state_file() {
  mkdir -p "$state_dir"

  local matches=()
  while IFS= read -r file; do
    matches+=("$file")
  done < <(find "$state_dir" -maxdepth 1 -type f -name '*.env' | sort)

  if [[ "${#matches[@]}" -eq 0 ]]; then
    die "No smoke state found in $state_dir"
  fi

  if [[ "${#matches[@]}" -gt 1 ]]; then
    die "Multiple smoke state files found in $state_dir; remove old state files before continuing"
  fi

  state_file="${matches[0]}"
  stack_name="$(basename "$state_file" .env)"
}

ensure_no_existing_state_file() {
  mkdir -p "$state_dir"

  if find "$state_dir" -maxdepth 1 -type f -name '*.env' | grep -q .; then
    die "Existing smoke state found in $state_dir; run scripts/smoke-destroy.sh before provisioning again"
  fi
}

ensure_default_vpc_exists() {
  local default_vpc_id

  default_vpc_id="$(aws ec2 describe-vpcs \
    --region "$aws_region" \
    --filters Name=isDefault,Values=true \
    --query 'Vpcs[0].VpcId' \
    --output text 2>/dev/null || true)"

  if [[ -z "$default_vpc_id" || "$default_vpc_id" == "None" ]]; then
    die "No default VPC found in $aws_region. Create one with: aws ec2 create-default-vpc --region $aws_region"
  fi
}

write_state_file() {
  local previous_umask

  mkdir -p "$state_dir"
  chmod 700 "$state_dir"
  previous_umask="$(umask)"
  umask 077

  cat >"$state_file" <<EOF
STACK_NAME="$stack_name"
AWS_REGION="$aws_region"
AWS_KEY_NAME="$aws_key_name"
SSH_PRIVATE_KEY="$ssh_private_key"
SSH_CIDR="$ssh_cidr"
HTTP_CIDR="$http_cidr"
HTTPS_CIDR="$https_cidr"
PUBLIC_IP="$public_ip"
PUBLIC_DNS="$public_dns"
ROUTE53_ZONE_ID="$route53_zone_id"
GENERATED_TLS_DOMAIN="$generated_tls_domain"
MODE="$mode"
ANSIBLE_USER="$ansible_user"
VNC_PASSWORD="$vnc_password"
NAME_PREFIX="$name_prefix"
EOF
  chmod 600 "$state_file"
  umask "$previous_umask"
}

load_state_file() {
  [[ -f "$state_file" ]] || return 1
  # shellcheck disable=SC1090
  source "$state_file"
}

delete_state_file() {
  rm -f "$state_file"
}

create_imported_key_pair() {
  mkdir -p "$ssh_key_dir"
  chmod 700 "$ssh_key_dir"

  local ssh_public_key="${ssh_private_key}.pub"

  [[ ! -e "$ssh_private_key" ]] || die "Refusing to overwrite existing key: $ssh_private_key"

  log "Generating SSH keypair: $ssh_private_key"
  ssh-keygen -q -t rsa -b 4096 -m PEM -N '' -f "$ssh_private_key"
  chmod 600 "$ssh_private_key"

  log "Importing AWS key pair: $aws_key_name"
  aws ec2 import-key-pair \
    --region "$aws_region" \
    --key-name "$aws_key_name" \
    --public-key-material "fileb://$ssh_public_key" \
    >/dev/null
}

delete_imported_key_pair() {
  aws ec2 delete-key-pair \
    --region "$aws_region" \
    --key-name "$aws_key_name" \
    >/dev/null 2>&1 || true
}

delete_local_key_pair() {
  rm -f "$ssh_private_key" "${ssh_private_key}.pub"
}

random_hostname_for_zone() {
  local zone="$1"
  local cleaned_prefix random_suffix label

  cleaned_prefix="$(printf '%s' "$name_prefix" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9-' '-' | sed 's/^-*//; s/-*$//')"
  random_suffix="$(date -u +%Y%m%d%H%M%S)-$RANDOM"
  label="${cleaned_prefix}-${random_suffix}"
  label="$(printf '%s' "$label" | cut -c1-63 | sed 's/-*$//')"
  printf '%s.%s\n' "$label" "$zone"
}

find_route53_zone_id() {
  local zone="$1"
  local normalized_zone query_result

  normalized_zone="$(normalize_domain "$zone")"
  query_result="$(aws route53 list-hosted-zones-by-name \
    --dns-name "${normalized_zone}." \
    --query "HostedZones[?Name=='${normalized_zone}.' && Config.PrivateZone==\`false\`].Id | [0]" \
    --output text)"

  if [[ "$query_result" == "None" || -z "$query_result" ]]; then
    return 1
  fi

  printf '%s\n' "${query_result##*/}"
}

create_route53_record() {
  local zone_id="$1"
  local fqdn="$2"
  local ip="$3"
  local change_batch_file

  change_batch_file="$(mktemp)"
  cat >"$change_batch_file" <<EOF
{
  "Comment": "novnc-openbox-ansible smoke test record for ${stack_name}",
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "${fqdn}.",
        "Type": "A",
        "TTL": 60,
        "ResourceRecords": [
          {
            "Value": "${ip}"
          }
        ]
      }
    }
  ]
}
EOF

  aws route53 change-resource-record-sets \
    --hosted-zone-id "$zone_id" \
    --change-batch "file://$change_batch_file" \
    >/dev/null

  rm -f "$change_batch_file"
}

delete_route53_record() {
  local zone_id="$1"
  local fqdn="$2"
  local ip="$3"
  local change_batch_file

  [[ -n "$zone_id" && -n "$fqdn" && -n "$ip" ]] || return 0

  change_batch_file="$(mktemp)"
  cat >"$change_batch_file" <<EOF
{
  "Comment": "Delete novnc-openbox-ansible smoke test record for ${stack_name}",
  "Changes": [
    {
      "Action": "DELETE",
      "ResourceRecordSet": {
        "Name": "${fqdn}.",
        "Type": "A",
        "TTL": 60,
        "ResourceRecords": [
          {
            "Value": "${ip}"
          }
        ]
      }
    }
  ]
}
EOF

  aws route53 change-resource-record-sets \
    --hosted-zone-id "$zone_id" \
    --change-batch "file://$change_batch_file" \
    >/dev/null 2>&1 || true

  rm -f "$change_batch_file"
}

tf() {
  terraform -chdir="$tf_dir" "$@"
}

tf_select_workspace() {
  if tf workspace select "$stack_name" >/dev/null 2>&1; then
    return 0
  fi

  tf workspace new "$stack_name" >/dev/null
}

tf_require_workspace() {
  tf workspace select "$stack_name" >/dev/null 2>&1 || die "Terraform workspace $stack_name does not exist"
}

build_tf_vars() {
  TF_VARS=(
    -var "aws_region=$aws_region"
    -var "stack_name=$stack_name"
    -var "key_name=$aws_key_name"
    -var "instance_type=$instance_type"
    -var "ssh_cidr=$ssh_cidr"
    -var "http_cidr=$http_cidr"
    -var "https_cidr=$https_cidr"
    -var "name_prefix=$name_prefix"
  )
}

tf_output_raw_or_empty() {
  local key="$1"
  tf output -raw "$key" 2>/dev/null || true
}

refresh_state_from_terraform_outputs() {
  local tf_public_ip tf_public_dns

  tf_public_ip="$(tf_output_raw_or_empty public_ip)"
  tf_public_dns="$(tf_output_raw_or_empty public_dns)"

  if [[ -n "$tf_public_ip" ]]; then
    public_ip="$tf_public_ip"
  fi
  if [[ -n "$tf_public_dns" ]]; then
    public_dns="$tf_public_dns"
  fi
}

prepare_provision_context() {
  smoke_require_base_tools
  smoke_require_provision_tools
  smoke_validate_mode
  smoke_validate_target_mode

  if [[ -z "$stack_name" ]]; then
    stack_name="novnc-smoke-$(date -u +%Y%m%d%H%M%S)"
  fi

  ensure_no_existing_state_file
  ensure_default_vpc_exists
  if [[ -z "$ssh_cidr" ]]; then
    ssh_cidr="$(resolve_public_ssh_cidr)"
  fi
  if [[ -z "$http_cidr" ]]; then
    if [[ "$mode" == "certbot" || "$mode" == "both" ]]; then
      http_cidr="0.0.0.0/0"
    else
      http_cidr="$ssh_cidr"
    fi
  fi
  if [[ -z "$https_cidr" ]]; then
    if [[ "$mode" == "certbot" || "$mode" == "both" ]]; then
      https_cidr="0.0.0.0/0"
    else
      https_cidr="$ssh_cidr"
    fi
  fi

  aws_key_name="${name_prefix}-${stack_name}"
  ssh_private_key="$ssh_key_dir/${aws_key_name}.pem"
  state_file="$state_dir/${stack_name}.env"
}

prepare_existing_context() {
  smoke_require_base_tools
  smoke_validate_target_mode

  if [[ -z "$stack_name" ]]; then
    resolve_single_state_file
  else
    state_file="$state_dir/${stack_name}.env"
  fi

  load_state_file || die "Smoke state file not found: $state_file"

  stack_name="${STACK_NAME:-$stack_name}"
  aws_region="${AWS_REGION:-$aws_region}"
  aws_key_name="${AWS_KEY_NAME:-$aws_key_name}"
  ssh_private_key="${SSH_PRIVATE_KEY:-$ssh_private_key}"
  ssh_cidr="${SSH_CIDR:-$ssh_cidr}"
  http_cidr="${HTTP_CIDR:-$http_cidr}"
  https_cidr="${HTTPS_CIDR:-$https_cidr}"
  public_ip="${PUBLIC_IP:-$public_ip}"
  public_dns="${PUBLIC_DNS:-$public_dns}"
  route53_zone_id="${ROUTE53_ZONE_ID:-$route53_zone_id}"
  generated_tls_domain="${GENERATED_TLS_DOMAIN:-$generated_tls_domain}"
  mode="${MODE:-$mode}"
  ansible_user="${ANSIBLE_USER:-$ansible_user}"
  vnc_password="${VNC_PASSWORD:-$vnc_password}"
  name_prefix="${NAME_PREFIX:-$name_prefix}"

  if [[ -z "$ssh_cidr" ]]; then
    ssh_cidr="0.0.0.0/0"
  fi
}

prepare_terraform() {
  local create_workspace="$1"
  build_tf_vars
  tf init -input=false >/dev/null

  if [[ "$create_workspace" == "true" ]]; then
    tf_select_workspace
  else
    tf_require_workspace
  fi
}

ssh_opts() {
  printf '%s\n' \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 \
    -i "$ssh_private_key"
}

wait_for_ssh() {
  local host="$1"
  local attempt

  for attempt in $(seq 1 60); do
    if ssh $(ssh_opts) "$ansible_user@$host" true >/dev/null 2>&1; then
      return 0
    fi
    sleep 10
  done

  die "Timed out waiting for SSH on $host"
}

wait_for_cloud_init() {
  local host="$1"
  ssh $(ssh_opts) "$ansible_user@$host" \
    'if command -v cloud-init >/dev/null 2>&1; then sudo cloud-init status --wait; fi' \
    >/dev/null 2>&1 || true
}

run_playbook() {
  local host="$1"
  local use_certbot="$2"
  local requested_domain="${3:-}"
  local requested_email="${4:-}"
  local extra_vars_file

  extra_vars_file="$(mktemp)"
  cat >"$extra_vars_file" <<EOF
vnc_password: "$vnc_password"
use_certbot: $use_certbot
smoke_test_marker_enabled: true
EOF

  if [[ -n "$requested_domain" ]]; then
    cat >>"$extra_vars_file" <<EOF
tls_domain: "$requested_domain"
EOF
  fi

  if [[ -n "$requested_email" ]]; then
    cat >>"$extra_vars_file" <<EOF
letsencrypt_email: "$requested_email"
EOF
  fi

  env \
    ANSIBLE_LOCAL_TEMP=/tmp/ansible-local \
    ANSIBLE_REMOTE_TEMP=/tmp/ansible-remote \
    ansible-playbook \
      -i "$host," \
      -u "$ansible_user" \
      --private-key "$ssh_private_key" \
      --ssh-common-args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null' \
      -e @"$extra_vars_file" \
      "$repo_root/site.yml"

  rm -f "$extra_vars_file"
}

resolve_certbot_email() {
  if [[ -n "$certbot_email" ]]; then
    printf '%s\n' "$certbot_email"
    return 0
  fi

  git -C "$repo_root" config --global user.email 2>/dev/null || true
}

resolve_target_mode() {
  if [[ "$target_mode" != "auto" ]]; then
    printf '%s\n' "$target_mode"
    return 0
  fi

  case "$mode" in
    self-signed)
      printf 'self-signed\n'
      ;;
    certbot)
      printf 'certbot\n'
      ;;
    both)
      die "--target is required when the provisioned smoke environment used --mode both"
      ;;
    *)
      die "Unable to resolve target mode from state"
      ;;
  esac
}

target_base_url() {
  local resolved_target="$1"

  case "$resolved_target" in
    self-signed)
      [[ -n "$public_ip" ]] || die "Smoke state is missing PUBLIC_IP"
      printf 'https://%s\n' "$public_ip"
      ;;
    certbot)
      [[ -n "$generated_tls_domain" ]] || die "Smoke state is missing GENERATED_TLS_DOMAIN for certbot checks"
      printf 'https://%s\n' "$generated_tls_domain"
      ;;
    *)
      die "Unknown target mode: $resolved_target"
      ;;
  esac
}

target_url_requires_insecure() {
  local resolved_target="$1"

  if [[ "$resolved_target" == "self-signed" ]]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}

print_urls() {
  local ip="$1"
  local domain="$2"
  local current_mode="$3"

  if [[ "$current_mode" == "self-signed" ]]; then
    printf '\nSelf-signed test URL:\n'
    printf '  https://%s/\n' "$ip"
    printf '  noVNC: https://%s/vnc.html\n' "$ip"
    printf '  VNC password: %s\n' "$vnc_password"
    return 0
  fi

  printf '\nCertbot test URL:\n'
  printf '  https://%s/\n' "$domain"
  printf '  noVNC: https://%s/vnc.html\n' "$domain"
  printf '  VNC password: %s\n' "$vnc_password"
}

print_ssh_command() {
  [[ -n "$public_ip" ]] || return 0
  printf '\nSSH command:\n'
  printf '  ssh -i %s -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null %s@%s\n' \
    "$ssh_private_key" "$ansible_user" "$public_ip"
}

run_provision() {
  local instance_id resolved_email normalized_zone derived_domain

  prepare_provision_context

  log "Terraform config: $tf_dir"
  log "Stack: $stack_name"
  log "AWS region: $aws_region"

  prepare_terraform true
  write_state_file

  create_imported_key_pair

  if [[ "$skip_galaxy_install" != "true" ]]; then
    log "Installing Ansible Galaxy dependencies"
    (
      cd "$repo_root"
      env ANSIBLE_LOCAL_TEMP=/tmp/ansible-local ANSIBLE_REMOTE_TEMP=/tmp/ansible-remote \
        ansible-galaxy install -r requirements.yml
    )
  fi

  log "Applying Terraform"
  tf apply -auto-approve "${TF_VARS[@]}"

  refresh_state_from_terraform_outputs
  write_state_file
  instance_id="$(tf_output_raw_or_empty instance_id)"

  log "Instance created: $instance_id"
  log "Public IP: $public_ip"
  log "Public DNS: $public_dns"
  log "AWS key pair: $aws_key_name"

  log "Waiting for SSH"
  wait_for_ssh "$public_ip"
  wait_for_cloud_init "$public_ip"

  if [[ "$mode" == "self-signed" || "$mode" == "both" ]]; then
    log "Running Ansible in self-signed mode"
    run_playbook "$public_ip" false "" ""
    print_urls "$public_ip" "" "self-signed"
  fi

  if [[ "$mode" == "certbot" || "$mode" == "both" ]]; then
    resolved_email="$(resolve_certbot_email)"
    [[ -n "$resolved_email" ]] || die "certbot mode requires --certbot-email or git config --global user.email"

    if [[ -n "$tls_domain" ]]; then
      normalized_zone="$(normalize_domain "$tls_domain")"
      route53_zone_id="$(find_route53_zone_id "$normalized_zone")" || die "--tls-domain $normalized_zone does not match a public Route 53 hosted zone"
      generated_tls_domain="$(random_hostname_for_zone "$normalized_zone")"
      log "Creating Route 53 record $generated_tls_domain in hosted zone $route53_zone_id"
      create_route53_record "$route53_zone_id" "$generated_tls_domain" "$public_ip"
      derived_domain="$generated_tls_domain"
    else
      derived_domain="$public_ip.sslip.io"
      generated_tls_domain="$derived_domain"
    fi

    write_state_file

    log "Running Ansible in certbot mode with domain $derived_domain"
    run_playbook "$public_ip" true "$derived_domain" "$resolved_email"
    print_urls "$public_ip" "$derived_domain" "certbot"
  fi

  write_state_file

  printf '\nTerraform workspace:\n'
  printf '  %s\n' "$stack_name"
  print_ssh_command
  printf '\nDestroy when finished:\n'
  printf '  %s/smoke-destroy.sh\n' "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
}

run_destroy() {
  prepare_existing_context

  log "Terraform config: $tf_dir"
  log "Stack: $stack_name"
  log "AWS region: $aws_region"

  prepare_terraform false
  refresh_state_from_terraform_outputs

  if [[ -n "$route53_zone_id" && -n "$generated_tls_domain" && -n "$public_ip" ]]; then
    log "Deleting Route 53 record: $generated_tls_domain"
    delete_route53_record "$route53_zone_id" "$generated_tls_domain" "$public_ip"
  fi

  log "Destroying stack $stack_name"
  tf destroy -auto-approve "${TF_VARS[@]}"

  log "Deleting AWS key pair: $aws_key_name"
  delete_imported_key_pair
  log "Deleting local key files: $ssh_private_key"
  delete_local_key_pair
  delete_state_file
  log "Stack destroyed"
}

curl_fetch_with_retries() {
  local output_file="$1"
  shift

  local attempt
  for attempt in $(seq 1 12); do
    if curl "$@" >"$output_file"; then
      return 0
    fi
    sleep 5
  done

  return 1
}

run_initial_checks() {
  local resolved_target base_url insecure_flag landing_file vnc_file curl_args=()

  smoke_require_curl_tools
  prepare_existing_context
  prepare_terraform false
  refresh_state_from_terraform_outputs
  write_state_file

  resolved_target="$(resolve_target_mode)"
  base_url="$(target_base_url "$resolved_target")"
  insecure_flag="$(target_url_requires_insecure "$resolved_target")"
  landing_file="$(mktemp)"
  vnc_file="$(mktemp)"

  curl_args=(-fsSL --retry 0 --connect-timeout 10 --max-time 30)
  if [[ "$insecure_flag" == "true" ]]; then
    curl_args+=(-k)
  fi

  log "Checking landing page: $base_url/"
  curl_fetch_with_retries "$landing_file" "${curl_args[@]}" "$base_url/" || die "curl failed for $base_url/"
  grep -q 'noVNC Desktop Access' "$landing_file" || die "Landing page did not contain expected noVNC heading"

  log "Checking noVNC page: $base_url/vnc.html"
  curl_fetch_with_retries "$vnc_file" "${curl_args[@]}" "$base_url/vnc.html" || die "curl failed for $base_url/vnc.html"
  grep -qi 'noVNC' "$vnc_file" || die "noVNC page did not contain expected noVNC marker"

  rm -f "$landing_file" "$vnc_file"
  log "Initial curl checks passed for $resolved_target"
}

run_playwright_stage() {
  local resolved_target base_url insecure_flag screenshot_file

  smoke_require_playwright_tools
  prepare_existing_context
  prepare_terraform false
  refresh_state_from_terraform_outputs
  write_state_file

  resolved_target="$(resolve_target_mode)"
  base_url="$(target_base_url "$resolved_target")"
  insecure_flag="$(target_url_requires_insecure "$resolved_target")"

  mkdir -p "$artifacts_dir"
  screenshot_file="$artifacts_dir/${stack_name}-${resolved_target}.png"

  if [[ ! -f "$repo_root/package.json" ]]; then
    die "package.json is missing; cannot bootstrap Playwright"
  fi

  if [[ ! -d "$repo_root/node_modules/playwright" ]]; then
    log "Installing npm dependencies for Playwright"
    (
      cd "$repo_root"
      npm install
    )
  fi

  log "Installing Chromium for Playwright"
  (
    cd "$repo_root"
    npx playwright install chromium
  )

  log "Running Playwright smoke test against $base_url"
  (
    cd "$repo_root"
    node "$playwright_script" \
      --url "$base_url" \
      --vnc-password "$vnc_password" \
      --screenshot "$screenshot_file" \
      --ignore-https-errors "$insecure_flag"
  )

  log "Playwright smoke test passed"
  log "Screenshot: $screenshot_file"
}
