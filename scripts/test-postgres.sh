#!/bin/sh
set -eu

: "${SHOP_PG_PORT:?Set SHOP_PG_PORT to the disposable test database port}"
: "${SHOP_PG_PASSWORD:?Set SHOP_PG_PASSWORD to the disposable test database password}"
export SHOP_PG_HOST="${SHOP_PG_HOST:-127.0.0.1}"
export SHOP_PG_USER="${SHOP_PG_USER:-petshop}"
export SHOP_PG_DATABASE="${SHOP_PG_DATABASE:-petshop}"

project=$(cd "$(dirname "$0")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
cd "$temp"

"${BLAISE:-blaise}" --no-incremental \
  --source "$project/backend/persistence/src/integration/pascal/ShopPersistenceIntegration.pas" \
  --output persistence-test \
  --unit-path "$project/backend/repository/src/main/pascal" \
  --unit-path "$project/backend/persistence/src/main/pascal" \
  --unit-path "$project/../blaise-sql/src/main/pascal" \
  --unit-path "$project/../blaise-sql-pgsql/src/main/pascal"
./persistence-test
