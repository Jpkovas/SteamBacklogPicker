import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The address of a login as a QR code. Whoever reads it can approve the login, so it is drawn here and never leaves the memory.
struct LoginCode: View {
    /// The most that the code may take, without the margin.
    private static let largestSide: CGFloat = 188
    /// Readers need a clear margin around the code, also in the dark appearance.
    private static let margin: CGFloat = 20

    let address: URL
    let help: String

    var body: some View {
        if let picture = Self.draw(address.absoluteString) {
            Image(nsImage: picture)
                .padding(Self.margin)
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel(help)
                .accessibilityIdentifier("Settings_LoginCode")
        }
    }

    /// Every square of the code gets the same whole number of points, so its edges are sharp on any screen.
    private static func draw(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "Q"
        // One square is one pixel here.
        guard let code = filter.outputImage, !code.extent.isEmpty else { return nil }

        let points = max(1, (largestSide / code.extent.width).rounded(.down))
        let pixels = points * 2
        let enlarged = code.samplingNearest().transformed(by: CGAffineTransform(scaleX: pixels, y: pixels))
        guard let picture = CIContext().createCGImage(enlarged, from: enlarged.extent) else { return nil }
        return NSImage(cgImage: picture, size: NSSize(width: code.extent.width * points, height: code.extent.height * points))
    }
}
