import Foundation

/// Plain-value view of an item, so the recommendation rules can be tested without a database.
struct NowCandidate: Equatable {
    var id: UUID
    var hasNextStep: Bool
    var minutes: Int?
    var pinnedDay: Date?
    var dueDate: Date?
    var waitingUntil: Date?
    var status: ItemStatus
    var isReference: Bool
    var isArchived: Bool
    var updatedAt: Date
}

/// Why an item was picked. Every case maps to a fact the user entered; nothing is inferred.
enum NowReason: Equatable {
    case pinnedToday
    case overdue
    case dueToday
    case dueSoon
    /// The "waiting until" date the user chose has arrived.
    case backFromWaiting
    /// Fallback: the item the user touched most recently.
    case recent
}

struct NowPick: Equatable {
    var id: UUID
    var reason: NowReason
    /// True when a time budget was chosen but this step has no duration set.
    var durationUnknown: Bool
}

struct NowResult: Equatable {
    var primary: NowPick?
    var alternatives: [NowPick]
    /// Open steps that were left out only because they are longer than the chosen time.
    var hiddenByTime: Int

    static let empty = NowResult(primary: nil, alternatives: [], hiddenByTime: 0)
}

/// Simple, explainable ordering: pinned today, then confirmed dates, then items back from waiting, then recency.
/// With a time budget, steps longer than the budget are left out, steps with a known fitting duration come
/// before steps whose duration was never set (those are still offered, flagged as unknown).
enum NowEngine {
    static let maxAlternatives = 2

    static func recommend(_ candidates: [NowCandidate], availableMinutes: Int?, now: Date,
                          calendar: Calendar = .current) -> NowResult {
        let eligible = candidates.filter { isEligible($0, now: now) }
        var hiddenByTime = 0
        var ranked: [(candidate: NowCandidate, reason: NowReason, rank: Int, unknown: Bool)] = []
        for candidate in eligible {
            if let budget = availableMinutes, let minutes = candidate.minutes, minutes > budget {
                hiddenByTime += 1
                continue
            }
            let (reason, rank) = classify(candidate, now: now, calendar: calendar)
            ranked.append((candidate, reason, rank, availableMinutes != nil && candidate.minutes == nil))
        }
        ranked.sort { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            if a.unknown != b.unknown { return !a.unknown }
            // A missing date sorts as "far away" so the ordering stays consistent.
            let da = a.candidate.dueDate ?? .distantFuture, db = b.candidate.dueDate ?? .distantFuture
            if da != db { return da < db }
            if a.candidate.updatedAt != b.candidate.updatedAt { return a.candidate.updatedAt > b.candidate.updatedAt }
            return a.candidate.id.uuidString < b.candidate.id.uuidString
        }
        let picks = ranked.prefix(1 + maxAlternatives).map {
            NowPick(id: $0.candidate.id, reason: $0.reason, durationUnknown: $0.unknown)
        }
        return NowResult(primary: picks.first, alternatives: Array(picks.dropFirst()), hiddenByTime: hiddenByTime)
    }

    /// Reference-only, step-less, finished, archived and still-waiting items are never recommended.
    static func isEligible(_ c: NowCandidate, now: Date) -> Bool {
        guard !c.isArchived, !c.isReference, c.hasNextStep, c.status != .done else { return false }
        if c.status == .waiting {
            guard let until = c.waitingUntil, until <= now else { return false }
        }
        return true
    }

    private static func classify(_ c: NowCandidate, now: Date, calendar: Calendar) -> (NowReason, Int) {
        if let pinned = c.pinnedDay, calendar.isDate(pinned, inSameDayAs: now) { return (.pinnedToday, 0) }
        if let due = c.dueDate {
            let today = calendar.startOfDay(for: now)
            let dueDay = calendar.startOfDay(for: due)
            if dueDay < today { return (.overdue, 1) }
            if dueDay == today { return (.dueToday, 2) }
            if c.status != .waiting,
               let days = calendar.dateComponents([.day], from: today, to: dueDay).day, days <= 3 { return (.dueSoon, 4) }
        }
        if c.status == .waiting { return (.backFromWaiting, 3) }
        return (.recent, 5)
    }
}

extension Item {
    var nowCandidate: NowCandidate {
        NowCandidate(id: id, hasNextStep: hasNextStep, minutes: nextStepMinutes, pinnedDay: pinnedDay,
                     dueDate: dueDate, waitingUntil: waitingUntil, status: status, isReference: isReference,
                     isArchived: isArchived, updatedAt: updatedAt)
    }
}
