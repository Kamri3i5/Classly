import XCTest
@testable import ClasslyCore

/// Reminders, storage shared between app and widget, backups, editing, formatting, deep links.
final class DataTests: XCTestCase {
    let calendar = Fixture.calendar
    let engine = Fixture.engine
    var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ClasslyTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Notifications

    private var planner: NotificationPlanner { NotificationPlanner(engine: engine, formatter: Fixture.formatter) }

    func testWeeklyRemindersUseRepeatingTriggers() {
        let plan = planner.plan(sessions: [Fixture.database], leadTimes: [15, 10, 5], now: Fixture.monday(8))
        XCTAssertEqual(plan.count, 3)
        XCTAssertEqual(Set(plan.map(\.identifier)).count, 3)
        XCTAssertTrue(plan.contains { $0.trigger == .weekly(weekday: 2, hour: 13, minute: 15) })
        XCTAssertTrue(plan.contains { $0.trigger == .weekly(weekday: 2, hour: 13, minute: 25) })
        XCTAssertEqual(plan.first?.nextFireDate, Fixture.monday(13, 15))
        XCTAssertEqual(plan.first?.title, "Database Systems in 15 min")
        XCTAssertEqual(plan.first?.body, "13:30 – 15:00 · Room 304")
    }

    func testReminderWrapsAcrossMidnightAndWeek() {
        let sundayEarly = ClassSession(title: "Early", weekday: .sunday, start: (0, 5), end: (1, 0))
        XCTAssertEqual(NotificationPlanner.weeklyTrigger(for: sundayEarly, leadMinutes: 15), .weekly(weekday: 7, hour: 23, minute: 50))
        let mondayEarly = ClassSession(title: "Early", weekday: .monday, start: (0, 10), end: (1, 0))
        XCTAssertEqual(NotificationPlanner.weeklyTrigger(for: mondayEarly, leadMinutes: 60), .weekly(weekday: 1, hour: 23, minute: 10))
    }

    func testReplanningGivesSameIdentifiersSoNoDuplicates() {
        let first = planner.plan(sessions: Fixture.mondayWeek, leadTimes: [10], now: Fixture.monday(8))
        let second = planner.plan(sessions: Fixture.mondayWeek, leadTimes: [10, 10], now: Fixture.monday(8, 1))
        XCTAssertEqual(first.map(\.identifier).sorted(), second.map(\.identifier).sorted())
    }

    func testOneShotRemindersForBiweeklyAndOnce() {
        let anchor = LocalDate(year: 2026, month: 12, day: 7)
        let lab = ClassSession(title: "Lab", weekday: .monday, start: (10, 0), end: (12, 0), recurrence: .biweekly(anchor: anchor))
        let exam = ClassSession(title: "Exam", weekday: .wednesday, start: (9, 0), end: (11, 0),
                                recurrence: .once(date: LocalDate(year: 2026, month: 12, day: 9)))
        let plan = planner.plan(sessions: [lab, exam], leadTimes: [10], now: Fixture.monday(8))
        let labDates = plan.filter { $0.sessionID == lab.id }.map(\.nextFireDate)
        // Every other Monday within the next 28 days (Jan 4 at 10:00 falls just outside).
        XCTAssertEqual(labDates, [Fixture.monday(9, 50), calendar.at(2026, 12, 21, 9, 50)])
        XCTAssertEqual(plan.filter { $0.sessionID == exam.id }.map(\.nextFireDate), [calendar.at(2026, 12, 9, 8, 50)])
        XCTAssertTrue(plan.allSatisfy { if case .once = $0.trigger { return true } else { return false } })
    }

    func testPastRemindersAreSkipped() {
        let exam = ClassSession(title: "Exam", weekday: .monday, start: (9, 0), end: (11, 0),
                                recurrence: .once(date: LocalDate(year: 2026, month: 12, day: 7)))
        XCTAssertTrue(planner.plan(sessions: [exam], leadTimes: [15], now: Fixture.monday(8, 50)).isEmpty)
    }

    func testLockedTimeZoneUsesOneShotTriggers() {
        let plan = planner.plan(sessions: [Fixture.database], leadTimes: [10], now: Fixture.monday(8), useRepeatingTriggers: false)
        XCTAssertFalse(plan.isEmpty)
        XCTAssertTrue(plan.allSatisfy { if case .once = $0.trigger { return true } else { return false } })
    }

    func testReminderLimitKeepsSoonest() {
        let many = (0..<40).map { i in
            ClassSession(title: "C\(i)", weekday: Weekday(rawValue: i % 7 + 1)!, startMinute: 8 * 60 + (i / 7) * 60, durationMinutes: 45)
        }
        let plan = planner.plan(sessions: many, leadTimes: [5, 10, 15], now: Fixture.monday(0))
        XCTAssertEqual(plan.count, NotificationPlanner.maxPending)
        XCTAssertEqual(plan.map(\.nextFireDate), plan.map(\.nextFireDate).sorted())
    }

    func testNoLeadTimesMeansNoReminders() {
        XCTAssertTrue(planner.plan(sessions: Fixture.mondayWeek, leadTimes: [], now: Fixture.monday(8)).isEmpty)
    }

    // MARK: Shared storage (App Group)

    func testAppAndWidgetSeeTheSameData() throws {
        let app = SharedStore(directory: directory)
        let widget = SharedStore(directory: directory)   // a separate instance, like the widget process
        XCTAssertTrue(widget.loadSessions().isEmpty)

        try app.saveSessions(Fixture.mondayWeek)
        var settings = AppSettings()
        settings.timeFormat = .twelveHour
        settings.notificationLeadTimes = [15, 5]
        try app.saveSettings(settings)

        XCTAssertEqual(widget.loadSessions(), Fixture.mondayWeek)
        XCTAssertEqual(widget.loadSettings(), settings)

        // Data survives "restarting" (new instances reading from disk).
        XCTAssertEqual(SharedStore(directory: directory).loadSessions().count, 4)
    }

    func testCorruptFilesFallBackToDefaults() throws {
        let store = SharedStore(directory: directory)
        try Data("not json".utf8).write(to: directory.appendingPathComponent(SharedStore.scheduleFileName))
        try Data("{}".utf8).write(to: directory.appendingPathComponent(SharedStore.settingsFileName))
        XCTAssertEqual(store.loadSessions(), [])
        XCTAssertEqual(store.loadSettings(), AppSettings())
    }

    func testOlderFilesWithMissingFieldsStillLoad() throws {
        let json = """
        {"version":1,"sessions":[{"title":"Old","weekday":2,"startMinute":600,"durationMinutes":60}]}
        """
        let store = SharedStore(directory: directory)   // creates the directory
        try Data(json.utf8).write(to: directory.appendingPathComponent(SharedStore.scheduleFileName))
        let sessions = store.loadSessions()
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions[0].recurrence, .weekly)
        XCTAssertEqual(sessions[0].room, "")
    }

    func testAppGroupMatchingAfterResigning() {
        XCTAssertEqual(AppGroup.bestMatch(configured: "group.a.b", granted: ["group.a.b"]), "group.a.b")
        XCTAssertEqual(AppGroup.bestMatch(configured: "group.a.b", granted: ["group.a.b.TEAM123456"]), "group.a.b.TEAM123456")
        XCTAssertEqual(AppGroup.bestMatch(configured: "group.a.b", granted: ["group.other", "group.x.classly"]), "group.x.classly")
        XCTAssertEqual(AppGroup.bestMatch(configured: nil, granted: ["group.only"]), "group.only")
        XCTAssertNil(AppGroup.bestMatch(configured: "group.a.b", granted: []))
    }

    func testProvisioningProfileParsing() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key><array><string>group.a.b.TEAM</string></array>
        </dict></dict></plist>
        """
        var data = Data([0x30, 0x82, 0x01, 0x02])   // pretend CMS header
        data.append(Data(plist.utf8))
        data.append(Data([0x00, 0x01]))
        XCTAssertEqual(ProvisioningProfile.applicationGroups(profileData: data), ["group.a.b.TEAM"])
        XCTAssertEqual(ProvisioningProfile.applicationGroups(profileData: Data("garbage".utf8)), [])
    }

    // MARK: Backup

    func testBackupRoundTrip() throws {
        var settings = AppSettings()
        settings.firstWeekday = 1
        let backup = ScheduleBackup(sessions: Fixture.mondayWeek, settings: settings, exportedAt: Fixture.monday(12))
        let decoded = try ScheduleBackup.decode(try backup.encoded())
        XCTAssertEqual(decoded.sessions, Fixture.mondayWeek)
        XCTAssertEqual(decoded.settings, settings)
    }

    func testImportRejectsOtherFiles() {
        XCTAssertThrowsError(try ScheduleBackup.decode(Data("{\"hello\":1}".utf8))) { error in
            XCTAssertEqual(error as? ScheduleBackup.ImportError, .notABackup)
        }
    }

    // MARK: Editing

    func testAddEditDeleteDuplicate() throws {
        var timetable = Timetable()
        timetable.upsert(Fixture.database)
        XCTAssertEqual(timetable.sessions.count, 1)

        var edited = Fixture.database
        edited.room = "Room 999"
        timetable.upsert(edited)
        XCTAssertEqual(timetable.sessions.count, 1)
        XCTAssertEqual(timetable.session(id: edited.id)?.room, "Room 999")

        let copy = try XCTUnwrap(timetable.duplicate(id: edited.id, to: .thursday))
        XCTAssertNotEqual(copy.id, edited.id)
        XCTAssertEqual(copy.weekday, .thursday)
        XCTAssertEqual(copy.startMinute, edited.startMinute)
        XCTAssertEqual(timetable.sessions(on: .thursday).map(\.id), [copy.id])

        XCTAssertNotNil(timetable.delete(id: edited.id))
        XCTAssertNil(timetable.delete(id: edited.id))
        XCTAssertEqual(timetable.sessions.map(\.id), [copy.id])
    }

    func testDuplicatingAOneOffClassMovesItsDate() {
        let exam = ClassSession(title: "Exam", weekday: .monday, start: (9, 0), end: (10, 0),
                                recurrence: .once(date: LocalDate(year: 2026, month: 12, day: 7)))
        let copy = exam.duplicate(to: .wednesday)
        XCTAssertEqual(copy.recurrence, .once(date: LocalDate(year: 2026, month: 12, day: 9)))
    }

    func testMergeCountsAddedAndUpdated() {
        var timetable = Timetable(sessions: [Fixture.database])
        var changed = Fixture.database
        changed.title = "Databases"
        let result = timetable.merge([changed, Fixture.tuesday])
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.updated, 1)
        XCTAssertEqual(timetable.sessions.count, 2)
    }

    func testSampleWeekIsValid() {
        let sample = SampleSchedule.week()
        XCTAssertFalse(sample.isEmpty)
        XCTAssertTrue(sample.allSatisfy { ClassValidator.validate($0).isEmpty })
        for session in sample {
            if case .biweekly(let anchor) = session.recurrence {
                XCTAssertEqual(anchor.weekday(in: calendar), session.weekday)
            }
        }
    }

    // MARK: Formatting and deep links

    func testTimeFormats() {
        let posix = Locale(identifier: "en_US_POSIX")
        XCTAssertEqual(TimeFormatter(format: .twentyFourHour, locale: posix).string(minuteOfDay: 13 * 60 + 30), "13:30")
        XCTAssertEqual(TimeFormatter(format: .twelveHour, locale: posix).string(minuteOfDay: 13 * 60 + 30), "1:30 PM")
        XCTAssertEqual(TimeFormatter(format: .twentyFourHour, locale: posix).string(minuteOfDay: 25 * 60), "01:00")
        XCTAssertEqual(TimeFormatter.duration(minutes: 45), "45 min")
        XCTAssertEqual(TimeFormatter.duration(minutes: 60), "1h")
        XCTAssertEqual(TimeFormatter.duration(minutes: 90), "1h 30m")
        XCTAssertEqual(TimeFormatter.countdown(seconds: 42 * 60 - 10), "42 min")
        XCTAssertEqual(TimeFormatter.countdown(seconds: 30), "<1 min")
        XCTAssertEqual(TimeFormatter.countdown(seconds: 3 * 86400), "3 days")
    }

    func testDeepLinksRoundTrip() {
        let id = UUID()
        let links: [DeepLink] = [.today, .week(nil), .week(.friday), .classDetail(id), .addClass(nil), .addClass(.monday), .settings]
        for link in links {
            XCTAssertEqual(DeepLink(url: link.url), link, "\(link.url)")
        }
        XCTAssertNil(DeepLink(url: URL(string: "https://example.com/today")!))
        XCTAssertNil(DeepLink(url: URL(string: "classly://class/not-a-uuid")!))
    }
}
