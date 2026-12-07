#!/usr/bin/env bash
# Makes several real database queries against the Waitangi Wheel Supabase
# project so Supabase counts it as active. Needs URL, KEY and REF in the env.
# Exits 1 (and prints a GitHub ::error:: line) if no query gets through.
set -u
QUERIES=${QUERIES:-6}
ok=0; fail=0; last=""
for i in $(seq 1 "$QUERIES"); do
  code=$(curl -s -o /tmp/body -w '%{http_code}' --max-time 30 \
    -X POST "$URL/rest/v1/rpc/wheel_get" \
    -H "apikey: $KEY" -H "Authorization: Bearer $KEY" \
    -H "Content-Type: application/json" \
    -d "{\"p_token\":\"keepalive-ping-$i\"}")
  rc=$?
  if [ "$rc" -ne 0 ]; then code="curl-exit-$rc"; fi
  echo "query $i: HTTP $code $(head -c 120 /tmp/body 2>/dev/null)"
  if [ "$code" = "200" ]; then ok=$((ok+1)); else fail=$((fail+1)); fi
  last=$code
  sleep "${SLEEP:-2}"
done
echo "$ok of $QUERIES queries answered HTTP 200"

if [ "$ok" -eq 0 ]; then
  # Work out why. A paused project's API hostname stops resolving (curl exit 6),
  # but its storage hostname still answers HTTP 540 "Project paused".
  st=$(curl -s -o /tmp/st -w '%{http_code}' --max-time 20 "https://$REF.storage.supabase.co/storage/v1/version" || echo "000")
  if [ "$st" = "540" ]; then
    echo "::error::Supabase project $REF is PAUSED ($(cat /tmp/st)). Pings cannot wake a paused project - restore it within 90 days at https://supabase.com/dashboard/project/$REF"
  else
    echo "::error::Supabase did not answer any query (last result: $last; storage probe HTTP $st). The project may be paused or unreachable - check https://supabase.com/dashboard/project/$REF"
  fi
  exit 1
fi
if [ "$fail" -gt 0 ]; then
  echo "::warning::$fail of $QUERIES queries failed (last: $last) - the project is awake but flaky"
fi
