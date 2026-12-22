# Staryard Deploy Action

Reusable GitHub Action to build and deploy applications using the [Staryard](https://github.com/sunriser-sh/staryard) CLI, with modular cloud provider scripts and generic `kubeconfig` support.

## Features

- Builds the `staryard` CLI directly from `sunriser-sh/staryard` (configurable ref/branch/tag) and removes the build directory before deploying.
- **Modular cloud provider setup/cleanup** via `scripts/manage-cloud.sh` and `scripts/provider/<provider>.sh`.
- **DigitalOcean (DOKS) support (`scripts/provider/digitalocean.sh`):**
  - Installs `doctl` (latest release or pinned via `doctl-version`) and initializes auth config for `kubectl` exec-credentials.
  - Temporarily adds the GitHub Actions runner IP to the DOKS Control Plane Firewall, verifies API reachability (3 consecutive checks), and cleans up both the firewall rule and local `doctl` config afterward (`if: always()`).
  - Auto-detected when `do-token` is set and `cloud-provider` is omitted.
- Supports any other Kubernetes cluster via a base64-encoded `kubeconfig`.
- Optional Container Registry login (e.g. `ghcr.io`) for Docker-based applications.

## Prerequisites & Secrets

Configure the required secrets in your application repository under **Settings → Secrets and variables → Actions**:

| Secret | Required | Description |
| :--- | :---: | :--- |
| `STARYARD_REPO_TOKEN` | If `staryard` is private | GitHub PAT with read access to `sunriser-sh/staryard`. |
| `DIGITALOCEAN_ACCESS_TOKEN` | For DOKS | DigitalOcean API token with permission to read/update the cluster and save kubeconfig. |
| `KUBECONFIG_BASE64` | For non-DOKS | Base64-encoded kubeconfig (`base64 -w 0 kubeconfig` or `base64 < kubeconfig \| tr -d '\n'`). |

---

## Usage Examples

### 1. Docker-based App on DOKS (e.g. GHCR)

```yaml
name: Deploy

on:
  push:
    branches: [main]
  workflow_dispatch:

concurrency:
  group: deploy-${{ github.repository }}
  cancel-in-progress: false

jobs:
  deploy:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    permissions:
      contents: read
      packages: write
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Deploy with Staryard
        uses: sunriser-sh/staryard-action@v1
        with:
          staryard-repo-token: ${{ secrets.STARYARD_REPO_TOKEN }}
          cloud-provider: digitalocean # optional: auto-detected when do-token is set
          do-token: ${{ secrets.DIGITALOCEAN_ACCESS_TOKEN }}
          do-cluster: petme-do
          registry: ghcr.io
          registry-username: ${{ github.actor }}
          registry-password: ${{ secrets.GITHUB_TOKEN }}
          deploy-timeout: 10m
```

### 2. Static Site on DOKS

```yaml
name: Deploy

on:
  push:
    branches: [main]
  workflow_dispatch:

concurrency:
  group: deploy-${{ github.repository }}
  cancel-in-progress: false

jobs:
  deploy:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Stage static site files
        run: |
          mkdir -p "${{ runner.temp }}/site"
          cp index.html staryard.toml "${{ runner.temp }}/site/"

      - name: Deploy with Staryard
        uses: sunriser-sh/staryard-action@v1
        with:
          working-directory: ${{ runner.temp }}/site
          staryard-repo-token: ${{ secrets.STARYARD_REPO_TOKEN }}
          do-token: ${{ secrets.DIGITALOCEAN_ACCESS_TOKEN }}
          do-cluster: petme-do
```

### 3. Generic Kubernetes Cluster (Kubeconfig)

Omit `cloud-provider` and `do-token`, and pass `kubeconfig-base64` instead:

```yaml
      - name: Deploy with Staryard
        uses: sunriser-sh/staryard-action@v1
        with:
          staryard-repo-token: ${{ secrets.STARYARD_REPO_TOKEN }}
          kubeconfig-base64: ${{ secrets.KUBECONFIG_BASE64 }}
```

---

## Inputs

| Input | Default | Description |
| :--- | :--- | :--- |
| `working-directory` | `.` | Directory containing `staryard.toml`. |
| `staryard-repo` | `sunriser-sh/staryard` | Repository containing the Staryard CLI source. |
| `staryard-ref` | `main` | Branch, tag, or commit SHA of Staryard to build. |
| `staryard-repo-token` | `""` | GitHub token to checkout `staryard-repo` (required if private). |
| `deploy-timeout` | `10m` | Timeout passed to `staryard deploy --timeout`. |
| `deploy-args` | `--to current-cluster` | Extra arguments passed to `staryard deploy`. |
| `cloud-provider` | `""` | Cloud provider script name under `scripts/provider/` (e.g. `digitalocean`; alias `digital-ocean` is also accepted). Auto-detected as `digitalocean` when `do-token` is set. |
| `do-token` | `""` | DigitalOcean API token (auto-enables `digitalocean` provider if `cloud-provider` is empty). |
| `do-cluster` | `""` | DOKS cluster name or ID (required for `digitalocean` provider). |
| `do-manage-firewall` | `true` | Temporarily add/remove the runner IP in the DOKS Control Plane Firewall. |
| `doctl-version` | `""` | Pin `doctl` version (defaults to the latest GitHub release). |
| `kubeconfig-base64` | `""` | Base64-encoded kubeconfig fallback (used when `cloud-provider` is empty). |
| `registry` | `ghcr.io` | Container registry host. |
| `registry-username` | `github.actor` | Container registry username (defaults to `github.actor` when empty). |
| `registry-password` | `""` | Container registry password or token (enables `docker/login-action`). |

---

## Adding a New Cloud Provider

Provider logic is isolated from `action.yml` through `scripts/manage-cloud.sh`:

```text
scripts/
├── manage-cloud.sh           # Entrypoint: --provider <name> --action <setup|cleanup>
└── provider/
    ├── digitalocean.sh       # DigitalOcean (DOKS) implementation
    └── <new-provider>.sh     # Add new providers here (files prefixed with "_" are ignored)
```

To add a new provider:
1. Create `scripts/provider/<provider>.sh` handling the `$1` argument (`setup` and `cleanup`).
2. Add any provider-specific inputs to `action.yml` and pass them as environment variables to the **Setup cloud provider** and **Cleanup cloud provider** steps.
3. (Optional) Add provider aliases in `scripts/manage-cloud.sh` or auto-detection rules in the **Resolve cloud provider** step of `action.yml`.

---

## Notes

- **Use `concurrency`:** Always set a `concurrency` group with `cancel-in-progress: false` in your workflow to avoid overlapping firewall updates when multiple commits are pushed closely together.
- **Cross-org GHCR push:** If `staryard.toml` pushes images to a GHCR namespace different from the current repository's owner, pass a PAT with `write:packages` instead of `secrets.GITHUB_TOKEN`.
