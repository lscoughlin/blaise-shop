#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
project=$(pwd -P)
temp=$(mktemp -d)
label=blaise-shop-$(basename "$temp" | tr '[:upper:].' '[:lower:]-')
backend_pid=
frontend_pid=
db_started=

cleanup() {
  result=$?
  trap - EXIT INT TERM
  for process in "$frontend_pid" "$backend_pid"; do
    if [ -n "$process" ]; then
      kill "$process" 2>/dev/null || true
      wait "$process" 2>/dev/null || true
    fi
  done
  if [ -n "$db_started" ]; then docker rm -f "$label" >/dev/null 2>&1 || true; fi
  if [ "$result" -eq 0 ]; then rm -rf "$temp"; else printf 'E2E logs: %s\n' "$temp" >&2; fi
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker run -d --name "$label" -p 127.0.0.1::5432 \
  -e POSTGRES_DB=petshop -e POSTGRES_USER=petshop -e POSTGRES_PASSWORD=shop-e2e-test \
  "${SHOP_POSTGRES_IMAGE:-postgres:18-alpine}" >/dev/null
db_started=yes
port=$(docker port "$label" 5432/tcp | cut -d: -f2)
i=0
until docker exec "$label" pg_isready -h 127.0.0.1 -U petshop -d petshop >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -ge 30 ]; then docker logs "$label" >&2; exit 1; fi
  sleep 1
done

export SHOP_JDBC_URL="jdbc:postgresql://127.0.0.1:$port/petshop"
export SHOP_DB_USER=petshop SHOP_DB_PASSWORD=shop-e2e-test
for repeat in 1 2; do
  scripts/schema.sh migrate
  scripts/schema.sh seed
done
SHOP_PG_PORT="$port" SHOP_PG_PASSWORD="$SHOP_DB_PASSWORD" scripts/test-postgres.sh

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' \
  -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
  -keyout "$temp/key.pem" -out "$temp/cert.pem" >"$temp/tls.log" 2>&1
awk '
  /^minimum = "warn"$/ {
    print "minimum = \"debug\"";
    print "emitters = [\"stderr\", \"debug_queue\"]";
    next;
  }
  /^path = / { print "path = \"logs/shop.jsonl\""; next; }
  { print; }
' config/slog.example.toml > "$temp/slog.toml"
cat > "$temp/shop.toml" <<CONFIG
[server]
listen = "127.0.0.1:0"
certificate = "$temp/cert.pem"
private_key = "$temp/key.pem"

[datasource.petshop]
type = "postgres"
host = "127.0.0.1"
port = $port
database = "petshop"
username = "petshop"
ssl_mode = "disable"
max_connections = 4
acquire_timeout_ms = 2000

[logging]
config = "$temp/slog.toml"
observe_di = true
observe_sql = true
observe_http = true
CONFIG

printf '[server]\n' > "$temp/bad.toml"
if "${SHOP_BACKEND:-backend/shop/target/blaise-shop}" "$temp/bad.toml" \
    >"$temp/bad.out" 2>"$temp/bad.log"; then
  printf 'Backend accepted an incomplete configuration\n' >&2
  exit 1
fi
rg -F 'Missing TOML table datasource' "$temp/bad.log" >/dev/null
test ! -s "$temp/bad.out"

start_backend() {
  "${SHOP_BACKEND:-backend/shop/target/blaise-shop}" "$temp/shop.toml" >"$temp/backend.out" 2>"$temp/backend.log" &
  backend_pid=$!
  port=
  i=0
  until [ -n "$port" ]; do
    port=$(sed -n 's/^SHOP_READY \([0-9][0-9]*\)$/\1/p' "$temp/backend.out" | tail -1)
    if ! kill -0 "$backend_pid" 2>/dev/null; then cat "$temp/backend.log" >&2; exit 1; fi
    i=$((i + 1))
    if [ "$i" -ge 60 ]; then printf 'Backend startup timed out\n' >&2; exit 1; fi
    if [ -z "$port" ]; then sleep 1; fi
  done
  origin="https://127.0.0.1:$port"
}

start_backend
python3 scripts/test-http.py "$origin" "$temp/cert.pem" --ids-file "$temp/owner-id"

docker exec -i "$label" psql -v ON_ERROR_STOP=1 -U petshop -d petshop <<'SQL'
CREATE FUNCTION shop_e2e_commit_failure() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.last_name = 'ShopCommitFailure' THEN
    RAISE EXCEPTION 'injected commit failure';
  END IF;
  RETURN NEW;
END
$$;
CREATE CONSTRAINT TRIGGER shop_e2e_commit_failure
  AFTER INSERT ON owners DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION shop_e2e_commit_failure();

CREATE FUNCTION shop_e2e_pet_commit_failure() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.name = 'ShopPetCommitFailure' THEN
    RAISE EXCEPTION 'injected pet commit failure';
  END IF;
  RETURN NEW;
END
$$;
CREATE CONSTRAINT TRIGGER shop_e2e_pet_commit_failure
  AFTER UPDATE ON pets DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION shop_e2e_pet_commit_failure();
SQL
request_id=$(python3 scripts/test-http.py "$origin" "$temp/cert.pem" --commit-failure)
rg -F "$request_id" "$temp/backend.log" | rg 'operation=commit outcome=failed' >/dev/null
rg -F "$request_id" "$temp/backend.log" | rg 'Owner creation failed' >/dev/null
rg -F "$request_id" "$temp/backend.log" | rg 'status=500' >/dev/null
pet_ids=$(python3 scripts/test-http.py "$origin" "$temp/cert.pem" \
  --pet-commit-failure "$(cat "$temp/owner-id")")
read -r missing_pet_id failed_pet_id <<EOF
$pet_ids
EOF
rg -F "$failed_pet_id" "$temp/backend.log" | rg 'Pet update failed' >/dev/null
rg -F "$failed_pet_id" "$temp/backend.log" | rg 'operation=commit outcome=failed' >/dev/null
if rg -F "$missing_pet_id" "$temp/backend.log" | rg -q 'Pet update failed'; then
  printf 'The expected pet 404 was logged as an unexpected update failure\n' >&2
  exit 1
fi
if rg -q 'shop-e2e-test|ShopCommitFailure|0123456789|5 Test Lane' "$temp/backend.log"; then
  printf 'A sensitive test value appeared in observer logs\n' >&2
  exit 1
fi
printf 'Commit failure produced a correlated HTTP 500 and preserved database state.\n'

kill "$backend_pid"
wait "$backend_pid"
backend_pid=
rg -F "$request_id" "$temp/logs/shop.jsonl" | rg 'status=500' >/dev/null
if rg -q 'shop-e2e-test|ShopCommitFailure|0123456789|5 Test Lane' "$temp/logs/shop.jsonl"; then
  printf 'A sensitive test value appeared in JSON Lines diagnostics\n' >&2
  exit 1
fi
start_backend
python3 scripts/test-http.py "$origin" "$temp/cert.pem" --read-owner "$(cat "$temp/owner-id")"

if [ "${SHOP_E2E_HTTP_ONLY:-0}" != 1 ]; then
  frontend_port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  (
    cd "$project/frontend"
    export BACKEND_ORIGIN="$origin" BACKEND_CA="$temp/cert.pem" PORT="$frontend_port"
    exec node node_modules/vite/bin/vite.js preview --host 127.0.0.1 --port "$frontend_port" --strictPort
  ) >"$temp/frontend.log" 2>&1 &
  frontend_pid=$!
  i=0
  until curl -fsS "http://127.0.0.1:$frontend_port/api/pettypes" >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -ge 30 ] || ! kill -0 "$frontend_pid" 2>/dev/null; then
      cat "$temp/frontend.log" >&2
      exit 1
    fi
    sleep 1
  done
  (cd frontend && SHOP_E2E_FRONTEND_URL="http://127.0.0.1:$frontend_port" npm run test:browser)
  kill "$frontend_pid"
  wait "$frontend_pid" || true
  frontend_pid=
fi

kill "$backend_pid"
wait "$backend_pid"
backend_pid=
sed -e 's/observe_di = true/observe_di = false/' \
    -e 's/observe_sql = true/observe_sql = false/' \
    -e 's/observe_http = true/observe_http = false/' \
    "$temp/shop.toml" > "$temp/shop-plain.toml"
mv "$temp/shop-plain.toml" "$temp/shop.toml"
start_backend
python3 scripts/test-http.py "$origin" "$temp/cert.pem"
python3 scripts/test-http.py "$origin" "$temp/cert.pem" --commit-failure
printf 'Plain pool passed with observers disabled.\n'
