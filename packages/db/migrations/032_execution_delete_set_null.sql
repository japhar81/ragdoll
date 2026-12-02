-- Retention sweep fix: let old executions be pruned without tripping child FKs.
--
-- The retention sweep (apps/worker/src/systemSweeps.ts) DELETEs rows from
-- `executions` once they exceed the configured retention window. Two tables
-- reference `executions(execution_id)` with NO explicit ON DELETE action, so
-- Postgres defaults to NO ACTION and REFUSES the delete whenever a child row
-- still points at the execution:
--
--   update or delete on table "executions" violates foreign key constraint
--   "usage_records_execution_id_fkey" on table "usage_records"
--
-- That made every retention sweep retry and dead-letter. Migration 013 fixed
-- the ON DELETE behavior for a batch of FKs but missed these two.
--
-- Both columns are NULLABLE and both tables outlive the execution they point
-- at: `usage_records` is billing/metering history with its own retention
-- resource, and `evaluations` hang off a pipeline_version. Pruning an
-- execution must therefore DETACH these rows, not cascade-delete them (which
-- would destroy billing history and evaluation results). ON DELETE SET NULL.

ALTER TABLE usage_records
  DROP CONSTRAINT IF EXISTS usage_records_execution_id_fkey,
  ADD CONSTRAINT usage_records_execution_id_fkey
    FOREIGN KEY (execution_id) REFERENCES executions(execution_id) ON DELETE SET NULL;

ALTER TABLE evaluations
  DROP CONSTRAINT IF EXISTS evaluations_execution_id_fkey,
  ADD CONSTRAINT evaluations_execution_id_fkey
    FOREIGN KEY (execution_id) REFERENCES executions(execution_id) ON DELETE SET NULL;
