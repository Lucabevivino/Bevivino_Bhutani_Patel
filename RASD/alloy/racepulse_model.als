module RacePulse_Verification

// ============================================================================
// RacePulse - Formal Analysis Model (Alloy 6)
// Covers: domain structure (Competition, Session, Event hierarchy), persistent
// Archive + spike Buffer, disjoint Priority/Standard delivery channels, selective
// subscriptions (matchesFilter), consumer fault isolation, and the safety
// assertions NoSilentDataLoss / ArchivedSessionsFullyFlushed /
// NoUnrequestedDataDelivered / CriticalEventsAlwaysPrioritized /
// IsolatedConsumerReceivesNothing.
// ============================================================================

// 1. ENUMERATIONS
enum SessionState     { Scheduled, Live, Paused, Finished, Archived }
enum ConnectionState  { Connected, Isolated }
enum PriorityLevel    { Normal, Critical }
enum DataCategory     { Telemetry, Location, Timing, PitStop, Weather, RaceControl }

// 2. CORE SIGNATURES
sig Competition { sessions : set Session }
sig Car {}

sig Session {
    state  : one SessionState,
    cars   : set Car,
    events : set Event
}

abstract sig Event {
    category : one DataCategory,
    priority : one PriorityLevel,
    carRef   : lone Car       // 0 for Weather / global RC, 1 for car events
}
sig TelemetryEvent extends Event {}
sig TimingEvent extends Event {}
sig WeatherEvent extends Event {}
sig RaceControlEvent extends Event {}

one sig Archive         { stored :     set Event }
one sig Buffer          { queued :     set Event }
one sig PriorityChannel { dispatched : set Event }
one sig StandardChannel { dispatched : set Event }

abstract sig Consumer {
    connState : one ConnectionState,
    sub       : lone Subscription,
    received  : set Event
}
sig HumanUser extends Consumer {}
sig ExternalSystem extends Consumer {}

sig Subscription {
    targetSession : one Session,
    categories    : some DataCategory,
    carFilter     : set Car        // empty = all cars; non-empty = listed cars
}

// 3. DOMAIN FACTS ( INVARIANTS )
fact UniqueCompetitionOwnership {
    all s: Session | one c: Competition | s in c.sessions
}
fact UniqueEventOwnership {
    all e: Event | one s: Session | e in s.events
}
fact NoEventsBeforeStart {
    all s: Session | s.state = Scheduled implies no s.events
}
fact EventClassification {
    all e: TelemetryEvent   | e.category in (Telemetry + Location)
                               and e.priority = Normal and some e.carRef
    all e: TimingEvent      | e.category in (Timing + PitStop)
                               and e.priority = Normal and some e.carRef
    all e: WeatherEvent     | e.category = Weather
                               and e.priority = Normal and no e.carRef
    all e: RaceControlEvent | e.category = RaceControl
}
fact EventCarInSession {
    all s: Session, e: s.events | some e.carRef implies e.carRef in s.cars
}
fact PersistenceAndBuffering {
    all e: Event | e in Archive.stored or e in Buffer.queued
    all s: Session | s.state in (Finished + Archived)
                       implies s.events in Archive.stored
    all s: Session | s.state = Archived
                       implies no (s.events & Buffer.queued)
}
fact PriorityRouting {
    no (PriorityChannel.dispatched & StandardChannel.dispatched)
    all e: Event | (e.priority = Critical and
         e in (PriorityChannel.dispatched + StandardChannel.dispatched))
         implies e in PriorityChannel.dispatched
    all e: Event | e in PriorityChannel.dispatched implies e.priority = Critical
    all e: RaceControlEvent | (e.priority = Critical and
         some s: Session | e in s.events and s.state in (Live + Paused))
         implies e in PriorityChannel.dispatched
}
fact UniqueSubscriptionOwnership {
    all sb: Subscription | one u: Consumer | u.sub = sb
}
pred matchesFilter [e: Event, sb: Subscription] {
    e in sb.targetSession.events
    e.category in sb.categories
    (some sb.carFilter and some e.carRef) implies (e.carRef in sb.carFilter)
}
fact SelectiveDelivery {
    all u: Consumer | no u.sub implies no u.received
    all u: Consumer, e: u.received |
         some u.sub and matchesFilter[e, u.sub]
         and e in (PriorityChannel.dispatched + StandardChannel.dispatched)
}
fact ConsumerFaultIsolation {
    all u: Consumer | u.connState = Isolated implies no u.received
}

// 4. SAFETY ASSERTIONS
assert NoSilentDataLoss {
    all e: Event | e in (Archive.stored + Buffer.queued)
}
assert ArchivedSessionsFullyFlushed {
    all s: Session | s.state = Archived
        implies (s.events in Archive.stored and no (s.events & Buffer.queued))
}
assert NoUnrequestedDataDelivered {
    all u: Consumer, e: u.received | some u.sub and matchesFilter[e, u.sub]
}
assert CriticalEventsAlwaysPrioritized {
    all e: RaceControlEvent | e.priority = Critical
        implies e not in StandardChannel.dispatched
}
assert IsolatedConsumerReceivesNothing {
    all u: Consumer | u.connState = Isolated implies no u.received
}

// 5. CHECKS & SCENARIO PREDICATES
check NoSilentDataLoss for 5
check ArchivedSessionsFullyFlushed for 5
check NoUnrequestedDataDelivered for 5
check CriticalEventsAlwaysPrioritized for 5
check IsolatedConsumerReceivesNothing for 5

pred showLiveAndFaultIsolation {
    # Competition >= 2
    some s1: Session | s1.state = Live and some s1.events
    some s2: Session | s2.state = Archived and some s2.events
    some rc: RaceControlEvent | rc.priority = Critical
                                 and rc in PriorityChannel.dispatched
    some Buffer.queued
    some u1: Consumer | u1.connState = Connected and some u1.received
    some u2: Consumer | u2.connState = Isolated and some u2.sub
}
run showLiveAndFaultIsolation for 5
