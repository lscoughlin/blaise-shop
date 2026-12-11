#!/bin/sh
set -eu

case "${1:-}" in
  migrate) changelog=schema/changelog/db.changelog.xml ;;
  seed) changelog=schema/seed/db.seed.xml ;;
  *) printf 'Usage: %s migrate|seed\n' "$0" >&2; exit 2 ;;
esac

: "${SHOP_JDBC_URL:?Set SHOP_JDBC_URL to the target PostgreSQL JDBC URL}"
: "${SHOP_DB_USER:?Set SHOP_DB_USER to the target database role}"
: "${SHOP_DB_PASSWORD:?Set SHOP_DB_PASSWORD to the target database password}"
cd "$(dirname "$0")/.."
export LIQUIBASE_COMMAND_URL=$SHOP_JDBC_URL
export LIQUIBASE_COMMAND_USERNAME=$SHOP_DB_USER
export LIQUIBASE_COMMAND_PASSWORD=$SHOP_DB_PASSWORD
export LIQUIBASE_COMMAND_CHANGELOG_FILE=$changelog
tool=${SHOP_LIQUIBASE:-liquibase}
"$tool" validate
exec "$tool" update
