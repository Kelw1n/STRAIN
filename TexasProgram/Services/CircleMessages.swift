import AVFoundation
import CoreImage
import Foundation
import Observation
import UIKit

/// Записанный кружок: квадратный MP4 (H.264 + AAC 360×360), длительность и JPEG-постер.
struct CircleRecording: Sendable {
    let fileURL: URL
    let durationMs: Int
    let poster: Data?
}

/// Запись видеосообщения-кружка с живым переключением камер (фронт ↔ основная)
/// БЕЗ остановки записи, вспышкой (LED-фонарик сзади + подсветка экрана спереди)
/// и аппаратным сжатием в квадратный MP4 360×360.
@Observable
@MainActor
final class CircleRecorder {
    nonisolated static let maxDuration: TimeInterval = 60
    nonisolated static let minDuration: TimeInterval = 0.5
    nonisolated static let outputSize: Int = 360

    private(set) var isRecording = false
    private(set) var isPreparing = false
    private(set) var isFrontCamera = true
    private(set) var flashEnabled = false
    private(set) var elapsed: TimeInterval = 0
    private(set) var canFlipCamera = false
    private(set) var hasRearTorch = false

    @ObservationIgnored var onLimit: (() -> Void)?
    @ObservationIgnored let session = AVCaptureSession()
    /// Единый `AVCaptureVideoPreviewLayer`, привязанный к `RotationCoordinator`,
    /// чтобы превью и записанный MP4 всегда имели одинаковый правильный угол на любом iPhone.
    @ObservationIgnored let previewLayer = AVCaptureVideoPreviewLayer()

    @ObservationIgnored private let captureQueue = DispatchQueue(label: "strain.circle.capture", qos: .userInitiated)
    @ObservationIgnored private let pipeline = CapturePipeline()
    @ObservationIgnored private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored nonisolated(unsafe) private var timer: Timer?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var stopContinuation: CheckedContinuation<CircleRecording?, Never>?

    init() {
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        )
        let hasFront = discovery.devices.contains { $0.position == .front }
        let hasBack = discovery.devices.contains { $0.position == .back }
        canFlipCamera = hasFront && hasBack
        hasRearTorch = discovery.devices.first { $0.position == .back }?.hasTorch ?? false
        if !hasFront && hasBack { isFrontCamera = false }
    }

    /// Определяет реальный угол поворота сенсора для текущего iPhone через `RotationCoordinator`.
    /// На iPhone 17 (фронт-камера Center Stage) в портрете это `0°`, на более ранних — `90°`.
    private func resolveRotationAngle(for position: AVCaptureDevice.Position) -> CGFloat {
        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            return 90
        }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: cam, previewLayer: previewLayer)
        rotationCoordinator = coordinator
        return coordinator.videoRotationAngleForHorizonLevelPreview
    }

    func syncPreviewConnection(front: Bool? = nil) {
        let isFront = front ?? isFrontCamera
        let angle = resolveRotationAngle(for: isFront ? .front : .back)
        guard let conn = previewLayer.connection else { return }
        if conn.isVideoRotationAngleSupported(angle) {
            conn.videoRotationAngle = angle
        }
        if conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = isFront
        }
    }

    deinit {
        timer?.invalidate()
    }

    static var permissionsGranted: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }

    static var permissionsDenied: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .denied
            || AVCaptureDevice.authorizationStatus(for: .video) == .restricted
            || AVAudioApplication.shared.recordPermission == .denied
    }

    func requestPermissions() async -> Bool {
        let videoOK: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: videoOK = true
        case .notDetermined: videoOK = await AVCaptureDevice.requestAccess(for: .video)
        default: videoOK = false
        }
        guard videoOK else { return false }
        let audioOK: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted: audioOK = true
        case .undetermined: audioOK = await AVAudioApplication.requestRecordPermission()
        default: audioOK = false
        }
        return audioOK
    }

    /// Быстрый старт кружка. Камера и запись поднимаются на отдельной очереди `captureQueue`,
    /// чтобы интерфейс никогда не фризил при зажатии кнопки.
    @discardableResult
    func start() -> Bool {
        guard !isRecording, Self.permissionsGranted else { return false }
        VoicePlayer.shared.stop()
        CirclePlayer.shared.stop()

        let front = isFrontCamera
        let flash = flashEnabled
        let initialAngle = resolveRotationAngle(for: front ? .front : .back)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("circle-\(UUID().uuidString.lowercased()).mp4")

        isPreparing = true
        isRecording = true
        elapsed = 0
        startedAt = nil

        let session = self.session
        let pipeline = self.pipeline
        captureQueue.async { [weak self] in
            let ok = pipeline.start(session: session, outputURL: outputURL, front: front, flash: flash, rotationAngle: initialAngle)
            Task { @MainActor [weak self] in
                guard let self else {
                    if ok { pipeline.cancel(session: session) }
                    return
                }
                self.isPreparing = false
                guard self.isRecording else {
                    // Пользователь уже отпустил или отменил во время запуска камеры.
                    self.captureQueue.async { pipeline.cancel(session: session) }
                    return
                }
                guard ok else {
                    self.isRecording = false
                    self.timer?.invalidate()
                    self.timer = nil
                    return
                }
                self.syncPreviewConnection(front: self.isFrontCamera)
                self.startedAt = Date()
                self.timer?.invalidate()
                self.timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.tick() }
                }
            }
        }
        return true
    }

    /// Переключает фронтальную и основную камеру прямо во время записи в тот же MP4.
    func flipCamera() {
        guard isRecording, canFlipCamera else { return }
        let nextFront = !isFrontCamera
        isFrontCamera = nextFront
        let flash = flashEnabled
        let nextAngle = resolveRotationAngle(for: nextFront ? .front : .back)
        let session = self.session
        let pipeline = self.pipeline
        captureQueue.async { [weak self] in
            pipeline.switchCamera(session: session, toFront: nextFront, flash: flash, rotationAngle: nextAngle)
            Task { @MainActor [weak self] in
                self?.syncPreviewConnection(front: nextFront)
            }
        }
    }

    /// Включает/выключает вспышку: на основной камере — LED-фонарик, на фронталке — подсветку экрана.
    func toggleFlash() {
        flashEnabled.toggle()
        let enabled = flashEnabled
        let front = isFrontCamera
        let pipeline = self.pipeline
        captureQueue.async {
            pipeline.applyTorch(enabled: enabled && !front)
        }
    }

    func stop() async -> CircleRecording? {
        guard isRecording else { return nil }
        isRecording = false
        isPreparing = false
        flashEnabled = false
        timer?.invalidate()
        timer = nil
        let measuredElapsed = startedAt.map { Date().timeIntervalSince($0) } ?? elapsed
        startedAt = nil
        elapsed = 0

        let session = self.session
        let pipeline = self.pipeline
        return await withCheckedContinuation { continuation in
            captureQueue.async {
                pipeline.finish(session: session, fallbackDuration: measuredElapsed) { result in
                    continuation.resume(returning: result)
                }
            }
        }
    }

    func cancel() {
        guard isRecording || isPreparing else { return }
        isRecording = false
        isPreparing = false
        timer?.invalidate()
        timer = nil
        startedAt = nil
        elapsed = 0
        flashEnabled = false
        let session = self.session
        let pipeline = self.pipeline
        captureQueue.async {
            pipeline.cancel(session: session)
        }
    }

    private func tick() {
        guard isRecording, let startedAt else { return }
        let now = Date().timeIntervalSince(startedAt)
        elapsed = min(now, Self.maxDuration)
        if now >= Self.maxDuration {
            onLimit?()
        }
    }
}

/// Внутренний потокобезопасный конвейер захвата (`captureQueue`):
/// кроп до квадрата 360×360 на GPU через переиспользуемый `CIContext` + запись H.264/AAC
/// в один MP4 через `AVAssetWriter` с бесшовной подменой камеры.
private final class CapturePipeline: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "strain.circle.frames", qos: .userInitiated)

    private var currentVideoDevice: AVCaptureDevice?
    private var currentVideoInput: AVCaptureDeviceInput?
    private var currentAudioInput: AVCaptureDeviceInput?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var outputURL: URL?

    private var active = false
    private var writerStarted = false
    private var switchingCamera = false
    private var frontCamera = true
    private var startPTS: CMTime = .invalid
    private var lastVideoPTS: CMTime = .invalid
    private var lastAudioPTS: CMTime = .invalid
    private var posterData: Data?
    private var videoFrameCount = 0
    private var sessionActive = false

    func start(session: AVCaptureSession, outputURL: URL, front: Bool, flash: Bool, rotationAngle: CGFloat) -> Bool {
        cleanupSession(session)
        self.outputURL = outputURL
        self.frontCamera = front
        self.active = false
        self.writerStarted = false
        self.switchingCamera = false
        self.startPTS = .invalid
        self.lastVideoPTS = .invalid
        self.lastAudioPTS = .invalid
        self.posterData = nil
        self.videoFrameCount = 0

        let audioSession = AVAudioSession.sharedInstance()
        do {
            let options: AVAudioSession.CategoryOptions
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                options = [.defaultToSpeaker, .allowBluetoothHFP]
            } else {
                options = [.defaultToSpeaker, .allowBluetooth]
            }
            #else
            options = [.defaultToSpeaker, .allowBluetooth]
            #endif
            try audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: options)
            try audioSession.setActive(true)
            sessionActive = true
        } catch {
            return false
        }

        // 1. AVAssetWriter 360×360 H.264 + AAC
        try? FileManager.default.removeItem(at: outputURL)
        guard let newWriter = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else {
            deactivateAudioSession()
            return false
        }

        let size = CircleRecorder.outputSize
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size,
            AVVideoHeightKey: size,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 850_000,
                AVVideoMaxKeyFrameIntervalKey: 30,
                AVVideoExpectedSourceFrameRateKey: 30,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        vInput.expectsMediaDataInRealTime = true

        let bufferAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size,
            kCVPixelBufferHeightKey as String: size,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
        ]
        let pixelAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: vInput,
            sourcePixelBufferAttributes: bufferAttrs
        )

        let audioSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 48_000
        ]
        let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        aInput.expectsMediaDataInRealTime = true

        guard newWriter.canAdd(vInput), newWriter.canAdd(aInput) else {
            deactivateAudioSession()
            return false
        }
        newWriter.add(vInput)
        newWriter.add(aInput)

        // 2. AVCaptureSession
        session.beginConfiguration()
        session.automaticallyConfiguresApplicationAudioSession = false
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        } else if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        } else if session.canSetSessionPreset(.medium) {
            session.sessionPreset = .medium
        }

        guard let camera = device(for: front ? .front : .back) ?? device(for: front ? .back : .front),
              let vDevInput = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(vDevInput) else {
            session.commitConfiguration()
            deactivateAudioSession()
            return false
        }
        enableLowLightBoost(on: camera)
        session.addInput(vDevInput)
        currentVideoDevice = camera
        currentVideoInput = vDevInput
        frontCamera = (camera.position == .front)

        if let mic = AVCaptureDevice.default(for: .audio),
           let aDevInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(aDevInput) {
            session.addInput(aDevInput)
            currentAudioInput = aDevInput
        }

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        audioOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }

        configureVideoConnection(front: frontCamera, rotationAngle: rotationAngle)
        session.commitConfiguration()
        // Повторная проверка после commitConfiguration: на некоторых устройствах соединение создаётся при коммите.
        configureVideoConnection(front: frontCamera, rotationAngle: rotationAngle)

        guard newWriter.startWriting() else {
            cleanupSession(session)
            return false
        }

        self.writer = newWriter
        self.videoInput = vInput
        self.audioInput = aInput
        self.adaptor = pixelAdaptor
        self.active = true

        session.startRunning()
        if flash && !frontCamera {
            applyTorch(enabled: true)
        }
        return true
    }

    func switchCamera(session: AVCaptureSession, toFront: Bool, flash: Bool, rotationAngle: CGFloat) {
        guard active else { return }
        switchingCamera = true
        applyTorch(enabled: false)

        guard let target = device(for: toFront ? .front : .back),
              let newInput = try? AVCaptureDeviceInput(device: target) else {
            switchingCamera = false
            return
        }

        enableLowLightBoost(on: target)
        session.beginConfiguration()
        if let old = currentVideoInput { session.removeInput(old) }
        if session.canAddInput(newInput) {
            session.addInput(newInput)
            currentVideoInput = newInput
            currentVideoDevice = target
            frontCamera = (target.position == .front)
        } else if let old = currentVideoInput, session.canAddInput(old) {
            session.addInput(old)
        }
        configureVideoConnection(front: frontCamera, rotationAngle: rotationAngle)
        session.commitConfiguration()
        configureVideoConnection(front: frontCamera, rotationAngle: rotationAngle)

        if flash && !frontCamera {
            applyTorch(enabled: true)
        }
        switchingCamera = false
    }

    private func enableLowLightBoost(on device: AVCaptureDevice) {
        guard device.isLowLightBoostSupported else { return }
        do {
            try device.lockForConfiguration()
            device.automaticallyEnablesLowLightBoostWhenAvailable = true
            device.unlockForConfiguration()
        } catch {}
    }

    func applyTorch(enabled: Bool) {
        guard let device = currentVideoDevice, device.position == .back, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if enabled {
                try device.setTorchModeOn(level: 1.0)
            } else {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {}
    }

    func finish(session: AVCaptureSession, fallbackDuration: TimeInterval, completion: @escaping @Sendable (CircleRecording?) -> Void) {
        queue.sync {
            active = false
        }
        applyTorch(enabled: false)
        if session.isRunning { session.stopRunning() }

        guard let writer, let url = outputURL else {
            cleanupSession(session)
            completion(nil)
            return
        }

        let capturedPoster = posterData
        let computedDuration: TimeInterval
        if startPTS.isValid && lastVideoPTS.isValid {
            computedDuration = CMTimeGetSeconds(CMTimeSubtract(lastVideoPTS, startPTS))
        } else {
            computedDuration = fallbackDuration
        }
        let duration = max(computedDuration, fallbackDuration)

        if !writerStarted || writer.status != .writing {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            cleanupSession(session)
            completion(nil)
            return
        }

        videoInput?.markAsFinished()
        audioInput?.markAsFinished()

        writer.finishWriting { [weak self] in
            self?.cleanupSession(session)
            guard writer.status == .completed, duration >= CircleRecorder.minDuration else {
                try? FileManager.default.removeItem(at: url)
                completion(nil)
                return
            }
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            guard size > 0 else {
                try? FileManager.default.removeItem(at: url)
                completion(nil)
                return
            }
            let ms = Int((min(duration, CircleRecorder.maxDuration) * 1000).rounded())
            let finalPoster = capturedPoster ?? Self.extractPosterJPEG(from: url)
            completion(CircleRecording(fileURL: url, durationMs: ms, poster: finalPoster))
        }
    }

    private static func extractPosterJPEG(from url: URL) -> Data? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 240)
        for sec in [0.35, 0.0] {
            let time = CMTime(seconds: sec, preferredTimescale: 600)
            if let cg = try? generator.copyCGImage(at: time, actualTime: nil),
               let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.78) {
                return data
            }
        }
        return nil
    }

    func cancel(session: AVCaptureSession) {
        queue.sync {
            active = false
        }
        applyTorch(enabled: false)
        if session.isRunning { session.stopRunning() }
        writer?.cancelWriting()
        if let url = outputURL { try? FileManager.default.removeItem(at: url) }
        cleanupSession(session)
    }

    private func cleanupSession(_ session: AVCaptureSession) {
        applyTorch(enabled: false)
        if session.isRunning { session.stopRunning() }
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        session.commitConfiguration()
        currentVideoDevice = nil
        currentVideoInput = nil
        currentAudioInput = nil
        writer = nil
        videoInput = nil
        audioInput = nil
        adaptor = nil
        outputURL = nil
        writerStarted = false
        deactivateAudioSession()
    }

    private func deactivateAudioSession() {
        guard sessionActive else { return }
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func device(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func configureVideoConnection(front: Bool, rotationAngle: CGFloat) {
        guard let connection = videoOutput.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = front
        }
    }

    // MARK: Sample buffers

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard active, !switchingCamera, let writer else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard pts.isValid else { return }

        if output === videoOutput {
            guard let src = CMSampleBufferGetImageBuffer(sampleBuffer),
                  let vInput = videoInput,
                  let adaptor else { return }

            if !writerStarted {
                writer.startSession(atSourceTime: pts)
                startPTS = pts
                writerStarted = true
            }
            if lastVideoPTS.isValid && pts <= lastVideoPTS { return }
            guard vInput.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }

            var dst: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &dst) == kCVReturnSuccess,
                  let pixelBuffer = dst else { return }

            let targetSide = CGFloat(CircleRecorder.outputSize)
            let rawImage = CIImage(cvPixelBuffer: src)
            let extent = rawImage.extent
            let side = min(extent.width, extent.height)
            let cropRect = CGRect(
                x: extent.midX - side / 2,
                y: extent.midY - side / 2,
                width: side,
                height: side
            )
            let cropped = rawImage
                .cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))
                .transformed(by: CGAffineTransform(scaleX: targetSide / side, y: targetSide / side))

            ciContext.render(cropped, to: pixelBuffer)

            if adaptor.append(pixelBuffer, withPresentationTime: pts) {
                lastVideoPTS = pts
                videoFrameCount += 1
                // Первый кадр — запасной вариант; на 12-м (~0.4с) переписываем превью, когда
                // автоэкспозиция и баланс белого уже выровнялись (кружок не выглядит чёрным).
                if posterData == nil || videoFrameCount == 12 {
                    let posterImage = cropped.transformed(by: CGAffineTransform(scaleX: 240 / targetSide, y: 240 / targetSide))
                    if let cg = ciContext.createCGImage(posterImage, from: CGRect(x: 0, y: 0, width: 240, height: 240)) {
                        posterData = UIImage(cgImage: cg).jpegData(compressionQuality: 0.78)
                    }
                }
            }
        } else if output === audioOutput {
            guard writerStarted, let aInput = audioInput, aInput.isReadyForMoreMediaData else { return }
            if lastAudioPTS.isValid && pts <= lastAudioPTS { return }
            if aInput.append(sampleBuffer) {
                lastAudioPTS = pts
            }
        }
    }
}

private enum CirclePosterFrameCache {
    nonisolated(unsafe) static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 80
        return c
    }()
}

/// Проигрывание кружков: **строго один `AVPlayer`** на всю переписку,
/// поэтому скролл чата остаётся плавным даже при десятках кружков.
/// MP4 кэшируется на диск (`Caches/circles/<id>.mp4`) и не качается повторно.
@Observable
@MainActor
final class CirclePlayer {
    static let shared = CirclePlayer()
    private static let maxCacheBytes: Int64 = 120 * 1024 * 1024

    private(set) var playingId: String?
    private(set) var isPaused = false
    private(set) var loadingId: String?
    private(set) var failedId: String?
    private(set) var activePlayer: AVPlayer?

    @ObservationIgnored var onFinish: ((String) -> Void)?
    @ObservationIgnored private var onFinishToken: UUID?

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var cachedProgress: Double = 0
    @ObservationIgnored private var cachedTime: TimeInterval = 0

    /// Достаёт кадр-превью из уже закэшированного локального MP4 (например, только что
    /// отправленного кружка или уже просмотренного), если сетевой постер не успел загрузиться.
    nonisolated static func cachedPoster(for id: String) async -> UIImage? {
        if let hit = CirclePosterFrameCache.cache.object(forKey: id as NSString) { return hit }
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let fileURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("circles", isDirectory: true)
            .appendingPathComponent("\(safe).mp4")
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: fileURL)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 260, height: 260)
            for sec in [0.35, 0.0] {
                let time = CMTime(seconds: sec, preferredTimescale: 600)
                if let cg = (try? await generator.image(at: time))?.image {
                    let img = UIImage(cgImage: cg)
                    CirclePosterFrameCache.cache.setObject(img, forKey: id as NSString)
                    return img
                }
            }
            return nil
        }.value
    }

    func setOnFinish(token: UUID, _ handler: ((String) -> Void)?) {
        if let handler {
            onFinishToken = token
            onFinish = handler
        } else if onFinishToken == token {
            onFinishToken = nil
            onFinish = nil
        }
    }

    static var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("circles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func cacheURL(for id: String) -> URL {
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return cacheDir.appendingPathComponent("\(safe).mp4")
    }

    nonisolated static func clearCache() {
        CirclePosterFrameCache.cache.removeAllObjects()
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("circles", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
    }

    func progress(of id: String) -> Double {
        playingId == id ? cachedProgress : 0
    }

    func currentTime(of id: String) -> TimeInterval {
        playingId == id ? cachedTime : 0
    }

    func toggle(_ circle: SocialCircle) {
        if playingId == circle.id, let player = activePlayer {
            if isPaused {
                try? AVAudioSession.sharedInstance().setActive(true)
                player.play()
                isPaused = false
            } else {
                player.pause()
                isPaused = true
            }
            return
        }
        if loadingId == circle.id {
            stop()
            return
        }
        play(circle)
    }

    func play(_ circle: SocialCircle) {
        VoicePlayer.shared.stop()
        stop()
        failedId = nil
        let gen = generation
        loadingId = circle.id
        loadTask = Task { await start(circle, generation: gen) }
    }

    func stop() {
        let hadPlayer = activePlayer != nil
        generation += 1
        loadTask?.cancel()
        loadTask = nil
        loadingId = nil
        if let observer = timeObserver, let player = activePlayer {
            player.removeTimeObserver(observer)
        }
        timeObserver = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        activePlayer?.pause()
        activePlayer?.replaceCurrentItem(with: nil)
        activePlayer = nil
        playingId = nil
        isPaused = false
        cachedProgress = 0
        cachedTime = 0
        if hadPlayer {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func start(_ circle: SocialCircle, generation gen: Int) async {
        guard gen == generation, !Task.isCancelled else { return }
        defer {
            if gen == generation {
                loadingId = nil
                loadTask = nil
            }
        }

        let fileURL = Self.cacheURL(for: circle.id)
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            guard let remoteURL = SocialService.shared.circleURL(circle.id) else {
                failedId = circle.id
                return
            }
            do {
                var request = URLRequest(url: remoteURL)
                if let token = SocialService.shared.token {
                    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                }
                let (tmpURL, response) = try await URLSession.shared.download(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    try? FileManager.default.removeItem(at: tmpURL)
                    throw URLError(.badServerResponse)
                }
                let fileSize = (try? tmpURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                guard fileSize > 0 && fileSize <= 12 * 1024 * 1024 else {
                    try? FileManager.default.removeItem(at: tmpURL)
                    throw URLError(.dataLengthExceedsMaximum)
                }
                guard gen == generation, !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: tmpURL)
                    return
                }
                try? FileManager.default.removeItem(at: fileURL)
                try FileManager.default.moveItem(at: tmpURL, to: fileURL)
                Task.detached(priority: .utility) { Self.pruneCache() }
            } catch {
                if gen == generation, !Task.isCancelled { failedId = circle.id }
                return
            }
        }

        guard gen == generation, !Task.isCancelled else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
        } catch {}

        let item = AVPlayerItem(url: fileURL)
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        activePlayer = player
        playingId = circle.id
        isPaused = false
        cachedProgress = 0
        cachedTime = 0

        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self, weak player] time in
            MainActor.assumeIsolated {
                guard let self, self.activePlayer === player else { return }
                let cur = max(0, CMTimeGetSeconds(time))
                let dur = player?.currentItem?.duration.seconds ?? 0
                let effectiveDur = (dur.isFinite && dur > 0) ? dur : max(0.5, circle.duration)
                self.cachedTime = min(cur, effectiveDur)
                self.cachedProgress = min(max(cur / effectiveDur, 0), 1)
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.playingId == circle.id else { return }
                self.stop()
                self.onFinish?(circle.id)
            }
        }

        player.play()
    }

    nonisolated private static func pruneCache() {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("circles", isDirectory: true)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentAccessDateKey, .fileSizeKey]
        ) else { return }

        var entries: [(url: URL, date: Date, size: Int64)] = urls.compactMap { url in
            guard let vals = try? url.resourceValues(forKeys: [.contentAccessDateKey, .fileSizeKey]) else { return nil }
            return (url, vals.contentAccessDate ?? .distantPast, Int64(vals.fileSize ?? 0))
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > maxCacheBytes else { return }
        entries.sort { $0.date < $1.date }
        for entry in entries where total > maxCacheBytes {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.size
        }
    }
}
