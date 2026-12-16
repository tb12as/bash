#!/usr/bin/env bash
# report dev cache usage; delete only with --apply
set -u

apply=0
case "${1:-}" in
  --apply) apply=1 ;;
  "") ;;
  *) echo "usage: $(basename "$0") [--apply]" >&2; exit 2 ;;
esac

has() { command -v "$1" >/dev/null 2>&1; }
row() { printf '  %-20s %8s\n' "$1" "$2"; }

size() {
  if [ -d "$1" ]; then du -sh "$1" 2>/dev/null | cut -f1; else echo 0; fi
}

free_space() { df -h / | awk 'NR==2{print $4 " free (" $5 " used)"}'; }

echo "disk: $(free_space)"
echo

if has go; then
  row "go build cache" "$(size "$(go env GOCACHE)")"
  row "go module cache" "$(size "$(go env GOMODCACHE)")"
fi

npm_dir=""
if has npm; then
  npm_dir=$(npm config get cache)
  row "npm cache" "$(size "$npm_dir/_cacache")"
  row "npx packages" "$(size "$npm_dir/_npx")"
fi

# prune only drops packages no project references, so this is an upper bound
if has pnpm; then row "pnpm store (max)" "$(size "$(pnpm store path 2>/dev/null)")"; fi

docker_ok=0
if has docker && docker info >/dev/null 2>&1; then
  docker_ok=1
  while IFS=$'\t' read -r t r; do
    case "$t" in Images|"Build Cache") row "docker ${t,,}" "$r" ;; esac
  done < <(docker system df --format '{{.Type}}\t{{.Reclaimable}}')
fi

echo
if [ "$apply" = 0 ]; then
  echo "dry run. re-run with --apply to clean."
  exit 0
fi

if has go; then go clean -cache -modcache; fi
# npm cache clean leaves _npx behind; npx re-downloads on next use
if [ -n "$npm_dir" ]; then npm cache clean --force 2>/dev/null; rm -rf "$npm_dir/_npx"; fi
if has pnpm; then pnpm store prune; fi

# volumes are skipped on purpose: they can hold database data
if [ "$docker_ok" = 1 ]; then
  docker builder prune -af
  docker image prune -af
fi

echo
echo "disk: $(free_space)"
