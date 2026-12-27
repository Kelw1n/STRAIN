import PhotosUI
import SwiftUI

/// Квадратная картинка упражнения. Своя из галереи, если поставлена, иначе иллюстрация.
struct ExerciseThumb: View {
    let name: String
    var size: CGFloat = 48
    /// Крупный подиум на экране техники: мягкий студийный свет без тяжёлой серой подложки.
    var podium: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * (podium ? 0.16 : 0.25), style: .continuous)
        let custom = ExerciseArt.shared.hasCustomImage(for: name)
        Group {
            if let image = ExerciseArt.shared.image(for: name) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: custom ? .fill : .fit)
                    .padding(custom ? 0 : size * (podium ? 0.05 : 0.07))
            } else {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
        }
        .frame(width: size, height: size)
        .background {
            if podium {
                shape.fill(
                    RadialGradient(
                        colors: [Color.ink.opacity(0.08), Color.tone(0.07)],
                        center: .center,
                        startRadius: 8,
                        endRadius: size * 0.6
                    )
                )
            } else {
                shape.fill(Color.tone(0.10))
            }
        }
        .overlay(shape.strokeBorder(Color.ink.opacity(podium ? 0.07 : 0.05), lineWidth: 1))
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// Цель экрана техники/картинки: `sourceID` привязывает зум-переход к конкретной карточке.
struct ExerciseArtTarget: Identifiable, Hashable {
    let name: String
    let sourceID: String
    var id: String { sourceID }

    init(name: String, sourceID: String? = nil) {
        self.name = name
        self.sourceID = sourceID ?? name
    }
}

/// Лист с крупной картинкой упражнения: поставить свою из галереи или вернуть стандартную.
struct ExerciseArtSheet: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var loading = false

    private var art: ExerciseArt { ExerciseArt.shared }

    var body: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.ink.opacity(0.25))
                .frame(width: 40, height: 5)
                .padding(.top, 10)

            Text(name)
                .font(.strain(size: 20, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            ExerciseThumb(name: name, size: 240, podium: true)
                .overlay {
                    if loading {
                        ProgressView().tint(.ink)
                    }
                }
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                .id(art.revision)
                .transition(.scale(scale: 0.92).combined(with: .opacity))

            Text(L("Стандартная иллюстрация подбирается по названию. Можно поставить свою — она будет у этого упражнения во всех тренировках."))
                .font(.strain(.footnote))
                .foregroundStyle(Color.ink.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            VStack(spacing: 10) {
                PhotosPicker(selection: $pick, matching: .images) {
                    Label(L("Выбрать из галереи"), systemImage: "photo.on.rectangle")
                        .font(.strain(size: 16, weight: .bold))
                        .foregroundStyle(.canvas)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color.ink, in: Capsule())
                }
                .buttonStyle(.pressable)

                if art.hasCustomImage(for: name) {
                    Button(role: .destructive) {
                        withAnimation(Motion.snappy) { art.removeCustomImage(for: name) }
                    } label: {
                        Text(L("Вернуть стандартную"))
                            .font(.strain(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(Color.tone(0.07).ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .onChange(of: pick) { _, item in
            guard let item else { return }
            loading = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    loading = false
                    pick = nil
                    guard let data, let image = UIImage(data: data) else { return }
                    withAnimation(Motion.bouncy) { art.setCustomImage(image, for: name) }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
        }
    }
}
