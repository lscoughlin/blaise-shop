#!/bin/sh
set -eu

compiler=${BLAISE:-blaise}
for tool in "$compiler" pasbuild node npm psql openssl "${SHOP_LIQUIBASE:-liquibase}" python3 curl docker rg; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Missing required tool %s\n' "$tool" >&2
    exit 1
  fi
done

"$compiler" --version
pasbuild --version
node --version
npm --version
psql --version
"${SHOP_LIQUIBASE:-liquibase}" --version
