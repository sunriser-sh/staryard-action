# Staryard Deploy Action

Reusable GitHub Action to build and deploy applications using the [Staryard](https://github.com/sunriser-sh/staryard) CLI.

## Features

- Builds the `staryard` CLI directly from `sunriser-sh/staryard` (configurable ref/branch/tag) and cleans up the build directory before deploying.
- Automatically adds the GitHub Actions runner IP to the **DigitalOcean Kubernetes (DOKS) Control Plane Firewall** before deployment and removes it afterward (`if: always()`).
- Supports non-DOKS clusters via a base64-encoded `kubeconfig`.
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
| `do-token` | `""` | DigitalOcean API token (enables `doctl` + DOKS flow). |
| `do-cluster` | `""` | DOKS cluster name or ID (required when `do-token` is set). |
| `do-manage-firewall` | `true` | Temporarily add/remove the runner IP in the DOKS Control Plane Firewall. |
| `kubeconfig-base64` | `""` | Base64-encoded kubeconfig (used when `do-token` is empty). |
| `registry` | `ghcr.io` | Container registry host. |
| `registry-username` | `github.actor` | Container registry username. |
| `registry-password` | `""` | Container registry password or token (enables `docker/login-action`). |

---

## Notes

- **Use `concurrency`:** Always set a `concurrency` group with `cancel-in-progress: false` in your workflow to avoid overlapping DOKS firewall updates when multiple commits are pushed closely together.
- **Cross-org GHCR push:** If `staryard.toml` pushes images to a GHCR namespace different from the current repository's owner, pass a PAT with `write:packages` instead of `secrets.GITHUB_TOKEN`.
