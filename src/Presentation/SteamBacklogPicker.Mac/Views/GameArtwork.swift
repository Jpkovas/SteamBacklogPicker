import AppKit
import SwiftUI

enum ArtworkMetrics {
    /// The proportion of a Steam header picture.
    static let headerRatio: CGFloat = 460 / 215
}

/// The first picture that loads, or the placeholder when none does. Screen readers skip the picture, because the title is always near it.
struct GameArtwork<Placeholder: View>: View {
    private struct Attempt {
        let urls: [URL]
        let picture: NSImage?
    }

    let urls: [URL]
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var latestAttempt: Attempt?

    var body: some View {
        // The same view can receive another game, and must not show the picture of the previous one.
        let attempt = latestAttempt?.urls == urls ? latestAttempt : nil

        Group {
            if let picture = attempt?.picture ?? ArtworkLoader.shared.picture(amongst: urls) {
                framed(Image(nsImage: picture))
                    .accessibilityHidden(true)
            } else if attempt != nil || urls.isEmpty {
                placeholder()
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .task(id: urls) {
            let picture = await ArtworkLoader.shared.load(amongst: urls)
            // A row that scrolled away tries again when it comes back.
            if !Task.isCancelled {
                latestAttempt = Attempt(urls: urls, picture: picture)
            }
        }
    }

    /// The whole picture over a blurred copy of itself, because pictures come in several proportions.
    private func framed(_ image: Image) -> some View {
        image
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                image
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 28)
                    .opacity(0.55)
            }
            .clipped()
    }
}

/// Holds the place of a picture that Steam never downloaded.
struct ArtworkPlaceholder: View {
    var symbolSize: CGFloat = 34

    var body: some View {
        ZStack {
            Color(nsColor: .textBackgroundColor)
                .opacity(0.55)
            Image(systemName: "gamecontroller")
                .font(.system(size: symbolSize))
                .foregroundStyle(.tertiary)
        }
        .accessibilityHidden(true)
    }
}

/// Keeps the latest pictures, so that lists can scroll without loading them over and over.
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    private let pictures = NSCache<NSURL, NSImage>()
    /// Addresses that answered without a picture. Asking again would only get the same answer.
    private var missing = Set<URL>()

    private init() {
        pictures.countLimit = 300
    }

    /// What can be shown right now. An earlier address that was not tried yet comes first, so it ends the search.
    func picture(amongst urls: [URL]) -> NSImage? {
        for url in urls {
            if let picture = picture(at: url) {
                return picture
            }
            if !url.isFileURL, !missing.contains(url) {
                return nil
            }
        }
        return nil
    }

    func load(amongst urls: [URL]) async -> NSImage? {
        for url in urls {
            if let picture = picture(at: url) {
                return picture
            }
            if let picture = await download(url) {
                return picture
            }
            if Task.isCancelled {
                return nil
            }
        }
        return nil
    }

    private func picture(at url: URL) -> NSImage? {
        if let picture = pictures.object(forKey: url as NSURL) {
            return picture
        }
        guard url.isFileURL, let picture = NSImage(contentsOf: url) else { return nil }
        pictures.setObject(picture, forKey: url as NSURL)
        return picture
    }

    private func download(_ url: URL) async -> NSImage? {
        // A lost connection says nothing about the picture, so only an answer counts as missing.
        guard
            !url.isFileURL, !missing.contains(url),
            let (data, response) = try? await URLSession.shared.data(from: url)
        else { return nil }
        guard (response as? HTTPURLResponse)?.statusCode == 200, let picture = NSImage(data: data) else {
            missing.insert(url)
            return nil
        }
        pictures.setObject(picture, forKey: url as NSURL)
        return picture
    }
}
