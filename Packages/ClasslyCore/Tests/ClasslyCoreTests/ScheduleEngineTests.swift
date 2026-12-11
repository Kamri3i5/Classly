import XCTest
@testable import ClasslyCore

final class ScheduleEngineTests: XCTestCase {
    let calendar = Fixture.calendar
    let engine = Fixture.engine

    // MARK: Placing classes

    func testWeeklyClassOccursOnlyOnItsWeekday() {
        let monday = LocalDate(year: 2026, month: 12, day: 7)
        XCTAssertNotNil(engine.occurrence(of: Fixture.database, on: monday))
        XCTAssertNil(engine.occurrence(of: Fixture.database, on: monday.adding(days: 1, calendar: calendar)))
        XCTAssertNotNil(engine.occurrence(of: Fixture.database, on: monday.adding(days: 7, calendar: calendar)))
    }

    func testOccurrenceTimesUseWallClock() throws {
        let occurrence = try XCTUnwrap(engine.occurrence(of: Fixture.database, on: LocalDate(year: 2026, month: 12, day: 7)))
        XCTAssertEqual(occurrence.start, Fixture.monday(13, 30))
        XCTAssertEqual(occurrence.end, Fixture.monday(15, 0))
        XCTAssertEqual(occurrence.duration, 90 * 60)
    }

    func testMidnightStartIsOnTheSameDay() throws {
        let early = ClassSession(title: "Night", weekday: .monday, start: (0, 0), end: (1, 0))
        let occurrence = try XCTUnwrap(engine.occurrence(of: early, on: LocalDate(year: 2026, month: 12, day: 7)))
        XCTAssertEqual(occurrence.start, Fixture.monday(0, 0))
    }

    func testClassCrossingMidnightEndsNextDay() throws {
        let late = ClassSession(title: "Astronomy", weekday: .monday, start: (23, 0), end: (1, 0))
        XCTAssertEqual(late.durationMinutes, 120)
        XCTAssertTrue(late.crossesMidnight)
        let occurrence = try XCTUnwrap(engine.occurrence(of: late, on: LocalDate(year: 2026, month: 12, day: 7)))
        XCTAssertEqual(occurrence.end, calendar.at(2026, 12, 8, 1, 0))

        // At 00:30 on Tuesday the class is current, and it belongs to Tuesday's day view.
        let status = engine.status(of: [late], at: calendar.at(2026, 12, 8, 0, 30))
        XCTAssertEqual(status.currentClass?.session.id, late.id)
        let tuesday = engine.occurrences(of: [late], onDayContaining: calendar.at(2026, 12, 8, 12))
        XCTAssertEqual(tuesday.count, 1)
    }

    func testOverlappingIntervalIsSortedAndComplete() {
        let interval = DateInterval(start: Fixture.monday(0), end: calendar.at(2026, 12, 9, 0))
        let result = engine.occurrences(of: Fixture.mondayWeek, overlapping: interval)
        XCTAssertEqual(result.map(\.session.title), ["Physics", "Database Systems", "Mathematics", "Calculus"])
    }

    func testBiweeklyParity() {
        let anchor = LocalDate(year: 2026, month: 12, day: 7)
        let lab = ClassSession(title: "Lab", weekday: .monday, start: (10, 0), end: (12, 0), recurrence: .biweekly(anchor: anchor))
        XCTAssertTrue(lab.occurs(on: anchor, calendar: calendar))
        XCTAssertFalse(lab.occurs(on: anchor.adding(days: 7, calendar: calendar), calendar: calendar))
        XCTAssertTrue(lab.occurs(on: anchor.adding(days: 14, calendar: calendar), calendar: calendar))
        XCTAssertFalse(lab.occurs(on: anchor.adding(days: -7, calendar: calendar), calendar: calendar))
        XCTAssertTrue(lab.occurs(on: anchor.adding(days: -14, calendar: calendar), calendar: calendar))
        // Parity holds across the new year and a 53-week boundary.
        XCTAssertTrue(lab.occurs(on: anchor.adding(days: 14 * 10, calendar: calendar), calendar: calendar))
    }

    func testOnceClassOnlyOnItsDate() {
        let date = LocalDate(year: 2026, month: 12, day: 9)
        let exam = ClassSession(title: "Exam", weekday: .wednesday, start: (10, 0), end: (12, 0), recurrence: .once(date: date))
        XCTAssertTrue(exam.occurs(on: date, calendar: calendar))
        XCTAssertFalse(exam.occurs(on: date.adding(days: 7, calendar: calendar), calendar: calendar))
        XCTAssertNil(engine.nextOccurrence(of: exam, after: calendar.at(2026, 12, 10, 0)))
        XCTAssertEqual(engine.nextOccurrence(of: exam, after: calendar.at(2026, 12, 1, 0))?.day, date)
    }

    // MARK: Status: A, B, C, D

    func testBeforeFirstClass() {
        let status = engine.status(of: Fixture.mondayWeek, at: Fixture.monday(8, 0))
        guard case .beforeClasses(let next) = status else { return XCTFail("got \(status)") }
        XCTAssertEqual(next.session.title, "Physics")
        XCTAssertEqual(next.start.timeIntervalSince(Fixture.monday(8, 0)), 3600)
    }

    func testDuringClassWithNextClass() {
        let now = Fixture.monday(14, 25)
        let status = engine.status(of: Fixture.mondayWeek, at: now)
        guard case .inClass(let current, let next) = status else { return XCTFail("got \(status)") }
        XCTAssertEqual(current.session.title, "Database Systems")
        XCTAssertEqual(current.end.timeIntervalSince(now), 35 * 60)
        XCTAssertEqual(next?.session.title, "Mathematics")
    }

    func testClassIsCurrentExactlyAtStartAndNotAtEnd() {
        XCTAssertEqual(engine.status(of: Fixture.mondayWeek, at: Fixture.monday(13, 30)).currentClass?.session.title, "Database Systems")
        let atEnd = engine.status(of: Fixture.mondayWeek, at: Fixture.monday(15, 0))
        XCTAssertNil(atEnd.currentClass)
        guard case .freeTime(let next, let since) = atEnd else { return XCTFail("got \(atEnd)") }
        XCTAssertEqual(next.session.title, "Mathematics")
        XCTAssertEqual(since, Fixture.monday(15, 0))
    }

    func testBetweenClassesFreeTime() {
        let now = Fixture.monday(15, 15)
        let status = engine.status(of: Fixture.mondayWeek, at: now)
        guard case .freeTime(let next, _) = status else { return XCTFail("got \(status)") }
        XCTAssertEqual(next.start.timeIntervalSince(now), 75 * 60) // "1h 15m free"
    }

    func testAfterLastClassShowsTomorrow() {
        let status = engine.status(of: Fixture.mondayWeek, at: Fixture.monday(19, 0))
        guard case .doneForToday(let next) = status else { return XCTFail("got \(status)") }
        XCTAssertEqual(next?.session.title, "Calculus")
        XCTAssertEqual(next?.day, LocalDate(year: 2026, month: 12, day: 8))
    }

    func testDayWithoutClasses() {
        // Friday has nothing; the next class is Monday's Physics (week transition).
        let status = engine.status(of: Fixture.mondayWeek, at: calendar.at(2026, 12, 11, 10))
        guard case .freeDay(let next) = status else { return XCTFail("got \(status)") }
        XCTAssertEqual(next?.session.title, "Physics")
        XCTAssertEqual(next?.day, LocalDate(year: 2026, month: 12, day: 14))
    }

    func testDoneForTodayWithNothingAhead() {
        let once = ClassSession(title: "Exam", weekday: .monday, start: (9, 0), end: (10, 0),
                                recurrence: .once(date: LocalDate(year: 2026, month: 12, day: 7)))
        let status = engine.status(of: [once], at: Fixture.monday(12))
        XCTAssertEqual(status, .doneForToday(next: nil))
    }

    func testEmptySchedule() {
        XCTAssertEqual(engine.status(of: [], at: Fixture.monday(12)), .noSchedule)
        XCTAssertTrue(engine.snapshot(of: [], at: Fixture.monday(12)).classes.isEmpty)
    }

    func testOverlappingClassesPickEarliestEnding() {
        let long = ClassSession(title: "Long", weekday: .monday, start: (13, 0), end: (17, 0))
        let status = engine.status(of: [long, Fixture.database], at: Fixture.monday(14))
        XCTAssertEqual(status.currentClass?.session.title, "Database Systems")
    }

    // MARK: Snapshot counts and day transitions

    func testSnapshotCountsAndPhases() {
        let snapshot = engine.snapshot(of: Fixture.mondayWeek, at: Fixture.monday(14))
        XCTAssertEqual(snapshot.totalCount, 3)
        XCTAssertEqual(snapshot.completedCount, 1)
        XCTAssertEqual(snapshot.remainingCount, 2)
        XCTAssertEqual(snapshot.classes.map { snapshot.phase(of: $0) }, [.completed, .current, .upcoming])
    }

    func testDayTransitionAtMidnight() {
        let beforeMidnight = engine.snapshot(of: Fixture.mondayWeek, at: Fixture.monday(23, 59, 59))
        let afterMidnight = engine.snapshot(of: Fixture.mondayWeek, at: calendar.at(2026, 12, 8, 0, 0))
        XCTAssertEqual(beforeMidnight.day, LocalDate(year: 2026, month: 12, day: 7))
        XCTAssertEqual(afterMidnight.day, LocalDate(year: 2026, month: 12, day: 8))
        XCTAssertEqual(afterMidnight.classes.map(\.session.title), ["Calculus"])
        guard case .beforeClasses = afterMidnight.status else { return XCTFail("got \(afterMidnight.status)") }
    }

    func testNextClassDayAfterToday() {
        let snapshot = engine.snapshot(of: Fixture.mondayWeek, at: Fixture.monday(20))
        XCTAssertEqual(snapshot.nextClassDay?.day, LocalDate(year: 2026, month: 12, day: 8))
        XCTAssertEqual(snapshot.nextClassDay?.classes.map(\.session.title), ["Calculus"])
    }

    func testWeekStartsOnConfiguredDay() {
        let mondayFirst = engine.week(containing: calendar.at(2026, 12, 11, 12))
        XCTAssertEqual(mondayFirst.first, LocalDate(year: 2026, month: 12, day: 7))
        let sundayFirst = ScheduleEngine(calendar: TestCalendar.make(firstWeekday: 1)).week(containing: calendar.at(2026, 12, 11, 12))
        XCTAssertEqual(sundayFirst.first, LocalDate(year: 2026, month: 12, day: 6))
        XCTAssertEqual(Weekday.ordered(startingAt: 7).first, .saturday)
    }

    // MARK: Time zones and daylight saving

    func testTimeZoneChangeKeepsWallClockTimes() throws {
        let tokyo = ScheduleEngine(calendar: TestCalendar.make("Asia/Tokyo"))
        let occurrence = try XCTUnwrap(tokyo.occurrence(of: Fixture.database, on: LocalDate(year: 2026, month: 12, day: 7)))
        let parts = tokyo.calendar.dateComponents([.hour, .minute], from: occurrence.start)
        XCTAssertEqual(parts.hour, 13)
        XCTAssertEqual(parts.minute, 30)
        // The same wall-clock class is a different absolute moment than in Berlin.
        XCTAssertNotEqual(occurrence.start, Fixture.monday(13, 30))
    }

    func testSpringForwardGapMovesToNextValidTime() throws {
        // US clocks jump from 02:00 to 03:00 on 2026-03-08 (a Sunday).
        let newYork = ScheduleEngine(calendar: TestCalendar.make("America/New_York"))
        let session = ClassSession(title: "Early", weekday: .sunday, start: (2, 30), end: (4, 0))
        let occurrence = try XCTUnwrap(newYork.occurrence(of: session, on: LocalDate(year: 2026, month: 3, day: 8)))
        XCTAssertGreaterThan(occurrence.end, occurrence.start)
        XCTAssertEqual(newYork.calendar.component(.hour, from: occurrence.end), 4)
        XCTAssertEqual(newYork.calendar.component(.hour, from: occurrence.start), 3)
    }

    func testFallBackDayStillHasCorrectDayLength() {
        // 2026-11-01 is 25 hours long in New York.
        let newYork = TestCalendar.make("America/New_York")
        let interval = LocalDate(year: 2026, month: 11, day: 1).interval(in: newYork)
        XCTAssertEqual(interval.duration, 25 * 3600)
    }

    func testSettingsCalendarUsesLockedTimeZone() {
        var settings = AppSettings()
        settings.scheduleTimeZoneID = "Asia/Tokyo"
        settings.firstWeekday = 1
        let calendar = settings.makeCalendar()
        XCTAssertEqual(calendar.timeZone.identifier, "Asia/Tokyo")
        XCTAssertEqual(calendar.firstWeekday, 1)
    }
}
