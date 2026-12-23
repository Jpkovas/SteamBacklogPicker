import AppKit
import SwiftUI

enum ArtworkMetrics {
    /// The proportion of a Steam header picture.
    static let headerRatio: CGFloat = 460 / 215
}

/// The first picture that loads, or the placeholder when none does. Screen readers skip the picture, because the title is always near it.
struct GameArtwork<Placeholder: View>: View {
    let urls: [URL]
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var currentIndex = 0

    var body: some View {
        if currentIndex < urls.count {
            ArtworkCandidate(url: urls[currentIndex], onFailure: showNextCandidate)
                // A view reports its failure when it appears, so each candidate has to be a new view.
                .id(currentIndex)
                .accessibilityHidden(true)
        } else {
            placeholder()
        }
    }

    private func showNextCandidate() {
        guard currentIndex < urls.count else { return }
        DispatchQueue.main.async {
            currentIndex += 1
        }
    }
}

private struct ArtworkCandidate: View {
    let url: URL
    let onFailure: () -> Void

    var body: some View {
        if url.isFileURL {
            if let image = NSImage(contentsOf: url) {
                framed(Image(nsImage: image))
            } else {
                ProgressView()
                    .onAppear(perform: onFailure)
            }
        } else {
            AsyncImage(url: url) { phase in
                switch phase {
                case let .success(image):
                    framed(image)
                case .empty:
                    ProgressView()
                case .failure:
                    ProgressView()
                        .onAppear(perform: onFailure)
                @unknown default:
                    ProgressView()
                        .onAppear(perform: onFailure)
                }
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
