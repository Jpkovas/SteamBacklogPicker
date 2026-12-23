import AppKit
@testable import SteamBacklogPickerMac

/// Invented games with the shape of a real library: a few obsessions, many good intentions.
/// Their covers are drawn here, so pictures of the app need nobody's artwork.
enum DemoLibrary {
    private static let gigabyte = 1_073_741_824.0
    private static let action = 1, strategy = 2, rpg = 3, casual = 4, racing = 9, sports = 18, indie = 23, adventure = 25, simulation = 28

    private struct Sample {
        let title: String
        let studio: String
        let year: Int
        let minutes: Int
        let idleDays: Double?
        let reviews: Int?
        let genres: [Int]
        var gigabytes: Double?
        var recentMinutes: Int?
        var achievements: AchievementProgress?
        var metacritic: Int?
        var collections: [String] = []
    }

    private static let samples = [
        Sample(title: "Last Lantern", studio: "Two Moths", year: 2021, minutes: 0, idleDays: nil, reviews: 96, genres: [casual, adventure, indie], gigabytes: 4.2, achievements: AchievementProgress(unlocked: 0, total: 31), metacritic: 90, collections: ["Backlog", "Histórias curtas"]),
        Sample(title: "Neon Orchard", studio: "Pomar Digital", year: 2023, minutes: 41, idleDays: 412, reviews: 93, genres: [simulation, casual], gigabytes: 2.8, achievements: AchievementProgress(unlocked: 3, total: 40), collections: ["Backlog"]),
        Sample(title: "Drift Cartographer", studio: "Northbound Ink", year: 2019, minutes: 7_350, idleDays: 2, reviews: 91, genres: [adventure, simulation], gigabytes: 11, recentMinutes: 380, metacritic: 84),
        Sample(title: "Paper Kingdoms", studio: "Folded Crown", year: 2018, minutes: 14_210, idleDays: 95, reviews: 88, genres: [strategy], gigabytes: 7.5),
        Sample(title: "Brass Monsoon", studio: "Gear & Tide", year: 2022, minutes: 0, idleDays: nil, reviews: 87, genres: [action, rpg], gigabytes: 92, metacritic: 86),
        Sample(title: "Quiet Orbit", studio: "Apoapse", year: 2020, minutes: 262, idleDays: 611, reviews: 95, genres: [casual, indie], achievements: AchievementProgress(unlocked: 9, total: 24)),
        Sample(title: "Salt and Circuit", studio: "Maré Alta", year: 2024, minutes: 95, idleDays: 9, reviews: 90, genres: [rpg, indie], gigabytes: 3.4, recentMinutes: 95),
        Sample(title: "Moss Engine", studio: "Verdigris", year: 2017, minutes: 0, idleDays: nil, reviews: 78, genres: [simulation]),
        Sample(title: "Cinder Rally", studio: "Hairpin", year: 2021, minutes: 540, idleDays: 190, reviews: 84, genres: [racing, sports], gigabytes: 38),
        Sample(title: "Tiny Parliament", studio: "Quorum Games", year: 2022, minutes: 28, idleDays: 233, reviews: 92, genres: [strategy, simulation]),
        Sample(title: "Volt Monastery", studio: "Static Choir", year: 2023, minutes: 0, idleDays: nil, reviews: 97, genres: [action, indie], gigabytes: 1.6, metacritic: 91),
        Sample(title: "Hollow Tide", studio: "Undertow", year: 2016, minutes: 3_120, idleDays: 1_480, reviews: 89, genres: [action, adventure]),
        Sample(title: "Thousand Tiny Trains", studio: "Bitola Larga", year: 2020, minutes: 1_980, idleDays: 47, reviews: 90, genres: [simulation, strategy], gigabytes: 4.9),
        Sample(title: "Night Shift at the Observatory", studio: "Perigee", year: 2019, minutes: 0, idleDays: nil, reviews: 91, genres: [adventure]),
        Sample(title: "Harbor of Crows", studio: "Corvid Works", year: 2015, minutes: 16, idleDays: 2_310, reviews: 72, genres: [rpg]),
        Sample(title: "Small Gods of Route 9", studio: "Milepost", year: 2022, minutes: 0, idleDays: nil, reviews: 95, genres: [adventure, rpg]),
        Sample(title: "Copper Saints", studio: "Oficina 47", year: 2023, minutes: 0, idleDays: nil, reviews: 82, genres: [action]),
        Sample(title: "Sable Court", studio: "Black Velvet", year: 2020, minutes: 5_230, idleDays: 16, reviews: 85, genres: [rpg, strategy], gigabytes: 54, recentMinutes: 210),
        Sample(title: "Ember Protocol", studio: "Redline", year: 2017, minutes: 9_600, idleDays: 700, reviews: 80, genres: [action]),
        Sample(title: "Grumpy Mage Tower", studio: "Pint Size", year: 2023, minutes: 0, idleDays: nil, reviews: 89, genres: [strategy]),
        Sample(title: "Lichen", studio: "Verdigris", year: 2024, minutes: 0, idleDays: nil, reviews: nil, genres: [indie]),
        Sample(title: "The Umbrella Heist", studio: "Corvid Works", year: 2019, minutes: 0, idleDays: nil, reviews: 83, genres: [action, adventure]),
        Sample(title: "Second Winter", studio: "Cold Snap", year: 2018, minutes: 0, idleDays: nil, reviews: 87, genres: [action, rpg], gigabytes: 47),
        Sample(title: "Bright Machinery", studio: "Static Choir", year: 2023, minutes: 0, idleDays: nil, reviews: 96, genres: [strategy, indie], metacritic: 92)
    ]

    static func games(coversIn folder: URL) throws -> [GameEntry] {
        try samples.enumerated().map { index, sample in
            let cover = folder.appendingPathComponent("\(index).jpg")
            try drawCover(seed: index).write(to: cover)
            var game = testGame(
                UInt32(90_000_010 + index * 10), sample.title, minutes: sample.minutes, recentMinutes: sample.recentMinutes,
                idleDays: sample.idleDays, installed: sample.gigabytes != nil, size: sample.gigabytes.map { Int64($0 * gigabyte) },
                metadata: GameMetadata(
                    genreIds: sample.genres, reviewPercentage: sample.reviews, metacriticScore: sample.metacritic,
                    releaseDate: Calendar(identifier: .gregorian).date(from: DateComponents(year: sample.year, month: 1 + index % 12, day: 9)),
                    controllerSupport: .full, developer: sample.studio
                )
            )
            // The family lends some of what is not installed.
            game.ownershipType = sample.gigabytes == nil && index.isMultiple(of: 3) ? .familyShared : .owned
            game.achievements = sample.achievements
            game.tags = sample.collections
            game.coverURL = cover
            return game
        }
    }

    /// Hills under a sun, in the proportion of a Steam header.
    private static func drawCover(seed: Int) throws -> Data {
        let palettes: [(sky: UInt32, horizon: UInt32, sun: UInt32, ground: UInt32)] = [
            (0x1B1036, 0xE8615A, 0xFFD27A, 0x160B24), (0x062B3F, 0x3FB6A8, 0xF4F1C9, 0x04161F), (0x2A1A5E, 0xF08A4B, 0xFFE3A3, 0x1A0F33),
            (0x0B1D3A, 0x5B8DEF, 0xE9F1FF, 0x07101F), (0x3A0F2B, 0xE0457B, 0xFFC4A8, 0x1E0715), (0x10321F, 0x8CC152, 0xFDF6B2, 0x081A10)
        ]
        let palette = palettes[seed % palettes.count]
        let width = 920, height = 430
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else {
            throw CocoaError(.fileWriteUnknown)
        }

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        NSGradient(starting: color(palette.horizon), ending: color(palette.sky))?
            .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)
        color(palette.sun).setFill()
        NSBezierPath(ovalIn: NSRect(x: 180 + seed * 97 % 520, y: 210 + seed * 31 % 90, width: 92, height: 92)).fill()
        for layer in 0..<4 {
            let hill = NSBezierPath()
            hill.move(to: NSPoint(x: 0, y: 0))
            for x in stride(from: 0, through: width, by: 8) {
                let wave = sin(Double(x) * 0.006 + Double(seed + layer * 2)) * 34 + sin(Double(x) * 0.019 + Double(seed * 3 + layer)) * 11
                hill.line(to: NSPoint(x: Double(x), y: Double(210 - layer * 52) + wave))
            }
            hill.line(to: NSPoint(x: width, y: 0))
            hill.close()
            (color(palette.horizon).blended(withFraction: 0.4 + 0.2 * Double(layer), of: color(palette.ground)) ?? .black).setFill()
            hill.fill()
        }
        context.flushGraphics()

        guard let data = bitmap.representation(using: .jpeg, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data
    }

    private static func color(_ rgb: UInt32) -> NSColor {
        NSColor(
            deviceRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1
        )
    }
}
