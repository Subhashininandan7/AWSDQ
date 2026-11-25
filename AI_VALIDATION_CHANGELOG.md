# Changes in AI + AWS Glue Data Quality edition

The original migration UI remains intact. Updated files:

- `migration-ui/validation_agent.py`: defensive SSIS XML extraction, generated-Python static checks, per-package review plan, optional Bedrock reviewer (sanitized metadata, strict output acceptance), and constrained DQDL generation.
- `migration-ui/validation_aws.py`: AWS SDK integration for live Glue Catalog lookups, preview, ruleset creation, evaluation submission, result inspection. Real AWS runs require credentials/permissions and user confirmation.
- `migration-ui/app.py`: additional planning, preview, submit, status endpoints; report includes separate plan and DQ evidence. Removed hard-coded fictitious PostgreSQL readback.
- `migration-ui/static/index.html`, `static/app.js`, `static/styles.css`: new Step 05 controls, rule preview, explicit billing/target confirmation, real quality results. Removed fake PostgreSQL result display.
- `migration-ui/requirements.txt`: includes boto3. `Start_UI.cmd` checks/install dependencies in its virtual environment and respects your AWS default profile.
- `migration-ui/tests/test_validation_agent.py`: local tests with mocked AWS calls.
- `migration-ui/VALIDATION_AGENT_GUIDE.md`: UI-only instructions, permissions, limitations.

**Tested locally:** 7 automated tests passing; FastAPI page served; frontend JavaScript syntax validated. **Not tested:** actual Bedrock or Glue Data Quality calls in your AWS account. The solution does not claim SSIS-vs-Glue data parity without original reference results.
