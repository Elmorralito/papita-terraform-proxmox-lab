#!/usr/bin/env bash
# Disable zombie crons + pause workflows on Hatchet's built-in "default" tenant.
# App workers use piggies-preprod / piggies-prod only; leftover */15 Default
# outbox/projector schedules still enqueue CANCELLED noise and contend on PG.
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/k8s-ha-admin.conf}"
export KUBECONFIG

kubectl -n orchestrator exec -i deploy/hatchet-lite -- \
  sh -c 'psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -At' <<'SQL'
UPDATE "WorkflowTriggerCronRef" c
SET enabled = false, "updatedAt" = CURRENT_TIMESTAMP
FROM "WorkflowTriggers" wt
JOIN "WorkflowVersion" wv ON wv.id = wt."workflowVersionId"
JOIN "Workflow" w ON w.id = wv."workflowId"
JOIN "Tenant" tn ON tn.id = w."tenantId"
WHERE c."parentId" = wt.id
  AND tn.slug = 'default'
  AND c.enabled = true
  AND c."deletedAt" IS NULL
RETURNING 'cron_disabled|' || w.name || '|' || c.cron;

UPDATE "Workflow" w
SET
  "isPaused" = true,
  "pausedWorkflowCronRunQueueBehavior" = 'DROP',
  "pausedWorkflowScheduledRunQueueBehavior" = 'DROP',
  "pausedWorkflowQueueTTL" = interval '1 hour'
FROM "Tenant" tn
WHERE tn.id = w."tenantId"
  AND tn.slug = 'default'
  AND w."isPaused" = false
RETURNING 'workflow_paused|' || w.name;
SQL

echo "OK  default tenant crons disabled + workflows paused (DROP)"
