# Lake Compute

> **Correct as of: 2026-12-10**, verified against the dbt docs pages listed
> under References (last updated Nov 20 – Dec 1, 2026). Lake Compute is in
> **Public Preview** (Fivetran release phases). Preview features change
> quickly — re-check the linked documentation before relying on anything below.
>
> **Source of truth:** all Lake Compute docs live on docs.getdbt.com. Fivetran's
> own MDLS pages only cover the destination and mention Lake Compute once, with
> a link back to dbt's docs.
>
> **Agent note:** items marked *(observed locally)* come from the working
> `~/.dbt/profiles.yml`, not from published docs.

This project uses Lake Compute as a dev-only **sidecar** for one pilot
branch. Snowflake remains the default adapter; Lake Compute runs selected
models only.

## What Lake Compute is

Lake Compute is a hosted, serverless compute engine for running dbt models,
powered by DuckDB and Apache Iceberg. It reads and writes **Iceberg only**, so
upstream sources must be Iceberg tables. Supported warehouses are Snowflake
and BigQuery; the Snowflake sidecar is the pattern used here. In sidecar mode it reads upstream
Iceberg tables from the Snowflake Horizon catalog, runs selected models, and
propagates the results back to Horizon so downstream Snowflake models can
`ref` them — one dbt project, one DAG, one `ref` graph.

## Prerequisites

- A dbt project running on **dbt v2** (docs say "a recent dbt v2 release";
  this machine runs dbt 2.0.18). Update the client if needed:
  `dbt system update --version VERSION`.
- A Fivetran account. During public preview there is no billing for MDLS or
  Lake Compute usage; connector trials last 14 days.
- A Fivetran **Managed Data Lake Service (MDLS)** destination — which
  includes the MDLS Iceberg catalog (Polaris) and an Amazon S3 bucket — in a
  supported AWS region (all Fivetran AWS and GCP regions are supported;
  `us-east-1` is recommended to reduce latency and egress). Lake Compute, the
  storage bucket, and the Snowflake primary data must all be in the same
  region.
- Permission to configure cloud storage, the Snowflake catalog integration,
  key-pair authentication, and (for PAT auth) network policy allowlisting.
  Some Snowflake steps require `ACCOUNTADMIN` or delegated equivalents such
  as `NETWORK_ADMIN`.

## Fivetran setup

1. Create or open the MDLS destination on AWS S3, following Fivetran's
   Managed Data Lake Service setup guide. The IAM trust policy uses
   Fivetran's AWS account (`834469178297`) and the destination's External ID
   (`group_id`). Bucket name and prefix must not contain `#`, `%`, `^`, `{`,
   `}`, `[`, `]`, `"`, `?`, `|`, backslash, or spaces; the prefix cannot start
   or end with `/`.
2. Click **Save & Test** and confirm every test passes. Only enable Lake
   Compute after the MDLS connection tests are all green.
3. On the destination's **Compute** tab, turn on **Enable Lake Compute**.
4. Generate a token (user-scoped or service account). It starts with `dct_`
   and Fivetran shows it only once — save it in a password manager.

Keep the token in the environment, never in files that dbt parses. The
variable name is your choice (dbt's docs use `LAKE_COMPUTE_TOKEN`; this
project's profile reads `DBT_LAKE_COMPUTE_TOKEN`):

```bash
export DBT_LAKE_COMPUTE_TOKEN=dct_...
```

Production Fivetran endpoints need no host configuration. A `401` or
`token exchange failed` error usually means the token was issued by a
non-production Fivetran environment (needs `base_url` and `fivetran_auth_url`
overrides) or is wrong.

## Opt in to multi-adapter invocations

dbt gates Lake Compute behind an experimental opt-in. Without it, dbt fails
at parse time with a message naming the variable rather than falling back to
the default adapter:

```bash
export DBT_ENGINE_EXPERIMENTAL_MULTI_ADAPTER=true
export DBT_ALLOW_EXPERIMENTAL_ADAPTERS=true
```

The first variable gates `type: lakecompute` in `profiles.yml`, the
`adapter` config on nodes, and the `--adapter` CLI flag. The second does not
substitute for it. Add both to the terminal profile so they persist across
sessions.

## Connection profile (sidecar)

Add a `lakecompute` output alongside Snowflake, keeping Snowflake as the
default adapter:

```yaml
default:
  target: dev
  outputs:
    dev:
      - name: snowflake
        type: snowflake
        default: true
        method: keypair
        private_key: "{{ env_var('DBT_ENV_SECRET_SNOWFLAKE_PRIVATE_KEY') }}"
        private_key_passphrase: "{{ env_var('DBT_ENV_SECRET_SNOWFLAKE_PRIVATE_KEY_PASSPHRASE') }}"
        account: YOUR_ACCOUNT
        user: YOUR_USER
        role: YOUR_ROLE
        database: YOUR_DATABASE
        warehouse: YOUR_WAREHOUSE
        schema: YOUR_SCHEMA
      - name: lakecompute
        type: lakecompute
        method: fivetran
        fivetran_credential: "{{ env_var('DBT_LAKE_COMPUTE_TOKEN') }}"
        # (observed locally) JWT auth also sets, on this output:
        #   auth_type: jwt
        #   private_key / private_key_passphrase: same env_var() values as snowflake
```

`auth_type: jwt` and the key fields on the lakecompute output are what the
working local profile uses for Option 2 below; the published docs describe the
JWT option in prose but show no YAML for it, so confirm with `dbt debug`.
dbt's docs sample shows `fivetran_credential` as a bare variable name; this
project uses `env_var()`, which is what the other docs examples use.

The sidecar output inherits `database` and `schema` from the default
Snowflake adapter config, and Lake Compute uses them as the default write
location for MDLS tables propagated back to Horizon.

## Snowflake authentication

Lake Compute connects to Snowflake in one of two ways:

- **Option 1 (PAT)** — compatible with any supported method (`sso` with
  `authenticator: externalbrowser` for local development, `keypair`,
  `self_signed_jwt`, `workload_identity`). Lake Compute creates a
  Snowflake personal access token from the connection profile (about one
  month by default; configurable with `pat_duration`). PAT creation requires
  a network policy, even on accounts that don't otherwise enforce one.
- **Option 2 (JWT)** — compatible with `keypair` only. Lake Compute signs a
  JWT directly with the private key, so no network policy is needed.

Register the public key first:
`ALTER USER USER_NAME SET RSA_PUBLIC_KEY='PUBLIC_KEY_BODY';`

This project keeps Snowflake on `keypair` (Option 2). Despite the name,
`self_signed_jwt` still creates and caches a PAT under the hood — it follows
Option 1 and still needs a network policy. Password, password+MFA, and
OAuth methods are not supported yet. The Lake Compute token has exactly the
same access as the user and role in the Snowflake connection profile.

### Network policy (PAT only)

Skip this section while using `keypair` JWT auth. Otherwise, check for a
policy; if neither command returns one, skip it too:

```sql
SHOW PARAMETERS LIKE 'NETWORK_POLICY' IN ACCOUNT;
SHOW PARAMETERS LIKE 'NETWORK_POLICY' IN USER YOUR_USER;
```

A user-level policy replaces the account policy for that user. Creating the
rule needs `SECURITYADMIN` or higher, or the global `CREATE NETWORK POLICY`
privilege. Add Lake Compute's egress IPs (list as of 2026-12-10; re-check the
Snowflake page):

```sql
CREATE NETWORK RULE lakecompute_ipv4
  TYPE = IPV4
  MODE = INGRESS
  VALUE_LIST = (
    '34.85.252.27/32',
    '35.197.105.90/32',
    '3.239.194.48/29', -- AWS us-east-1
    '35.80.36.104/29'  -- AWS us-west-2
  );

ALTER NETWORK POLICY EXISTING_POLICY_NAME SET ALLOWED_NETWORK_RULE_LIST = (
  'EXISTING_RULE_NAME',
  'lakecompute_ipv4'
);
```

`SET ALLOWED_NETWORK_RULE_LIST` replaces the entire list, so run
`DESC NETWORK POLICY EXISTING_POLICY_NAME;` first and include the existing
rules. Accounts that block PAT authentication also need an
authentication policy that explicitly permits it.

## Snowflake catalog integration

Create the catalog integration from the pre-generated SQL in the Fivetran UI
under **Catalog integration > Snowflake**, replacing the OAuth client
credentials with existing or regenerated ones. Lake Compute uses this
integration to propagate Iceberg table metadata from MDLS to Snowflake after
each build, so grant it to every role that runs dbt with Lake Compute:

```sql
grant usage on integration CATALOG_INTEGRATION_NAME to role ROLE_NAME;
```

## dbt platform

dbt's docs call this a temporary workaround from the private beta. Set the `lakecompute` Extended Attributes key on the environment:

```yaml
lakecompute:
  method: fivetran
  fivetran_credential: "{{ env_var('DBT_ENV_SECRET_LAKE_COMPUTE_TOKEN') }}"
```

Never paste the token itself into Extended Attributes — reference it with
`env_var()` and store the value in a secret environment variable. Then set:

- `DBT_ENGINE_EXPERIMENTAL_MULTI_ADAPTER=true`
- `DBT_ALLOW_EXPERIMENTAL_ADAPTERS=true`
- `DBT_ENV_SECRET_LAKE_COMPUTE_TOKEN` — the `dct_` token

## Pilot

The pilot candidate is
`models/intermediate/finance/int_state_demo__order_enrichment.sql`, with its
four `state_demo` staging inputs staying on Snowflake as Iceberg tables:

```sql
-- staging input (Snowflake)
{{ config(materialized='table', table_format='iceberg') }}

-- pilot model (Lake Compute)
{{ config(adapter='lakecompute') }}
```

A Lake Compute model runs **DuckDB SQL** — rewrite any Snowflake-specific
functions using their DuckDB equivalents before switching. Validate the
pilot before moving additional models:

```bash
dbt debug
dbt build --select +int_state_demo__order_enrichment
```

Do not run the pilot build until `dbt debug` passes. For Lake Compute,
`debug` tests authentication against every adapter in the output with both a
write test and a read-back test, and verifies that tables written to MDLS
propagate to the Horizon catalog so downstream Snowflake nodes can `ref`
them. If a write succeeds but read-back or propagation fails, confirm that
a Snowflake network policy isn't blocking Lake Compute's egress IPs (a
documented cause), the Snowflake catalog integration points at the same MDLS
destination as the token, its OAuth secret and storage access are current, and
the dbt role can use the integration (the last three are practical checks, not
from the docs).

For larger migrations, dbt provides a native tool (`dbt init lakecompute`, Snowflake only for now)
with four steps — check, size, switch, and validate. Agent skills for it exist
for Claude and Cursor:
<https://github.com/dbt-labs/dbt-agent-skills/tree/main/skills/dbt/skills>.
Take `--baseline` before switching and again after manual fixes:

```bash
dbt init lakecompute --baseline                              # snapshot Snowflake fingerprints
dbt init lakecompute --json --quiet --dry-run --summary      # check (offline classification)
dbt init lakecompute --snowflake --history-days 1 --json --quiet --yes   # size
dbt init lakecompute --switch --convert-views --dry-run      # switch; drop --dry-run to write
DBT_ENGINE_EXPERIMENTAL_MULTI_ADAPTER=true dbt build --target lakecompute --select config.adapter:lakecompute
dbt init lakecompute --validate                              # after the Lake Compute build
```

It classifies models offline, sizes candidates from warehouse query history
and table sizes, adds `adapter='lakecompute'` to models it can move while
translating deterministic syntax, and compares table fingerprints against
the Snowflake baseline. Start with a small `--history-days` value; reading
30 days of history took about 15 minutes on a large account in dbt's
testing.

## Public preview support and limitations

Supported during public preview:

- `table` (the default) and `incremental` materializations with
  `incremental_strategy: append` or `insert_overwrite` (plus `partition_by`)
- `ephemeral` models
- Data tests executed on Lake Compute against Lake Compute models
- `dbt show --select MODEL_NAME --adapter lakecompute` and
  `dbt show --inline SQL_QUERY --adapter lakecompute`

Not yet supported:

- `view` materialization, grants, `persist_docs`, pre-hooks and post-hooks,
  unit tests
- Warehouse-native AI/ML functions and automatic SQL dialect translation (also
  no automatic model selection — watch VARIANT/OBJECT/ARRAY, implicit casts,
  window-function and timestamp differences)
- Distributed or multi-node execution, including large two-sided joins
- dbt v1 projects, JDBC/ODBC access, and direct BI tool connections
- RBAC on Iceberg tables within MDLS, and Azure regions or storage (GCS is
  supported only for the BigQuery sidecar pattern)

Keep the view-heavy staging and intermediate DAG on Snowflake until each
branch has been converted and validated independently. Lake Compute is free
during public preview, with no SLA and limited technical support — don't
treat it as production-critical without a fallback plan. Route dbt-side
failures (parsing, dbt v2 behaviour, DAG/ref, orchestration) to dbt Support;
Fivetran account, MDLS destination health, write credentials, catalog, and
Fivetran service errors to Fivetran Support; unclear cases to either. Label
tickets "Lake Compute public preview" and leave out secrets.

## References

- About Lake Compute: <https://docs.getdbt.com/docs/lake-compute>
- Onboarding to Lake Compute: <https://docs.getdbt.com/docs/lake-compute/compute-onboarding>
- Lake Compute with Snowflake: <https://docs.getdbt.com/docs/lake-compute/compute-onboarding-snowflake>
- Migrate models to Lake Compute: <https://docs.getdbt.com/docs/lake-compute/lake-compute-migration>
- Lake Compute FAQs: <https://docs.getdbt.com/docs/lake-compute/compute-faq>
- Fivetran MDLS setup guide (AWS; no Lake Compute content): <https://fivetran.com/docs/managed-data-lake-service/setup-guide>
- Fivetran MDLS overview (mentions Lake Compute under Transformations): <https://fivetran.com/docs/destinations/managed-data-lake-service>

