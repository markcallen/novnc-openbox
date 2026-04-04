# Smoke Testing

The repository includes an EC2-backed smoke path and a Playwright browser
check for the deployed noVNC endpoint.

## Components

- [`scripts/smoke-provision.sh`](../scripts/smoke-provision.sh): Creates the EC2 host and applies the role.
- [`scripts/smoke-playwright.sh`](../scripts/smoke-playwright.sh): Runs the Playwright browser validation.
- [`scripts/smoke-destroy.sh`](../scripts/smoke-destroy.sh): Tears down the smoke environment.
- [`smoke/ec2`](../smoke/ec2): Terraform root for the EC2 smoke host.

## Local Validation

```bash
terraform -chdir=smoke/ec2 init -backend=false
terraform -chdir=smoke/ec2 validate
terraform fmt -check -recursive smoke/ec2
npm ci
npm run lint:smoke
```

## End-to-End Flow

1. Provision the smoke host with `scripts/smoke-provision.sh`.
2. Run `scripts/smoke-playwright.sh` against the provisioned host.
3. Inspect `.smoke-artifacts/` for screenshots and logs when the browser check fails.
4. Destroy the environment with `scripts/smoke-destroy.sh`.

## Live Verification Caveat

The smoke workflow is the only reliable way to validate package installation,
systemd startup, Nginx TLS, and browser interaction together. Static checks do
not prove those runtime paths.
