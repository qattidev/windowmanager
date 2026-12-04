import Foundation

public struct WindowCandidateMatch: Equatable, Sendable {
    public let entry: PresetWindowEntry
    public let snapshot: WindowSnapshot
    public let score: Int

    public init(entry: PresetWindowEntry, snapshot: WindowSnapshot, score: Int) {
        self.entry = entry
        self.snapshot = snapshot
        self.score = score
    }
}

public struct WindowMatchResult: Equatable, Sendable {
    public let matches: [WindowCandidateMatch]
    public let unmatchedEntries: [PresetWindowEntry]

    public init(matches: [WindowCandidateMatch], unmatchedEntries: [PresetWindowEntry]) {
        self.matches = matches
        self.unmatchedEntries = unmatchedEntries
    }
}

public struct WindowCandidateMatcher: Sendable {
    public static let exactTitleScore = 100
    public static let substringTitleScore = 50
    public static let sameDisplayScore = 20
    public static let sameWindowIndexScore = 10

    public init() {}

    public func match(
        entries: [PresetWindowEntry],
        candidates: [WindowSnapshot],
        candidateDisplayUUIDs: [UInt32: String] = [:]
    ) -> WindowMatchResult {
        let orderedCandidates = candidates.sorted(by: { $0.zOrderIndex < $1.zOrderIndex })

        var perAppCounter: [String: Int] = [:]
        var candidateIndexWithinApp: [UInt32: Int] = [:]
        for candidate in orderedCandidates {
            let bundle = candidate.identity.bundleIdentifier
            let appIndex = perAppCounter[bundle, default: 0]
            candidateIndexWithinApp[candidate.identity.windowID] = appIndex
            perAppCounter[bundle] = appIndex + 1
        }

        struct ScoredPair {
            let entryIndex: Int
            let candidateIndex: Int
            let score: Int
            let entryZOrder: Int
        }

        var scoredPairs: [ScoredPair] = []
        for (entryIndex, entry) in entries.enumerated() {
            for (candidateIndex, candidate) in orderedCandidates.enumerated() {
                guard candidate.identity.bundleIdentifier == entry.bundleIdentifier else {
                    continue
                }
                let score = Self.computeScore(
                    entry: entry,
                    candidate: candidate,
                    candidateDisplayUUID: candidateDisplayUUIDs[candidate.identity.windowID],
                    candidateWindowIndexWithinApp: candidateIndexWithinApp[candidate.identity.windowID]
                )
                scoredPairs.append(
                    ScoredPair(
                        entryIndex: entryIndex,
                        candidateIndex: candidateIndex,
                        score: score,
                        entryZOrder: entry.zOrderIndex
                    )
                )
            }
        }

        scoredPairs.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            if lhs.entryZOrder != rhs.entryZOrder {
                return lhs.entryZOrder < rhs.entryZOrder
            }
            if lhs.entryIndex != rhs.entryIndex {
                return lhs.entryIndex < rhs.entryIndex
            }
            return lhs.candidateIndex < rhs.candidateIndex
        }

        var claimedEntries = Set<Int>()
        var claimedCandidates = Set<Int>()
        var matches: [WindowCandidateMatch] = []

        for pair in scoredPairs {
            guard !claimedEntries.contains(pair.entryIndex),
                  !claimedCandidates.contains(pair.candidateIndex) else {
                continue
            }
            claimedEntries.insert(pair.entryIndex)
            claimedCandidates.insert(pair.candidateIndex)
            matches.append(
                WindowCandidateMatch(
                    entry: entries[pair.entryIndex],
                    snapshot: orderedCandidates[pair.candidateIndex],
                    score: pair.score
                )
            )
        }

        let unmatched = entries.enumerated().compactMap { index, entry in
            claimedEntries.contains(index) ? nil : entry
        }

        return WindowMatchResult(matches: matches, unmatchedEntries: unmatched)
    }

    public static func computeScore(
        entry: PresetWindowEntry,
        candidate: WindowSnapshot,
        candidateDisplayUUID: String?,
        candidateWindowIndexWithinApp: Int?
    ) -> Int {
        var score = 0

        if let hint = entry.windowTitleHint, !hint.isEmpty, !candidate.title.isEmpty {
            if hint == candidate.title {
                score += exactTitleScore
            } else if candidate.title.localizedCaseInsensitiveContains(hint) ||
                        hint.localizedCaseInsensitiveContains(candidate.title) {
                score += substringTitleScore
            }
        }

        if let candidateDisplayUUID, candidateDisplayUUID == entry.displayUUID {
            score += sameDisplayScore
        }

        if let candidateWindowIndexWithinApp,
           candidateWindowIndexWithinApp == entry.windowIndexWithinApp {
            score += sameWindowIndexScore
        }

        return score
    }
}
