#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-setup}"
BIN_DIR="${RUNNER_TEMP:-/tmp}/staryard-bin"
STATE_FILE="${RUNNER_TEMP:-/tmp}/staryard-do-runner-cidr"
export PATH="${BIN_DIR}:${PATH}"

install_doctl() {
  if command -v doctl >/dev/null 2>&1; then
    echo "doctl already installed: $(doctl version | head -n 1)"
    return 0
  fi

  local os arch version url
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  case "$(uname -m)" in
    x86_64|amd64)  arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      echo "Error: unsupported architecture '$(uname -m)'" >&2
      exit 1
      ;;
  esac

  version="${DOCTL_VERSION:-}"
  if [[ -z "$version" ]]; then
    # ดึงเลขเวอร์ชันล่าสุดจาก redirect URL โดยไม่กินโควตา GitHub API
    version="$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
      https://github.com/digitalocean/doctl/releases/latest | sed 's|.*/v||')"
  fi

  if [[ -z "$version" ]]; then
    echo "Error: failed to resolve doctl version" >&2
    exit 1
  fi

  url="https://github.com/digitalocean/doctl/releases/download/v${version}/doctl-${version}-${os}-${arch}.tar.gz"
  echo "Installing doctl v${version} (${os}/${arch})..."
  mkdir -p "$BIN_DIR"
  curl -fsSL "$url" | tar -xz -C "$BIN_DIR" doctl
  chmod +x "${BIN_DIR}/doctl"

  if [[ -n "${GITHUB_PATH:-}" ]]; then
    echo "$BIN_DIR" >> "$GITHUB_PATH"
  fi
}

setup_do() {
  if [[ -z "${DO_TOKEN:-}" ]]; then
    echo "Error: DO_TOKEN is required for digital-ocean provider" >&2
    exit 1
  fi
  if [[ -z "${DO_CLUSTER:-}" ]]; then
    echo "Error: DO_CLUSTER is required for digital-ocean provider" >&2
    exit 1
  fi

  export DIGITALOCEAN_ACCESS_TOKEN="$DO_TOKEN"
  install_doctl
  doctl auth init --access-token "$DO_TOKEN"

  if [[ "${DO_MANAGE_FIREWALL:-true}" == "true" ]]; then
    local runner_ip runner_cidr updated_list
    runner_ip="$(curl -4 -fsSL https://api.ipify.org || curl -4 -fsSL https://checkip.amazonaws.com)"
    runner_cidr="${runner_ip}/32"

    updated_list="$(doctl kubernetes cluster get "$DO_CLUSTER" -o json | jq -r --arg ip "$runner_cidr" '
      (if type == "array" then .[0] else . end)
      | ((.control_plane_firewall.allowed_addresses // []) + [$ip])
      | unique | join(",")
    ')"

    echo "Adding ${runner_cidr} to DOKS control plane firewall (${DO_CLUSTER})..."
    doctl kubernetes cluster update "$DO_CLUSTER" \
      --enable-control-plane-firewall \
      --control-plane-firewall-allowed-addresses "$updated_list"

    printf '%s' "$runner_cidr" > "$STATE_FILE"
  fi

  doctl kubernetes cluster kubeconfig save "$DO_CLUSTER"
  local consecutive=0
  for i in $(seq 1 24); do
    if kubectl --request-timeout=5s get ns default >/dev/null 2>&1; then
      consecutive=$((consecutive + 1))
      if [[ "$consecutive" -ge 3 ]]; then
        echo "Cluster API reachable (verified ${consecutive}x)"
        return 0
      fi
      sleep 2
    else
      consecutive=0
      echo "Waiting for firewall propagation ($i/24)..."
      sleep 5
    fi
  done

  echo "Error: timed out waiting for DOKS API access" >&2
  exit 1
}

cleanup_do() {
  if [[ "${DO_MANAGE_FIREWALL:-true}" != "true" ]]; then
    return 0
  fi

  if [[ ! -s "$STATE_FILE" ]]; then
    echo "No runner IP recorded; skipping DOKS firewall cleanup."
    return 0
  fi

  export DIGITALOCEAN_ACCESS_TOKEN="${DO_TOKEN:?DO_TOKEN is required for cleanup}"
  install_doctl

  local runner_cidr clean_list
  runner_cidr="$(cat "$STATE_FILE")"

  clean_list="$(doctl kubernetes cluster get "$DO_CLUSTER" -o json | jq -r --arg ip "$runner_cidr" '
    (if type == "array" then .[0] else . end)
    | (.control_plane_firewall.allowed_addresses // [])
    | map(select(. != $ip)) | unique | join(",")
  ')"

  if [[ -z "$clean_list" ]]; then
    echo "Error: refusing to update firewall with empty allowlist" >&2
    exit 1
  fi

  echo "Removing ${runner_cidr} from DOKS control plane firewall (${DO_CLUSTER})..."
  doctl kubernetes cluster update "$DO_CLUSTER" \
    --enable-control-plane-firewall \
    --control-plane-firewall-allowed-addresses "$clean_list"

  rm -f "$STATE_FILE"
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/doctl/config.yaml"
}

case "$ACTION" in
  setup)   setup_do ;;
  cleanup) cleanup_do ;;
  *)
    echo "Error: unknown action '$ACTION' (expected setup or cleanup)" >&2
    exit 1
    ;;
esac
