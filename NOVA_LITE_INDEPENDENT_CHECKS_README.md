# Amazon Nova Lite — optional SSIS-derived output checks

This changes **only the separate Amazon Nova Lite add-on** and its UI display. The original Python bulk validator (`bulk_input_parity.py`, `input_validation.py`, `independent_csv_contract.py`, and `ssis_expected_join.py`) is not edited.

## Workflow

1. Run the existing **Validate all packages** first. It captures read-only actual Glue output rows from S3, and for configured PostgreSQL mappings it may reuse an approved AFTER snapshot.
2. Approve the potentially billable Bedrock Nova Lite assessment in the **Additional AI validation** section and click its separate run button.
3. A bounded allowlist of candidate rules is extracted from the original `.dtsx` metadata (graph/expressions, mapped join destination or explicitly *declared* external-task contract). The AI receives candidates plus redacted metadata and summary metrics, **not raw CSV rows**, and selects only grounded rule IDs.
4. A **new, separate local read-only check executor** evaluates those rule IDs against the real captured `validation_evidence/<package>/<output>/actual.csv`. It does not use `expected.csv` as its comparison source or execute any Bedrock-generated code or SQL. Where available, a filtered input-count check reads the independently mapped original source CSV. S3/DB live reads are not repeated.
5. The UI shows separate Python validation and **AI-derived checks against actual Glue rows**, with PASS, FAIL or NOT_VERIFIED for checks actually executed. AI text remains advisory. Python PASS/FAIL is never altered.

## Scope

- Allowlisted checks: declared output schema; output filter; arithmetic derived column; derived SSIS expression; routed conditional split branch; single-source filtered input count.
- **Not** a general-purpose SSIS interpreter. Unsupported actions, external process effects, complex join row membership and unresolved source mappings remain outside the verified scope. In particular the Scenario C Execute Process contract is from a **task description**, not proof its external program was executed.
- For PostgreSQL, the executor may evaluate rows in a separately captured, mapped database evidence file when the original SSIS destination maps to it. A database snapshot is as-of-capture, not a fresh live database query.
- A PASS means **the selected and executed checks passed on the saved real-output snapshot**. It is not a certification of complete original SSIS runtime parity. If Nova selects no executable rule, the result is NOT_VERIFIED.
- Raw CSV rows remain local. Bedrock sees only grounded metadata/rule candidates and existing metrics, subject to AWS request billing. Treat all SSIS descriptions as untrusted.

## Files changed

- `migration-ui/nova_rule_checks.py` — **new** separate executor
- `migration-ui/nova_validation_addon.py` — Bedrock chooses grounded rules, results attached separately
- `migration-ui/app.py` — passes session evidence location and job source metadata into add-on
- `migration-ui/static/app.js` — displays independent executed checks
- `migration-ui/tests/test_nova_independent_checks.py` — new tests

The old Python validator was not modified. No new checkbox, automatic Bedrock invocation, or changes to deployment are added.
