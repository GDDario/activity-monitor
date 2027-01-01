#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: run_flutter.sh [--device <id>] [-- <flutter-run arguments>]

Runs this worktree's Flutter app with isolated local ports and --print-dtd.
The default device is linux. A browser is used only when chosen explicitly, for
example with --device chrome, and the app does not support running in one.
EOF
}

device=linux
while (( $# > 0 )); do
  case $1 in
    --device|-d)
      (( $# >= 2 )) || { usage >&2; exit 64; }
      device=$2
      shift 2
      ;;
    --)
      shift
      break
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 64
      ;;
  esac
done

repository_root=$(git rev-parse --show-toplevel)
app_directory="$repository_root/app"
[[ -d "$app_directory" ]] || {
  printf 'Flutter app directory not found: %s\n' "$app_directory" >&2
  exit 66
}

# Flutter includes Dart, so this needs no other installation.
read -r web_port browser_debug_port vm_service_port dds_port < <(
  dart "$(dirname -- "${BASH_SOURCE[0]}")/find_free_ports.dart" "$repository_root"
)

printf 'Worktree: %s\n' "$repository_root"
printf 'Ports: web=%s browser-debug=%s vm-service=%s dds=%s\n' \
  "$web_port" "$browser_debug_port" "$vm_service_port" "$dds_port"

arguments=(
  run
  --print-dtd
  --device-id "$device"
  --dds-port "$dds_port"
)

# A desktop application listens on the device port. Flutter uses the host port
# only for connections that it forwards.
case $device in
  linux|macos|windows)
    arguments+=(--device-vmservice-port "$vm_service_port")
    ;;
  *)
    arguments+=(--host-vmservice-port "$vm_service_port")
    ;;
esac

if [[ "$device" == chrome || "$device" == web-server ]]; then
  arguments+=(
    --web-hostname 127.0.0.1
    --web-port "$web_port"
  )
fi

if [[ "$device" == chrome ]]; then
  arguments+=(--web-browser-debug-port "$browser_debug_port")
fi

cd "$app_directory"
exec flutter "${arguments[@]}" "$@"
