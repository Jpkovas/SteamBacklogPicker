import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The address of a login as a QR code. Whoever reads it can approve the login, so it is drawn here and never leaves the memory.
struct LoginCode: View {
    private static let side: CGFloat = 188
    /// Readers need a clear margin around the code, also in the dark appearance.
    private static let margin: CGFloat = 20

    let address: URL
    let help: String

    var body: some View {
        if let picture = Self.draw(address.absoluteString) {
            Image(nsImage: picture)
                .interpolation(.none)
                .resizable()
                .frame(width: Self.side, height: Self.side)
                .padding(Self.margin)
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel(help)
                .accessibilityIdentifier("Settings_LoginCode")
        }
    }

    private static func draw(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "Q"
        guard
            let output = filter.outputImage,
            let picture = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return NSImage(cgImage: picture, size: output.extent.size)
    }
}
