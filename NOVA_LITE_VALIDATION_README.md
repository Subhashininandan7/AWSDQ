# Optional Nova Lite review — validation UI patch

This patch is made against the `SSIS_to_AWS-main.zip` uploaded on 2026-11-23.

## Install
1. Stop `Start_UI.cmd` and back up `migration-ui/static`.
2. Copy the 3 files under `migration-ui/static` into the same folder in your existing solution.
3. Restart `Start_UI.cmd`, refresh the browser (Ctrl+F5), and open **Step 05 — Validate**.

## Usage
- **Default:** leave **Optional: AI migration review with Amazon Nova Lite** unchecked to keep deterministic Python-only validation.
- To demonstrate AI review, check the optional Nova Lite box *and* the existing AWS validation approval, then click **Validate all packages**.
- The backend already supports `use_nova_lite: true` and `approve_model_charges: true`, invokes `bedrock-runtime.converse` using `amazon.nova-lite-v1:0`, and caches successful reviews per unchanged package and generated script.
- Advisory results are shown under each package's validation results. The AI cannot change PASS/FAIL or SSIS parity status.
- New Bedrock requests can incur charges and require AWS credentials, Bedrock model access in the configured region, and IAM permission for `bedrock:InvokeModel`. If unavailable, the package shows `UNAVAILABLE` for AI while deterministic validation continues.

## Where it helps in your three scenarios
- **A:** Ask the model to flag filter, decimal/rounding, and field-mapping risks in the SSIS-to-PySpark migration.
- **B:** Review merge-join keys, nulls, duplicates, and routing of valid versus rejected order rows.
- **C:** Highlight limits of reconstructing missing PowerShell Execute Process logic and possible unsupported side effects. PostgreSQL downstream load validation remains deterministic and separate.

This patch changes the three static UI files only; all Python, conversion, deployment, Glue, PostgreSQL and database snapshot code remains unchanged. Live Bedrock invocation was **not** tested in the user's AWS account; tests exercise UI wiring and the existing mocked backend contract.
