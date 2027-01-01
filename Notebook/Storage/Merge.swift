import Foundation

enum Merge {
    static func entries<Item>(mine: [Item], base: [Item], theirs: [Item], same: (Item, Item) -> Bool) -> [Item] {
        func has(_ list: [Item], _ item: Item) -> Bool { list.contains { same($0, item) } }
        let kept = mine.filter { !has(base, $0) || has(theirs, $0) }
        return kept + theirs.filter { !has(base, $0) && !has(kept, $0) }
    }

    static func book(mine: Book, base: Book?, theirs: Book) -> Book {
        var result = mine
        result.notes = entries(mine: mine.notes, base: base?.notes ?? [], theirs: theirs.notes) { $0.sameContent(as: $1) }
        guard let base else { return result }
        if mine.title == base.title { result.title = theirs.title }
        if mine.author == base.author { result.author = theirs.author }
        if mine.isReading == base.isReading { result.isReading = theirs.isReading }
        if mine.cover == base.cover { result.cover = theirs.cover }
        if mine.finished == base.finished { result.finished = theirs.finished }
        if mine.rating == base.rating { result.rating = theirs.rating }
        if mine.verdict == base.verdict {
            result.verdict = theirs.verdict
        } else if theirs.verdict != base.verdict, theirs.verdict != mine.verdict, !theirs.verdict.isEmpty {
            result.verdict = [mine.verdict, theirs.verdict].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        result.chapters = mine.chapters == base.chapters ? theirs.chapters : entries(mine: mine.chapters, base: base.chapters, theirs: theirs.chapters, same: ==)
        if mine.extra == base.extra { result.extra = theirs.extra }
        return result
    }

    static func todos(mine: [Todo], base: [Todo], theirs: [Todo]) -> [Todo] {
        func isSameTask(_ a: Todo, _ b: Todo) -> Bool { a.text == b.text && a.due == b.due }
        let merged = entries(mine: mine, base: base, theirs: theirs) { $0.sameContent(as: $1) }
        let own = Set(mine.map(\.id))
        return merged.filter { item in
            own.contains(item.id) || !(base.contains { isSameTask($0, item) } && merged.contains { own.contains($0.id) && isSameTask($0, item) })
        }
    }

    static func assessment(mine: Assessment, base: Assessment, theirs: Assessment) -> Assessment {
        Assessment(
            people: entries(mine: mine.allPeople, base: base.allPeople, theirs: theirs.allPeople, same: ==),
            own: entries(mine: mine.own, base: base.own, theirs: theirs.own, same: ==),
            answers: entries(mine: mine.answers, base: base.answers, theirs: theirs.answers) { $0.sameContent(as: $1) }
        ).complete()
    }

    static func pad(mine: DayPad, base: DayPad?, theirs: DayPad) -> DayPad {
        var result = mine
        result.entries = entries(mine: mine.entries, base: base?.entries ?? [], theirs: theirs.entries) { $0.sameContent(as: $1) }
        result.merge([])
        return result
    }
}
