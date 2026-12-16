#!/usr/bin/env bash
# Dipanggil dari Quickshell (Services/Wifi.qml). Jalan sebagai user biasa.
# Bagian yang butuh root didelegasikan ke quickshell-hotspot-root via sudo NOPASSWD
# (didefinisikan di hotspot.nix), jadi tidak ada popup polkit dan tidak ada nix-shell.
set -euo pipefail

ROOT_BIN="/run/current-system/sw/bin/quickshell-hotspot-root"

cmd="${1:-status}"

case "$cmd" in
    status)
        # Tanpa root, tanpa pgrep: cukup cek ada interface bertipe AP atau tidak.
        out="$(iw dev 2>/dev/null || true)"
        if [[ "$out" == *"type AP"* ]]; then
            echo "ACTIVE"
        else
            echo "INACTIVE"
        fi
        ;;
    start|stop)
        if [[ ! -x "$ROOT_BIN" ]]; then
            echo "quickshell-hotspot-root belum terpasang (cek hotspot.nix lalu rebuild)" >&2
            exit 1
        fi
        shift
        if ! sudo -n "$ROOT_BIN" "$cmd" "$@"; then
            exit 1
        fi
        ;;
    *)
        echo "Usage: $0 {status|start <ap> <inet> <ssid> <pw> <band> <ch>|stop [ap]}" >&2
        exit 2
        ;;
esac
