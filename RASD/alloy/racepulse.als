// ============================================================================
// RacePulse - Formal Analysis Model (Alloy 6, checked with Alloy Analyzer 6.2.0)
//
// Modeling discipline
// -------------------
//   * `fact` blocks encode the system *mechanism*: structural domain rules,
//     lifecycle rules, and step-local transition rules (what the platform is
//     built/permitted to do at each transition).
//   * `assert` blocks encode the *safety properties* we want to prove FOLLOW
//     from that mechanism. Each assertion is an inductive invariant: it is NOT
//     a literal restatement of any single fact, so a `check` that finds no
//     counterexample is a genuine verification (the property is derived from
//     the step-local facts by induction over time).
//   * `run` predicates demonstrate that the specification is satisfiable
//     (non-vacuous): the intended live/fault/suspension/multi-competition
//     traces are actually realizable.
//
// Covers:
//   1. Domain structure: Competitions, RacingSessions, Cars, Drivers, DataItems
//      (Telemetry, Location, LapTiming, PitStop, Weather, RaceControl)
//   2. Selective Subscriptions: Consumers (HumanUser / ExternalSystem) & Filters
//   3. Dynamic evolution: Session lifecycle (incl. Red-Flag Suspended),
//      ingestion, selective delivery, persistence, consumer fault isolation,
//      and multi-competition isolation (evolution)
// ============================================================================

abstract sig DataType {}
one sig TelemetryType, LocationType, LapTimingType, PitStopType, WeatherType, RaceControlType extends DataType {}

abstract sig Severity {}
one sig RoutineSeverity, CriticalSeverity extends Severity {}

abstract sig SessionStatus {}
one sig Scheduled, LiveActive, Suspended, Finished, Archived extends SessionStatus {}

abstract sig Bool {}
one sig True, False extends Bool {}

sig Competition {}

sig Driver {}

sig Car {
    assignedDriver: one Driver
}

sig RacingSession {
    competition: one Competition,
    participants: set Car,
    var status: one SessionStatus,
    var ingestedData: set DataItem
}

abstract sig DataItem {
    session: one RacingSession,
    kind: one DataType,
    severity: one Severity,
    relatedCar: lone Car,
    var persisted: one Bool
}

sig TelemetrySample extends DataItem {} {
    kind = TelemetryType
    severity = RoutineSeverity
    one relatedCar
}

sig LocationSample extends DataItem {} {
    kind = LocationType
    severity = RoutineSeverity
    one relatedCar
}

sig LapTimingRecord extends DataItem {} {
    kind = LapTimingType
    severity = RoutineSeverity
    one relatedCar
}

sig PitStop extends DataItem {} {
    kind = PitStopType
    severity = RoutineSeverity
    one relatedCar
}

sig WeatherSample extends DataItem {} {
    kind = WeatherType
    severity = RoutineSeverity
    no relatedCar
}

sig RaceControlEvent extends DataItem {} {
    kind = RaceControlType
    no relatedCar
}

abstract sig Consumer {
    var healthy: one Bool,
    var subscriptions: set Subscription,
    var receivedData: set DataItem
}

sig HumanUser extends Consumer {}
sig ExternalSystem extends Consumer {}

var sig Subscription {
    var subscriber: one Consumer,
    var targetSession: one RacingSession,
    var subscribedTypes: set DataType,
    var targetCars: set Car,       // empty means "all cars in targetSession"
    var active: one Bool
}

// ---------- [ STRUCTURAL & DOMAIN FACTS ] ----------

fact uniqueDriversPerSession {
    all s: RacingSession, disj c1, c2: s.participants |
        c1.assignedDriver != c2.assignedDriver
}

fact dataItemCarInSession {
    all d: DataItem |
        some d.relatedCar implies d.relatedCar in d.session.participants
}

fact criticalOnlyForRaceControl {
    all d: DataItem |
        d.severity = CriticalSeverity implies d in RaceControlEvent
}

fact subscriptionOwnerCoherence {
    always all sub: Subscription, c: Consumer |
        sub in c.subscriptions <=> sub.subscriber = c
}

fact subscriptionOwnerImmutable {
    always all sub: Subscription |
        (sub in Subscription and sub in Subscription') implies
            sub.subscriber' = sub.subscriber
}

fact nonEmptySubscriptionFilter {
    always all sub: Subscription |
        some sub.subscribedTypes
}

fact targetCarsBelongToSession {
    always all sub: Subscription |
        sub.targetCars in sub.targetSession.participants
}

// Subscriptions persist once created; "delete" (R8) is abstracted as
// deactivation (active = False). This keeps the ownership facts total over time.
fact subscriptionNeverDeleted {
    always all sub: Subscription | sub in Subscription'
}

// A subscription's filter spec (session, data types, car scope) is immutable;
// only the active flag changes over time (pause/resume). Editing a filter (R8
// "modify") is therefore modeled as creating a new Subscription.
fact subscriptionSpecImmutable {
    always all sub: Subscription |
        (sub in Subscription and sub in Subscription') implies (
            sub.targetSession' = sub.targetSession and
            sub.subscribedTypes' = sub.subscribedTypes and
            sub.targetCars' = sub.targetCars
        )
}

// ---------- [ INITIAL STATE ] ----------

fact init {
    // sessions start with no ingested data
    all s: RacingSession | no s.ingestedData
    // consumers start healthy and with nothing delivered yet
    all c: Consumer | (c.healthy = True and no c.receivedData)
    // nothing is durably persisted at time 0
    all d: DataItem | d.persisted = False
}

// ---------- [ LIFECYCLE & PERSISTENCE MECHANISM ] ----------

fact sessionLifecycleMonotonic {
    always all s: RacingSession |
        (s.status = Scheduled implies s.status' in (Scheduled + LiveActive)) and
        (s.status = LiveActive implies s.status' in (LiveActive + Suspended + Finished)) and
        (s.status = Suspended implies s.status' in (Suspended + LiveActive + Finished)) and
        (s.status = Finished implies s.status' in (Finished + Archived)) and
        (s.status = Archived implies s.status' = Archived)
}

fact ingestedDataMonotonic {
    always all s: RacingSession |
        s.ingestedData in s.ingestedData'
}

fact ingestionOnlyWhenLive {
    always all s: RacingSession, d: DataItem |
        (d in s.ingestedData' and d not in s.ingestedData) implies
            (s.status = LiveActive and d.session = s)
}

// Step-local persistence mechanism: a newly ingested item is durably persisted
// in the same transition that ingests it, and persisted items are never
// un-persisted (durability).
fact persistenceStep {
    always all s: RacingSession, d: DataItem |
        (d in s.ingestedData' and d not in s.ingestedData) implies
            d.persisted' = True
}

fact persistedDataNeverLost {
    always all d: DataItem |
        d.persisted = True implies d.persisted' = True
}

// ---------- [ SELECTIVE DELIVERY & FAULT ISOLATION MECHANISM ] ----------

// Static filter match (ignores the transient active flag): the item is of the
// right session, data type and car/driver scope for the subscription.
pred matchesFilterStatic[d: DataItem, sub: Subscription] {
    d.session = sub.targetSession
    d.kind in sub.subscribedTypes
    (no sub.targetCars or d.relatedCar in sub.targetCars or no d.relatedCar)
}

// Active filter match: a static match whose subscription is currently streaming.
pred matchesFilter[d: DataItem, sub: Subscription] {
    sub.active = True
    matchesFilterStatic[d, sub]
}

// Step-local selective delivery: a consumer only GAINS a data item if that item
// is ingested (in the same transition) and matches one of its active subscriptions.
fact selectiveDeliveryStep {
    always all c: Consumer, d: DataItem |
        (d in c.receivedData' and d not in c.receivedData) implies (
            d in d.session.ingestedData' and
            some sub: c.subscriptions | matchesFilter[d, sub]
        )
}

fact receivedDataMonotonic {
    always all c: Consumer |
        c.receivedData in c.receivedData'
}

fact unhealthyConsumerReceivesNothingNew {
    always all c: Consumer |
        c.healthy = False implies c.receivedData' = c.receivedData
}

// Priority-delivery mechanism: a critical race-control event that is ingested
// and matches a healthy consumer's subscription is delivered to that consumer
// in the same transition.
fact criticalEventPriorityDelivery {
    always all c: Consumer, d: RaceControlEvent |
        (
            c.healthy = True and
            d.severity = CriticalSeverity and
            d in d.session.ingestedData' and
            some sub: c.subscriptions | matchesFilter[d, sub]
        ) implies d in c.receivedData'
}

// ---------- [ ASSERTIONS - safety properties to verify ] ----------

// No silent data loss: every item ever ingested is durably persisted forever.
// (Derived from persistenceStep + persistedDataNeverLost + init by induction.)
assert noSilentDataLoss {
    always all s: RacingSession, d: s.ingestedData |
        always (d.persisted = True)
}

// Selective delivery soundness: a consumer never holds data from a wrong
// session, data type, or car scope. (The active flag is intentionally not
// required here: pausing a subscription does not retract already-delivered
// history. Derived from selectiveDeliveryStep + receivedDataMonotonic + init
// by induction.)
assert selectiveDeliverySoundness {
    always all c: Consumer, d: c.receivedData |
        some sub: c.subscriptions | matchesFilterStatic[d, sub]
}

// Consumer fault isolation: when one consumer is unhealthy and another is
// healthy, a freshly-ingested critical event still reaches the healthy
// subscriber and never leaks into the unhealthy one.
assert consumerFaultIsolation {
    always all c1, c2: Consumer, d: RaceControlEvent |
        (
            c1 != c2 and
            c1.healthy = False and
            c2.healthy = True and
            d.severity = CriticalSeverity and
            d in d.session.ingestedData' and
            d not in c1.receivedData and
            some sub: c2.subscriptions | matchesFilter[d, sub]
        ) implies (d in c2.receivedData' and d not in c1.receivedData')
}

// Session lifecycle integrity: an archived session is terminal, and no data is
// ingested while a session is not live.
assert sessionLifecycleIntegrity {
    always all s: RacingSession |
        (s.status = Archived implies always (s.status = Archived)) and
        (s.status in (Scheduled + Suspended + Archived) implies s.ingestedData' = s.ingestedData)
}

// Multi-competition isolation: data delivered to a consumer always belongs to
// the same competition as the target session of its subscription.
assert multiCompetitionIsolation {
    always all c: Consumer, d: c.receivedData |
        some sub: c.subscriptions |
            d.session.competition = sub.targetSession.competition
}

// ---------- [ SCENARIO PREDICATES ] ----------

pred racePulseLiveAndFaultScenario {
    one s: RacingSession |
    some disj c1: HumanUser, c2: ExternalSystem |
    some disj car1, car2: Car |
        s.status = Scheduled and
        no s.ingestedData and
        car1 in s.participants and
        car2 in s.participants and
        c1.healthy = True and
        c2.healthy = True and
        no c1.receivedData and
        no c2.receivedData and
        after (
            s.status = LiveActive and
            some sub1: c1.subscriptions | (
                sub1.active = True and
                sub1.targetSession = s and
                TelemetryType in sub1.subscribedTypes and
                RaceControlType in sub1.subscribedTypes and
                sub1.targetCars = car1
            ) and
            some sub2: c2.subscriptions | (
                sub2.active = True and
                sub2.targetSession = s and
                RaceControlType in sub2.subscribedTypes
            ) and
            after (
                some t1, t2: TelemetrySample, rc: RaceControlEvent |
                    t1.relatedCar = car1 and
                    t2.relatedCar = car2 and
                    rc.severity = CriticalSeverity and
                    (t1 + t2 + rc) in s.ingestedData and
                    t1 in c1.receivedData and
                    t2 not in c1.receivedData and
                    rc in c1.receivedData and
                    rc in c2.receivedData and
                after (
                    c1.healthy = False and
                    c2.healthy = True and
                    some rc2: RaceControlEvent |
                        rc2 != rc and
                        rc2.severity = CriticalSeverity and
                        rc2 in s.ingestedData and
                        rc2 in c2.receivedData and
                        rc2 not in c1.receivedData and
                    after (
                        s.status = Finished and
                        after (
                            s.status = Archived and
                            all d: s.ingestedData | d.persisted = True
                        )
                    )
                )
            )
        )
}

pred suspensionAndResumptionScenario {
    one s: RacingSession |
    some c: HumanUser |
        s.status = LiveActive and
        c.healthy = True and
        some sub: c.subscriptions | (
            sub.active = True and
            sub.targetSession = s and
            RaceControlType in sub.subscribedTypes
        ) and
        after (
            s.status = Suspended and
            after (
                s.status = LiveActive and
                some w: WeatherSample |
                    w.session = s and
                    w in s.ingestedData and
                after (
                    s.status = Finished and
                    after (s.status = Archived)
                )
            )
        )
}

pred evolutionMultiCompetitionScenario {
    some disj comp1, comp2: Competition |
    some disj s1, s2: RacingSession |
    some disj c1, c2: Consumer |
        s1.competition = comp1 and
        s2.competition = comp2 and
        s1.status = LiveActive and
        s2.status = LiveActive and
        no s1.ingestedData and
        no s2.ingestedData and
        c1.healthy = True and
        c2.healthy = True and
        some sub1: c1.subscriptions | (sub1.active = True and sub1.targetSession = s1 and TelemetryType in sub1.subscribedTypes) and
        some sub2: c2.subscriptions | (sub2.active = True and sub2.targetSession = s2 and PitStopType in sub2.subscribedTypes) and
        after (
            some t1: TelemetrySample, p2: PitStop |
                t1.session = s1 and p2.session = s2 and
                t1 in s1.ingestedData and p2 in s2.ingestedData and
                t1 in c1.receivedData and t1 not in c2.receivedData and
                p2 in c2.receivedData and p2 not in c1.receivedData
        )
}

// ---------- [ VERIFICATION COMMANDS ] ----------

check noSilentDataLoss for 8 steps, 2 Competition, 2 RacingSession, 4 Car, 4 Driver, 6 DataItem, 4 Consumer, 4 Subscription
check selectiveDeliverySoundness for 8 steps, 2 Competition, 2 RacingSession, 4 Car, 4 Driver, 6 DataItem, 4 Consumer, 4 Subscription
check consumerFaultIsolation for 8 steps, 2 Competition, 2 RacingSession, 4 Car, 4 Driver, 6 DataItem, 4 Consumer, 4 Subscription
check sessionLifecycleIntegrity for 8 steps, 2 Competition, 2 RacingSession, 4 Car, 4 Driver, 6 DataItem, 4 Consumer, 4 Subscription
check multiCompetitionIsolation for 8 steps, 2 Competition, 2 RacingSession, 4 Car, 4 Driver, 6 DataItem, 4 Consumer, 4 Subscription

run racePulseLiveAndFaultScenario for 8 steps, 1 Competition, 1 RacingSession, 2 Car, 2 Driver, 6 DataItem, 2 Consumer, 2 Subscription
run suspensionAndResumptionScenario for 6 steps, 1 Competition, 1 RacingSession, 2 Car, 2 Driver, 4 DataItem, 1 Consumer, 1 Subscription
run evolutionMultiCompetitionScenario for 4 steps, 2 Competition, 2 RacingSession, 2 Car, 2 Driver, 4 DataItem, 2 Consumer, 2 Subscription
