# CLAUDE.md

Workshop repo: from an empty repo to your own Hetzner server with Coolify and CI/CD.
`README.md` is the recipe and follows the same order as the presentation (steps 0–7).

## Rules

- **Never run `tofu apply` or `tofu destroy` without asking first.** `fmt`, `validate` and `plan` are fine.
- Never commit secrets: no `terraform.tfvars`, no state, no tokens, not even in examples.
- README and presentation material in Norwegian. Code, code comments and commit messages in English.
- Keep everything simple enough to show on a slide. Readability beats elegance.
- Use OpenTofu (`tofu`), not Terraform.

## Layout

- `infra/` – OpenTofu: firewall and lookup of the existing server (`main.tf`), DNS zone and records (`dns.tf`),
  optional server creation (`server.tf`, only with `create_server = true`), Coolify install (`cloud-init.yaml`)
- `app/` – TypeScript web app on Node without dependencies or a compile step, built by Coolify from `app/Dockerfile`
- `.github/workflows/ci.yml` – tests, Docker build, infra validation, optional deploy job

## Commands

```sh
cd infra && tofu fmt && tofu validate    # after every infra change
cd app && npm test                       # Node 24 (or 22.18+) required, no install step
docker build -t workshop-app app         # also runs the tests
docker run --rm -p 3000:3000 workshop-app
```

## Things worth knowing

- Default: each participant's server `workshop-<name>` is created by the organizer before the workshop, with Coolify
  installed via `cloud-init.yaml`. Tofu only attaches a firewall and DNS to it. `create_server = true` is the opt-in.
- Tofu owns DNS (zone, `@` and `*` records). Coolify owns routing and TLS.
- Hetzner DNS does not support zones for subdomains. The alternative is `manage_dns = false`.
- Coolify leaves `SOURCE_COMMIT` out of builds by default. It is turned on per app under Advanced → Build.
- Branches `checkpoint-1` … `checkpoint-7` hold the repo as it looks after each README step.
  When changing a file, consider whether the checkpoint branches need the same change.
