#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${1:-http://localhost:3000}"

if ! command -v curl >/dev/null 2>&1; then
  echo "ERROR: curl is required"
  exit 1
fi

function parse_json() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys, json; print(json.load(sys.stdin)' 2>/dev/null
  else
    cat
  fi
}

function extract_value() {
  local key="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "import sys, json; obj=json.load(sys.stdin); print(obj.get('$key', ''))"
  else
    grep -oE '"'$key'"\s*:\s*"[^"]*"' | head -n1 | sed -E 's/.*"'$key'"\s*:\s*"([^"]*)".*/\1/'
  fi
}

function header() {
  echo
  echo "================================================================"
  echo "==> $1"
  echo "================================================================"
}

header "API test script for LLM Chat Backend"
echo "Base URL: $BASE_URL"

echo "1) Health check"
health=$(curl -sfS "$BASE_URL/health" || true)
echo "Response: $health"

header "2) Create a new session"
create_response=$(curl -sfS -X POST "$BASE_URL/sessions" \
  -H 'Content-Type: application/json' \
  -d '{"title":"curl test session"}')
echo "$create_response"
session_id=$(printf '%s' "$create_response" | extract_value id)
if [[ -z "$session_id" ]]; then
  echo "ERROR: failed to parse session id from create response"
  exit 1
fi
echo "Session ID: $session_id"

header "3) List all sessions"
curl -sfS "$BASE_URL/sessions"

echo
header "4) Get created session details"
curl -sfS "$BASE_URL/sessions/$session_id"

echo
header "5) Create a user message and obtain LLM reply"
message_response=$(curl -sfS -X POST "$BASE_URL/sessions/$session_id/messages" \
  -H 'Content-Type: application/json' \
  -d '{"content":"Hello from curl script. Please reply with a short greeting."}')
echo "$message_response"
assistant_text=$(printf '%s' "$message_response" | extract_value content)
echo
if [[ -n "$assistant_text" ]]; then
  echo "Assistant reply: $assistant_text"
else
  echo "Assistant reply not extracted cleanly"
fi

header "6) List messages for the session"
curl -sfS "$BASE_URL/sessions/$session_id/messages"

echo
header "7) Stream message reply via SSE"
# The server returns text/event-stream;
curl -N -s -X POST "$BASE_URL/sessions/$session_id/messages/stream" \
  -H 'Content-Type: application/json' \
  -d '{"content":"Stream test: please send a short answer."}'

echo
header "8) Delete the session"
curl -sfS -X DELETE "$BASE_URL/sessions/$session_id"
echo
header "DONE"
