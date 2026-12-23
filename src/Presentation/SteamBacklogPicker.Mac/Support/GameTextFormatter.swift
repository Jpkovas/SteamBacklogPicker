import Foundation

/// One line of the fact sheet of a game.
struct GameFact: Identifiable, Equatable {
    let label: String
    let value: String

    var id: String { label }
}

/// Turns game facts into short sentences in the interface language.
struct GameTextFormatter {
    static let separator = " · "
    private static let genreLimit = 3
    private static let secondsPerDay: TimeInterval = 86_400
    private static let daysPerMonth = 30.0
    private static let daysPerYear = 365.25

    let language: AppLanguage
    var calendar = Calendar.current

    func text(_ key: String) -> String {
        Localization.text(key, language: language)
    }

    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: Localization.locale(language), arguments: arguments)
    }

    func gameCount(_ count: Int) -> String {
        Localization.gameCount(count, language: language)
    }

    func playtime(minutes: Int) -> String {
        guard minutes >= 60 else { return format("Time_Minutes", String(max(0, minutes))) }
        let hours = Double(minutes) / 60
        return format("Time_Hours", hours < 10 ? tenths(hours) : whole(hours))
    }

    /// Time that already passed, such as "5 days", "3 months" or "2 years". An incomplete unit does not count.
    func span(_ interval: TimeInterval) -> String {
        span(interval, rounding: .towardZero)
    }

    /// Time still to come. Leaving out the incomplete unit would promise the end too early.
    func forecast(_ interval: TimeInterval) -> String {
        span(interval, rounding: .toNearestOrAwayFromZero)
    }

    private func span(_ interval: TimeInterval, rounding: FloatingPointRoundingRule) -> String {
        let days = max(1, Int((interval / Self.secondsPerDay).rounded(.toNearestOrEven)))
        if days == 1 {
            return format("Time_Day", String(days))
        }
        // Each unit starts at two, which also keeps the plural right.
        if Double(days) < 2 * Self.daysPerMonth {
            return format("Time_Days", String(days))
        }
        if Double(days) < 2 * Self.daysPerYear {
            return format("Time_Months", number(Int((Double(days) / Self.daysPerMonth).rounded(rounding))))
        }
        return format("Time_Years", number(Int((Double(days) / Self.daysPerYear).rounded(rounding))))
    }

    /// Compares calendar days, because a session last night happened "yesterday" even eight hours ago.
    func ago(_ moment: Date, now: Date) -> String {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: moment), to: calendar.startOfDay(for: now)
        ).day ?? 0
        switch days {
        case ...0:
            return text("Time_Today")
        case 1:
            return text("Time_Yesterday")
        default:
            return format("Time_Ago", span(TimeInterval(days) * Self.secondsPerDay))
        }
    }

    func size(_ bytes: Int64) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824
        guard gigabytes >= 1 else { return whole(Double(bytes) / 1_048_576) + "\u{A0}MB" }
        return (gigabytes < 100 ? tenths(gigabytes) : whole(gigabytes)) + "\u{A0}GB"
    }

    func month(_ date: Date) -> String {
        write(date, as: "MMM yyyy", in: TimeZone(secondsFromGMT: 0))
    }

    private func write(_ date: Date, as format: String, in timeZone: TimeZone?) -> String {
        let formatter = DateFormatter()
        formatter.locale = Localization.locale(language)
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    func dateAndTime(_ moment: Date) -> String {
        write(moment, as: language == .portuguese ? "dd/MM/yyyy HH:mm" : "M/d/yyyy h:mm a", in: calendar.timeZone)
    }

    func time(_ moment: Date) -> String {
        write(moment, as: "HH:mm", in: calendar.timeZone)
    }

    func number(_ value: Int) -> String {
        whole(Double(value))
    }

    func percentage(_ value: Int) -> String {
        "\(value)%"
    }

    func percentage(ofRatio ratio: Double) -> String {
        let percentage = ratio * 100
        if percentage <= 0 {
            return "0%"
        }
        if percentage < 1 {
            return "<1%"
        }
        // Rounding 99.6% up would claim that nothing is left.
        if percentage > 99, percentage < 100 {
            return "99%"
        }
        return "\(Int(percentage.rounded()))%"
    }

    /// The joke about the share of the library that was never opened.
    func quip(neverPlayedRatio: Double) -> String {
        switch neverPlayedRatio {
        case ...0:
            return text("Insights_Quip_None")
        case ..<0.25:
            return text("Insights_Quip_Low")
        // Half still belongs here, because the next one says "more than half".
        case ...0.5:
            return text("Insights_Quip_Medium")
        case ..<0.75:
            return text("Insights_Quip_High")
        default:
            return text("Insights_Quip_Extreme")
        }
    }

    /// Odds keep a decimal place, since a fair draw in a large library is well below 1%.
    func odds(_ chance: Double) -> String {
        let percentage = chance * 100
        if percentage > 0, percentage < 0.1 {
            return "<" + tenths(0.1) + "%"
        }
        return (percentage < 10 ? tenths(percentage, minimumDigits: 1) : "\(Int(percentage.rounded()))") + "%"
    }

    func playtimeBand(_ band: PlaytimeBand) -> String {
        text("Playtime_" + band.rawValue)
    }

    func genres(_ game: GameEntry) -> String {
        game.metadata.genreIds
            .compactMap { StoreVocabulary.genreName($0, language: language) }
            .prefix(Self.genreLimit)
            .joined(separator: ", ")
    }

    func reason(_ reason: DrawReason, now: Date) -> String {
        switch reason {
        case .wantToPlay:
            return text("Reason_WantToPlay")
        case .playing:
            return text("Reason_Playing")
        case .neverPlayed:
            return text("Reason_NeverPlayed")
        case let .longUntouched(idle):
            return format("Reason_LongUntouched", span(idle))
        case let .recentlyPlayed(lastPlayed):
            return format("Reason_RecentlyPlayed", ago(lastPlayed, now: now))
        case let .barelyPlayed(minutes):
            return format("Reason_BarelyPlayed", playtime(minutes: minutes))
        case let .acclaimed(reviews?):
            return format("Reason_AcclaimedShare", percentage(reviews))
        case .acclaimed(nil):
            return text("Reason_Acclaimed")
        case let .criticsChoice(score):
            return format("Reason_CriticsChoice", number(score))
        case let .wellReviewed(reviews):
            return format("Reason_WellReviewed", percentage(reviews))
        case .quickSession:
            return text("Reason_QuickSession")
        }
    }

    /// Playtime, last session and reviews in one line. Empty when Steam knows nothing about them.
    func activity(_ game: GameEntry, now: Date) -> String {
        var parts: [String] = []
        if let playtime = playtimeFact(game) {
            parts.append(playtime)
        }
        if let lastPlayed = game.lastPlayed {
            parts.append(ago(lastPlayed, now: now))
        }
        if let reviews = game.metadata.reviewPercentage {
            parts.append(format("Fact_ReviewsValue", percentage(reviews)))
        }
        return parts.joined(separator: Self.separator)
    }

    /// Genres and studio in one line.
    func description(_ game: GameEntry) -> String {
        [genres(game), game.metadata.developer ?? ""].filter { !$0.isEmpty }.joined(separator: Self.separator)
    }

    /// Everything known about a game, most useful first.
    func facts(_ game: GameEntry, now: Date) -> [GameFact] {
        let metadata = game.metadata
        let isInstalled = game.installState == .installed
        let facts: [(key: String, value: String?)] = [
            ("Fact_Playtime", playtimeFact(game)),
            ("Fact_LastSession", game.lastPlayed.map { ago($0, now: now) }),
            ("Fact_Reviews", metadata.reviewPercentage.map { format("Fact_ReviewsValue", percentage($0)) }),
            ("Fact_Metacritic", metadata.metacriticScore.map(number)),
            ("Fact_Achievements", game.achievements.map { format("Fact_AchievementsValue", number($0.unlocked), number($0.total)) }),
            ("Fact_Genres", genres(game)),
            ("Fact_Developer", metadata.developer),
            ("Fact_Release", metadata.releaseDate.map(month)),
            ("Fact_Controller", controllerFact(metadata.controllerSupport)),
            ("Fact_Deck", deckFact(game.deckCompatibility)),
            ("Fact_Size", isInstalled ? game.sizeOnDisk.flatMap { $0 > 0 ? size($0) : nil } : nil)
        ]
        return facts.compactMap { fact in
            guard let value = fact.value, !value.isEmpty else { return nil }
            return GameFact(label: text(fact.key), value: value)
        }
    }

    private func playtimeFact(_ game: GameEntry) -> String? {
        if game.playState == .neverPlayed {
            return text("Fact_NeverOpened")
        }
        guard let minutes = game.playtimeMinutes, minutes > 0 else { return nil }
        return playtime(minutes: minutes)
    }

    private func controllerFact(_ support: ControllerSupport) -> String? {
        switch support {
        case .full:
            return text("Fact_ControllerFull")
        case .partial:
            return text("Fact_ControllerPartial")
        case .unknown:
            return nil
        }
    }

    private func deckFact(_ compatibility: SteamDeckCompatibility) -> String? {
        switch compatibility {
        case .verified:
            return text("Fact_DeckVerified")
        case .playable:
            return text("Fact_DeckPlayable")
        case .unsupported:
            return text("Fact_DeckUnsupported")
        case .unknown:
            return nil
        }
    }

    // Halves are rounded the way .NET does it, so that the same library shows the same numbers in every app.

    private func whole(_ value: Double) -> String {
        decimal(value.rounded(.toNearestOrEven))
    }

    private func tenths(_ value: Double, minimumDigits: Int = 0) -> String {
        decimal((value * 10).rounded() / 10, minimumDigits: minimumDigits)
    }

    private func decimal(_ rounded: Double, minimumDigits: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Localization.locale(language)
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = minimumDigits
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: rounded)) ?? String(rounded)
    }
}
