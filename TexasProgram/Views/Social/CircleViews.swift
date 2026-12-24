import AVFoundation
import SwiftUI
import UIKit

/// Живое превью камеры в круге — использует общий `AVCaptureVideoPreviewLayer`
/// из `CircleRecorder`, чтобы угол поворота совпадал с записанным видео.
struct CircleCameraPreview: UIViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer
    var onAttach: (() -> Void)? = nil

    func makeUIView(context: Context) -> PreviewHostView {
        let view = PreviewHostView()
        if view.attach(previewLayer) { onAttach?() }
        return view
    }

    func updateUIView(_ uiView: PreviewHostView, context: Context) {
        if uiView.attach(previewLayer) { onAttach?() }
    }

    final class PreviewHostView: UIView {
        private weak var hostedLayer: AVCaptureVideoPreviewLayer?

        @discardableResult
        func attach(_ layer: AVCaptureVideoPreviewLayer) -> Bool {
            if hostedLayer !== layer || layer.superlayer !== self.layer {
                layer.removeFromSuperlayer()
                layer.videoGravity = .resizeAspectFill
                self.layer.addSublayer(layer)
                hostedLayer = layer
                setNeedsLayout()
                return true
            }
            return false
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let hostedLayer else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            hostedLayer.frame = bounds
            CATransaction.commit()
        }
    }
}

/// Лёгкий слой единственного активного `AVPlayer` для воспроизведения кружка.
struct CirclePlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    final class PlayerLayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// Оверлей записи кружка:
/// - круг 264×264 с живым превью камеры и прогресс-кольцом 0–60 с;
/// - двойной тап или кнопка меняют камеру (фронт ↔ основная) БЕЗ остановки записи;
/// - вспышка: настоящий LED-фонарик на основной камере и яркая белая подсветка экрана на фронталке;
/// - в режиме замка (`isLocked`) доступны Удалить, Вспышка, Сменить камеру и Отправить.
struct CircleRecordOverlay: View {
    let recorder: CircleRecorder
    let isLocked: Bool
    let dragX: CGFloat
    let cancelDistance: CGFloat
    let onCancel: () -> Void
    let onSend: () -> Void

    @State private var flipTurns: Double = 0
    @State private var savedBrightness: CGFloat?

    private var screenFlashActive: Bool {
        recorder.flashEnabled && recorder.isFrontCamera
    }

    var body: some View {
        let cancelPull = min(1, max(0, -dragX / cancelDistance))
        let progress = min(1, max(0, recorder.elapsed / CircleRecorder.maxDuration))

        ZStack {
            // Затемнение фона ИЛИ яркая подсветка экрана для селфи-вспышки.
            (screenFlashActive ? Color.white.opacity(0.94) : Color.black.opacity(0.62))
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.2), value: screenFlashActive)
                .allowsHitTesting(isLocked)

            VStack(spacing: 22) {
                Spacer(minLength: 24)

                // Плашка со временем и красной точкой.
                HStack(spacing: 8) {
                    Circle()
                        .fill(Theme.record)
                        .frame(width: 9, height: 9)
                        .phaseAnimator([false, true]) { dot, dim in
                            dot.opacity(dim ? 0.3 : 1)
                        } animation: { _ in .easeInOut(duration: 0.55) }
                    Text(SocialVoice.format(recorder.elapsed))
                        .font(.system(size: 16, weight: .bold).monospacedDigit())
                        .foregroundStyle(screenFlashActive ? Color.black : Color.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    screenFlashActive ? Color.black.opacity(0.08) : Color.clear,
                    in: Capsule()
                )
                .appleBarGlass(Capsule(), enabled: !screenFlashActive)

                // Круглое превью камеры + прогресс-кольцо.
                ZStack {
                    if screenFlashActive {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 306, height: 306)
                            .shadow(color: .white.opacity(0.95), radius: 36)
                    }

                    Circle()
                        .stroke(
                            screenFlashActive ? Color.black.opacity(0.14) : Color.white.opacity(0.22),
                            lineWidth: 4
                        )
                        .frame(width: 274, height: 274)

                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            Theme.accent,
                            style: StrokeStyle(lineWidth: 4, lineCap: .round)
                        )
                        .frame(width: 274, height: 274)
                        .rotationEffect(.degrees(-90))

                    CircleCameraPreview(previewLayer: recorder.previewLayer) {
                        recorder.syncPreviewConnection()
                    }
                        .frame(width: 262, height: 262)
                        .background(Color.black)
                        .clipShape(Circle())
                        .opacity(1.0 - Double(cancelPull) * 0.45)
                        .scaleEffect(1 - cancelPull * 0.08)
                        .overlay {
                            if recorder.isPreparing {
                                ProgressView().tint(.white)
                            }
                        }
                        .onTapGesture(count: 2) {
                            flip()
                        }
                }
                .allowsHitTesting(isLocked)

                if isLocked {
                    // Замок зафиксирован — системные стеклянные кнопки под кружком.
                    GlassGroup(spacing: 12) {
                        HStack(spacing: 16) {
                            controlButton(
                                icon: "trash.fill",
                                tint: Theme.record,
                                useGlass: !screenFlashActive,
                                bg: screenFlashActive ? Color.black.opacity(0.08) : Color.clear,
                                label: L("Удалить кружок"),
                                action: onCancel
                            )

                            controlButton(
                                icon: recorder.flashEnabled ? "bolt.fill" : "bolt.slash.fill",
                                tint: recorder.flashEnabled ? Color.yellow : (screenFlashActive ? Color.black : Color.white),
                                useGlass: !screenFlashActive,
                                bg: recorder.flashEnabled
                                    ? Color.black.opacity(screenFlashActive ? 0.85 : 0.0)
                                    : (screenFlashActive ? Color.black.opacity(0.08) : Color.clear),
                                tintGlass: recorder.flashEnabled && !screenFlashActive ? Color.black.opacity(0.45) : nil,
                                label: recorder.flashEnabled ? L("Выключить вспышку") : L("Включить вспышку"),
                                action: toggleFlash
                            )

                            if recorder.canFlipCamera {
                                Button(action: flip) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundStyle(screenFlashActive ? Color.black : Color.white)
                                        .rotation3DEffect(.degrees(flipTurns * 180), axis: (x: 0, y: 1, z: 0))
                                        .frame(width: 52, height: 52)
                                        .contentShape(Circle())
                                        .background(
                                            screenFlashActive ? Color.black.opacity(0.08) : Color.clear,
                                            in: Circle()
                                        )
                                        .appleBarGlass(Circle(), enabled: !screenFlashActive, interactive: true)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L("Сменить камеру"))
                            }

                            Button(action: onSend) {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 22, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .frame(width: 58, height: 58)
                                    .contentShape(Circle())
                                    .appleBarGlass(Circle(), interactive: true, tint: Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("Отправить кружок"))
                        }
                    }
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else {
                    Text(L("↑ замок · ← отмена"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(screenFlashActive ? Color.black.opacity(0.6) : Color.white.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            screenFlashActive ? Color.black.opacity(0.07) : Color.clear,
                            in: Capsule()
                        )
                        .appleBarGlass(Capsule(), enabled: !screenFlashActive)
                        .allowsHitTesting(false)
                }

                Spacer(minLength: isLocked ? 44 : 110)
            }
            .padding(.horizontal, 20)
        }
        .onAppear { syncBrightness(active: screenFlashActive) }
        .onChange(of: screenFlashActive) { _, active in syncBrightness(active: active) }
        .onDisappear { restoreBrightness() }
    }

    private func controlButton(icon: String, tint: Color, useGlass: Bool = true, bg: Color, tintGlass: Color? = nil, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 52, height: 52)
                .contentShape(Circle())
                .background(bg, in: Circle())
                .appleBarGlass(Circle(), enabled: useGlass, interactive: true, tint: tintGlass)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func flip() {
        guard recorder.canFlipCamera else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Motion.snappy) { flipTurns += 1 }
        recorder.flipCamera()
    }

    private func toggleFlash() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        recorder.toggleFlash()
    }

    private func syncBrightness(active: Bool) {
        if active {
            if savedBrightness == nil {
                savedBrightness = UIScreen.main.brightness
            }
            UIScreen.main.brightness = 1.0
        } else {
            restoreBrightness()
        }
    }

    private func restoreBrightness() {
        if let saved = savedBrightness {
            UIScreen.main.brightness = saved
            savedBrightness = nil
        }
    }
}

/// Круглое видеосообщение в переписке (216×216):
/// в покое показывает лёгкий JPEG-постер (0 видеодекодеров при скролле!),
/// по нажатию плавно подключает единственный `AVPlayer`.
struct CircleMessageContent: View {
    let circle: SocialCircle
    let fromMe: Bool
    var localPoster: UIImage? = nil
    var isLocal = false
    var heard = true
    var onListen: () -> Void = {}

    private var player: CirclePlayer { .shared }
    static let diameter: CGFloat = 216
    @State private var cachedVideoFrame: UIImage?

    var body: some View {
        let active = player.playingId == circle.id
        let paused = active && player.isPaused
        let loading = player.loadingId == circle.id
        let failed = player.failedId == circle.id

        ZStack {
            // Превью-постер (всегда под плеером, чтобы не было чёрной вспышки).
            posterView
                .frame(width: Self.diameter, height: Self.diameter)
                .background(Color.black.opacity(0.65))
                .clipShape(Circle())

            if active, let avPlayer = player.activePlayer {
                CirclePlayerLayerView(player: avPlayer)
                    .frame(width: Self.diameter, height: Self.diameter)
                    .clipShape(Circle())
                    .transition(.opacity)
            }

            // Кольцо прогресса вокруг кружка (обновляется только пока играет этот кружок).
            TimelineView(.animation(paused: !active || paused)) { _ in
                let progress = player.progress(of: circle.id)
                ZStack {
                    Circle()
                        .strokeBorder(
                            fromMe ? Theme.accent.opacity(0.45) : Color.ink.opacity(0.16),
                            lineWidth: 2.5
                        )
                    if active && progress > 0 {
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(
                                fromMe ? Color.white : Theme.accent,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .padding(1.5)
                    }

                    // Плашка с длительностью и точкой «не просмотрено» по центру снизу.
                    VStack {
                        Spacer()
                        HStack(spacing: 5) {
                            let shown = active ? player.currentTime(of: circle.id) : circle.duration
                            Text(SocialVoice.format(shown))
                                .font(.system(size: 11, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                            if !heard && !isLocal {
                                Circle()
                                    .fill(fromMe ? Color.white : Theme.accent)
                                    .frame(width: 6, height: 6)
                                    .accessibilityLabel(L("Не просмотрено"))
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .padding(.bottom, 10)
                    }
                }
            }
            .frame(width: Self.diameter, height: Self.diameter)

            // Центральный значок ▶ / загрузка / повтор.
            if loading || isLocal {
                Circle()
                    .fill(Color.black.opacity(0.45))
                    .frame(width: 48, height: 48)
                    .overlay(ProgressView().tint(.white))
            } else if !active || paused || failed {
                Circle()
                    .fill(Color.black.opacity(0.45))
                    .frame(width: 48, height: 48)
                    .overlay(
                        Image(systemName: failed ? "arrow.clockwise" : "play.fill")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(.white)
                            .offset(x: failed ? 0 : 1.5)
                    )
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .contentShape(Circle())
        .onTapGesture {
            guard !isLocal else { return }
            if !active || paused { onListen() }
            player.toggle(circle)
        }
        .onDisappear {
            if player.playingId == circle.id {
                player.stop()
            }
        }
        .task(id: circle.id) {
            guard localPoster == nil, !isLocal else { return }
            cachedVideoFrame = await CirclePlayer.cachedPoster(for: circle.id)
        }
        .animation(Motion.snappy, value: active)
        .animation(Motion.snappy, value: paused)
        .accessibilityLabel(active && !paused ? L("Пауза") : L("Видеосообщение, \(Int(circle.duration.rounded())) с"))
    }

    @ViewBuilder
    private var posterView: some View {
        if let localPoster {
            Image(uiImage: localPoster).resizable().scaledToFill()
        } else if let posterId = circle.poster {
            RemoteImage(id: posterId, maxPoints: 260, fallbackImage: cachedVideoFrame)
        } else if let cachedVideoFrame {
            Image(uiImage: cachedVideoFrame).resizable().scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color.black.opacity(0.7), Color.black.opacity(0.4)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "video.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
        }
    }
}
