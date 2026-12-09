import XCTest
@testable import Rega

final class NowEngineTests: XCTestCase {

    /// 2030-06-12 09:00 UTC.
    private let now = TestClock.now
    private let calendar = TestClock.calendar
    private let day: TimeInterval = 86_400

    private func candidate(hasNextStep: Bool = true, minutes: Int? = nil, pinnedDay: Date? = nil,
                           dueDate: Date? = nil, waitingUntil: Date? = nil, status: ItemStatus = .active,
                           isReference: Bool = false, isArchived: Bool = false,
                           updatedAgo: TimeInterval = 3600) -> NowCandidate {
        NowCandidate(id: UUID(), hasNextStep: hasNextStep, minutes: minutes, pinnedDay: pinnedDay,
                     dueDate: dueDate, waitingUntil: waitingUntil, status: status, isReference: isReference,
                     isArchived: isArchived, updatedAt: now.addingTimeInterval(-updatedAgo))
    }

    private func recommend(_ candidates: [NowCandidate], minutes: Int? = nil) -> NowResult {
        NowEngine.recommend(candidates, availableMinutes: minutes, now: now, calendar: calendar)
    }

    private func ids(_ result: NowResult) -> [UUID] {
        ([result.primary].compactMap { $0 } + result.alternatives).map(\.id)
    }

    // MARK: Empty

    func testEmptyInputGivesEmptyResult() {
        XCTAssertEqual(recommend([]), .empty)
        XCTAssertEqual(recommend([], minutes: 5), .empty)
    }

    func testOnlyIneligibleItemsGiveEmptyResult() {
        let result = recommend([candidate(hasNextStep: false), candidate(isReference: true)])
        XCTAssertEqual(result, .empty)
    }

    // MARK: Eligibility

    func testPlainActiveItemWithStepIsEligible() {
        XCTAssertTrue(NowEngine.isEligible(candidate(), now: now))
    }

    func testReferenceIsExcluded() {
        XCTAssertFalse(NowEngine.isEligible(candidate(isReference: true), now: now))
    }

    func testItemWithoutStepIsExcluded() {
        XCTAssertFalse(NowEngine.isEligible(candidate(hasNextStep: false), now: now))
    }

    func testDoneIsExcluded() {
        XCTAssertFalse(NowEngine.isEligible(candidate(status: .done), now: now))
    }

    func testArchivedIsExcluded() {
        XCTAssertFalse(NowEngine.isEligible(candidate(isArchived: true), now: now))
    }

    func testWaitingWithFutureDateIsExcluded() {
        let c = candidate(waitingUntil: now.addingTimeInterval(60), status: .waiting)
        XCTAssertFalse(NowEngine.isEligible(c, now: now))
    }

    func testWaitingWithoutDateIsExcluded() {
        XCTAssertFalse(NowEngine.isEligible(candidate(waitingUntil: nil, status: .waiting), now: now))
    }

    func testWaitingWithPastDateIsEligible() {
        let c = candidate(waitingUntil: now.addingTimeInterval(-60), status: .waiting)
        XCTAssertTrue(NowEngine.isEligible(c, now: now))
    }

    func testWaitingWhoseDateIsExactlyNowIsEligible() {
        XCTAssertTrue(NowEngine.isEligible(candidate(waitingUntil: now, status: .waiting), now: now))
    }

    func testExcludedItemsNeverAppearEvenWhenPinnedOrOverdue() {
        let today = calendar.startOfDay(for: now)
        let excluded = [
            candidate(pinnedDay: today, isReference: true),
            candidate(hasNextStep: false, pinnedDay: today),
            candidate(dueDate: now.addingTimeInterval(-day), status: .done),
            candidate(pinnedDay: today, isArchived: true),
            candidate(dueDate: now, waitingUntil: now.addingTimeInterval(day), status: .waiting),
            candidate(pinnedDay: today, waitingUntil: nil, status: .waiting),
        ]
        let ok = candidate()

        let result = recommend(excluded + [ok])

        XCTAssertEqual(result.primary?.id, ok.id)
        XCTAssertTrue(result.alternatives.isEmpty)
        XCTAssertEqual(result.hiddenByTime, 0)
    }

    // MARK: Reasons

    func testPinnedTodayReason() {
        let c = candidate(pinnedDay: calendar.startOfDay(for: now))
        XCTAssertEqual(recommend([c]).primary, NowPick(id: c.id, reason: .pinnedToday, durationUnknown: false))
    }

    func testPinFromYesterdayIsNotPinnedToday() {
        let c = candidate(pinnedDay: calendar.startOfDay(for: now.addingTimeInterval(-day)))
        XCTAssertEqual(recommend([c]).primary?.reason, .recent)
    }

    func testOverdueReason() {
        let c = candidate(dueDate: now.addingTimeInterval(-day))
        XCTAssertEqual(recommend([c]).primary?.reason, .overdue)
    }

    func testDueEarlierTodayIsDueTodayNotOverdue() {
        let c = candidate(dueDate: now.addingTimeInterval(-3600))
        XCTAssertEqual(recommend([c]).primary?.reason, .dueToday)
    }

    func testDueLaterTodayReason() {
        let c = candidate(dueDate: now.addingTimeInterval(6 * 3600))
        XCTAssertEqual(recommend([c]).primary?.reason, .dueToday)
    }

    func testDueWithinThreeDaysIsDueSoon() {
        for offset in 1...3 {
            let c = candidate(dueDate: now.addingTimeInterval(Double(offset) * day))
            XCTAssertEqual(recommend([c]).primary?.reason, .dueSoon, "due in \(offset) day(s)")
        }
    }

    func testDueInFourDaysIsJustRecent() {
        let c = candidate(dueDate: now.addingTimeInterval(4 * day))
        XCTAssertEqual(recommend([c]).primary?.reason, .recent)
    }

    func testBackFromWaitingReason() {
        let c = candidate(waitingUntil: now.addingTimeInterval(-3600), status: .waiting)
        XCTAssertEqual(recommend([c]).primary, NowPick(id: c.id, reason: .backFromWaiting, durationUnknown: false))
    }

    func testRecentReason() {
        XCTAssertEqual(recommend([candidate()]).primary?.reason, .recent)
    }

    func testPinnedWinsOverDueDateOnTheSameItem() {
        let c = candidate(pinnedDay: calendar.startOfDay(for: now), dueDate: now.addingTimeInterval(-day))
        XCTAssertEqual(recommend([c]).primary?.reason, .pinnedToday)
    }

    // MARK: Ordering

    func testOrderingAcrossAllReasons() {
        let pinned = candidate(pinnedDay: calendar.startOfDay(for: now), updatedAgo: 6 * day)
        let overdue = candidate(dueDate: now.addingTimeInterval(-2 * day), updatedAgo: 5 * day)
        let dueToday = candidate(dueDate: now.addingTimeInterval(3600), updatedAgo: 4 * day)
        let back = candidate(waitingUntil: now.addingTimeInterval(-60), status: .waiting, updatedAgo: 3 * day)
        let dueSoon = candidate(dueDate: now.addingTimeInterval(2 * day), updatedAgo: 2 * day)
        let recent = candidate(updatedAgo: 60)
        let all = [recent, dueSoon, back, dueToday, overdue, pinned]
        let expected: [(NowCandidate, NowReason)] = [
            (pinned, .pinnedToday), (overdue, .overdue), (dueToday, .dueToday),
            (back, .backFromWaiting), (dueSoon, .dueSoon), (recent, .recent),
        ]

        // Walk down the ranking by removing the winner each time.
        var remaining = all
        for (winner, reason) in expected {
            let result = recommend(remaining)
            XCTAssertEqual(result.primary?.id, winner.id, "expected \(reason) to lead")
            XCTAssertEqual(result.primary?.reason, reason)
            remaining.removeAll { $0.id == winner.id }
        }
    }

    func testTopThreeOfFullRanking() {
        let pinned = candidate(pinnedDay: calendar.startOfDay(for: now))
        let overdue = candidate(dueDate: now.addingTimeInterval(-day))
        let dueToday = candidate(dueDate: now)
        let recent = candidate(updatedAgo: 1)

        let result = recommend([recent, dueToday, overdue, pinned])

        XCTAssertEqual(ids(result), [pinned.id, overdue.id, dueToday.id])
        XCTAssertEqual(result.alternatives.map(\.reason), [.overdue, .dueToday])
    }

    func testBackFromWaitingComesBeforeDueSoon() {
        let back = candidate(waitingUntil: now.addingTimeInterval(-60), status: .waiting, updatedAgo: 5 * day)
        let dueSoon = candidate(dueDate: now.addingTimeInterval(day), updatedAgo: 60)

        XCTAssertEqual(ids(recommend([dueSoon, back])), [back.id, dueSoon.id])
    }

    /// An item that returned from waiting and also has a date in the next days is still "back from waiting"
    /// (rank 3), not demoted to "due soon" (rank 4).
    func testBackFromWaitingWithUpcomingDateKeepsItsRank() {
        let backWithDate = candidate(dueDate: now.addingTimeInterval(2 * day),
                                     waitingUntil: now.addingTimeInterval(-60), status: .waiting, updatedAgo: 5 * day)
        let dueSoon = candidate(dueDate: now.addingTimeInterval(day), updatedAgo: 60)

        let result = recommend([dueSoon, backWithDate])

        XCTAssertEqual(result.primary?.id, backWithDate.id)
        XCTAssertEqual(result.primary?.reason, .backFromWaiting)
    }

    func testBackFromWaitingThatIsOverdueIsOverdue() {
        let c = candidate(dueDate: now.addingTimeInterval(-day), waitingUntil: now.addingTimeInterval(-60),
                          status: .waiting)
        XCTAssertEqual(recommend([c]).primary?.reason, .overdue)
    }

    func testEarlierDueDateFirstWithinSameReason() {
        let older = candidate(dueDate: now.addingTimeInterval(-5 * day), updatedAgo: 9 * day)
        let newer = candidate(dueDate: now.addingTimeInterval(-1 * day), updatedAgo: 60)

        XCTAssertEqual(ids(recommend([newer, older])), [older.id, newer.id])
    }

    func testMostRecentlyUpdatedFirstAmongRecent() {
        let stale = candidate(updatedAgo: 3 * day)
        let fresh = candidate(updatedAgo: 60)
        let middle = candidate(updatedAgo: day)

        XCTAssertEqual(ids(recommend([stale, fresh, middle])), [fresh.id, middle.id, stale.id])
    }

    func testResultDoesNotDependOnInputOrder() {
        let a = candidate(dueDate: now.addingTimeInterval(-day))
        let b = candidate(updatedAgo: 60)
        let c = candidate(updatedAgo: 120)
        let d = candidate(pinnedDay: calendar.startOfDay(for: now))

        XCTAssertEqual(recommend([a, b, c, d]), recommend([d, c, b, a]))
        XCTAssertEqual(recommend([a, b, c, d]), recommend([b, d, a, c]))
    }

    func testTieIsBrokenDeterministically() {
        let a = candidate(updatedAgo: 60)
        let b = candidate(updatedAgo: 60)

        XCTAssertEqual(recommend([a, b]), recommend([b, a]))
    }

    // MARK: Alternatives

    func testAtMostTwoAlternatives() {
        let many = (0..<6).map { candidate(updatedAgo: TimeInterval(60 * ($0 + 1))) }

        let result = recommend(many)

        XCTAssertEqual(NowEngine.maxAlternatives, 2)
        XCTAssertEqual(result.primary?.id, many[0].id)
        XCTAssertEqual(result.alternatives.map(\.id), [many[1].id, many[2].id])
    }

    func testSingleItemHasNoAlternatives() {
        let result = recommend([candidate()])
        XCTAssertNotNil(result.primary)
        XCTAssertTrue(result.alternatives.isEmpty)
    }

    func testPrimaryIsNotRepeatedInAlternatives() {
        let result = recommend([candidate(), candidate(updatedAgo: 10)])
        XCTAssertEqual(result.alternatives.count, 1)
        XCTAssertNotEqual(result.primary?.id, result.alternatives.first?.id)
    }

    // MARK: Time budget

    func testLongerStepsAreHiddenAndCounted() {
        let short = candidate(minutes: 5)
        let exact = candidate(minutes: 10, updatedAgo: 7200)
        let long = candidate(minutes: 25)
        let longer = candidate(minutes: 60)

        let result = recommend([long, short, longer, exact], minutes: 10)

        XCTAssertEqual(Set(ids(result)), [short.id, exact.id])
        XCTAssertEqual(result.hiddenByTime, 2)
    }

    func testStepEqualToBudgetFits() {
        let c = candidate(minutes: 5)
        let result = recommend([c], minutes: 5)
        XCTAssertEqual(result.primary, NowPick(id: c.id, reason: .recent, durationUnknown: false))
        XCTAssertEqual(result.hiddenByTime, 0)
    }

    func testLongPinnedStepIsStillHidden() {
        let pinnedLong = candidate(minutes: 25, pinnedDay: calendar.startOfDay(for: now))
        let short = candidate(minutes: 5)

        let result = recommend([pinnedLong, short], minutes: 10)

        XCTAssertEqual(ids(result), [short.id])
        XCTAssertEqual(result.hiddenByTime, 1)
    }

    func testOnlyLongStepsGivesNoPickButCountsThem() {
        let result = recommend([candidate(minutes: 25), candidate(minutes: 30)], minutes: 5)

        XCTAssertNil(result.primary)
        XCTAssertTrue(result.alternatives.isEmpty)
        XCTAssertEqual(result.hiddenByTime, 2)
    }

    func testIneligibleLongStepsAreNotCountedAsHidden() {
        let result = recommend([candidate(minutes: 25, status: .done), candidate(minutes: 25, isArchived: true)],
                               minutes: 5)
        XCTAssertEqual(result, .empty)
    }

    func testUnknownDurationIsFlaggedWithBudget() {
        let c = candidate(minutes: nil)
        let result = recommend([c], minutes: 10)
        XCTAssertEqual(result.primary, NowPick(id: c.id, reason: .recent, durationUnknown: true))
        XCTAssertEqual(result.hiddenByTime, 0)
    }

    func testUnknownDurationIsNotFlaggedWithoutBudget() {
        let result = recommend([candidate(minutes: nil)])
        XCTAssertEqual(result.primary?.durationUnknown, false)
    }

    func testKnownFittingStepRanksBeforeUnknownWithinSameRank() {
        let unknownFresh = candidate(minutes: nil, updatedAgo: 60)
        let fittingStale = candidate(minutes: 5, updatedAgo: 5 * day)

        let result = recommend([unknownFresh, fittingStale], minutes: 10)

        XCTAssertEqual(ids(result), [fittingStale.id, unknownFresh.id])
        XCTAssertEqual(result.primary?.durationUnknown, false)
        XCTAssertEqual(result.alternatives.first?.durationUnknown, true)
    }

    func testHigherRankStillBeatsKnownDuration() {
        let pinnedUnknown = candidate(minutes: nil, pinnedDay: calendar.startOfDay(for: now))
        let fittingRecent = candidate(minutes: 5, updatedAgo: 60)

        let result = recommend([fittingRecent, pinnedUnknown], minutes: 10)

        XCTAssertEqual(ids(result), [pinnedUnknown.id, fittingRecent.id])
        XCTAssertEqual(result.primary, NowPick(id: pinnedUnknown.id, reason: .pinnedToday, durationUnknown: true))
    }

    func testWithoutBudgetNothingIsHidden() {
        let result = recommend([candidate(minutes: 240), candidate(minutes: nil)])
        XCTAssertEqual(ids(result).count, 2)
        XCTAssertEqual(result.hiddenByTime, 0)
    }

    // MARK: Calendar

    func testDayBoundariesFollowTheGivenCalendar() {
        // 2030-06-12 23:30 UTC is already 13 June in UTC+3; a date on 12 June 20:00 UTC is then "yesterday".
        var jerusalemLike = Calendar(identifier: .gregorian)
        jerusalemLike.timeZone = TimeZone(secondsFromGMT: 3 * 3600) ?? calendar.timeZone
        let lateNow = now.addingTimeInterval(14.5 * 3600)
        let c = NowCandidate(id: UUID(), hasNextStep: true, minutes: nil, pinnedDay: nil,
                             dueDate: now.addingTimeInterval(11 * 3600), waitingUntil: nil, status: .active,
                             isReference: false, isArchived: false, updatedAt: now)

        let utc = NowEngine.recommend([c], availableMinutes: nil, now: lateNow, calendar: calendar)
        let shifted = NowEngine.recommend([c], availableMinutes: nil, now: lateNow, calendar: jerusalemLike)

        XCTAssertEqual(utc.primary?.reason, .dueToday)
        XCTAssertEqual(shifted.primary?.reason, .overdue)
    }
}
