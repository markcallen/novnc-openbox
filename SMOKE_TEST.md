# Smoke Test Runbook

This repository ships a live smoke path that creates an EC2 host, applies the
Ansible role, checks the deployed site with `curl`, and validates browser
interaction with Playwright.

Use this guide when you want to prove the role works end to end, not just pass
lint and syntax checks.

## What The Smoke Test Does

The smoke workflow uses these scripts:

- `scripts/smoke-provision.sh`: creates the EC2 instance, imports a temporary
  AWS key pair, applies Terraform, then runs `ansible-playbook` against the host
- `scripts/smoke-initial-checks.sh`: fetches `/` and `/vnc.html` with `curl`
  and checks for expected markers
- `scripts/smoke-playwright.sh`: launches Chromium with Playwright, opens
  `vnc.html`, enters the VNC password, waits for the VNC canvas to render, and
  verifies the green smoke marker on the desktop
- `scripts/smoke-destroy.sh`: destroys the Terraform-managed smoke resources,
  deletes the temporary AWS key pair, deletes the local SSH key, and removes the
  saved smoke state

The workflow persists state in `.smoke-state/<stack>.env` so the later stages
know which host, key, password, and URL to use.

## Local Prerequisites

Install the local controller tools first:

- AWS CLI v2
- Terraform
- Ansible
- Node.js 22 or newer
- `npm`
- `curl`
- `ssh`
- `ssh-keygen`

From the repository root, install repo dependencies:

```bash
nvm install
nvm use
ansible-galaxy install -r requirements.yml
npm ci
```

If you do not use `nvm`, install Node.js 22 or newer with your preferred package
manager, then run `ansible-galaxy install -r requirements.yml` and `npm ci`.

## AWS CLI Setup

Use a dedicated AWS account or a tightly scoped sandbox account for smoke
testing. The smoke scripts create and destroy public infrastructure.

### 1. Install AWS CLI v2

On macOS:

```bash
brew install awscli
```

On Linux, follow the official AWS CLI v2 install instructions for your
distribution, then confirm the binary is available:

```bash
aws --version
```

### 2. Configure credentials

Set up a named AWS CLI profile or default credentials before running any smoke
script. The scripts call `aws` directly and expect the CLI to already be
authenticated.

If you use access keys:

```bash
aws configure
```

Provide:

- AWS Access Key ID
- AWS Secret Access Key
- Default region, for example `us-east-1`
- Default output format, for example `json`

If you use a named profile instead of the default profile:

```bash
aws configure --profile novnc-smoke
export AWS_PROFILE=novnc-smoke
```

### 3. Verify authentication before provisioning

Do not skip this. Confirm the CLI can reach AWS and that you are targeting the
expected account and region:

```bash
aws sts get-caller-identity
aws configure get region
```

If you plan to use a non-default region, export it explicitly:

```bash
export AWS_REGION=us-east-1
export AWS_DEFAULT_REGION=us-east-1
```

### 4. Verify the AWS account has the required baseline

The smoke scripts assume:

- your account has a default VPC in the target region
- you can create EC2 instances, security groups, and key pairs
- you can describe EC2 networking resources
- if you run `--mode certbot` with `--tls-domain`, you can manage records in a
  public Route 53 hosted zone for that domain

Check the default VPC now:

```bash
aws ec2 describe-vpcs \
  --region "${AWS_REGION:-us-east-1}" \
  --filters Name=isDefault,Values=true \
  --query 'Vpcs[].VpcId' \
  --output text
```

If this returns nothing, create one before continuing:

```bash
aws ec2 create-default-vpc --region "${AWS_REGION:-us-east-1}"
```

## Recommended First Run

Start with the self-signed path. It is the fastest path and does not require DNS
or Route 53.

From the repository root:

```bash
scripts/smoke-provision.sh --mode self-signed
scripts/smoke-initial-checks.sh --target self-signed
scripts/smoke-playwright.sh --target self-signed
scripts/smoke-destroy.sh
```

What to expect:

1. `scripts/smoke-provision.sh` creates a new Terraform workspace, generates a
   local SSH private key under `.smoke-keys/`, imports the matching AWS key
   pair, provisions the EC2 instance, waits for SSH, and runs the role.
2. `scripts/smoke-initial-checks.sh` verifies the landing page and `vnc.html`
   return the expected content.
3. `scripts/smoke-playwright.sh` runs the browser flow and saves a screenshot in
   `.smoke-artifacts/`.
4. `scripts/smoke-destroy.sh` cleans up everything created by the smoke run.

## Accessing The Site After Provisioning

When provisioning finishes, the script prints the exact URLs and SSH command to
use.

### Self-signed mode

Use the public IP:

- Landing page: `https://<public-ip>/`
- noVNC directly: `https://<public-ip>/vnc.html`

The default VNC password is:

```text
SmokePassw0rd!
```

If you passed `--vnc-password`, use that value instead.

Because the certificate is self-signed, your browser will show a certificate
warning. Continue past the warning for the smoke session.

In self-signed mode, the smoke scripts default `--http-cidr` and
`--https-cidr` to the same detected public IP CIDR used for SSH access, rather
than `0.0.0.0/0`. That means `https://<public-ip>/` and
`https://<public-ip>/vnc.html` are usually only reachable from the provisioning
machine's current public IP unless you override those flags.

### Certbot mode

Use the generated TLS hostname:

- Landing page: `https://<generated-hostname>/`
- noVNC directly: `https://<generated-hostname>/vnc.html`

In certbot mode the browser should trust the certificate normally once DNS and
certificate issuance complete.

### SSH access

Provisioning also prints the exact SSH command. It will look like this:

```bash
ssh -i .smoke-keys/<generated-key>.pem \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  ubuntu@<public-ip>
```

Use SSH when you need to inspect systemd services or Nginx on the smoke host.

## Prescriptive Self-Signed Walkthrough

Run this exact sequence for a clean self-signed smoke check:

```bash
aws sts get-caller-identity
ansible-galaxy install -r requirements.yml
npm ci
scripts/smoke-provision.sh --mode self-signed
scripts/smoke-initial-checks.sh --target self-signed
scripts/smoke-playwright.sh --target self-signed
scripts/smoke-destroy.sh
```

If you want to keep the host up long enough to inspect it manually, stop after
provisioning, open the printed URL in your browser, log in with the printed VNC
password, then destroy the stack when you are done.

## Certbot Smoke Run

Use certbot mode only when you want to validate public DNS plus Let's Encrypt.

### Option 1: use `sslip.io`

This does not require Route 53:

```bash
scripts/smoke-provision.sh \
  --mode certbot \
  --certbot-email you@example.com

scripts/smoke-initial-checks.sh --target certbot
scripts/smoke-playwright.sh --target certbot
scripts/smoke-destroy.sh
```

The scripts derive the hostname as `<public-ip>.sslip.io`.

### Option 2: use your own Route 53 public zone

This requires a public hosted zone already present in Route 53:

```bash
scripts/smoke-provision.sh \
  --mode certbot \
  --certbot-email you@example.com \
  --tls-domain example.com

scripts/smoke-initial-checks.sh --target certbot
scripts/smoke-playwright.sh --target certbot
scripts/smoke-destroy.sh
```

The script finds the matching public hosted zone, creates a random A record
under that zone, runs the role with certbot enabled, and records the generated
hostname in `.smoke-state/<stack>.env`.

## Important Script Options

Use these options when the defaults are not appropriate:

- `--aws-region`: override the AWS region
- `--stack-name`: provide a stable Terraform workspace name
- `--ssh-cidr`: restrict SSH access to a known CIDR instead of auto-detecting
  your current public IP
- `--http-cidr`: override inbound HTTP access
- `--https-cidr`: override inbound HTTPS access
- `--instance-type`: change the EC2 size
- `--vnc-password`: replace the default smoke password
- `--skip-galaxy-install`: skip `ansible-galaxy install -r requirements.yml`
  during provisioning

Read `scripts/smoke-provision.sh --help` before using certbot mode in a shared
AWS account.

## How The Playwright Test Works

The browser smoke path is intentionally narrow and deterministic.

`scripts/smoke-playwright.sh` does the following:

1. Loads the saved smoke state from `.smoke-state/`
2. Resolves the target URL from that state
3. Creates `.smoke-artifacts/` if it does not already exist
4. Installs npm dependencies automatically with `npm install` if
   `node_modules/playwright` is missing
5. Runs `npx playwright install chromium`
6. Starts headless Chromium
7. Opens `/vnc.html?autoconnect=1&resize=remote`
8. Enters the VNC password if noVNC prompts for credentials
9. Waits for the VNC canvas to appear
10. Samples the rendered canvas and fails unless it sees the expected green
    smoke marker rendered by the role
11. Writes a screenshot to `.smoke-artifacts/<stack>-<target>.png`

The self-signed path sets Playwright to ignore HTTPS certificate errors. The
certbot path does not.

The actual browser assertion is not generic screenshot matching. The role turns
on `smoke_test_marker_enabled: true` during smoke provisioning, and the
Playwright script verifies that marker is visible in the canvas.

## Troubleshooting

Use these checks first:

- `aws sts get-caller-identity` fails: your AWS CLI session is not configured or
  not authenticated
- `No default VPC found`: create one in the target region before provisioning
- `Existing smoke state found in .smoke-state`: destroy the prior stack with
  `scripts/smoke-destroy.sh` before provisioning again
- Browser access fails in self-signed mode: make sure your browser continued
  past the self-signed certificate warning
- `scripts/smoke-initial-checks.sh` fails: the host may still be converging, or
  Nginx/noVNC may not have started correctly
- `scripts/smoke-playwright.sh` fails: inspect the screenshot in
  `.smoke-artifacts/` and SSH to the host to check `systemctl status`,
  `journalctl`, and Nginx logs

Useful remote checks after SSH:

```bash
sudo systemctl status vncserver@:1.service
sudo systemctl status novnc.service
sudo systemctl status nginx
journalctl -u vncserver@:1.service -n 200 --no-pager
journalctl -u novnc.service -n 200 --no-pager
sudo tail -n 200 /var/log/nginx/error.log
```

## Cleanup

Always destroy the smoke environment when you are finished:

```bash
scripts/smoke-destroy.sh
```

If you used a custom stack name, pass it again during destroy:

```bash
scripts/smoke-destroy.sh --stack-name <your-stack-name>
```
