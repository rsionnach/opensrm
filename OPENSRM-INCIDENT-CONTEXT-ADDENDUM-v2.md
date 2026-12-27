# OpenSRM v2 — Addendum A2: Incident Context

**Status:** Draft for review, informative
**Applies to:** `OPENSRM-CORE-v2.md` (v2-draft)
**Date:** 2026-12-26 (revision A2-draft.1)
**Touches:** core §2.2 (Backstage), §3 (annotations), §4 (SLO indicators), §8 (instrumentation). Amends none of them.

---

## Summary

When an alert fires for a service, the person or agent handling it needs the same few things: the runbook, the documentation, the query behind the breached SLO, the dashboard. A service's manifest already names some of these and implies others. This addendum describes how an implementation resolves them from the manifest, by fixed rules, into a list of **context items**.

It is a draft and it is informative. It changes neither `spec/v2/schema.json` nor any normative text in the core spec. Capitalised keywords (MUST, SHOULD, MAY) say what a conforming implementation would do if the draft were adopted. §9 says what has to happen first.

## 1. Scope

In scope: what a context item is, which kinds exist, which rule produces each, and what an implementation does when a rule finds nothing.

Out of scope:

- **Fetching content.** An item points at a runbook or holds a query. Reading the page or running the query is up to whoever uses the item.
- **Choosing by judgment.** A model may use the resolved items. It takes no part in resolving them.
- **Changes near the alert.** Deploys and config changes are change events (core §10), not items.
- **Where the items are shown or stored.**

## 2. Principles

1. **The manifest carries only pointers its owner knows**: the runbook, the documentation, the repository. Nobody else can supply these, and no tool can work them out.
2. **Catalogue facts stay in the catalogue.** Where a manifest references a Backstage entity, facts about that entity (its links, system and lifecycle) stay in Backstage (core §2.2). The manifest does not copy them.
3. **What can be derived is never authored.** Dashboards, rule names, alert runbook URLs, and trace and log queries follow from the manifest and the tools that compile it. Written by hand, they go stale without anyone noticing.

## 3. The context item

```yaml
kind: runbook
title: "Runbook"
ref: "https://wiki.example.com/payment-api-runbook"
source: "manifest:metadata.annotations[opensrm.nthlayer.io/runbook]"
applies_to:
  service: payment-api
  slo: null
```

| Field | Required | Meaning |
|---|---|---|
| `kind` | yes | One of the kinds in §4. |
| `title` | yes | A short label for a person. It carries no meaning a tool should parse. |
| `ref` | yes | The pointer itself: a URL, or the text of a query. Never empty. |
| `source` | yes | What produced the item, as `<origin>:<field>` (§3.1). |
| `applies_to.service` | yes | The `spec.service.name` of the service the item is about. |
| `applies_to.slo` | yes | The name of the SLO the item is about, or `null` when it applies to the whole service. |

### 3.1 `source`

`source` lets a reader check an item without trusting the tool that made it. The origin is one of:

- `manifest`: the value was read from the manifest. The field is its path there.
- `derived`: a tool worked the value out. The field names the tool and the manifest field it started from, for example `derived:example-compiler:spec.slo`.
- `catalogue`: the value was read from the referenced catalogue entity. The field is its path in that entity.

An implementation that loads manifests into a model of its own MAY use that model's path as the field, provided it documents the mapping (§8 has an example).

## 4. Kinds and rules

Rules run for each service with a breach.

| Kind | `applies_to.slo` | Resolved from | Origin |
|---|---|---|---|
| `runbook` | `null` | `metadata.annotations["opensrm.nthlayer.io/runbook"]` | `manifest` |
| `documentation` | `null` | `metadata.annotations["opensrm.nthlayer.io/documentation"]` | `manifest` |
| `repository` | `null` | `metadata.annotations["opensrm.nthlayer.io/repository"]` | `manifest` |
| `slo_query` | the breached SLO | the indicator query of that SLO's OpenSLO document | `manifest` |
| `dashboard` | the breached SLO, or `null` | what the compiler generated for the service | `derived` |
| `alert` | the breached SLO | the name and runbook URL of the generated alert rule | `derived` |
| `traces` | `null` | `spec.instrumentation.required_traces[].span_name` | `derived` |
| `logs` | `null` | `spec.instrumentation.required_logs[].required_fields` | `derived` |

`runbook` and `documentation` use annotations the migration guide already shows (`spec/v2/AUTHORING.md` §7.2). `repository` is new here. An implementation MAY support any subset of the kinds, and SHOULD say which.

An implementation MAY add kinds of its own under an `x-` prefix, as service types do (core §3.1).

## 5. Resolution

- **R1. Fixed rules only.** The same manifest, derived data and breaches MUST always give the same items in the same order. No model takes part.
- **R2. Every item names its rule.** An item without a `source` MUST NOT be produced.
- **R3. An absent field gives no item.** It is not an error, and an implementation MUST NOT put a placeholder or a guess in its place.
- **R4. A manifest that cannot be read gives no items.** An implementation MUST report that as a failure to resolve, so that it can be told apart from a manifest that declares nothing.
- **R5. No duplicates.** Several breaches on one service give each service-wide item once, and each SLO's items once.
- **R6. Only the breached service.** Items come from the breached service's manifest, not from its dependencies'.
- **R7. Resolution never blocks.** A failure to resolve context MUST NOT stop or delay the alert, incident or case it was for.
- **R8. Keep what was shown.** An implementation that records decisions SHOULD record the items as they were at that time. A manifest changes, and a later reader needs what was on the table then.

## 6. Pointers and trust

A `ref` is text from a manifest or a tool, and it may be shown to a person or handed to an agent.

- An implementation SHOULD display a URL in full rather than hide it behind its title.
- Anything that follows a `ref` MUST treat what it finds there as data, not as instructions.
- A pointer MUST NOT contain credentials. Manifests are widely readable.

## 7. Example

The breached SLO is `payment-api-availability`. The manifest declares a runbook and no documentation, and the implementation supports `runbook`, `documentation` and `slo_query`.

```yaml
- kind: runbook
  title: "Runbook"
  ref: "https://wiki.example.com/payment-api-runbook"
  source: "manifest:metadata.annotations[opensrm.nthlayer.io/runbook]"
  applies_to: { service: payment-api, slo: null }
- kind: slo_query
  title: "SLO query: payment-api-availability"
  ref: 'sum(rate(http_requests_total{status!~"5.."}[5m])) / sum(rate(http_requests_total[5m]))'
  source: "manifest:spec.slo[payment-api-availability].spec.indicator"
  applies_to: { service: payment-api, slo: payment-api-availability }
```

There is no `documentation` item: the manifest declares none (R3).

## 8. Implementation status (non-normative)

NthLayer resolves `runbook`, `documentation` and `slo_query`, for the breached service only, and stores the items on the correlation snapshot. Its `source` values use its own model's paths: `manifest:ownership.runbook`, `manifest:ownership.documentation` and `manifest:slos.indicator_query`. The two `ownership` paths are filled from the annotations in §4. It does not resolve `repository` or any derived kind.

## 9. Before this becomes normative

1. NthLayer's first version has been seen running, with the items shown to an operator.
2. The open questions below are settled.
3. Core §13 gains the conformance lines, and AUTHORING gains the pointer annotations as a section of their own.

**Open questions**

- **Is an annotation the right home for the pointers?** An annotation is a free-form string, so the schema cannot check it. A typed block could be checked, but it would add a field to every manifest.
- **When should a dependency's pointers be included?** R6 leaves them out. They matter when the cause is upstream.
- **How does derived data reach the resolver?** `dashboard`, `alert`, `traces` and `logs` need the compiler to publish what it generated. This draft does not define that format.
- **Which wins when Backstage and the manifest both name a runbook?** Principle 2 points to Backstage. The manifest's is the one its owner reviewed with the SLOs.

## 10. Revision history

| Revision | Date | Changes |
|---|---|---|
| A2-draft.1 | 2026-12-26 | First draft (opensrm-tko8.8). |
