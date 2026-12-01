#!/usr/bin/env bash
# End-to-end check against the compose stack (docker compose up -d --build):
# one contract message must yield exactly one email, even when sent twice.
set -euo pipefail

cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-seleto-notifications}"
MAILPIT="${MAILPIT_URL:-http://127.0.0.1:18025}"
QUEUE_URL="http://floci:4566/000000000000/seleto-candidate-notifications"
TIMEOUT="${SMOKE_TIMEOUT:-40}"

outbox_id="$(cat /proc/sys/kernel/random/uuid)"
subject="Your application for Senior Backend Engineer was updated"
body=$(printf '{"outboxId":"%s","eventType":"application.step_changed","payload":{"applicationId":"0b1b3a7e-0a39-4b83-b0a6-5b4a1ad1c001","vacancyId":"9a4c3a0e-39c6-4a7d-8d70-7c1f3d6a2002","previousStatus":"applied","status":"interview","candidateEmail":"ana@candidates.example.com","candidateName":"Ana Ribeiro","vacancyTitle":"Senior Backend Engineer"},"traceparent":null}' "$outbox_id")

send() {
  docker compose run --rm --no-deps --entrypoint aws queue-init \
    --endpoint-url http://floci:4566 sqs send-message \
    --queue-url "$QUEUE_URL" --message-body "$body" >/dev/null
}

# Prints "<subject>|<sender>" for every Mailpit message carrying this outbox id.
emails_for_outbox() {
  python3 -I - "$MAILPIT" "$outbox_id" <<'PY'
import json, sys, urllib.request

base, outbox_id = sys.argv[1], sys.argv[2]
get = lambda path: json.load(urllib.request.urlopen(base + path, timeout=5))
for message in get("/api/v1/messages?limit=500")["messages"]:
    headers = get(f"/api/v1/message/{message['ID']}/headers")
    if outbox_id in headers.get("X-Seleto-Outbox-Id", []):
        print(f"{message['Subject']}|{headers.get('X-Seleto-Sender', [''])[0]}")
PY
}

fail() { echo "SMOKE FAIL: $*" >&2; exit 1; }

echo "sending outbox $outbox_id"
send

deadline=$((SECONDS + TIMEOUT))
until [ -n "$(emails_for_outbox)" ]; do
  [ "$SECONDS" -lt "$deadline" ] || fail "no email in Mailpit after ${TIMEOUT}s"
  sleep 1
done

first="$(emails_for_outbox)"
[ "$first" = "$subject|elixir" ] || fail "expected '$subject|elixir', got '$first'"

echo "sending the same message again"
send
sleep "${SMOKE_SETTLE:-8}"

count="$(emails_for_outbox | wc -l)"
[ "$count" -eq 1 ] || fail "expected 1 email for the outbox id, found $count"

echo "SMOKE PASS: one email, X-Seleto-Sender: elixir, subject '$subject'"
