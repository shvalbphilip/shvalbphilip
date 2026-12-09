import XCTest
import SwiftData
@testable import Rega

/// Stand-in for the notification centre. Records what the store asked for.
/// Guarded by a lock because the protocol's async methods do not run on the main actor.
final class FakeReminders: ReminderScheduling, @unchecked Sendable {
    struct Scheduled: Equatable {
        var title: String
        var body: String
        var date: Date
        var itemID: UUID
    }

    private let lock = NSLock()
    private var _authorization: ReminderAuthorization
    private var _requestResult: Bool
    private var _failScheduling = false
    private var _requestCount = 0
    private var _scheduleCalls = 0
    private var _requests: [String: Scheduled] = [:]
    private var _cancelled: [String] = []

    init(authorization: ReminderAuthorization = .authorized, requestResult: Bool = true) {
        _authorization = authorization
        _requestResult = requestResult
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    // MARK: Configuration

    var authorization: ReminderAuthorization {
        get { locked { _authorization } }
        set { locked { _authorization = newValue } }
    }

    /// What the system prompt "answers" when authorization is not determined.
    var requestResult: Bool {
        get { locked { _requestResult } }
        set { locked { _requestResult = newValue } }
    }

    var failScheduling: Bool {
        get { locked { _failScheduling } }
        set { locked { _failScheduling = newValue } }
    }

    // MARK: Recorded

    /// Pending requests by identifier, like the real centre: same id replaces, cancel removes.
    var scheduled: [String: Date] { locked { _requests.mapValues { $0.date } } }
    var requests: [String: Scheduled] { locked { _requests } }
    var cancelled: [String] { locked { _cancelled } }
    var requestCount: Int { locked { _requestCount } }
    var scheduleCalls: Int { locked { _scheduleCalls } }

    // MARK: ReminderScheduling

    func authorizationState() async -> ReminderAuthorization {
        locked { _authorization }
    }

    func requestAuthorization() async -> Bool {
        locked {
            _requestCount += 1
            _authorization = _requestResult ? .authorized : .denied
            return _requestResult
        }
    }

    func schedule(id: String, title: String, body: String, at date: Date, itemID: UUID) async throws {
        let failed: Bool = locked {
            if _failScheduling { return true }
            _scheduleCalls += 1
            _requests[id] = Scheduled(title: title, body: body, date: date, itemID: itemID)
            return false
        }
        if failed { throw FakeReminderError.schedulingFailed }
    }

    func cancel(id: String) {
        locked {
            _cancelled.append(id)
            _requests[id] = nil
        }
    }
}

enum FakeReminderError: Error {
    case schedulingFailed
}

enum TestClock {
    /// 2030-06-12 09:00:00 UTC, a Wednesday.
    static let now = Date(timeIntervalSince1970: 1_907_485_200)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        return calendar
    }
}

enum TestFiles {
    static func makeTempDirectory(_ label: String = "Dir") -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RegaTests-\(label)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func fileNames(in directory: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
    }
}

/// A store on a fresh in-memory database, with media pointed at a fresh temporary folder
/// and a fixed clock. The caller must keep the returned container alive for as long as the store is used.
@MainActor
func makeStore(authorization: ReminderAuthorization = .authorized,
               now: Date = TestClock.now) throws -> (ItemStore, ModelContainer, FakeReminders) {
    MediaStore.directory = TestFiles.makeTempDirectory("Media")
    let container = try RegaSchema.container(inMemory: true)
    let reminders = FakeReminders(authorization: authorization)
    let store = ItemStore(context: container.mainContext, reminders: reminders)
    store.now = { now }
    store.calendar = TestClock.calendar
    return (store, container, reminders)
}

/// Base class that owns the container (a dropped container kills its context) and cleans temporary folders.
class StoreTestCase: XCTestCase {
    var container: ModelContainer?
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        container = nil
        temporaryDirectories.forEach(TestFiles.remove)
        temporaryDirectories = []
        super.tearDown()
    }

    @MainActor
    func makeTestStore(authorization: ReminderAuthorization = .authorized,
                       now: Date = TestClock.now) throws -> (ItemStore, FakeReminders) {
        let (store, container, reminders) = try makeStore(authorization: authorization, now: now)
        self.container = container
        temporaryDirectories.append(MediaStore.directory)
        return (store, reminders)
    }

    func makeTempDirectory(_ label: String = "Dir") -> URL {
        let url = TestFiles.makeTempDirectory(label)
        temporaryDirectories.append(url)
        return url
    }

    /// All items in the store's context (unsorted).
    @MainActor
    func allItems(_ store: ItemStore) throws -> [Item] {
        try store.context.fetch(FetchDescriptor<Item>())
    }

    /// Lets work started with `Task { }` on the main actor finish, up to a short timeout.
    @MainActor
    func waitUntil(timeout: TimeInterval = 2, _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}
