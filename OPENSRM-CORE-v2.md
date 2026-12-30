# OpenSRM — Open Service Reliability Manifest — v2-draft

**Status:** Draft for implementation
**Supersedes:** OpenSRM v1 (dev.to article, February 2026)
**Date:** 2026-08-25

---

## Delta Summary

OpenSRM v1 was specified as a self-contained format with its own SLO syntax, ownership model, contract references, and dependency notation. v2 repositions OpenSRM as a **composition of established CNCF-adjacent standards with a narrow original contribution**: the judgment SLO framework and the reliability-contract semantics.

What this changes:

| v1 (standalone) | v2 (composed) | Rationale |
|---|---|---|
| Bespoke classical SLO syntax | **OpenSLO v1 documents** embedded or referenced | OpenSLO is the existing standard; paralleling it was a mistake |
| Bespoke ownership model | **Backstage entity compatibility** via alignment with kinds and annotations | Existing Backstage catalogues can adopt OpenSRM incrementally |
| Bespoke contract references | **OpenAPI 3.1 / AsyncAPI 3.x references** | Contracts are APIs and events; reuse the existing specs |
| Bespoke change-event schema | **CloudEvents v1.0 envelope** with OTel semantic conventions on payload | CNCF-graduated, battle-tested |
| Proposed `gen_ai.decision.*` OTel conventions | **Emit decision records as `nthlayer.decision` events ([Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md))**, use the shipped `gen_ai.evaluation.result` for grader evaluations, and propose `gen_ai.decision.*` upstream | Contribute rather than fork; keep OpenSRM-defined names out of `gen_ai.*` until upstream accepts them |
| Bespoke SLI query syntax | **OpenSLO indicator semantics** with PromQL as a supported query language | Existing standards already specify this correctly |
| Policy semantics implicit | **Rego-evaluable** where relevant (see RBAC extension) | Same substrate as RBAC extension |
| Runtime workload needs out of scope | **Score compatibility noted** as complementary pattern | Score describes workload needs, OpenSRM describes reliability contracts |

What stays original:

- The **judgment SLO framework** (reversal rate, high-confidence failure, audit sampling, outcomes, escalation, segments, stability, calibration) — this is the novel contribution and nobody else owns it
- The **reliability contract** as a first-class cross-service promise
- The **dependency-with-expected-guarantees** relationship model
- The **template inheritance** mechanism for scaling manifest authorship

The positioning shift from "OpenSRM is a new spec" to "OpenSRM composes existing specs with a focused original contribution" is deliberate. It makes adoption easier, reduces the bar for CNCF Sandbox submission, and is more honest about where the novelty actually lies.

---

## 1. Introduction

OpenSRM (Open Service Reliability Manifest) is a specification for declaring a service's reliability as code. A manifest captures the service's identity and ownership, its reliability targets (classical SLOs and, for AI-inflected services, judgment SLOs), its external reliability contracts, its dependencies with expected guarantees, and the instrumentation required to observe those guarantees.

OpenSRM is designed as a **composition layer** over existing CNCF-adjacent standards rather than a replacement for them. It borrows entity semantics from Backstage, SLO semantics from OpenSLO, event semantics from CloudEvents and OpenTelemetry, API contract references from OpenAPI and AsyncAPI, and policy-evaluable preconditions (for the authorisation extension) from Rego.

The original contributions are:

1. **Judgment SLOs** — reliability targets specifically shaped for services that make consequential decisions (human-consequential classifications, credit decisions, content moderation, safety gates, and especially AI agent decisions). Classical SLOs measure whether the service is up and fast; judgment SLOs measure whether its decisions are sound.
2. **Reliability contracts** — first-class declarations of what reliability a service promises to its callers, separate from its own internal SLOs, with explicit semantics for what happens when the contract is broken.
3. **Dependencies with expected guarantees** — a service declares not just that it depends on another service, but what reliability it expects from that dependency. When expectations diverge from reality, this is a correlation signal.
4. **Template inheritance** — an ergonomic mechanism for scaling manifest authorship across tens or hundreds of services in an organisation.

## 2. Relationship to Other Standards

Before specifying OpenSRM, it's useful to map its relationship to adjacent standards clearly. OpenSRM composes these; it does not replace them.

### 2.1 OpenSLO

**Role:** Classical SLOs (availability, latency, error rate, throughput).
**Integration:** An OpenSRM manifest either embeds `kind: SLO` documents inline or references external OpenSLO documents by URI. OpenSRM's `slo` block is syntactically an OpenSLO v1 document list.

### 2.2 Backstage

**Role:** Entity model (Component, API, System, Domain, Resource, Group, User).
**Integration:** OpenSRM manifests live alongside Backstage catalogues. A Backstage `Component` entity can reference an OpenSRM manifest via an annotation (`opensrm.nthlayer.io/manifest`). An OpenSRM manifest can reference Backstage entities for ownership (`owner: group:default/sre-team`). Where both are present, ownership lives in Backstage and reliability intent lives in OpenSRM.

### 2.3 OpenAPI 3.1 and AsyncAPI 3.x

**Role:** API and event contracts.
**Integration:** An OpenSRM `contracts` block references existing OpenAPI/AsyncAPI documents and overlays reliability expectations on specific operations (`operationId` for OpenAPI, channel/operation for AsyncAPI).

### 2.4 CloudEvents and OpenTelemetry

**Role:** Event envelope and decision telemetry.
**Integration:** OpenSRM's change events, decision records, and telemetry emissions use CloudEvents v1.0 envelopes with OTel semantic convention attributes on the payload. Decision, reversal and outcome records are the `nthlayer.decision`, `nthlayer.reversal` and `nthlayer.outcome` events ([Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4); grader evaluations use the upstream `gen_ai.evaluation.result` event. The `gen_ai.decision.*`, `gen_ai.reversal.*` and `gen_ai.outcome.*` forms are proposed upstream.

### 2.5 Score

**Role:** Workload runtime needs (images, resources, infrastructure dependencies).
**Integration:** Complementary. Score describes *what the service needs to run*; OpenSRM describes *what reliability it promises and expects*. A service can have both a `score.yaml` and an OpenSRM manifest; they don't overlap.

### 2.6 Rego

**Role:** Policy evaluation (for the RBAC extension and for precondition checks).
**Integration:** See RBAC extension v1.1. Not part of OpenSRM core, but OpenSRM's extensions build on Rego.

## 3. Manifest Structure

An OpenSRM manifest is a YAML document with the following top-level shape:

```yaml
apiVersion: opensrm.nthlayer.io/v2
kind: ServiceManifest
metadata:
  name: payment-service
  namespace: default
  annotations:
    # Optional Backstage entity reference
    backstage.io/component-ref: "component:default/payment-service"
  labels:
    domain: payments
    tier: critical
spec:
  # Ownership — references Backstage entities where possible
  owner:
    group: "group:default/sre-payments"
    escalation: "group:default/sre-on-call"
    technical_contact: "user:default/jane.doe"

  # Service identity
  service:
    name: payment-service
    type: ai-gate                                  # Required — see §3.1
    description: "Processes payment authorisation and capture for consumer transactions"

  # Classical SLOs — OpenSLO v1 documents
  slo:
    - $ref: "./slos/payment-availability.yaml"    # External reference
    - <inline OpenSLO document>                    # Or inline

  # Judgment SLOs — OpenSRM's original contribution (see §5)
  judgment_slo:
    - <see §5 for full schema>

  judgment_threshold:                           # §5.5 — bounds on error magnitudes (inline only)
    - <see §5.5 for full schema>

  # Reliability contracts — what this service promises to callers (see §6)
  contracts:
    - <see §6>

  # Dependencies with expected guarantees (see §7)
  dependencies:
    - <see §7>

  # Instrumentation requirements (see §8)
  instrumentation:
    <see §8>

  # What the service's decisions are worth (see §3.2)
  outcomes:
    <see §3.2>

  # Optional template references (see §9)
  template:
    extends: "template:default/payment-services-base"
```

In `owner`, `group` and `escalation` MUST be `group:` references. `technical_contact` MAY be any entity reference, usually a `user:`.

The manifest uses Backstage's `apiVersion/kind/metadata/spec` envelope shape. This is deliberate: any Backstage catalogue can treat OpenSRM manifests as additional entity kinds with no parsing infrastructure changes.

### 3.1 Service types

`spec.service.type` records the service's operational pattern. It is **required**.

An implementation MUST accept these six values:

| Type | Meaning |
|---|---|
| `api` | Synchronously called; callers depend on a latency and availability promise |
| `worker` | Processes queued work; nothing calls it synchronously |
| `stream` | Consumes an event stream; measured on lag and throughput |
| `ai-gate` | Makes decisions whose quality is measurable — the judgment SLO archetype |
| `batch` | Runs on a schedule; measured on completion and freshness |
| `database` | Stateful store; measured on query latency and replication |

`ai-gate` denotes decision-making, not AI implementation. A service qualifies because its output is a consequential classification, decision, or action whose quality can be measured — whether that output comes from a model, a rule engine, or a human approver (§5). A purely rule-based or human-in-the-loop approval service that wants judgment SLOs declares `type: ai-gate`.

An implementation MAY define additional types under the reserved `x-` prefix, matching `^x-[a-z][a-z0-9-]*$`. Implementations MUST NOT define additional bare types — a type that is neither one of the six nor `x-` prefixed MUST be rejected. This keeps an implementation-specific type valid under OpenSRM without OpenSRM adopting it.

Type-conditional validation, restoring the v1 rule:

- A manifest whose `spec.service.type` is not `ai-gate` MUST NOT declare `spec.judgment_slo`. Judgment SLOs measure decision quality and are only meaningful for a service that makes decisions. The key itself is what is forbidden: an empty `spec.judgment_slo: []` counts as declaring it and MUST be rejected. A tool that emits empty collections by default MUST omit the key on a non-`ai-gate` manifest. The rule follows the judgment SLO rather than the file it lives in: a standalone `kind: JudgmentSLO` document MUST NOT name a non-`ai-gate` service in its `spec.service`, and an implementation that resolves standalone judgment SLOs against the catalogue MUST enforce this at load time. Schema validation alone cannot — the two documents are validated separately, and neither can see the other.
- The same holds for `spec.judgment_threshold` (§5.5): a manifest whose `spec.service.type` is not `ai-gate`, an `x-` type included, MUST NOT declare it, and an empty `spec.judgment_threshold: []` counts as declaring it and MUST be rejected.
- An `ai-gate` service MAY declare judgment SLOs but is not required to. A service may adopt the type before its judgment SLOs are authored.
- The restriction is to `ai-gate` alone, not to decision services generally: an `x-` type MUST NOT declare judgment SLOs either. An implementation whose decision services want them declares `ai-gate` — which, per the paragraph above, is about what the service does and not how it is built.

`type` is not inheritable. A `ServiceManifestTemplate` MUST NOT declare `spec.service.type`, and an extending manifest MUST declare its own. Were a template permitted one, a template typed `ai-gate` carrying judgment SLOs and a manifest typed `worker` extending it would both validate alone, and the resolved manifest's verdict would depend on whose value an implementation kept — the same two files accepted by one conformant implementation and rejected by another.

`name` is not inheritable either. A `ServiceManifestTemplate` MUST NOT declare `spec.service.name`, and an extending manifest MUST declare its own; an implementation MUST NOT fall back to `metadata.name`. The name identifies one service, and a template's would give every manifest extending it the same one.

Because template resolution happens at load time rather than during schema validation, a template carrying `judgment_slo` or `judgment_threshold` could otherwise supply them to a manifest of any type. An implementation MUST therefore revalidate the fully resolved manifest, after template expansion, against the same rules (§9, §13).

### 3.2 Outcomes

`spec.outcomes` is optional. It declares what the service's decisions are worth, so that an implementation can estimate what an incident cost.

```yaml
outcomes:
  decision_value:
    correct: 2.4
    currency: EUR
    false_positive: { cost: 35, category: friction }
    false_negative: { cost: 180, category: financial_loss }
  revenue:
    attribution: direct
    signal: payment_revenue_total
  volume:
    estimated_daily_decisions: 40000
    peak_multiplier: 3
```

- `decision_value` is REQUIRED when the block is present, including in a manifest whose template declares one, with `correct` (the average value of one correct decision) and `currency` (an ISO 4217 alphabetic code). `false_positive` and `false_negative` are optional; each has a `cost` of zero or more and an optional `category`: `financial_loss`, `friction`, `compliance`, `reputational` or `operational`.
- `revenue` is optional: `attribution` (`direct`, `indirect` or `supporting`) and `signal`, the backend-neutral identifier of the signal that measures it.
- `volume` is optional: `estimated_daily_decisions` and `peak_multiplier` (default 1), both zero or more. It is a fallback. An implementation MUST prefer an observed decision count where it has one.

Where the manifest declares no failure cost for a kind of wrong decision, an implementation MUST report that cost as unknown, not as zero. The block is distinct from the `outcomes` judgment SLO type (§5.2.4).

## 4. Classical SLOs (via OpenSLO)

### 4.1 Embedded or referenced

The `slo` block is a list of OpenSLO v1 `kind: SLO` documents. They can be inline or referenced externally:

```yaml
slo:
  - $ref: "./slos/payment-availability.yaml"
  - apiVersion: openslo/v1
    kind: SLO
    metadata:
      name: payment-latency-p99
      annotations:
        opensrm.nthlayer.io/latency-threshold: "500ms"
    spec:
      service: payment-service
      indicator:
        metadata:
          name: latency-p99
        spec:
          ratioMetric:
            counter: true
            total:
              metricSource:
                type: Prometheus
                spec:
                  query: 'rate(http_requests_total{service="payment-service"}[5m])'
            good:
              metricSource:
                type: Prometheus
                spec:
                  query: 'rate(http_request_duration_seconds_bucket{service="payment-service",le="0.5"}[5m])'
      objectives:
        - displayName: "99% under 500ms"
          target: 0.99
```

A `$ref` item carries no key other than `$ref`. Everything about the SLO, its §4.2.1 annotation included, is written in the referenced document; an implementation MUST reject a `$ref` item with any other key, rather than ignore it or merge it into the document. Likewise an inline item never carries `$ref`. The schema checks both.

### 4.2 Extension via annotations

OpenSLO explicitly permits extensions in specific subtrees. OpenSRM extends OpenSLO through:

- `metadata.annotations.opensrm.nthlayer.io/*` for OpenSRM-specific metadata (e.g., contract links, judgment-SLO cross-references, latency bounds (§4.2.1))
- Free-form fields inside `indicator.spec.*` subtrees that OpenSLO sanctions
- Sibling `kind: JudgmentSLO` documents (see §5) for things that don't fit OpenSLO at all

#### 4.2.1 `opensrm.nthlayer.io/latency-threshold`

A latency SLO counts a request as good when it finishes within a bound. OpenSLO has no field for that bound on a ratio SLO: `objectives[].target` is the share of good requests, not the bound, and `displayName` is prose. A latency SLO therefore declares its bound in this annotation:

```yaml
metadata:
  name: checkout-latency-p99
  annotations:
    opensrm.nthlayer.io/latency-threshold: "300ms"
```

- The value MUST be a Duration (`^[0-9]+(ms|s|m|h|d|w)$`, as everywhere in this spec) and MUST be greater than zero: a zero bound counts no request as good.
- The annotation declares that the SLO measures latency. An implementation MUST treat an SLO that carries it as a latency SLO, whatever its name or indicator would otherwise suggest. The annotation alone is sufficient: no other condition need hold.
- An implementation MUST NOT read the bound from `displayName` or from `objectives[].target`. Without the annotation, the SLO declares no bound; an implementation that needs one MUST say which it used.
- When the SLO carries its own good query, the bound is also written in that query (for example `le="0.3"`), and the two SHOULD agree. This spec does not require an implementation to compare them.

`spec/v2/schema.json` checks the value on an inline SLO. It does not open a `$ref`'d OpenSLO document, so an implementation MUST check the value when it loads one.

This is the pattern Sumo Logic's slogen has used for log-query fields and multi-burn-rate alerts. OpenSRM follows the same playbook.

### 4.3 Compiler requirements

OpenSRM is a specification. It does not prescribe a compiler. However, any OpenSRM compiler SHOULD produce observability artifacts that correctly implement the declared reliability targets. For classical SLOs expressed as OpenSLO documents, this means generating recording and alerting rules that correctly implement multi-window multi-burn-rate alerting as described in Google's SRE methodology.

A compliant compiler must preserve semantic equivalence between the manifest's declared SLOs and the generated artifacts. Compilers may target different observability backends (Prometheus, Mimir, Thanos, Cortex, or others) and may implement generation through different strategies (direct translation, delegation to an external tool, or a compilation pipeline). These are implementation choices outside the scope of this specification.

**Reference implementation.** nthlayer-generate is the reference compiler for the NthLayer ecosystem. Its implementation, its dependencies, and its output formats are documented separately. Conformance to OpenSRM does not require using nthlayer-generate; any compiler producing semantically equivalent artifacts conforms.

### 4.4 Validation requirements

A compliant OpenSRM implementation MUST validate manifests at load time. The specific validations required:

- **OpenSLO conformance.** Embedded and referenced `kind: SLO` documents must conform to the OpenSLO v1 schema.
- **PromQL syntactic validity.** Where an SLO's indicator references a PromQL query, the query must parse successfully.
- **Cross-reference resolution.** Services referenced in dependencies must exist in the catalogue; contract references must resolve; template references must resolve; owner references must be valid (against Backstage where integrated, or against the local catalogue otherwise).
- **JSON Schema conformance.** The manifest as a whole must conform to the OpenSRM JSON Schema (§16).
- **Judgment SLO ownership.** Every judgment SLO a manifest lists, inline or by `$ref`, must belong to the manifest's service (§5.1).

Invalid manifests MUST fail at validation time rather than producing partial or unsafe outputs.

The specific libraries and tools used to implement these validations are an implementation concern, not a specification concern.

## 5. Judgment SLOs (OpenSRM's original contribution)

Judgment SLOs measure whether a service's decisions are sound. They apply to any service making consequential classifications, decisions, or actions — including AI agents, ML classifiers, rule-based decision systems, and human-in-the-loop approval services.

The framework is the **primary original contribution of OpenSRM**. Nobody else specifies this.

### 5.1 Kind

Judgment SLOs use a sibling kind to OpenSLO:

```yaml
apiVersion: opensrm.nthlayer.io/v2
kind: JudgmentSLO
metadata:
  name: triage-agent-reversal-rate
  namespace: default
spec:
  service: triage-agent
  judgment_type: reversal_rate  # see §5.2
  # ... type-specific fields
```

A service manifest lists its judgment SLOs in its `judgment_slo` block, each item in one of two forms: the judgment SLO's `spec` written inline, without the document envelope, or a `$ref` to a standalone `kind: JudgmentSLO` document. As in §4.1, a `$ref` item carries no key other than `$ref` and an inline item never carries `$ref`; an implementation MUST reject an item that breaks either rule.

**Ownership.** A judgment SLO belongs to exactly one service. A standalone document names it in `spec.service`, which is required there. A judgment SLO listed in a manifest's `judgment_slo` block belongs to that manifest's service, its `spec.service.name` after template expansion (§9):

- An inline item MAY omit `service`, and then belongs to the manifest's service. An inline item that sets `service` MUST name the manifest's service.
- A `$ref` item's document MUST name the manifest's service in its `spec.service`.
- Either form: an implementation MUST reject a manifest in which a judgment SLO names a service other than the manifest's.

A judgment SLO names the manifest's service when its `service` is the same string as the manifest's `spec.service.name`, compared exactly: it is a service name, not an entity reference, and no case folding or trimming applies. An empty `service` does not count as omitted; the schema rejects it. Schema validation cannot check the comparison, because it cannot compare one value with another or follow a `$ref`.

A standalone document that an implementation reaches both through a manifest's `$ref` and by resolving the catalogue (§3.1) is one judgment SLO, not two.

Omitting `service` is how a template carries a judgment SLO for every manifest that extends it. A `$ref`'d document names one service, so a template that references one can only be extended by that service's manifest.

### 5.2 Judgment SLO types

Five types are specified as the core vocabulary. Organisations can define additional types under their own `apiVersion`; conformant implementations MUST support the five standard types and MAY support additional types.

#### 5.2.1 Reversal rate

Tracks how often a decision is reversed (by a human, by the same service on reconsideration, or by downstream feedback).

```yaml
spec:
  service: triage-agent
  judgment_type: reversal_rate
  measurement:
    window: 7d
    source: lineage                    # lineage | calibration_sample | downstream_signal
  target:
    maximum_reversal_rate: 0.05        # 5% of decisions reversed is tolerable
  breach_actions:
    - notify: "group:default/sre-payments"
    - create_case: { priority: P2 }
```

#### 5.2.2 High-confidence failure rate

Tracks how often decisions the service expressed high confidence in turn out wrong. This is often a sharper signal than overall accuracy because high-confidence failures indicate calibration problems.

```yaml
spec:
  service: payment-service
  judgment_type: high_confidence_failure
  measurement:
    confidence_threshold: 0.9
    window: 30d
  target:
    maximum_failure_rate: 0.02         # 2% of high-confidence decisions wrong
```

#### 5.2.3 Audit sampling

Specifies sampling rates for human audit of decisions, with stratification by confidence, segment, or decision type.

```yaml
spec:
  service: refund-approver
  judgment_type: audit_sampling
  sampling:
    overall_rate: 0.01
    stratified:
      - segment: "high_stakes"
        rate: 0.1
      - segment: "low_confidence"
        rate: 0.25
  target:
    audit_completion_rate: 0.95
```

The audit backlog bound is a judgment threshold (§5.5, `type: audit_backlog`), not part of this target.

#### 5.2.4 Outcomes

Tracks whether decisions produced intended outcomes, where outcomes are resolvable via downstream signals.

```yaml
spec:
  service: remediation-agent
  judgment_type: outcomes
  outcome_signal:
    source: <consumer-defined>         # e.g. a retrospective-analysis consumer
    window: 1h                         # how long after decision to wait for outcome
  target:
    desired_outcome_rate: 0.9          # 90% of decisions produced desired outcome
```

#### 5.2.5 Escalation

Tracks how often decisions escalate to human review, and whether escalations resolve correctly.

```yaml
spec:
  service: triage-agent
  judgment_type: escalation
  target:
    maximum_escalation_rate: 0.15      # no more than 15% of decisions escalate
    escalation_human_agreement_rate: 0.8  # humans agree with escalation 80% of the time
```

An escalation's human resolution is the `nthlayer.outcome` of the escalate decision ([Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4.6 C6): `correct` when the escalation was warranted. `escalation_human_agreement_rate` is the share of escalate decisions whose outcome in effect is `correct` or `incorrect` that are `correct`.

### 5.3 Statistical requirements

Judgment SLO and threshold evaluation relies on established statistical methods, not bespoke formulas. A conformant implementation MUST compute:

- **Calibration metrics** (§5.5.3) using accepted methods such as Brier score or expected calibration error, binned over the specified measurement window
- **Confidence intervals** around reversal-rate and outcome-rate estimates, with interval width appropriate to the sample size
- **Segment-variance statistics** (§5.5.1) for `segments` judgment thresholds, using hypothesis tests appropriate to the segment distribution (reported with the §5.5.1 outcome; does not decide the breach)
- **Cohort retention analysis** for reversal rate and outcomes, tracking decisions from emission through resolution

The wire formats for judgment-SLO inputs are the four events of [Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4. `gen_ai.evaluation.result` carries grader evaluations only.

The specific mathematical libraries used to implement these computations are an implementation concern.

### 5.4 Breach actions

Judgment-SLO breaches produce structured events that consumers (observability platforms, incident-management systems, authorisation systems) can react to. The breach-action declaration is:

```yaml
breach_actions:
  - notify: <recipient>                # notification to an operator or team
  - create_case:                       # case for human attention in a consumer UI
      priority: P0|P1|P2|P3
      template: <template_ref>
  - reduce_autonomy:                   # for services making autonomous decisions
      agent: <agent_id>
      new_autonomy_level: <level>
  - action_request:                    # automatic remediation request
      action_id: <action>
      parameters: {...}
```

How these actions are dispatched — which consumer handles which action type, what the notification mechanism is, how cases are rendered — is a consumer concern, not an OpenSRM concern. The spec describes what the manifest *declares*; consumers decide what to *do* with the declaration.

### 5.5 Judgment thresholds

Some measures of decision quality are not SLOs. A segment variance, a drift bound, a calibration error, an audit backlog age and a feedback delay are *error magnitudes*: they have no population of good events, no complement and no error budget. In every standard surveyed they would be monitored metrics with thresholds. OpenSRM declares them under `spec.judgment_threshold`, an inline list on an `ai-gate` ServiceManifest, or a ServiceManifestTemplate it extends. The resolved `judgment_threshold` list is the template's entries followed by the manifest's entries — a manifest cannot remove a threshold its template declares; `overrides.judgment_threshold` may append entries but MUST NOT remove or replace a template's entries — and the ai-gate requirement applies to the resolved manifest. Each entry names a `type` and a closed `bounds` object. The entry itself is closed, and so are its `measurement`, `probe` and `outcome_signal` objects: a key its type does not define is an error, never a silently ignored field (opensrm-7zpz). Thresholds do not declare `breach_actions` in this version of the spec. A threshold entry MUST NOT carry `service`, `target` or `judgment_type`: the service is the enclosing manifest's, the value is `bounds`, and the discriminator is `type`. `segment_dimension` and each `segment_values` entry MUST be non-empty. A manifest MAY declare several entries of the same `type` (for example `segments` on two dimensions). How an implementation evaluates thresholds is defined in §5.5.6. (Decision 3c, opensrm-l33e.)

#### 5.5.1 Segments

Tracks that measured performance does not vary beyond the declared bound across meaningful segments (customer tiers, geographies, request types). A service with 95% accuracy overall but 60% accuracy on a specific segment has a segment problem that overall SLOs hide. `maximum_variance_from_overall` is the largest permitted absolute difference between any listed segment's rate (the rate `metric` names, below) and the overall rate (`0.05` = five percentage points): a segment's rate may sit at most that far from the overall rate, above or below, so a segment doing better than overall by more than the bound also breaches (§5.5.6 E1), because the bound caps spread. The breach is decided on the measured difference (the point estimate); the hypothesis tests §5.3 requires for segment variance are reported as confidence alongside it and do not decide the breach.

`metric` names the rate compared: `reversal_rate` (§5.2.1), `high_confidence_failure` (§5.2.2), `outcomes` (§5.2.4) or `escalation` (§5.2.5), with the definition that judgment SLO type gives it. For `escalation` that rate is the escalation rate, the fraction of decisions escalated to human review (the rate `maximum_escalation_rate` bounds); the human agreement rate among escalations is not a segments metric in this version of the spec. `audit_sampling` is not a segments metric: it measures how decisions are sampled, not how they perform. A metric whose judgment SLO form takes a parameter takes it here too:

- `measurement.window` — any metric; the population window, over which the rate is measured for each listed segment and for the overall population alike. Default `30d`; it MUST be greater than zero, since an empty population window could never be evaluated. Unlike the judgment SLO forms, which require `measurement.window`, a segments entry may omit it: the comparison is between segments within one window, so a shared default loses nothing.
- `measurement.source` — required for `reversal_rate`; not allowed with any other metric.
- `measurement.confidence_threshold` — required for `high_confidence_failure`; not allowed with any other metric.
- `outcome_signal` (`source`, `window`) — required for `outcomes`, with the same meaning as the outcomes judgment SLO's; not allowed with any other metric. Its `window` is how long to wait for a decision's outcome, not the population window. The `outcomes` rate counts only decisions in `measurement.window` whose `outcome_signal.window` has elapsed; a decision still awaiting its outcome is in neither the numerator nor the denominator.

One entry compares one rate; a manifest that needs several rates to hold evenly declares an entry for each. (opensrm-7zpz)

```yaml
judgment_threshold:
  - type: segments
    metric: reversal_rate
    measurement:
      source: lineage
      window: 7d          # optional; default 30d
    segment_dimension: customer_tier
    segment_values: [enterprise, smb, consumer]
    bounds:
      maximum_variance_from_overall: 0.05
```

#### 5.5.2 Stability

Tracks that the service produces consistent decisions for equivalent inputs over time. A service whose decisions drift with model updates, prompt changes, or upstream data changes has a stability problem.

```yaml
judgment_threshold:
  - type: stability
    probe:
      frozen_input_set: "s3://probes/credit-decision-2026q1.jsonl"
      frequency: daily
    bounds:
      maximum_drift: 0.02
```

#### 5.5.3 Calibration

Tracks that expressed confidence matches actual accuracy. If the service says it's 80% confident, does it get 80% of those decisions right?

```yaml
judgment_threshold:
  - type: calibration
    measurement:
      bins: 10
      window: 30d
    bounds:
      maximum_brier_score: 0.05
```

Declare either bound or both; each declared bound is evaluated.

#### 5.5.4 Audit backlog

The age of the oldest unaudited sample; a stale backlog means the audit sample is no longer representative. When every sampled decision has been audited the backlog is empty: its age is zero and it is within bounds. The outcome is *not evaluable* (§5.5.6 E3) only when no decision has been sampled yet.

```yaml
judgment_threshold:
  - type: audit_backlog
    bounds:
      maximum_age: 24h
```

#### 5.5.5 Feedback latency

How long until ground truth arrives for a decision; it bounds how quickly any judgment SLO can notice a regression. The p50 and p90 are computed over the decisions whose ground truth arrived in the last 30 days (a rolling window anchored on arrival; decisions still awaiting ground truth are not counted); a manifest cannot change that window in this version of the spec.

Ground truth *arrives* at the time it was determined, carried as the `Timestamp` of its `nthlayer.outcome` event ([Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4.3, T1–T3), not at the time the event was emitted or received.

```yaml
judgment_threshold:
  - type: feedback_latency
    bounds:
      maximum_p50: 1h
      maximum_p90: 24h
```

#### 5.5.6 Evaluation

The rules below apply to every threshold type, and E3 also to judgment SLOs; the type-specific rules in §5.5.1–§5.5.5 refine these; a type-specific rule may narrow a rule here (as §5.5.4 narrows E3 for an empty backlog) but never contradicts one, and where it narrows, it applies.

1. **E1 Breach.** A breach is a measured value strictly exceeding a declared bound; a value equal to the bound is within bounds. Every declared bound of every entry is evaluated, each entry independently, and a breach of any one bound of any entry is a breach.
2. **E2 Units.** Duration bounds are compared after normalising both values to a common unit.
3. **E3 Not evaluable.** When a bound cannot be measured — no decisions, a listed segment with no decisions (for `metric: outcomes`, none whose outcome window has elapsed), or no ground truth arriving in a `feedback_latency` window — its outcome is *not evaluable*: not a breach, and an implementation MUST report it rather than treat it as within bounds. The outcome is decided per bound and, for `segments`, per listed segment. The form of the report is implementation-defined. E3 applies equally to a judgment SLO (§5.2): one whose service has no decision records in its window is *not evaluable*, and an implementation MUST report it rather than treat it as within objective. Provider-emitted telemetry is not a decision record ([Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §3).
4. **E4 Precedence.** Where outcomes are combined — across bounds, across the listed segments of one entry, or across entries — a breach takes precedence over not evaluable, which takes precedence over within bounds.

## 6. Reliability Contracts (OpenSRM's original contribution)

A reliability contract is a first-class cross-service promise. A service declares what reliability it offers to its callers; its callers declare what they expect from it (in the `dependencies` block, §7). When these converge, the system is healthy. When they diverge, an OpenSRM consumer can surface the divergence as a correlation signal.

### 6.1 Shape

```yaml
contracts:
  - name: payment-authorisation-api
    # What API this contract applies to
    api_ref:
      openapi: "./api/payment-api.yaml"
      operation_id: "authorise"
    # What reliability we promise
    promise:
      availability: 0.999
      latency_p99: 500ms
      throughput: 10000rps
    # Conditions under which the promise applies
    conditions:
      - "Callers authenticate with valid API key"
      - "Request body conforms to OpenAPI schema"
    # What happens when the contract breaks
    breach_semantics:
      consumer_notification: "webhook:https://..."
      compensation:
        description: "Free retries for affected requests"
      sla_credits:
        enabled: true
        calculation_ref: "./sla-credits.yaml"
    # Who owns the contract
    contract_owner: "group:default/payments-platform"
```

### 6.2 Contract evaluation

An OpenSRM consumer that evaluates contracts at runtime should:

- Read the contract's `promise` (e.g., "availability 99.9%")
- Compute the actual reliability from the underlying SLO indicator
- Compare: if actual < promised for the measurement window, emit a `contract_breach` event
- Trigger `breach_semantics` (notify consumer, record for SLA credits, open a case)

The specific implementation — which component evaluates, what polling cadence is used, what event format is emitted — is a consumer concern. The spec defines the declaration, not the evaluator.

### 6.3 Relationship to classical SLOs

Contracts reference classical SLOs but aren't the same thing. A classical SLO is an internal reliability target; a contract is an external promise. A service might have an internal availability SLO of 99.95% (the target for internal operations) and a contract with customers promising 99.9% (the externally-promised level). The gap is the service's own error budget for internal issues that don't surface externally.

Contracts are always tied to a specific API operation (OpenAPI or AsyncAPI), not to the service as a whole. A payment service might have a high-reliability contract on its `authorise` operation and a lower-reliability contract on its `list_historical_transactions` operation.

### 6.4 Contract references

Contracts can be referenced by ID across the ecosystem:

```yaml
contract_ref: "contract:payments/payment-authorisation-api"
```

Dependencies (§7) use these references to declare expected guarantees.

## 7. Dependencies with Expected Guarantees (OpenSRM's original contribution)

The `dependencies` block declares that this service depends on other services and what reliability it expects from them.

```yaml
dependencies:
  - service: "component:default/fraud-detection"
    contract_ref: "contract:fraud/fraud-check-api"
    expected_availability: 0.995
    expected_latency_p99: 100ms
    fallback:
      type: "graceful_degradation"
      description: "Proceed with reduced fraud confidence if fraud-detection unavailable"
```

`service` is a `component:` or a `resource:` entity reference. A dependency has no `type` and no `criticality`: the reference kind carries the first, and `fallback` (§7.3) replaces the second.

### 7.1 Expectation divergence

When observed reliability of a dependency diverges from its declared contract or from the caller's expectations, this is a correlation signal. An OpenSRM consumer that performs correlation analysis should flag at least:

- **Expectations below contract**: caller expects less than dependency promises — probably fine, but worth surfacing (you might be getting lucky)
- **Expectations above contract**: caller expects more than dependency promises — architectural issue, the caller is exposed
- **Contract breach**: dependency isn't meeting its promise — the caller is at risk
- **Runtime divergence**: observed reliability doesn't match declared contract — something has changed

### 7.2 Topology drift

Dependencies declared in the manifest form the **declared topology**. The **observed topology** comes from runtime observation (for example, from OTel servicegraph connector metrics). Drift between these is a correlation signal:

- **Declared but not observed**: manifest says we depend on X, but no traffic is seen
- **Observed but not declared**: traffic flows to Y, but manifest doesn't mention it

Both are candidates for surfacing by a correlation-capable consumer. Declared-but-not-observed might mean dead code; observed-but-not-declared might mean undocumented dependencies creating risk.

### 7.3 Fallback declarations

Fallback declarations document what the service does when a dependency fails. This is both useful documentation (for humans) and usable by correlation engines to reason about blast radius.

## 8. Instrumentation Requirements

The `instrumentation` block declares what observability the service must emit for the manifest's SLOs and judgment SLOs to be computable.

```yaml
instrumentation:
  required_metrics:
    - name: http_requests_total
      type: counter
      labels: [method, path, status]
    - name: http_request_duration_seconds
      type: histogram
      labels: [method, path]
  required_traces:
    - span_name: "payment.authorise"
      required_attributes: [payment.amount, payment.currency, customer.id]
  required_logs:
    - format: structured
      required_fields: [timestamp, level, service, trace_id]
  required_events:
    # For judgment-SLO-bearing services
    - type: "io.nthlayer.decision.v1"
      schema_ref: "nthlayer.decision"  # Addendum A1 §4.1
```

This serves two purposes. First, it's a checklist for service owners ("here's what you need to emit for your SLOs to work"). Second, it's verifiable — CI can check that the service actually emits the declared instrumentation.

## 9. Template Inheritance

For organisations with many services, writing a full manifest per service is tedious. Templates let you extract common patterns:

```yaml
# templates/payment-services-base.yaml
apiVersion: opensrm.nthlayer.io/v2
kind: ServiceManifestTemplate
metadata:
  name: payment-services-base
spec:
  slo:
    - $ref: "./slos/baseline-availability.yaml"
  contracts: []
  instrumentation:
    required_metrics: [...]
```

A manifest can extend a template:

```yaml
apiVersion: opensrm.nthlayer.io/v2
kind: ServiceManifest
metadata:
  name: payment-service
spec:
  template:
    extends: "template:default/payment-services-base"
    overrides:
      slo:
        - append: ["./slos/payment-latency-p99.yaml"]
```

Template resolution happens at load time and produces a fully-expanded manifest. Templates themselves may not have templates (one level of inheritance) to avoid unbounded resolution complexity.

## 10. Change Events

OpenSRM manifests change. When they do, a conformant implementation MUST emit a change event so downstream consumers can react.

### 10.1 Format

Change events use **CloudEvents v1.0 envelope** with OpenSRM-specific payload:

```json
{
  "specversion": "1.0",
  "type": "io.nthlayer.opensrm.manifest.changed.v1",
  "source": "urn:opensrm:catalogue:production",
  "id": "01ARZ3NDEKTSV4RRFFQ69G5FAV",
  "time": "2026-04-19T09:32:15Z",
  "datacontenttype": "application/json",
  "subject": "component:default/payment-service",

  "data": {
    "manifest_cid_before": "bafyrei...old",
    "manifest_cid_after": "bafyrei...new",
    "change_type": "slo_modified | judgment_slo_added | dependency_changed | ...",
    "changed_by": "user:default/jane.doe",
    "commit_ref": "git:abc123..."
  }
}
```

### 10.2 Consumers

Any OpenSRM consumer that holds manifest-derived state needs to react to change events. Typical reactions:

- **SLO evaluation consumers** — reload SLO targets when manifest changes
- **Judgment-SLO evaluation consumers** — reload judgment-SLO targets
- **Authorisation consumers** — reload action declarations and preconditions
- **Correlation consumers** — reload topology

The specific components handling these reactions depend on the deployment. The spec requires only that change events are emitted; how they are consumed is out of scope.

### 10.3 Propagation

How change events are propagated from producer to consumers is a deployment concern. Common patterns include polling a shared store, subscribing to a message bus, or consuming a webhook feed. The spec requires only that the events conform to §10.1; the transport is unspecified.

## 11. Semantic Conventions (for telemetry)

OpenSRM-instrumented services emit telemetry following OpenTelemetry semantic conventions. The specific conventions:

### 11.1 Classical SLO telemetry

Standard OTel conventions apply. HTTP services use `http.*` attributes; RPC services use `rpc.*`; messaging uses `messaging.*`. No OpenSRM-specific extensions.

### 11.2 Judgment SLO telemetry

Superseded by [Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md). Decision, reversal and outcome records, and grader evaluations, are the events of its §4; their provenance rules are its §5. The example this section carried is withdrawn: `gen_ai.system` is no longer in the upstream registry (use `gen_ai.provider.name`), `gen_ai.response.id` is the provider's completion id, not a CID, and `gen_ai.evaluation.score.value` is an evaluator's score, not a decision's confidence.

### 11.3 Proposed decision-specific conventions

Superseded by [Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4.0 (namespace rule) and §4.1. The attributes this section proposed fold in as follows: `nthlayer.decision.type` keeps its name with the §4.1 meaning (the class of decision, not the option chosen); `nthlayer.decision.reversible` and `nthlayer.decision.autonomous` keep their names; `nthlayer.decision.reversal_of` is retired in favour of the `nthlayer.reversal` event, whose `nthlayer.reversal.decision_id` carries the link.

## 12. Migration from v1

Organisations running OpenSRM v1:

1. **Move classical SLOs to OpenSLO documents.** v1 SLO syntax maps 1:1 to OpenSLO v1. A migration tool produces OpenSLO documents from v1 manifests.
2. **Adopt Backstage entity references if Backstage is deployed.** Otherwise the v1 ownership model continues to work via `owner:` strings.
3. **Move API contract references to OpenAPI/AsyncAPI documents.** v1 bespoke contract references need to be rewritten.
4. **Retain judgment SLOs unchanged.** The judgment SLO framework is OpenSRM's original contribution; v2 formalises what v1 described informally.
5. **Adopt CloudEvents envelopes for change events.** If v1 emitted custom change events, they move under the CloudEvents envelope.
6. **Move `spec.type` to `spec.service.type`.** v1's service type moves onto the identity block and stays required, with the same six values `spec/v1/schema.json` already enumerates — v1's prose tabulated only four of them (`spec/v1/specification.md` §3.1). The field did not disappear in v2; it moved.

   It is not, however, a pure relocation. v1's prose marked `spec.type` a MUST, but the shipped `spec/v1/schema.json` left it optional, and v1 manifests exist that omit it. A migration tool must therefore prompt for the type, or apply a documented default, whenever the source manifest has none — the v2 field is required and has no fallback.

   On a `ServiceManifestTemplate`, delete `spec.type` outright rather than relocating it — templates MUST NOT declare a type (§3.1), so a mechanical relocation produces a document the schema rejects.

   Delete the old locations as you go. A manifest carrying both `spec.type` and `spec.service.type`, or carrying a `metadata.labels.type` alongside it, validates — the schema does not police either — and leaves two discriminators with no precedence rule between them. Implementations that read a label to recover the type before this field existed must be migrated to `spec.service.type` rather than left to disagree with it.

## 13. Conformance

An OpenSRM v2 implementation MUST:

- Parse manifests conforming to the JSON Schema in §16
- Validate embedded and referenced OpenSLO documents against the OpenSLO v1 schema
- Validate PromQL queries referenced in SLI definitions for syntactic correctness
- Resolve cross-references (dependencies, contracts, templates, owners) and fail load on unresolvable references
- Generate change events as CloudEvents v1.0 envelopes when manifests change
- Support template resolution (§9)
- Revalidate the fully resolved manifest after template expansion, so type-conditional rules (§3.1) cannot be bypassed by a template
- Enforce the same type-conditional rules on standalone `kind: JudgmentSLO` documents when binding them to the service each names, so the rules cannot be bypassed by moving a judgment SLO into a second file
- Bind every judgment SLO a manifest lists, inline or by `$ref`, to that manifest's service after template expansion, and reject a manifest in which one names another service (§5.1)
- Reject a `slo` or `judgment_slo` item that carries `$ref` beside any other key (§4.1, §5.1)
- Reject a manifest that declares no `spec.service.name` of its own, whatever its template or `metadata.name` says (§3.1)
- Where it estimates the cost of an incident, prefer an observed decision count to `outcomes.volume`, and report an undeclared failure cost as unknown (§3.2)
- Where it evaluates judgment thresholds, support all five threshold types (§5.5)
- Where it evaluates judgment thresholds, evaluate every declared bound of every entry, treating a measured value that strictly exceeds a bound as a breach and a value equal to it as within bounds (§5.5.6 E1)
- Where it evaluates judgment thresholds, compare Duration bounds after normalising both values to a common unit (§5.5.6 E2)
- Where it evaluates judgment thresholds or judgment SLOs, report a bound that cannot be measured, and a judgment SLO whose service has no decision records, as not evaluable (§5.5.6 E3)
- Where it evaluates judgment thresholds, combine outcomes by the precedence in §5.5.6 E4

An implementation SHOULD:

- Validate dependency and contract references against the resolved catalogue
- Emit the [Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) §4 events for decisions, reversals and outcomes, and `gen_ai.evaluation.result` for grader evaluations
- Integrate with a Backstage catalogue where one is deployed
- Produce observability artifacts (recording rules, alerting rules, dashboards) that preserve semantic equivalence with the declared SLOs

An implementation MAY:

- Extend judgment SLO types beyond the five standards under its own `apiVersion`
- Add custom annotations under reserved namespaces
- Target any observability backend capable of representing the declared SLOs

The specific libraries, parsers, validators, and generation tools used to meet these conformance requirements are an implementation concern. The spec describes *what* must be true; it does not prescribe *how*.

## 14. Positioning for CNCF Sandbox

Because OpenSRM v2 composes existing CNCF-adjacent standards with a narrow original contribution, the CNCF Sandbox submission is cleaner than a standalone spec would be:

- Builds on **OpenSLO** (incubating) — extending rather than replacing
- Aligns with **Backstage** (incubating) — complementary entity model
- Adopts **CloudEvents** (graduated) and **OpenTelemetry** (graduated) semantic conventions
- Uses **Rego/OPA** (graduated) for policy evaluation in the extension layer
- Complementary to **Score** (incubating) — different concern

The submission narrative is "OpenSRM is the missing composition layer between existing reliability standards, with an original contribution (judgment SLOs) for the AI-inflected services that none of the existing standards cover." This is easier to argue for than a standalone spec.

## 15. Open Questions

- **Judgment SLO type extensibility.** The five standard types may not cover all real-world needs. Should there be a formal extension mechanism (new types registered with a TC), or should organisations just use custom `apiVersion` values?
- **Contract breach credits.** The `sla_credits` block references an external calculation document. Is that enough, or should OpenSRM specify a contract-breach credit semantics?
- **Template composition.** One level of template inheritance is simple; some organisations may want more. Is the single-level limit acceptable?
- **Multi-cluster manifests.** A service deployed to multiple clusters/regions may have different reliability characteristics per cluster. Does the manifest model need to extend for this, or do we just recommend per-cluster manifests?

## 16. References

**This specification's machine-readable schema.** The JSON Schema (draft-07)
that validates OpenSRM v2 manifests — referenced by §4.4 and §13 — lives at
[`spec/v2/schema.json`](spec/v2/schema.json). See
[`spec/v2/README.md`](spec/v2/README.md) for what it validates, worked example
manifests (one per judgment-SLO type), and how to run validation.

### 16.1 Normative

Specifications this document composes with or depends on:

- OpenSLO v1: https://openslo.com/
- Backstage entity model: https://backstage.io/docs/features/software-catalog/descriptor-format/
- CloudEvents v1.0: https://cloudevents.io/
- OpenAPI 3.1: https://spec.openapis.org/oas/v3.1.0
- AsyncAPI 3.x: https://www.asyncapi.com/docs/reference/specification/v3.0.0
- OpenTelemetry GenAI semantic conventions: https://github.com/open-telemetry/semantic-conventions-genai (the conventions moved out of the core semantic-conventions repository; the former URL is a redirect notice)
- RFC 2119: Key words for use in RFCs

### 16.2 Informative

Adjacent specifications relevant to OpenSRM's positioning:

- Score: https://score.dev/
- OpenSRM RBAC Extension v1.1 (authorisation layer)

### 16.3 Non-normative implementation notes

The OpenSRM specification does not prescribe specific tooling. Readers looking for existing OSS projects that may be useful when building an OpenSRM implementation — SLO rule generators, PromQL parsers, OpenSLO validators, policy engines, capability-token libraries — should consult the companion "OSS Delegation Strategy" document published separately by the NthLayer reference-implementation team. That document is explicitly not part of this specification.

## 17. Revision History

| Version | Date | Changes |
|---------|------|---------|
| 1 | 2026-02 | Initial standalone spec (dev.to article) |
| 2-draft | 2026-04-19 | Repositioned as composition of CNCF-adjacent standards with narrow original contribution (judgment SLOs, reliability contracts, dependencies-with-expected-guarantees). Classical SLOs now use OpenSLO v1 documents; ownership aligns with Backstage entity refs; contracts reference OpenAPI/AsyncAPI documents; change events use CloudEvents v1.0 envelopes; telemetry uses OTel `gen_ai.*` conventions. Implementation-specific references (particular compilers, libraries, or validators) removed from normative text per the specification/tooling separation principle. |
| 2-draft (A1 errata) | 2026-10-31 | [Addendum A1](OPENSRM-TELEMETRY-ADDENDUM-v2.md) errata applied: §2.4 and §5.3 name the A1 §4 events; §8 example `schema_ref: nthlayer.decision`; §11.2 and §11.3 superseded by A1; §13 SHOULD/MAY lists updated (the `nthlayer.decision.*` MAY becomes an A1 §10.2 MUST); §16.1 GenAI conventions URL. §5.5.6 E3 extended to judgment SLOs with no decision records; §5.5.5 defines ground-truth arrival as the outcome event's `Timestamp`; §5.2.5 defines the escalation resolution as an `nthlayer.outcome`. |
| 2-draft (judgment SLO ownership) | 2026-12-15 | §5.1: a manifest's `judgment_slo` items are inline specs or `$ref`s to standalone documents, not embedded documents; a judgment SLO listed in a manifest belongs to the manifest's service, and an inline item's `service` is optional (opensrm-2027). §4.4 and §13 require the check. |
| 2-draft (`$ref` items) | 2026-12-18 | §4.1, §5.1: a `$ref` item in `slo` or `judgment_slo` carries no other key, and an implementation rejects one that does; the schema's `Ref` now refuses other keys, and an inline item never carries `$ref` (opensrm-ku6i). §13 requires the check. |
| 2-draft (v2 schema rulings) | 2026-12-26 | §3.1: `spec.service.name` is not inheritable and has no fallback. New §3.2 `outcomes`. §3, §7: `owner.group` and `owner.escalation` are `group:` references, `dependencies[].service` is `component:` or `resource:`, and a dependency has no `type` or `criticality` (opensrm-xktw.2, opensrm-vquh). |
| 2-draft (empty `judgment_threshold`) | 2026-12-30 | §3.1: `judgment_threshold` follows the `judgment_slo` rule by name, and an empty list counts as declaring it (opensrm-78tj). The schema already refused both. |
