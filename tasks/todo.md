# Task: Repo rule compliance baseline

## Context

- Owner: Codex
- Date: 2026-04-04
- Mode: Autonomous

## Scope

- In scope: repo policy files, lint/test automation, docs structure, Terraform versioning, and Ansible lint compliance fixes
- Out of scope: remote smoke execution, live infrastructure changes, and release tagging

## Constraints

- Preserve existing user changes in the worktree
- Keep changes compatible with the existing Ansible role and smoke scripts

## Risks and Tradeoffs

- Risk: adding CI and pre-commit baselines without exercising every external tool version locally
- Tradeoff: prefer explicit repo-managed config over relying on developer-global tool settings

## Execution Checklist

- [x] Audit AGENTS, Ballast config, and repo-local rule files
- [x] Add missing baseline config and documentation files
- [x] Fix Ansible lint issues in the role
- [x] Run local validation and capture evidence

## Test Strategy

- Unit: not applicable
- Integration: Ansible syntax checks and Terraform validation
- E2E: smoke scripts documented but not executed in this task
- Failure-path tests: linting on Ansible shell/idempotency and Terraform static analysis

## Rollback Strategy

- Trigger: new lint or CI config blocks normal repo workflows
- Rollback steps: revert added policy files or narrow workflow scope
- Validation after rollback: rerun syntax, lint, and Terraform validation commands

## Outcome

- Result: completed
- Evidence links/commands:
  - `ansible-playbook -i localhost, site.yml --syntax-check`
  - `ansible-playbook -i localhost, playbook-example.yml --syntax-check`
  - `env ANSIBLE_LOCAL_TEMP=/tmp/.ansible-local ANSIBLE_REMOTE_TEMP=/tmp/.ansible-remote ansible-lint`
  - `yamllint .`
  - `terraform fmt -check -recursive smoke/ec2`
  - `terraform -chdir=smoke/ec2 init -backend=false`
  - `terraform -chdir=smoke/ec2 validate`
  - `tflint --init --config=.tflint.hcl`
  - `tflint --chdir=smoke/ec2 --config=../../.tflint.hcl`
  - `tfsec smoke/ec2`
  - `npm run lint:smoke`
