import Foundation

/// A headline number.
struct ReportTile: Identifiable, Equatable {
    let label: String
    let value: String

    var id: String { label }
}

/// One bar of a ranking. Opening it lists the games behind it.
struct ReportBar: Identifiable, Equatable {
    let group: GameGroup
    let label: String
    let value: String
    /// Length relative to the largest bar of the ranking, from 0 to 1.
    let fraction: Double
    /// The whole story in a sentence, used by tooltips and screen readers.
    let detail: String

    var id: GameGroup { group }
}

/// A game highlighted by the report.
struct ReportGame: Identifiable, Equatable {
    let game: GameEntry
    let value: String

    var id: String { game.id }
}

/// The report about the library in the interface language, ready to be shown.
struct BacklogReport: Equatable {
    /// False when Steam has no activity on record, which makes every percentage meaningless.
    let hasActivityData: Bool
    /// Share of the library that was never opened.
    let headline: String
    let quip: String
    let tiles: [ReportTile]
    let playtimeBars: [ReportBar]
    let genreBars: [ReportBar]
    let mostPlayed: [ReportGame]
    let mostPlayedHelp: String
    let forgottenGems: [ReportGame]
    let forgottenGemsHelp: String
    let idleGames: [ReportGame]
    let idleHelp: String
    let projection: String
    /// How many of the drawn games were actually played afterwards.
    let followThrough: String
    /// Nil when every game has a record.
    let untracked: String?

    init(_ insights: BacklogInsights, followThrough: FollowThrough, formatter: GameTextFormatter) {
        hasActivityData = insights.trackedGames > 0
        headline = formatter.percentage(ofRatio: insights.neverPlayedRatio)
        quip = formatter.text("Insights_Quip_" + Self.quipLevel(insights.neverPlayedRatio))
        tiles = [
            ReportTile(label: formatter.text("Insights_Games"), value: formatter.number(insights.totalGames)),
            ReportTile(label: formatter.text("Insights_NeverOpened"), value: formatter.number(insights.neverPlayed)),
            ReportTile(label: formatter.text("Insights_Playtime"), value: formatter.playtime(minutes: insights.playtimeMinutes)),
            ReportTile(label: formatter.text("Insights_Recent"), value: formatter.playtime(minutes: insights.recentPlaytimeMinutes))
        ]

        let largestBand = insights.playtimeBands.map(\.games).max() ?? 0
        let bandTotal = insights.playtimeBands.reduce(0) { $0 + $1.games }
        playtimeBars = insights.playtimeBands.map { band in
            let label = formatter.playtimeBand(band.band)
            let share = Self.fraction(band.games, of: bandTotal)
            return ReportBar(
                group: .playtime(band.band),
                label: label,
                value: formatter.number(band.games),
                fraction: Self.fraction(band.games, of: largestBand),
                detail: formatter.format("Insights_BandDetail", label, formatter.gameCount(band.games), formatter.percentage(ofRatio: share))
            )
        }

        let largestGenre = insights.genres.map(\.games).max() ?? 0
        genreBars = insights.genres.compactMap { genre in
            guard let label = StoreGenres.name(genre.genreId, language: formatter.language) else { return nil }
            return ReportBar(
                group: .genre(genre.genreId),
                label: label,
                value: formatter.number(genre.games),
                fraction: Self.fraction(genre.games, of: largestGenre),
                detail: formatter.format(
                    "Insights_GenreDetail", label, formatter.gameCount(genre.games),
                    formatter.number(genre.neverPlayed), formatter.playtime(minutes: genre.playtimeMinutes)
                )
            )
        }

        mostPlayed = insights.mostPlayed.map { ReportGame(game: $0, value: formatter.playtime(minutes: $0.playtimeMinutes ?? 0)) }
        mostPlayedHelp = insights.mostPlayed.isEmpty
            ? formatter.text("Insights_MostPlayedEmpty")
            : formatter.format("Insights_MostPlayedHelp", formatter.percentage(ofRatio: insights.mostPlayedShare))
        forgottenGems = insights.forgottenGems.map { game in
            let praise = game.metadata.reviewPercentage.map(formatter.percentage) ?? game.metadata.metacriticScore.map(formatter.number)
            return ReportGame(game: game, value: praise ?? "")
        }
        forgottenGemsHelp = formatter.text(insights.forgottenGems.isEmpty ? "Insights_GemsEmpty" : "Insights_GemsHelp")
        idleGames = insights.largestIdleGames.map { ReportGame(game: $0, value: formatter.size($0.sizeOnDisk ?? 0)) }
        idleHelp = insights.idleGames == 0
            ? formatter.text("Insights_IdleEmpty")
            : formatter.format("Insights_IdleHelp", formatter.gameCount(insights.idleGames), formatter.size(insights.idleBytes))

        if let pile = insights.projection {
            if let duration = pile.duration {
                projection = formatter.format(
                    "Insights_Projection", formatter.gameCount(pile.games), formatter.playtime(minutes: pile.assumedMinutesPerGame),
                    formatter.playtime(minutes: insights.recentPlaytimeMinutes), formatter.span(duration)
                )
            } else {
                projection = formatter.format("Insights_ProjectionNever", formatter.gameCount(pile.games))
            }
        } else {
            projection = formatter.text("Insights_ProjectionDone")
        }

        self.followThrough = followThrough.draws == 0
            ? formatter.text("Insights_FollowEmpty")
            : formatter.format("Insights_Follow", formatter.number(followThrough.played), formatter.number(followThrough.draws))
        let untrackedGames = insights.totalGames - insights.trackedGames
        untracked = untrackedGames == 0 ? nil : formatter.format("Insights_Untracked", formatter.gameCount(untrackedGames))
    }

    private static func fraction(_ value: Int, of total: Int) -> Double {
        total == 0 ? 0 : Double(value) / Double(total)
    }

    private static func quipLevel(_ neverPlayedRatio: Double) -> String {
        switch neverPlayedRatio {
        case ...0:
            return "None"
        case ..<0.25:
            return "Low"
        case ..<0.5:
            return "Medium"
        case ..<0.75:
            return "High"
        default:
            return "Extreme"
        }
    }
}
