# Working on dbt Fundamentals

- Use the remote dbt MCP first, when available, for dbt project connection or metric questions. Use defined Semantic Layer metrics before deriving them from model SQL.
- Start with the [README](README.md) for the project map and validation commands, the [SQL style guide](dbt-styleguide.md) for conventions, and the model YAML for grain, keys, ownership, and tests. Use the dbt project index for current inventory and lineage.
- Keep changes focused and SQL readable. Preserve the staging, intermediate, and marts layout; use `source()` for raw inputs and `ref()` for dbt dependencies. Update adjacent docs and tests when behavior changes.
- Trace downstream models, metrics, and exposures before editing. Flag changes to grain, metric definitions, published columns, or PII for explicit human review. Do not include raw PII or secrets in review evidence.
- Start with parse and scoped compile. Report what passed, what wasn't run, and any deferral or environment assumptions. Run warehouse builds or tests only in an approved development or PR CI environment.
- Prepare a PR with evidence and let a human approve and merge it. Do not merge, deploy, write to production, or bypass review controls on your own.
