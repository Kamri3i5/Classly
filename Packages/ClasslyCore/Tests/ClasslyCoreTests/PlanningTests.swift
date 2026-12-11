import XCTest
@testable import ClasslyCore

/// Status wording, widget timelines and conflict detection.
final class PlanningTests: XCTestCase {
    let calendar = Fixture.calendar
    let engine = Fixture.engine
    let formatter = Fixture.formatter

    private func summary(at date: Date, sessions: [ClassSession] = Fixture.mondayWeek) -> StatusSummary {
        StatusSummary.make(for: engine.snapshot(of: sessions, at: date), formatter: formatter, calendar: calendar)
    }

    /// Monday without the morning class, so 12:48 is before the first class.
    private let afternoonOnly = [Fixture.database, Fixture.mathematics, Fixture.tuesday]

    // MARK: Status wording (matches the widget examples in the spec)

    func testBeforeClassWording() {
        let s = summary(at: Fixture.monday(12, 48), sessions: afternoonOnly)
        XCTAssertEqual(s.kicker, "NEXT CLASS")
        XCTAssertEqual(s.title, "Database Systems")
        XCTAssertEqual(s.subtitle, "13:30 – 15:00")
        XCTAssertEqual(s.countdownText(at: Fixture.monday(12, 48)), "Starts in 42 min")
        XCTAssertEqual(s.room, "Room 304")
        XCTAssertEqual(s.durationText, "1h 30m")
    }

    func testDuringClassWording() {
        let s = summary(at: Fixture.monday(14, 25))
        XCTAssertEqual(s.kicker, "CURRENT CLASS")
        XCTAssertEqual(s.subtitle, "Ends at 15:00")
        XCTAssertEqual(s.countdownText(at: Fixture.monday(14, 25)), "Ends in 35 min")
        XCTAssertEqual(s.footnote, "Next: Mathematics at 16:30")
        XCTAssertNotNil(s.current)
    }

    func testFreeTimeWording() {
        let s = summary(at: Fixture.monday(15, 15))
        XCTAssertEqual(s.kicker, "FREE TIME")
        XCTAssertEqual(s.title, "Next: Mathematics")
        XCTAssertEqual(s.subtitle, "Starts at 16:30")
        XCTAssertEqual(s.countdownText(at: Fixture.monday(15, 15)), "Free for 1h 15m")
    }

    func testDoneWording() {
        let s = summary(at: Fixture.monday(19))
        XCTAssertEqual(s.kicker, "YOU'RE DONE!")
        XCTAssertEqual(s.title, "No more classes today.")
        XCTAssertEqual(s.subtitle, "Enjoy your day.")
        XCTAssertEqual(s.footnote, "Tomorrow: Calculus at 09:00")
        XCTAssertNil(s.countdownTarget)
    }

    func testLastClassFootnote() {
        let s = summary(at: Fixture.monday(17))
        XCTAssertEqual(s.footnote, "Last class today")
    }

    func testSentenceForSiri() {
        let s = summary(at: Fixture.monday(12, 48), sessions: afternoonOnly)
        XCTAssertEqual(s.sentence(at: Fixture.monday(12, 48)), "Next class: Database Systems, 13:30 – 15:00. Starts in 42 min. In Room 304.")
    }

    func testDayLabels() {
        let today = LocalDate(year: 2026, month: 12, day: 7)
        let locale = Locale(identifier: "en_US_POSIX")
        XCTAssertEqual(StatusSummary.dayLabel(for: today, today: today, calendar: calendar, locale: locale), "Today")
        XCTAssertEqual(StatusSummary.dayLabel(for: today.adding(days: 1, calendar: calendar), today: today, calendar: calendar, locale: locale), "Tomorrow")
        XCTAssertEqual(StatusSummary.dayLabel(for: today.adding(days: 3, calendar: calendar), today: today, calendar: calendar, locale: locale), "Thursday")
    }

    // MARK: Widget timeline

    func testTimelineHasEntryAtEveryTransition() {
        let now = Fixture.monday(8)
        let plan = TimelinePlanner(engine: engine, horizon: 24 * 3600).plan(for: Fixture.mondayWeek, from: now)
        XCTAssertEqual(plan.entryDates.first, now)
        let expected: [Date] = [
            Fixture.monday(9), Fixture.monday(10, 30), Fixture.monday(13, 30), Fixture.monday(15),
            Fixture.monday(16, 30), Fixture.monday(18), calendar.at(2026, 12, 8, 0)
        ]
        for date in expected { XCTAssertTrue(plan.entryDates.contains(date), "missing \(date)") }
        XCTAssertEqual(plan.entryDates, plan.entryDates.sorted())
        XCTAssertEqual(Set(plan.entryDates).count, plan.entryDates.count)
        XCTAssertEqual(plan.reloadDate, now.addingTimeInterval(24 * 3600))
    }

    func testTimelineEntriesShowCorrectStatus() {
        let plan = TimelinePlanner(engine: engine).plan(for: Fixture.mondayWeek, from: Fixture.monday(8))
        // Every entry date that is a class start must show that class as current.
        for date in plan.entryDates where date == Fixture.monday(13, 30) {
            XCTAssertEqual(engine.status(of: Fixture.mondayWeek, at: date).currentClass?.session.title, "Database Systems")
        }
    }

    func testTimelineForEmptyScheduleStillReloadsAndCrossesMidnight() {
        let plan = TimelinePlanner(engine: engine, horizon: 36 * 3600).plan(for: [], from: Fixture.monday(20))
        XCTAssertEqual(plan.entryDates.first, Fixture.monday(20))
        XCTAssertTrue(plan.entryDates.contains(calendar.at(2026, 12, 8, 0)))
        XCTAssertGreaterThan(plan.reloadDate, Fixture.monday(20))
    }

    func testTimelineIsCappedAndReloadsAtLastEntry() {
        var many: [ClassSession] = []
        for weekday in Weekday.allCases {
            for hour in stride(from: 6, to: 22, by: 1) {
                many.append(ClassSession(title: "C\(hour)", weekday: weekday, startMinute: hour * 60, durationMinutes: 30))
            }
        }
        let plan = TimelinePlanner(engine: engine, horizon: 7 * 24 * 3600, maxEntries: 50).plan(for: many, from: Fixture.monday(5))
        XCTAssertEqual(plan.entryDates.count, 50)
        XCTAssertEqual(plan.reloadDate, plan.entryDates.last)
    }

    // MARK: Conflicts

    func testOverlapIsDetected() {
        let clash = ClassSession(title: "Clash", weekday: .monday, start: (14, 0), end: (14, 45))
        let conflicts = ConflictDetector(engine: engine).conflicts(for: clash, in: Fixture.mondayWeek, from: Fixture.monday(8))
        XCTAssertEqual(conflicts.map(\.existing.title), ["Database Systems"])
    }

    func testBackToBackIsNotAConflict() {
        let adjacent = ClassSession(title: "After", weekday: .monday, start: (15, 0), end: (16, 30))
        XCTAssertTrue(ConflictDetector(engine: engine).conflicts(for: adjacent, in: Fixture.mondayWeek, from: Fixture.monday(8)).isEmpty)
    }

    func testEditingAClassDoesNotConflictWithItself() {
        var moved = Fixture.database
        moved.startMinute += 15
        XCTAssertTrue(ConflictDetector(engine: engine).conflicts(for: moved, in: [Fixture.database], from: Fixture.monday(8)).isEmpty)
    }

    func testOppositeBiweeklyWeeksDoNotConflict() {
        let anchor = LocalDate(year: 2026, month: 12, day: 7)
        let a = ClassSession(title: "A", weekday: .monday, start: (10, 0), end: (12, 0), recurrence: .biweekly(anchor: anchor))
        let b = ClassSession(title: "B", weekday: .monday, start: (10, 0), end: (12, 0),
                             recurrence: .biweekly(anchor: anchor.adding(days: 7, calendar: calendar)))
        let c = ClassSession(title: "C", weekday: .monday, start: (11, 0), end: (12, 0), recurrence: .weekly)
        let detector = ConflictDetector(engine: engine)
        XCTAssertTrue(detector.conflicts(for: a, in: [b], from: Fixture.monday(8)).isEmpty)
        XCTAssertEqual(detector.conflicts(for: a, in: [c], from: Fixture.monday(8)).count, 1)
    }

    func testOnceClassConflictsWithWeeklyOnThatDate() {
        let exam = ClassSession(title: "Exam", weekday: .monday, start: (13, 0), end: (14, 0),
                                recurrence: .once(date: LocalDate(year: 2026, month: 12, day: 21)))
        let detector = ConflictDetector(engine: engine)
        let conflicts = detector.conflicts(for: exam, in: Fixture.mondayWeek, from: Fixture.monday(8))
        XCTAssertEqual(conflicts.first?.existing.title, "Database Systems")
        XCTAssertEqual(conflicts.first?.day, LocalDate(year: 2026, month: 12, day: 21))
        // Past one-off classes are ignored.
        XCTAssertTrue(detector.conflicts(for: exam, in: Fixture.mondayWeek, from: calendar.at(2027, 1, 10, 8)).isEmpty)
    }

    func testOvernightClassConflictsWithNextMorning() {
        let late = ClassSession(title: "Late", weekday: .monday, start: (23, 0), end: (9, 30))
        let conflicts = ConflictDetector(engine: engine).conflicts(for: late, in: Fixture.mondayWeek, from: Fixture.monday(8))
        XCTAssertEqual(conflicts.map(\.existing.title), ["Calculus"])
    }

    // MARK: Validation

    func testValidation() {
        XCTAssertEqual(ClassValidator.validate(ClassSession(title: "  ", weekday: .monday, startMinute: 600, durationMinutes: 60)), [.emptyTitle])
        XCTAssertEqual(ClassValidator.validate(ClassSession(title: "X", weekday: .monday, start: (10, 0), end: (10, 0))), [.invalidDuration])
        XCTAssertEqual(ClassValidator.validate(ClassSession(title: "X", weekday: .monday, start: (10, 0), end: (9, 0))), [.tooLong])
        XCTAssertTrue(ClassValidator.validate(Fixture.database).isEmpty)
    }
}
