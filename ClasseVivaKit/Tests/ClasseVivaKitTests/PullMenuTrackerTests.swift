import Testing
@testable import ClasseVivaKit

@Suite("Menu a tendina")
struct PullMenuTrackerTests {
    @Test func pullBelowThresholdIsIdle() {
        var t = PullMenuTracker()
        t.update(pull: 71, horizontalOffset: 0)
        #expect(t.highlighted == nil)
        #expect(t.release() == nil)
    }

    @Test func centerSwitchesDay() {
        var t = PullMenuTracker()
        t.update(pull: 80, horizontalOffset: 30)
        #expect(t.highlighted == .switchDay)
    }

    @Test func sidesReload() {
        var t = PullMenuTracker()
        t.update(pull: 80, horizontalOffset: -60)
        #expect(t.highlighted == .reloadLeft)
        t.update(pull: 80, horizontalOffset: 60)
        #expect(t.highlighted == .reloadRight)
    }

    @Test func pullBackBelowThresholdCancels() {
        var t = PullMenuTracker()
        t.update(pull: 90, horizontalOffset: 0)
        t.update(pull: 40, horizontalOffset: 0)
        #expect(t.release() == nil)
    }

    @Test func releaseResets() {
        var t = PullMenuTracker()
        t.update(pull: 90, horizontalOffset: 0)
        #expect(t.release() == .switchDay)
        #expect(t.highlighted == nil)
    }
}

@Suite("Menu a tendina: inizio del trascinamento")
struct PullMenuTrackerBeginTests {
    /// Riprendere la pagina mentre rimbalza dopo un rilascio non deve cambiare di nuovo giorno.
    @Test func interactionStartedDuringBounceIsIgnored() {
        var t = PullMenuTracker()
        t.begin(pull: 60)
        t.update(pull: 90, horizontalOffset: 0)
        #expect(t.highlighted == nil)
        #expect(t.release() == nil)
    }

    @Test func interactionStartedAtRestWorks() {
        var t = PullMenuTracker()
        t.begin(pull: 0)
        t.update(pull: 90, horizontalOffset: 0)
        #expect(t.release() == .switchDay)
    }
}
