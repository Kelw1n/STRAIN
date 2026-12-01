import SwiftUI

/// A cached poster supplies the background colors; animated covers keep one player.
/// The atmosphere stays behind the header and fades completely before the statistics.
struct ProfileCoverAtmosphere: View {
    let imageId: String?
    let accent: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.canvas
            .overlay {
                LinearGradient(colors: [Color.showcase(accent).opacity(0.38), .canvas], startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                if imageId != nil {
                    RemoteImage(id: imageId, maxPoints: 160, showsPlaceholder: false)
                        .scaleEffect(1.16)
                        .blur(radius: 26)
                }
            }
            .overlay { Color.canvas.opacity(scheme == .dark ? 0.52 : 0.74) }
            .overlay {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .canvas.opacity(0.08), location: 0.45),
                    .init(color: .canvas.opacity(0.64), location: 0.82),
                    .init(color: .canvas, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
