#!/usr/bin/env bash
# Template for adding a new cloud provider under scripts/provider/<name>.sh
# Copy to scripts/provider/<provider>.sh (e.g. hetzner.sh, aws.sh)
# matching the naming in staryard's providers/ directory.
set -euo pipefail

ACTION="${1:-setup}"
PROVIDER_NAME="template" # แก้ให้ตรงกับชื่อไฟล์ เช่น hetzner, aws
BIN_DIR="${RUNNER_TEMP:-/tmp}/staryard-bin"
STATE_FILE="${RUNNER_TEMP:-/tmp}/staryard-${PROVIDER_NAME}-state"
export PATH="${BIN_DIR}:${PATH}"

install_cli() {
  # เช็กว่ามี CLI ของค่ายนี้หรือยัง ถ้ายังให้โหลดลง "$BIN_DIR"
  # if command -v <cli> >/dev/null 2>&1; then
  #   return 0
  # fi
  # mkdir -p "$BIN_DIR"
  # ...
  # if [[ -n "${GITHUB_PATH:-}" ]]; then
  #   echo "$BIN_DIR" >> "$GITHUB_PATH"
  # fi
  :
}

wait_for_api() {
  local attempts="${1:-12}"
  local delay="${2:-5}"
  for i in $(seq 1 "$attempts"); do
    if kubectl --request-timeout=5s get --raw=/readyz >/dev/null 2>&1; then
      echo "Cluster API reachable"
      return 0
    fi
    echo "Waiting for cluster API access (${i}/${attempts})..."
    sleep "$delay"
  done
  echo "Error: timed out waiting for cluster API access" >&2
  exit 1
}

setup_provider() {
  # 1. เช็ก env ที่จำเป็น (token, cluster/firewall ID ฯลฯ)
  # 2. เรียก install_cli
  # 3. เพิ่ม IP ของ runner เข้า firewall ของค่ายนั้น แล้วบันทึกไว้ใน "$STATE_FILE"
  #    runner_ip="$(curl -4 -fsSL https://api.ipify.org || curl -4 -fsSL https://checkip.amazonaws.com)"
  #    printf '%s' "${runner_ip}/32" > "$STATE_FILE"
  # 4. บันทึก kubeconfig ลง "$HOME/.kube/config" (chmod 600)
  # 5. เรียก wait_for_api
  echo "Error: setup_provider is not implemented for '${PROVIDER_NAME}'" >&2
  exit 1
}

cleanup_provider() {
  # ต้องทำงานซ้ำได้อย่างปลอดภัย (idempotent) เพราะจะถูกรันใน if: always()
  if [[ ! -s "$STATE_FILE" ]]; then
    echo "No state recorded; skipping ${PROVIDER_NAME} cleanup."
    return 0
  fi

  # 1. เรียก install_cli (เผื่อรันคนละ step)
  # 2. อ่าน IP/rule ID จาก "$STATE_FILE" แล้วลบออกจาก cloud firewall
  # 3. ลบไฟล์ state ออก
  rm -f "$STATE_FILE"
}

case "$ACTION" in
  setup)   setup_provider ;;
  cleanup) cleanup_provider ;;
  *)
    echo "Error: unknown action '$ACTION' (expected setup or cleanup)" >&2
    exit 1
    ;;
esac
