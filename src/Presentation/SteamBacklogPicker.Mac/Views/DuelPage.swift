import AppKit
import SwiftUI

/// Two games at a time, until one is left.
struct DuelPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        if let duel = store.duel {
            if let champion = duel.champion {
                DuelResult(champion: store.currentData(of: champion), size: duel.size)
            } else {
                DuelArena(duel: duel)
            }
        } else {
            DuelIntro()
        }
    }
}

private struct DuelIntro: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "flag.2.crossed.fill")
                .font(.system(size: 46))
                .foregroundStyle(LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                .accessibilityHidden(true)

            Text(store.text("Duel_IntroTitle"))
                .font(.system(size: 26, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)

            Text(store.isRefreshing ? store.text("Status_LoadingLibrary") : store.duelIntro)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityIdentifier("Duel_Intro")

            Button {
                store.startDuel()
            } label: {
                Text(store.text("Duel_Start"))
                    .frame(minWidth: 150)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!store.canStartDuel)
            .padding(.top, 24)
            .accessibilityIdentifier("Duel_Start")
        }
        .frame(maxWidth: 420)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface()
    }
}

private struct DuelArena: View {
    private static let versusWidth: CGFloat = 64
    /// Everything but the pictures: progress, texts with a title in two lines, buttons and gaps.
    private static let heightWithoutArtwork: CGFloat = 306

    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let duel: DuelBracket

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(progress)
                        .font(.system(size: 15, weight: .semibold))
                        .accessibilityIdentifier("Duel_Progress")
                    ProgressView(value: Double(duel.decidedMatches), total: Double(duel.totalMatches))
                        .accessibilityLabel(progress)
                }

                if let left = duel.left, let right = duel.right {
                    HStack(spacing: 0) {
                        DuelCard(game: store.currentData(of: left), side: .left, artworkHeight: artworkHeight(in: geometry.size))
                        Text(store.text("Duel_Versus"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .background(Color(nsColor: .controlBackgroundColor), in: Circle())
                            .overlay { Circle().stroke(.separator) }
                            .frame(width: Self.versusWidth)
                            .accessibilityHidden(true)
                        DuelCard(game: store.currentData(of: right), side: .right, artworkHeight: artworkHeight(in: geometry.size))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: duel)
                }

                HStack(spacing: 10) {
                    Button(store.text("Duel_Undo")) {
                        unlessHeld { store.undoDuel() }
                    }
                    // The key sends this code. The "delete" of SwiftUI is the one that menus use, and it never matches here.
                    .keyboardShortcut("\u{7F}", modifiers: [])
                    .disabled(!store.canUndoDuel)
                    .accessibilityIdentifier("Duel_Undo")

                    Button(store.text("Duel_Quit")) {
                        store.endDuel()
                    }
                    .accessibilityIdentifier("Duel_Quit")

                    Spacer()

                    Text(store.text("Duel_Keys"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .controlSize(.large)

                Spacer(minLength: 0)
            }
        }
        .onChange(of: progress) { ScreenReader.announce($0) }
    }

    private var progress: String {
        store.formatter.format(
            "Duel_Progress", store.text("Duel_Round_\(duel.contendersInRound)"), String(duel.match), String(duel.matchesInRound)
        )
    }

    /// The whole header picture when it fits, and less than that in a wide and short window.
    private func artworkHeight(in size: CGSize) -> CGFloat {
        let cardWidth = (size.width - Self.versusWidth) / 2
        return max(120, min(cardWidth / ArtworkMetrics.headerRatio, size.height - Self.heightWithoutArtwork))
    }
}

/// Holding a key would otherwise decide a whole duel at once.
@MainActor
private func unlessHeld(_ choice: () -> Void) {
    if let event = NSApplication.shared.currentEvent, event.type == .keyDown, event.isARepeat {
        return
    }
    choice()
}

private struct DuelCard: View {
    @EnvironmentObject private var store: AppStore
    let game: GameEntry
    let side: DuelBracket.Side
    let artworkHeight: CGFloat

    var body: some View {
        let now = store.now()
        let activity = store.formatter.activity(game, now: now)
        let description = store.formatter.description(game)

        Button {
            unlessHeld { store.chooseContender(side) }
        } label: {
            // The stack lets the next game fade in over the one that leaves.
            ZStack {
                VStack(alignment: .leading, spacing: 0) {
                    GameArtwork(urls: game.artworkURLs) {
                        ArtworkPlaceholder()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: artworkHeight)
                    .clipped()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(game.title)
                            .font(.system(size: 20, weight: .semibold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(store.installStateText(game))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if !activity.isEmpty {
                            Text(activity)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if !description.isEmpty {
                            Text(description)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(store.text("Duel_Pick"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .font(.system(size: 13))
                    .padding(18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .id(game.id)
                .transition(.opacity)
            }
        }
        .buttonStyle(DuelCardStyle())
        .keyboardShortcut(side == .left ? .leftArrow : .rightArrow, modifiers: [])
        .accessibilityIdentifier(side == .left ? "Duel_LeftCard" : "Duel_RightCard")
        .accessibilityLabel(store.formatter.format("Duel_PickAutomation", game.title))
        .accessibilityValue([store.installStateText(game), activity, description].filter { !$0.isEmpty }.joined(separator: ". "))
    }
}

private struct DuelCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration)
    }

    private struct Card: View {
        let configuration: Configuration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isHovering ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: isHovering ? 2 : 1)
                }
                .opacity(configuration.isPressed ? 0.85 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onHover { isHovering = $0 }
        }
    }
}

private struct DuelResult: View {
    @EnvironmentObject private var store: AppStore
    let champion: GameEntry
    let size: Int

    var body: some View {
        let activity = store.formatter.activity(champion, now: store.now())

        HStack(spacing: 28) {
            GameArtwork(urls: champion.artworkURLs) {
                ArtworkPlaceholder()
            }
            .aspectRatio(ArtworkMetrics.headerRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(store.text("Duel_Champion"))
                Text(champion.title)
                    .font(.system(size: 32, weight: .bold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("Duel_ChampionTitle")
                Text(store.formatter.format("Duel_ChampionHelp", store.gameCount(size)))
                    .foregroundStyle(.secondary)
                if !activity.isEmpty {
                    Text(activity)
                        .foregroundStyle(.secondary)
                }

                FlowLayout(spacing: 10) {
                    if store.canLaunchSelectedGame {
                        Button {
                            store.openSelectedGame()
                        } label: {
                            Label(store.text("GameDetails_PlayButton"), systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("Duel_Play")
                        .accessibilityLabel(store.text("GameDetails_PlayButton_Automation"))
                    } else if store.canInstallSelectedGame {
                        Button(store.text("GameDetails_InstallButton")) {
                            store.installSelectedGame()
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("Duel_Install")
                        .accessibilityLabel(store.text("GameDetails_InstallButton_Automation"))
                    }

                    Button(store.text("Duel_Details")) {
                        store.page = .discover
                    }
                    .accessibilityIdentifier("Duel_Details")

                    Button(store.text("Duel_Again")) {
                        store.startDuel()
                    }
                    .disabled(!store.canStartDuel)
                    .accessibilityIdentifier("Duel_Again")
                }
                .controlSize(.large)
                .padding(.top, 14)
            }
            .font(.system(size: 14))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(28)
        .cardSurface()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { ScreenReader.announce(store.statusMessage) }
    }
}

/// Holds the place of a picture that Steam never downloaded.
private struct ArtworkPlaceholder: View {
    var body: some View {
        ZStack {
            Color(nsColor: .textBackgroundColor)
                .opacity(0.55)
            Image(systemName: "gamecontroller")
                .font(.system(size: 34))
                .foregroundStyle(.tertiary)
        }
        .accessibilityHidden(true)
    }
}
