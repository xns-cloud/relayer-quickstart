# Changelog

## [Unreleased]

- `cloud/` adds a cloud-init file for Ubuntu 24.04 and Terraform examples for
  Hetzner Cloud, DigitalOcean, AWS EC2 and Google Cloud, so a Relayer can run on
  a cloud server without local Docker. The README has a "Run on a cloud server"
  section with sizing, ports and the claim and HTTPS steps.
- With a `domain` variable, the cloud templates also start a Caddy container that
  gets a Let's Encrypt certificate (HTTP-01) and serves S3 over HTTPS on port
  443, and open ports 80 and 443. Without a domain nothing changes.

## [0.1.3] — 2026-12-11

- `COMPARISON.md` shows both XNS plans: $6.00 per TB with downloads free up to 1×
  stored each month, and $12.00 per TB with unlimited downloads. It no longer
  says XNS egress is free and uncapped on every plan.

## [0.1.2] — 2026-12-06

- `COMPARISON.md` states XNS at $6.00 per TB of 1,024 GB, the terabyte the bill
  charges, groups XNS with AWS and Wasabi, and names only keys the published price
  file has (`tb_basis`, `effective_date`). The terabyte difference is 2.4%, not 7%.

## [0.1.1] — 2026-11-06

- The compose file pulls the production release channel
  (`releases.scpri.me/xns-relayer:release-latest`) instead of beta, which stopped
  updating at 2.20.0. The README no longer calls the quickstart pre-release.
- `COMPARISON.md` — XNS against S3, R2, B2, Wasabi, Storj and MinIO.
- `scripts/verify-public-hygiene.sh` checks for the release channel.

## [0.1.0] — 2026-08-09

Initial release of the XNS Relayer quickstart.

- Single-service Docker Compose for the XNS Relayer
  (`releases.scpri.me/xns-relayer:beta-latest`), running unprivileged with a
  Docker-managed `relayer_data` volume.
- `.env.example` with port overrides, plus a `.gitignore` so a working `.env`
  can never be committed.
- README walkthrough: clone, `docker compose up`, claim the Relayer via the
  claim link shown in the welcome dialog, verify the dashboard and S3 endpoint.
- README sections on port exposure on public hosts, pinning the image tag, and
  what needs privileged access ("Storage and disks").
- `SECURITY.md` with a private vulnerability-reporting address.
- Apache-2.0 license (canonical text).
- CONTRIBUTING and PR template directing contributors to GitLab.
- `scripts/verify-public-hygiene.sh` — pre-mirror gate asserting no live `.env`,
  no internal references, the public image channel, and a byte-exact license.
