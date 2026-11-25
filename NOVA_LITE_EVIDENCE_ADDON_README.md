# Nova Lite evidence-based validation review (add-on)

This feature is separate from the existing Python validation. It does not modify `bulk_input_parity.py`, `validation_evidence.py`, or the deterministic PASS/FAIL comparisons.

## UI usage
1. Complete Step 5 **Validate all packages** using the existing Python engine.
2. Under **Additional AI validation review — Amazon Nova Lite**, authorize a potentially billable Bedrock invocation.
3. Click **Run Nova Lite validation review**. The AI assessment reports transformation coverage, metadata differences, output comparison interpretation, missing checks, and explanations of failures for each package.
4. Python validation remains the source of truth. An AI assessment is not a second independent record-by-record comparison or historical SSIS execution parity.

## Data and AWS
The Bedrock request contains bounded SSIS/Glue static metadata and Python-validation summary metrics (counts, column names, status, checks, and notes); no raw CSV input, expected or actual rows are sent. It requires AWS Bedrock runtime access to `amazon.nova-lite-v1:0` and can incur cost. Any failure of Nova Lite leaves Python results intact. The AI results are stored separately in `nova_validation_assessment` in the session JSON.

## Changed files
- `migration-ui/nova_validation_addon.py` (new, separate integration)
- `migration-ui/app.py` (two new endpoints)
- `migration-ui/static/app.js`, `static/index.html` (separate controls and results)
- `migration-ui/tests/test_nova_validation_addon.py` (new test)

## Important
Validation results reflect a particular run. Re-run the AI add-on after re-running Python validation to review the latest evidence.
