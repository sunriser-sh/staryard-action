#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROVIDER=""
ACTION="setup"

usage() {
  echo "Usage: $0 --provider <name> [--action <setup|cleanup>]" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --provider|-p)
      PROVIDER="${2:-}"
      shift 2
      ;;
    --action|-a)
      ACTION="${2:-}"
      shift 2
      ;;
    --help|-h)
      usage
      ;;
    *)
      echo "Error: unknown argument '$1'" >&2
      usage
      ;;
  esac
done

if [[ -z "$PROVIDER" ]]; then
  echo "Error: --provider is required" >&2
  usage
fi

# แปลงเป็นตัวพิมพ์เล็กและรองรับ alias
PROVIDER="$(printf '%s' "$PROVIDER" | tr '[:upper:]' '[:lower:]')"
case "$PROVIDER" in
  digital-ocean) PROVIDER="digitalocean" ;;
esac

# กันชื่อผิดรูปแบบและกันการเรียกไฟล์ที่ขึ้นต้นด้วย _ (เช่น _template)
if [[ ! "$PROVIDER" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
  echo "Error: invalid provider name '$PROVIDER'" >&2
  exit 1
fi

PROVIDER_SCRIPT="${SCRIPT_DIR}/provider/${PROVIDER}.sh"
if [[ ! -f "$PROVIDER_SCRIPT" ]]; then
  AVAILABLE="$(find "${SCRIPT_DIR}/provider" -maxdepth 1 -name '*.sh' ! -name '_*' -exec basename {} .sh \; | sort | tr '\n' ' ' | sed 's/ $//')"
  echo "Error: unsupported provider '$PROVIDER'." >&2
  echo "Available providers: ${AVAILABLE:-none}" >&2
  echo "Hint: for other clouds, omit cloud-provider and pass kubeconfig-base64 instead." >&2
  exit 1
fi

exec bash "$PROVIDER_SCRIPT" "$ACTION"
