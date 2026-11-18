#!/usr/bin/env bash
# Phase 4 soak checks for Hatchet Lite + Piggies workers.
# Exit 0 only when control plane, workers, schedules, and extract health look sane.
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/k8s-ha-admin.conf}"
export KUBECONFIG

fail=0
ok() { printf 'OK  %s\n' "$*"; }
bad() { printf 'FAIL %s\n' "$*"; fail=1; }

echo "== hatchet-lite =="
ready="$(kubectl -n orchestrator get deploy hatchet-lite -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)"
gen="$(kubectl -n orchestrator get deploy hatchet-lite -o jsonpath='{.status.observedGeneration}/{.metadata.generation}')"
max_conn="$(kubectl -n orchestrator get deploy hatchet-lite -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="DATABASE_MAX_CONNS")].value}')"
[[ "${ready:-0}" -ge 1 ]] && ok "deploy readyReplicas=${ready} gen=${gen}" || bad "deploy not ready"
[[ "${max_conn}" == "80" ]] && ok "DATABASE_MAX_CONNS=${max_conn}" || bad "DATABASE_MAX_CONNS=${max_conn} (want 80)"

echo "== piggies workers =="
for ns in piggies-vetpharma-preprod piggies-vetpharma; do
  for comp in worker-heavy worker-realtime; do
    r="$(kubectl -n "$ns" get deploy "piggies-vetpharma-${comp}" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)"
    avail="$(kubectl -n "$ns" get deploy "piggies-vetpharma-${comp}" -o jsonpath='{.status.updatedReplicas}' 2>/dev/null || echo 0)"
    [[ "${r:-0}" -ge 1 && "${avail:-0}" -ge 1 ]] && ok "${ns}/${comp} ready=${r} updated=${avail}" \
      || bad "${ns}/${comp} ready=${r} updated=${avail}"
  done
  outbox="$(kubectl -n "$ns" get deploy piggies-vetpharma-worker-realtime -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="OUTBOX_RELAY_CRON")].value}')"
  stock="$(kubectl -n "$ns" get deploy piggies-vetpharma-worker-realtime -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="STOCK_PROJECTOR_CRON")].value}')"
  [[ "$outbox" == "*/60 * * * * *" ]] && ok "${ns} OUTBOX_RELAY_CRON=${outbox}" || bad "${ns} OUTBOX_RELAY_CRON=${outbox}"
  [[ "$stock" == "*/60 * * * * *" ]] && ok "${ns} STOCK_PROJECTOR_CRON=${stock}" || bad "${ns} STOCK_PROJECTOR_CRON=${stock}"
done

echo "== hatchet task health (piggies tenants, 2d) =="
sql=$(cat <<'SQL'
SELECT tn.slug || ' status=' || t.readable_status::text || ' n=' || count(*)::text
FROM v1_tasks_olap t
JOIN "Tenant" tn ON tn.id = t.tenant_id
WHERE t.display_name ILIKE 'receipt-extract%'
  AND tn.slug IN ('piggies-preprod', 'piggies-prod')
  AND t.inserted_at > now() - interval '2 days'
GROUP BY tn.slug, t.readable_status
ORDER BY 1;
SQL
)
set +e
rows_raw="$(kubectl -n orchestrator exec -i deploy/hatchet-lite -- \
  sh -c 'psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -At' <<<"$sql" 2>&1)"
sql_rc=$?
set -e
if [[ "$sql_rc" -ne 0 ]]; then
  bad "v1_tasks_olap query failed: ${rows_raw}"
else
  mapfile -t rows <<<"$rows_raw"
  saw_completed=0
  saw_rows=0
  for line in "${rows[@]}"; do
    [[ -z "$line" ]] && continue
    saw_rows=1
    case "$line" in
      *status=FAILED*) bad "receipt-extract $line" ;;
      *status=COMPLETED*) saw_completed=1; ok "receipt-extract $line" ;;
      *status=QUEUED*|*status=RUNNING*)
        # Stale non-terminal rows are a problem; fresh in-flight is OK within 15m via age query below.
        ok "receipt-extract $line (in-flight)"
        ;;
      *) ok "receipt-extract $line" ;;
    esac
  done
  if [[ "$saw_rows" -eq 0 ]]; then
    bad "no piggies receipt-extract rows in last 2d — upload a PDF after deploy to prove the path"
  elif [[ "$saw_completed" -eq 0 ]]; then
    bad "no COMPLETED piggies receipt-extract in last 2d"
  fi
fi

echo "== stale queued receipt-extract (>15m) =="
stale_sql=$(cat <<'SQL'
SELECT count(*)::text
FROM v1_tasks_olap t
JOIN "Tenant" tn ON tn.id = t.tenant_id
WHERE t.display_name ILIKE 'receipt-extract%'
  AND tn.slug IN ('piggies-preprod', 'piggies-prod')
  AND t.readable_status::text IN ('QUEUED', 'RUNNING')
  AND t.inserted_at < now() - interval '15 minutes';
SQL
)
set +e
stale="$(kubectl -n orchestrator exec -i deploy/hatchet-lite -- \
  sh -c 'psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -At' <<<"$stale_sql" 2>&1)"
stale_rc=$?
set -e
if [[ "$stale_rc" -ne 0 ]]; then
  bad "stale-queue query failed: ${stale}"
else
  [[ "${stale:-0}" == "0" ]] && ok "stale queued/running=${stale}" || bad "stale queued/running=${stale}"
fi

echo "== default tenant hygiene =="
def_sql=$(cat <<'SQL'
SELECT count(*)::text
FROM "WorkflowTriggerCronRef" c
JOIN "WorkflowTriggers" wt ON wt.id = c."parentId"
JOIN "WorkflowVersion" wv ON wv.id = wt."workflowVersionId"
JOIN "Workflow" w ON w.id = wv."workflowId"
JOIN "Tenant" tn ON tn.id = w."tenantId"
WHERE tn.slug = 'default' AND c.enabled = true AND c."deletedAt" IS NULL;
SQL
)
set +e
def_on="$(kubectl -n orchestrator exec -i deploy/hatchet-lite -- \
  sh -c 'psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -At' <<<"$def_sql" 2>&1)"
def_rc=$?
set -e
if [[ "$def_rc" -ne 0 ]]; then
  bad "default-cron query failed: ${def_on}"
else
  [[ "${def_on:-0}" == "0" ]] && ok "default enabled_crons=${def_on}" \
    || bad "default enabled_crons=${def_on} (run scripts/disable-default-tenant-crons.sh)"
fi

echo "== worker heartbeat (last 2m) =="
for ns in piggies-vetpharma-preprod piggies-vetpharma; do
  hb="$(kubectl -n "$ns" logs deploy/piggies-vetpharma-worker-heavy --since=2m 2>/dev/null | grep -c 'failed heartbeat' || true)"
  [[ "${hb:-0}" -eq 0 ]] && ok "${ns} heavy failed_heartbeat=${hb:-0}" || bad "${ns} heavy failed_heartbeat=${hb}"
done

if [[ "$fail" -ne 0 ]]; then
  echo "acceptance FAILED"
  exit 1
fi
echo "acceptance OK"
exit 0
