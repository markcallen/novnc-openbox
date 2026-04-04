# Lessons

## 2026-04-04 Repo-managed lint config beats developer-global config

- Incident/bug: `ansible-lint` and `yamllint` disagreed with the developer's global yamllint settings and generated-content paths.
- Root cause pattern: repo validation depended on machine-local yamllint behavior and scanned generated directories like `.ansible/` and `node_modules/`.
- Early signal missed: the repository had no committed `.yamllint`, `.ansible-lint`, or pre-commit baseline.
- Preventative rule: commit repo-local lint config and exclude generated/vendor content from validation.
- Validation added (test/check/alert): Ansible lint, YAML lint, syntax checks, Terraform validation, and Node smoke-script syntax checks in CI and pre-commit.
