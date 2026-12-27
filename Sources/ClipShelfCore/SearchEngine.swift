import Foundation

public struct SearchResult: Equatable, Sendable {
    public let item: ClipItem
    public let score: Double
    public let matchedTerms: [String]

    public init(item: ClipItem, score: Double, matchedTerms: [String]) {
        self.item = item
        self.score = score
        self.matchedTerms = matchedTerms
    }
}

public struct SearchEngine: Sendable {
    public init() {}

    public func search(query: String, in items: [ClipItem], limit: Int? = nil) -> [SearchResult] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedQuery.isEmpty {
            let sorted = items.sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned {
                    return lhs.isPinned && !rhs.isPinned
                }
                return lhs.updatedAt > rhs.updatedAt
            }
            let results = sorted.map { SearchResult(item: $0, score: 1.0, matchedTerms: []) }
            return applyLimit(results, limit: limit)
        }

        let queryTerms = tokenize(normalizedQuery)
        var results: [SearchResult] = []

        for item in items {
            let evaluation = scoreItem(item, normalizedQuery: normalizedQuery, queryTerms: queryTerms)
            if evaluation.score > 0 {
                results.append(SearchResult(item: item, score: evaluation.score, matchedTerms: evaluation.matched))
            }
        }

        results.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            if lhs.item.isPinned != rhs.item.isPinned {
                return lhs.item.isPinned && !rhs.item.isPinned
            }
            return lhs.item.updatedAt > rhs.item.updatedAt
        }

        return applyLimit(results, limit: limit)
    }

    private func scoreItem(
        _ item: ClipItem,
        normalizedQuery: String,
        queryTerms: [String]
    ) -> (score: Double, matched: [String]) {
        let contentLower = item.content.lowercased()
        let sourceLower = (item.source ?? "").lowercased()
        let tagsLower = item.tags.map { $0.lowercased() }
        let candidateTokens = Set(tokenize(contentLower) + tokenize(sourceLower) + tagsLower)

        var score = 0.0
        var matched: [String] = []

        if contentLower.contains(normalizedQuery) {
            score += 10.0
        }
        if tagsLower.contains(where: { $0.contains(normalizedQuery) }) {
            score += 8.0
        }
        if !sourceLower.isEmpty && sourceLower.contains(normalizedQuery) {
            score += 4.0
        }

        for term in queryTerms {
            if candidateTokens.contains(term) || contentLower.contains(term) {
                score += 3.0
                matched.append(term)
            } else if term.count >= 3 {
                let maxDist = term.count >= 6 ? 2 : 1
                if candidateTokens.contains(where: { levenshtein($0, term) <= maxDist }) {
                    score += 1.5
                    matched.append(term)
                }
            }
        }

        if score > 0 && item.isPinned {
            score += 0.5
        }
        return (score: score, matched: Array(Set(matched)).sorted())
    }

    private func tokenize(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        if abs(a.count - b.count) > 2 { return abs(a.count - b.count) }

        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }

    private func applyLimit(_ results: [SearchResult], limit: Int?) -> [SearchResult] {
        guard let limit = limit, limit >= 0, results.count > limit else {
            return results
        }
        return Array(results.prefix(limit))
    }
}
