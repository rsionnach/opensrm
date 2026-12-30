# OpenSRM v2 schema

JSON Schema (draft-07) for OpenSRM **v2-draft** documents. It validates the
manifest format defined in [`../../OPENSRM-CORE-v2.md`](../../OPENSRM-CORE-v2.md).

> **Status: draft.** v2 is not yet stabilized. v1 remains canonical
> (`../v1/`). This schema exists so v2 manifests can be validated.

**Writing a manifest? Start with [`AUTHORING.md`](AUTHORING.md)** — the
practical guide to the format: block-by-block walkthrough, all eight
judgment SLO types worked, and v1→v2 migration. This README covers the
validator; that covers the format.

## What it validates

- `schema.json` — three document kinds, discriminated on `kind`:
  - **`ServiceManifest`** — the Backstage-style `apiVersion/kind/metadata/spec`
    envelope: `owner`, `service`, classical `slo`, `judgment_slo`, `contracts`,
    `dependencies`, `instrumentation`, `outcomes`, `template`.
  - **`JudgmentSLO`** — a standalone judgment-SLO document. `spec.judgment_type`
    selects one of the **eight** standard types, each with its own required
    `measurement`/`sampling`/`probe`/`target` shape:
    `reversal_rate`, `high_confidence_failure`, `audit_sampling`, `outcomes`,
    `escalation`, `segments`, `stability`, `calibration`.
  - **`ServiceManifestTemplate`** — shared defaults a `ServiceManifest` extends.

Conventions enforced: ratios are `0.0–1.0` (not percentages); durations match
`^[0-9]+(ms|s|m|h|d|w)$`; throughput matches `^[0-9]+rps$`; owner/dependency
references use Backstage `<kind>:<namespace>/<name>` form, where
`owner.group` and `owner.escalation` are `group:` references and a
dependency is a `component:` or a `resource:`;
`spec.service.type` is required and is one of `api`, `worker`, `stream`,
`ai-gate`, `batch`, `database` or an implementation-defined
`^x-[a-z][a-z0-9-]*$`.

One cross-field rule is enforced: `judgment_slo` is rejected on any type but
`ai-gate` — including on an `x-` type, and including an empty
`judgment_slo: []`, since the key is what the rule forbids. The same rule
covers `judgment_threshold` (spec §3.1). The rule does not run
the other way: an `ai-gate` need not declare judgment SLOs, and nothing
infers the type from their presence. A `ServiceManifestTemplate` is
validated by its own definition, so the rule never reaches one — a template
may not declare a `name` or a `type`, but it may still carry `judgment_slo`, so
revalidate after expansion (spec §13).

**Out of scope (per spec §4.4):** embedded classical SLOs under `slo` are
OpenSLO v1 documents and are validated against the OpenSLO schema separately,
not here — this schema only checks they are a `$ref` alone (no other key,
spec §4.1) or an OpenSLO-shaped object.

### Unknown keys

The schema leaves most objects open: a key it does not define validates and
means nothing. That is deliberate while v2 is a draft, so a manifest can
carry a key ahead of the schema. The cost is that a misspelled **optional**
key passes silently (a misspelled required one is caught as missing). The
exceptions are chosen one at a time:

- **Closed objects**, where an ignored key would mean a limit nobody
  enforces: each `judgment_threshold` entry and the objects inside it, and a
  `$ref` item.
- **Keys refused by name**, for one of three reasons:
  - It is a v1 or early v2 key that would otherwise be ignored:
    `spec.observability`, a dependency's `type` and `criticality`, and
    `audit_backlog_maximum_age` in an `audit_sampling` target.
  - It does not belong where it is: `service.name` and `service.type` in a
    template, the judgment blocks on a service that is not an `ai-gate`, and
    a `segments` threshold's parameters under a `metric` that does not take
    them.
  - A closed object would refuse it anyway, and naming it gives a clearer
    error: the `judgment_threshold` keys carried over from `judgment_slo`,
    and `measurement.method` on a `calibration` threshold.

A dependency's v1 `critical` is not refused yet: it is ignored.

To refuse a key, write `{ "not": {}, "description": "..." }` as the key's own
value. Not `false`, which cannot carry a description, and not through a `$ref`
or an `allOf`, which would hide the refusal from `validate.sh`. Tools print
the description to the manifest's author, so it says what to do instead,
without design history or issue ids. `validate.sh` checks that each refused key
has a description and that it names no issue.

Close the remaining objects when v2 leaves draft, not before.

## Layout

```
spec/v2/
├── AUTHORING.md                # how to WRITE a manifest (start here)
├── schema.json                 # the validator
├── validate.sh                 # asserts examples validate, invalid fixtures fail
│                               #   and refused keys are described
├── examples/                   # valid fixtures — every file here must validate,
│   │                           #   except the OpenSLO documents in slos/ (skipped)
│   ├── slos/*.yaml             # OpenSLO SLOs that service-manifest-full and
│   │                           #   service-manifest-template $ref
│   ├── judgment-slos/01..08-*.yaml   # one JudgmentSLO per standard type
│   ├── services/{api,worker,stream,ai-gate}.yaml  # one per service archetype
│   ├── services/{batch,database}.yaml # the two types with no archetype
│   ├── services/ai-gate-without-judgment-slos.yaml # the rule's permissive side
│   ├── services/slos/*.yaml    # OpenSLO SLOs that services/api.yaml $refs
│   ├── migration/api-full-v2.yaml    # the repo-root v1 manifest, migrated
│   ├── minimal.yaml            # smallest manifest the schema accepts
│   ├── service-manifest-full.yaml
│   ├── service-manifest-template.yaml
│   ├── judgment-slo-template.yaml # a template carrying judgment SLOs
│   ├── template-extension.yaml # a manifest extending that template
│   └── x-service-type.yaml     # an implementation-specific `x-` service type
└── tests/invalid/              # negative fixtures that MUST be rejected
    ├── expected-errors.txt     # why each one is rejected (validate.sh --update)
    └── slos/                   # ones the OpenSLO skip must not let through
```

## Validate

```bash
# validate one manifest
uvx check-jsonschema --schemafile spec/v2/schema.json path/to/manifest.yaml

# run the full fixture suite (positives validate, negatives are rejected for
# the recorded reasons); CI runs it too. Needs uvx and jq.
bash spec/v2/validate.sh

# after adding a negative fixture or changing the schema: rewrite the recorded
# reasons, then read the diff
bash spec/v2/validate.sh --update
```
