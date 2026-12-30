# Changelog

All notable changes to the Service Reliability Manifest specification will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed — BREAKING (v2-draft)
- **Reference kinds** (OPENSRM-CORE-v2.md §3, §7, opensrm-xktw.2).
  `owner.group` and `owner.escalation` must be `group:` references, and
  `dependencies[].service` a `component:` or `resource:` reference. Any
  entity kind validated before. Negative fixtures n111-n113 and n137.
- **Keys v2 replaced are refused by name** (opensrm-vquh):
  `spec.observability`, and `type` and `criticality` on a dependency. They
  validated and were ignored before. Negative fixtures n114-n117.
- **`spec.service.name` is not inheritable** (OPENSRM-CORE-v2.md §3.1,
  opensrm-xktw.2). A `ServiceManifestTemplate` may not declare it. Negative
  fixtures n118-n119.
- **A `$ref` item carries no other key** (OPENSRM-CORE-v2.md §4.1, §5.1, §13,
  opensrm-ku6i). A `$ref` item in `slo` or `judgment_slo` that carries any
  other key, such as a sibling `metadata.annotations` block, is rejected
  rather than ignored: everything about the SLO belongs in the referenced
  document. An inline item never carries `$ref`. `spec/v2/schema.json`'s
  `Ref` refuses other keys and both inline forms refuse `$ref` (`NotRef`);
  negative fixtures n105-n108. A manifest with keys beside a `$ref` no longer
  validates.

### Added (v2-draft)
- **Addendum A2: incident context** (OPENSRM-INCIDENT-CONTEXT-ADDENDUM-v2.md,
  opensrm-tko8.8), an informative draft. It defines the context item, its
  kinds and the fixed rules that resolve them from a manifest when an alert
  fires. No schema or normative change.
- **`spec.outcomes`** (OPENSRM-CORE-v2.md §3.2, opensrm-xktw.2). Optional:
  what a service's decisions are worth, for estimating an incident's cost.
  Negative fixtures n120-n136.
- **A refused key says what to do instead** (opensrm-78tj). Every key
  `spec/v2/schema.json` refuses by name now has a description written for the
  manifest's author, including the five that were set to `false` and had none.
  A validator's error for those five now names the key, not the object that
  holds it. What validates is unchanged. `spec/v2/validate.sh` checks that
  each refused key is described.
- **An empty `judgment_threshold` counts as declaring it**
  (OPENSRM-CORE-v2.md §3.1, opensrm-78tj), so it is rejected on any type but
  `ai-gate`, as an empty `judgment_slo` is. The schema already did this; the
  spec now says so. Negative fixtures n138-n139.
- **Rejection reasons are checked** (opensrm-vquh). `spec/v2/validate.sh`
  compares why each negative fixture is rejected with
  `tests/invalid/expected-errors.txt`, and runs in CI.
- **`opensrm.nthlayer.io/latency-threshold` annotation** (OPENSRM-CORE-v2.md
  §4.2.1, opensrm-8jpp). An OpenSLO latency SLO declares its bound as a
  Duration greater than zero in this annotation, which also declares the SLO
  a latency SLO. Implementations MUST NOT read the bound from `displayName`
  or `objectives[].target`. `spec/v2/schema.json` checks the value on inline
  SLOs (`LatencyThreshold`); negative fixtures n100-n104. The example
  latency SLOs carry it.

### Added — BREAKING for `ai-gate` conformance (v2-draft)
- **Addendum A1: telemetry binding and decision telemetry errata**
  (`OPENSRM-TELEMETRY-ADDENDUM-v2.md`, opensrm-ln7w). One decision-telemetry
  vocabulary: the application-emitted `nthlayer.decision`, `nthlayer.reversal`
  and `nthlayer.outcome` events, with `gen_ai.evaluation.result` for grader
  evaluations only. Admissibility classes (authoritative, corroborating,
  grader) govern which signals may feed judgment SLOs; provider spans never
  count. Calibration uses authoritative outcomes only. OpenSRM-defined
  Prometheus series use the `nthlayer_` prefix. Judgment SLOs count
  decisions, not events; the latest outcome is in effect; an escalation's
  human resolution is an `nthlayer.outcome` on it. Provider-specific bindings
  live in provider profiles (`profiles/`), the first being Claude Platform.
  **Breaking:** the `nthlayer.decision` event becomes a MUST for instrumented
  `ai-gate` services (core §13 had a MAY), and core §5.5.6 E3 now makes a
  judgment SLO with no decision records *not evaluable*.
- **A1 log-record carriage** (§4.0 rules L1–L4, opensrm-pdx7, opensrm-pq4c). Each
  `nthlayer.` event is one OpenTelemetry log record whose `EventName` is the
  event name, with no `Body`, every field an attribute, severity `INFO` (9)
  carrying no meaning, and `Timestamp` set to the event's own time.
  **Breaking:** a record named only by the deprecated `event.name` attribute,
  with no log record `EventName`, is no longer an `nthlayer.` event.
- **A1 well-formed counting** (§4.6 W1–W4, C1, §4.4; A1-draft.4,
  opensrm-pq4c). **Breaking** for consumers:
  - An empty `EventName` counts as absent, and the L1 report of records with
    an `nthlayer.` or `gen_ai.evaluation.result` name in `event.name` and no
    or a different `EventName` is a MUST. A grader evaluation is identified
    by `EventName` only.
  - Only well-formed records are counted (every Required attribute present
    and valid); the rest are reported. A decision with a missing or invalid
    Conditionally required attribute leaves the samples that need it (W4).
  - C1 keeps the fullest timed copy of a decision.
  - Neither `ObservedTimestamp` nor receipt time stands in for a
    `Timestamp`, grader evaluations included. An untimed evaluation audits
    no decision, and an untimed outcome is never in effect (L4).
  - An `opensrm.audit` evaluation with an absent or out-of-vocabulary label
    is excluded like one with no verdict (§4.4).
- **Schema:** `instrumentation.required_traces[].emitted_by`
  (`application` | `provider`), optional and additive.

### Changed — BREAKING (v2-draft)
- **A judgment SLO listed in a manifest belongs to that manifest's service**
  (core §5.1, §4.4, §13; opensrm-2027). Each `judgment_slo` item is an inline
  spec or a `$ref` to a standalone `kind: JudgmentSLO` document, not an
  embedded document. An inline item's `service` is now optional and defaults
  to the manifest's `spec.service.name`, after template expansion, so a
  template can carry judgment SLOs for every service that extends it. A
  standalone document still requires `spec.service`; the schema now says so
  (negative fixture n94), and `service` is never empty (n95, n96).
  **Breaking:** an implementation MUST reject a manifest whose inline item or
  `$ref`'d document names another service, compared as exact strings with
  `spec.service.name`, a comparison the schema cannot make. The examples
  follow: `02-high-confidence-failure` and `03-audit-sampling` name the
  manifests that reference them
  (`payment-service`, `refund-approver`), and the judgment SLO template and
  negative fixtures n13, n17 and n19 use inline items with no `service`.
- **A `segments` threshold names the rate it compares** (opensrm-7zpz).
  `metric` is now required: `reversal_rate`, `high_confidence_failure`,
  `outcomes` or `escalation` (the escalation rate), each defined as for the
  judgment SLO of that name; `audit_sampling` is excluded because it
  measures sampling, not performance. The
  rate's parameters come with it: `measurement.window` (population window,
  default `30d`), `measurement.source` (required for `reversal_rate`),
  `measurement.confidence_threshold` (required for
  `high_confidence_failure`) and `outcome_signal` (`source`, `window`;
  required for `outcomes`). Previously an entry named neither a rate nor a
  window, so no two implementations had to evaluate it alike.

  ```yaml
  judgment_threshold:
    - type: segments
      metric: reversal_rate
      measurement: { source: lineage }
      segment_dimension: customer_tier
      segment_values: [enterprise, smb, consumer]
      bounds: { maximum_variance_from_overall: 0.05 }
  ```
- **Judgment threshold entries are closed**, as are their `measurement`,
  `probe` and `outcome_signal` objects (opensrm-7zpz). A key the type does not define is now a
  validation error; before, a misplaced `window:` or a misspelled
  `frequncy:` validated and was silently ignored.
- **Judgment error magnitudes are no longer SLOs** (decision 3c, opensrm-l33e).
  `segments`, `stability` and `calibration` leave `judgment_slo`, and
  `audit_sampling`'s `audit_backlog_maximum_age` leaves its target. All four
  move to the new `spec.judgment_threshold` list, which also gains
  `feedback_latency`. A breach is the measured value exceeding a declared bound;
  there is no error budget and no complement.

  Before:

  ```yaml
  judgment_slo:
    - judgment_type: calibration
      measurement: { bins: 10, window: 30d, method: brier_score }
      target: { maximum_brier_score: 0.05 }
  ```

  After:

  ```yaml
  judgment_threshold:
    - type: calibration
      measurement: { bins: 10, window: 30d }
      bounds: { maximum_brier_score: 0.05 }
  ```

  `target` becomes `bounds`, with the same field names, except that the backlog
  bound is `bounds.maximum_age` under `type: audit_backlog`. `measurement.method`
  is removed: declare either calibration bound, or both, and each is evaluated.
  `judgment_threshold` is inline-only and, like `judgment_slo`, only permitted on
  an `ai-gate` service.

### Fixed (v2-draft)
- **`examples/slos/payment-latency-p99.yaml` exists** (opensrm-xiy0). The
  `template.overrides.slo` append in `template-extension.yaml`, also printed
  in core §9 and AUTHORING §4.8, named a file that did not exist.

### Changed
- Standardized `apiVersion` to `opensrm/v1` across spec, schema, and all examples (previously `opensrm.io/v1` in spec and `srm/v1` in schema/examples)
- Moved `judgment-slo-spec.md` to `spec/v1/judgment-slos.md` as canonical location
- Merged README drafts into single README.md with ecosystem overview

### Added
- Service Types field (`spec.type`) with values: `api`, `worker`, `stream`, `ai-gate`
- AI Gate support for AI-powered decision systems
- Judgment SLOs for AI gates:
  - `reversal_rate` - measures how often AI decisions are overridden
  - `high_confidence_failure` - measures failure rate of high-confidence decisions
  - `calibration` - measures whether confidence scores predict actual accuracy (ECE)
  - `feedback_latency` - measures time until decision quality can be assessed
- Instrumentation section for AI gate telemetry configuration
- Duration format now supports weeks (`w` suffix)
- Three new AI gate example manifests:
  - `ai-gate-minimal.reliability.yaml` - minimal AI gate configuration
  - `ai-gate-full.reliability.yaml` - complete AI gate with all judgment SLOs
  - `ai-gate-security-scanner.reliability.yaml` - security-focused AI gate

## [1.0.0-draft] - 2026-01-23

### Added
- Initial draft specification
- Core manifest structure (`apiVersion`, `kind`, `metadata`, `spec`)
- Metadata section with `name`, `team`, `tier`, `description`, `labels`, `annotations`
- SLO definitions: availability, latency, error_rate, throughput
- OpenSLO reference support
- Custom SLO types
- Dependencies section with criticality markers
- Ownership section with escalation and runbook links
- Observability section: metrics, dashboards, alerts, tracing
- Deployment section: environments, gates, rollback
- Extension points via annotations and `x-` prefixed custom gates
- JSON Schema for validation
- Example manifests

[Unreleased]: https://github.com/rsionnach/opensrm/compare/v1.0.0-draft...HEAD
[1.0.0-draft]: https://github.com/rsionnach/opensrm/releases/tag/v1.0.0-draft
