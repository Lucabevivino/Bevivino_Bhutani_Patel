# RASD Revision Report — v1.0 → v2.0

This report records the findings of a full consistency review of RASD v1.0 and the
corrective actions taken for v2.0. Findings are grouped into four areas: wrong references,
repetitions, inconsistencies, and weak or incomplete content. Each item states the problem
and its resolution; where the point belongs to a later document, the action is explicitly
deferred to the Design Document.

## 1. Wrong references

- **§1.A.1 (Project Goals)** states that goals are traced to functional requirements and use
  cases "in Section 3.B," without naming the subsections. Those elements actually appear in
  **§3.B.6 / §3.B.7**. → Point directly to §3.B.6 and §3.B.7.
- **§1.E (Reference Documents)** and **§7 (References)** duplicate the reference list and
  disagree: §1.E includes the Software Engineering 2 course slides, while §7 omits them.
  → Consolidate into a single list (keep §1.E and have §7 reference it).

## 2. Repetitions

- **§3.B.7 (Requirements Mapping):** tables 3.13 and 3.14 repeat the non-functional
  requirements. → Merge them so each requirement ID appears in a single table.
- **Numerical non-functional targets** (e.g. <2 s, <1 s, ≤3 s) are restated both in §1.A.1
  (G3/G4) and in §2.A.1 (scenarios). → Define each target once as a PR requirement and
  reference it from both places.
- **Data categories** ("telemetry, location, timing, intervals, pit stops, weather,
  race-control") recur in §1.B, §1.B.1, §1.B.2, §2.B (PF-1), §3.B.1 (Table 3.1), §3.B.3
  (UC1) and §3.B.6 (FR1). → Adopt a single canonical list and reference it from the other
  sections.
- **§2.C.1 (Stakeholder Profiles)** describes five stakeholders, but Table 2.1 lists only
  four; the two descriptions also overlap. → Align the prose and Table 2.1 on the same set.
- **§2.D (Assumptions):** DOM-1 and A-1 appear to cover the same ground. → Verify and either
  merge them or state the distinction explicitly.

## 3. Inconsistencies

- **Data categories:** the Alloy `DataCategory` enum has 6 items, whereas the prose treats
  "timing" and "intervals" as two separate categories (7 in total). → Align the enum and the
  canonical list on the same categories.
- **`connState`:** §2.A.2 describes 2 states (Connected, Isolated), while Figure 2.3(A)
  shows 3 (UpdatingFilter, Buffering, Closed). → Reconcile the two into a single state
  machine.
- **§2.A.2 (Domain Model & Class Diagram):**
  - The `priorityOnly` flag on `FilterSpecs` has no associated use case. → Add a use case or
    remove the flag.
  - **Subscription cardinality:** the class diagram allows 0..many subscriptions per
    consumer, while Alloy declares `sub: lone Subscription`. → Pick one cardinality and use
    it in both models.
  - **`RaceControlEvent`:** the class diagram treats it as a track-wide record (0..1 toward
    Car), while Alloy permits car-specific race-control events (`carRef: lone Car`). → Pick
    one interpretation.
- **§3.E (Software System Attributes)** is a flat bullet list with no numbering. → Number the
  attributes so requirements can reference them.
- **Alloy version naming:** §4.A says "Alloy 6", while §4.C.1 says "Alloy Analyzer v6.2.0"
  with the Sat4j solver. → State the version once (Alloy Analyzer 6.2.0, Sat4j) and reuse it.

## 4. Weak or incomplete content

- **Alloy execution evidence:** §4 reports assertion results in a table but does not show the
  underlying analyzer run (command output or exported worlds) beyond the single instance
  graph. → Add the analyzer execution evidence required by the assignment.
- **Tautological Alloy assertions:** all five `assert` statements follow directly from facts
  already declared, so each check passes trivially and verifies nothing new. → Encode the
  weaker system rules as facts and move the safety properties into independent assertions (or
  add assertions the facts do not already force).
- **§1.D (Revision History):** the placeholder "Student 1" has been replaced with the actual
  team names. *(resolved)*
- **§6 (Generative AI Disclosure)** is incomplete:
  - §6.A (Tools Utilized) mixes an AI tool (Google Gemini) with non-AI tools
    (PlantUML, Matplotlib) and omits **Claude Code**, used for the revision pass and
    consistency checks. → Separate AI from non-AI tools and name Claude Code.
  - §6.B (Usage Description) should record the actual prompts and techniques (e.g. generating
    a revision report listing wrong references, repetitions, inconsistencies and weak
    content, followed by human triage) and how each output was verified and integrated.
- **PR-6** imposes "first results ≤ 3 s" as an absolute limit, but the assignment explicitly
  allows complex telemetry analyses to take longer. → Qualify PR-6 to exempt complex
  analyses.
- **§2.A.2:** several domain-model fields are introduced but not referenced by any
  requirement or use case (`receivedAt`, `sourceProvider`, `priorityOnly`). → Trace each
  field to a requirement or remove it.
- **§3.B (Table 3.1):** car locations are given in three coordinates (x, y, z). Cars move on
  the circuit plane, so elevation is not a meaningful location coordinate. → Model location
  with the coordinates the data actually provides (x, y).
- **§3.A.3 (Software Interfaces):** mentions "a Time-Series Database" and "a Relational
  Metadata Database" without naming products or interface semantics. → Acceptable at the
  RASD level; carry the concrete choices to the DD.
- **§3.A.2 (Hardware Interfaces):** should state concrete requirements (browser versions,
  minimum resolution for the dark-mode dashboard). → Add them.
- **§3.A.4 (Communication Interfaces):** the detail is thin. → Acceptable to defer to the DD,
  but a little more here would strengthen the "unambiguous" claim.
- **Logical-data model:** The retention/partitioning/indexing model is
  currently scattered across §3.C (PR-5) and the Alloy model. → Fold the retention target into
  §3.C / PR-5 and note the concrete logical-data model as deferred to the DD. Should discuss to add or not a specific sections for the data model requirements?
- **Requirements ranking:** IEEE 830 lists "ranked for importance and/or stability" as a
  property of a good SRS. → Tag each PR target as critical / important / desirable.

## Carried forward to the DD

The concrete technology choices behind §3.A.3 (database products and interface semantics),
§3.A.4 (communication protocol detail) and the logical-database model are recorded here and
carried forward to the Design Document.
