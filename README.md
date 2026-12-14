# XNS Relayer — Quickstart

Run a self-hosted [XNS Relayer](https://xns.tech) from a single `docker compose up`.
The Relayer is an S3-compatible distributed storage gateway — it exposes a standard
S3 API on port 9000 and a web dashboard on port 8888.

> This quickstart pulls from the production release channel. Images are updated
> regularly; run `docker compose pull && docker compose up -d` to get the latest
> build.

## Requirements

| Requirement | Minimum |
|-------------|---------|
| Docker Engine (or Docker Desktop) | 20.10+ with the Compose V2 plugin |
| Memory | 4 GB (8 GB recommended) |
| Free disk | 10 GB |
| Free ports | 8888, 9000, 9443 |

You will also need an **xns account** (free to create) to claim the Relayer in
step 4, and a device with a browser you can sign in on.

## Quick start

### 1. Get the compose file

```bash
git clone https://github.com/xns-cloud/relayer-quickstart.git
cd relayer-quickstart
```

If you would rather not clone, create an empty directory and copy
[`docker-compose.yml`](docker-compose.yml) into it — that file is all you need.

### 2. Optional: change the ports

If 8888, 9000, or 9443 are already in use, copy
[`.env.example`](.env.example) to `.env` and uncomment the port lines:

```bash
cp .env.example .env
# edit .env — uncomment and change any port that conflicts
```

### 3. Start the Relayer

```bash
docker compose up -d
```

The first run downloads the image (a few hundred MB). When it finishes, open
**<http://localhost:8888>** in your browser.

### 4. Claim your Relayer

Claiming connects this Relayer to your xns account. Until it is claimed, the
Relayer runs but has no owner and storage operations do not persist to the
network.

1. Open **<http://localhost:8888>**. A **"Welcome to your Relayer"** dialog
   appears with two choices: **Connect to xns** and **I already have an
   account**.
2. Click **Connect to xns**. The dialog switches to a panel headed *"Complete
   this on another device"* and displays a **claim link** plus an expiry time.
3. **Open that link in a browser where you can sign into your xns account** —
   the same machine is fine, or copy the link to your phone or laptop. Use the
   **Copy link** button. Sign in (or create an account) and approve the claim
   there.
4. Return to the dashboard. It detects the completed claim on its own and
   refreshes — **within 15 minutes**, usually within a minute. You do not need
   to restart the container or reload manually.

Once the claim completes, the dashboard leaves the welcome dialog and shows the
normal owned view. You are the box owner.

> **What just happened?** The claim link ties this Relayer to your xns identity.
> The dashboard writes the resulting credential into the container so the
> storage engine can use it as its identity on every subsequent start. There is
> no file to edit by hand.

### 5. Verify

| Check | Expected |
|-------|----------|
| Dashboard loads at `http://localhost:8888` | The owned dashboard — not the "Welcome to your Relayer" dialog |
| Container is healthy | `docker compose ps` shows `xns-relayer` as `Up` |
| S3 port is bound | `docker compose ps` lists `0.0.0.0:9000->9000/tcp` |

Then point any S3-compatible client at `http://localhost:9000` to start storing
objects. Generate the access key and secret key your client needs from the
**IAM** section of the dashboard.

> The S3 gateway only starts serving once the Relayer is claimed. Before that,
> port 9000 accepts connections but returns nothing — that is expected, not a
> fault.

## Ports

| Port | Protocol | Purpose |
|------|----------|---------|
| 8888 | HTTP | Web dashboard |
| 9000 | HTTP | S3 API |
| 9443 | HTTPS | S3 API (active once a TLS certificate is installed) |

All three are configurable through the `.env` file.

> **Exposure.** The compose file publishes these ports on every host interface.
> That is fine on a laptop or a machine behind a firewall. On a cloud VM with a
> public IP, restrict them — a firewall rule, or bind to loopback in the compose
> file (`"127.0.0.1:8888:8888"`) — at least until the Relayer is claimed. Before
> claiming, anyone who can reach port 8888 sees the claim dialog.

## Storage and disks

This quickstart runs the container **unprivileged**, which is the right default
for a public, single-command install. Storage lives in a Docker-managed named
volume (`relayer_data`) and grows into the space available on the Docker host —
enough to install, claim, and use the S3 API.

Some features need access the container does not have by default:

| Feature | Needs |
|---------|-------|
| Attaching and formatting physical disks from the dashboard | `privileged: true` |
| Cloud Sync (rclone/FUSE mounts) | `/dev/fuse` and `CAP_SYS_ADMIN` |
| SMB / Windows file shares | additional published ports and capabilities |

If you need those, add the access explicitly to the `relayer` service in
`docker-compose.yml` — for example:

```yaml
    privileged: true
```

and run `docker compose up -d` again. Understand what that grants before you do
it: a privileged container has effectively root-level access to the host.

If you skip it, nothing crashes. The disk-management pages simply have no
physical disks to offer, and the sync and share features stay unavailable —
everything else in the walkthrough above works normally.

## Run on a cloud server

No local Docker? Start a Relayer on a cloud VM you own. The server, its disk and
its keys stay in your cloud account; nothing is created anywhere else.

[`cloud/cloud-init.yaml`](cloud/cloud-init.yaml) sets up a fresh Ubuntu 24.04
server. It creates a `relayer` account with sudo and runs the published install
script (`https://releases.xns.tech/relayer/install.sh`) as that account, because
the script refuses to run as root. The script installs Docker Engine, fetches the
release compose file into `/opt/xns-relayer` and starts the Relayer with its
bundled monitoring containers. Read the script before you run it.

| Provider | Example | Login user |
|----------|---------|------------|
| Hetzner Cloud | [`cloud/terraform/hetzner`](cloud/terraform/hetzner) | `root` |
| DigitalOcean | [`cloud/terraform/digitalocean`](cloud/terraform/digitalocean) | `root` |
| AWS EC2 | [`cloud/terraform/aws`](cloud/terraform/aws) | `ubuntu` |
| Google Cloud | [`cloud/terraform/gcp`](cloud/terraform/gcp) | `ubuntu` |

Each example creates one server, a firewall and your SSH key. Set the provider's
credentials the way its Terraform provider documents, then:

```bash
cd cloud/terraform/hetzner        # or digitalocean, aws, gcp
terraform init
terraform apply \
  -var 'ssh_public_key=ssh-ed25519 AAAA...' \
  -var 'admin_cidr=203.0.113.4/32'   # your own address range
```

The GCP example also needs `-var 'project=<project-id>'`. On any other provider,
paste `cloud/cloud-init.yaml` into the server's "user data" field instead.

**Sizing.** 4 GB of memory is the minimum and 8 GB is recommended (a 4 vCPU,
8 GB type on Hetzner and DigitalOcean; `t3.large` or `e2-standard-2` on AWS and
Google). The examples use a 50 GB disk on AWS and Google; Relayer data lives on
the server's disk, so size it for what you store, and note that deleting the
server deletes the data. Instance type names change; check the provider's list.

**Ports.** The examples open only what is needed. Every example firewall is
limited to the rules below, and the Google Cloud example creates its own network so
that no project-wide rule opens SSH to everyone.

| Port | Open to | Why |
|------|---------|-----|
| 22 | `admin_cidr` | SSH |
| 8888 | `admin_cidr` | Dashboard and claim. Before the claim, anyone who can reach it sees the claim dialog, so never open it to the world. |
| 80 | anyone, only with `domain` | Let's Encrypt challenge for Caddy |
| 443 | `s3_cidrs` (default: anyone), only with `domain` | S3 over HTTPS through Caddy |
| 9443 | `s3_cidrs` (default: anyone), only without `domain` | S3 over HTTPS from the Relayer itself, once a certificate is installed there |

Port 9000 (plain HTTP S3) stays closed to the internet. With a `domain`, 9443 is
not opened: HTTPS S3 is served on 443 by Caddy, and 8888 stays limited to
`admin_cidr`.

**HTTPS with a domain (optional).** S3 clients and connectors that refuse plain
HTTP to a public host need HTTPS. Give the example a `domain`
(`-var 'domain=s3.example.com'`, lower case) and it ends with an HTTPS S3
endpoint on port 443:

1. Create a DNS A record for that name pointing at the server's public IP
   (`public_ip` in the output). It can be created after `terraform apply`;
   Caddy keeps retrying until the name resolves.
2. At boot, cloud-init starts a Caddy container. It gets a Let's Encrypt
   certificate for the name by the HTTP-01 challenge (port 80), renews it, and
   proxies `https://<domain>` to the Relayer's S3 port on the server itself.
   Caddy passes the client's `Host` header through as received, which S3 request
   signing needs; clients should leave the default port out of the endpoint.
3. Point S3 clients at `https://<domain>`, with path-style addressing. Bucket
   subdomains (`bucket.<domain>`) are not served: they would need a wildcard
   certificate, which the HTTP-01 challenge cannot issue.

Only S3 is proxied. The dashboard and the Relayer's admin interfaces are not
reachable through Caddy; they stay on 8888 for `admin_cidr`. Like the rest of
S3, requests are refused until the Relayer is claimed.

Set `domain` when you create the server. It is read once, at first boot, so a
later change to the variable does not touch the running server (it would
otherwise be replaced, and its data deleted). To add or change it on a running
server, put the name in `/etc/xns-relayer/domain`, run
`sudo /usr/local/sbin/xns-relayer-https`, and open ports 80 and 443 yourself.

With no `domain`, nothing changes: no Caddy, no ports 80 or 443, and no HTTPS
endpoint until you install a certificate on 9443 (below). Connectors that need
HTTPS cannot use that Relayer before then.

If you paste `cloud/cloud-init.yaml` into another provider yourself, replace the
one `__RELAYER_DOMAIN__` placeholder with the domain, and open only ports 80 and
443 (plus SSH from your own address). Keep 8888 closed to everyone but you, and
keep 9000 closed: the Relayer publishes 8888, 9000 and 9443 on every interface,
and a provider without a firewall leaves the claim dialog and plain-HTTP S3
open to the internet.

**Wait for the install.** It takes a few minutes. Log in and follow it with
`sudo tail -f /var/log/cloud-init-output.log`; `cloud-init status --wait` returns
when it is done.

**Claim the Relayer.** Open `http://<public_ip>:8888` from the `admin_cidr`
range (or run `ssh -L 8888:localhost:8888 <user>@<public_ip>` and open
<http://localhost:8888>). Then follow [step 4](#4-claim-your-relayer) above.

**Optional: the Relayer's own HTTPS on 9443.** It is independent of Caddy. The
Relayer serves 9443 only after a certificate is installed, so the template cannot
turn it on by itself. The examples open 9443 only when no `domain` is set. After
the claim:

1. Point a DNS name you control at the server's public IP. The domain must be
   managed by Cloudflare, with the record set to "DNS only".
2. In the dashboard, open **Certificates**, choose Let's Encrypt, and enter the
   domain and a Cloudflare API token with DNS edit permission. The Relayer
   proves the domain through DNS, so port 80 stays closed.
3. Connect S3 clients to `https://<your-domain>:9443`. The Relayer renews the
   certificate on its own.

The token is entered in the dashboard and is never part of the template.
Not on Cloudflare? The Certificates page also takes an uploaded certificate.

## Updating

```bash
docker compose pull
docker compose up -d
```

Your data lives in the `relayer_data` volume and survives image updates.

`release-latest` is a moving tag — each `pull` fetches the newest release build.
For a deployment you want to hold steady, replace the tag in
`docker-compose.yml` with a specific version and change `pull_policy: always` to
`pull_policy: missing`.

## Stopping and removing

```bash
# Stop, keep data
docker compose down

# Stop and delete all data (irreversible)
docker compose down -v
```

## Troubleshooting

**"address already in use" / "port is already allocated"** — Another process on
the host is using 8888, 9000, or 9443. Docker reports it as
`failed to bind host port 0.0.0.0:8888/tcp: address already in use` (older
versions say "port is already allocated"). Copy `.env.example` to `.env`,
uncomment the port line for the clashing port, set a free number, and run
`docker compose up -d` again — the container is recreated on the new port:

```bash
cp .env.example .env
# edit .env — e.g. uncomment and set UI_PORT=8890
docker compose up -d
```

**"unauthorized" on image pull** — The release channel is public (no login
needed). If you see this, a stale registry login may be cached — run
`docker logout releases.scpri.me` and retry.

**The claim link expired** — Click **Back**, then **Connect to xns** again to
mint a fresh link.

**The dashboard still shows the welcome dialog after claiming** — Give it up to
15 minutes; it polls on its own. If it has not changed by then, reload the page.

**Container won't start or keeps restarting** — Check the logs:

```bash
docker compose logs --tail=100
```

**Can't reach the dashboard** — Confirm you are using `http://` (not
`https://`) and that `docker compose ps` shows the container as `running`.

## Using an AI assistant

The [relayer-mcp](https://github.com/xns-cloud/relayer-mcp) package lets
Claude (or any MCP-capable assistant) install and manage the Relayer for you.
Add it to your assistant and ask it to install the XNS Relayer — it handles
the setup, account creation, and verification.

## How XNS compares

[COMPARISON.md](COMPARISON.md) puts XNS next to S3, R2, B2, Wasabi, Storj and
self-hosted MinIO on list price, egress terms and minimum retention — including
a section naming where XNS loses. Every figure cites the provider's own source
and the date it was read.

## Security

Found a vulnerability? See [SECURITY.md](SECURITY.md) — please report it
privately.

## License

[Apache-2.0](LICENSE)
