import SwiftUI
import Speech
import AVFoundation

@MainActor
private final class LiveCommands: ObservableObject {
    @Published var listening = false
    @Published var message = ""
    private let engine = AVAudioEngine()
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var generation = UUID()
    private var tapped = false

    func stop() {
        generation = UUID()
        recognition?.cancel()
        recognition = nil
        engine.stop()
        if tapped {
            engine.inputNode.removeTap(onBus: 0)
            tapped = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        request = nil
        listening = false
    }

    func listen(_ command: @escaping (String) -> Void) {
        stop()
        listening = true
        message = "Готово · Добавь два с половиной · Ещё 30 секунд"
        let token = generation
        Task {
            let speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
            guard token == generation else { return }
            guard speech == .authorized, await AVAudioApplication.requestRecordPermission() else {
                stop()
                message = "Разреши микрофон и распознавание речи в настройках iPhone."
                return
            }
            guard token == generation else { return }
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")), recognizer.isAvailable else {
                stop()
                message = "Распознавание недоступно."
                return
            }
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
                try audio.setActive(true)
                let input = engine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    try? audio.setActive(false)
                    throw CocoaError(.featureUnsupported)
                }
                let req = SFSpeechAudioBufferRecognitionRequest()
                request = req
                req.shouldReportPartialResults = true
                req.contextualStrings = ["Готово", "Добавь 2,5 кг", "Ещё 30 секунд"]
                input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer) }
                tapped = true
                try engine.start()
                recognition = recognizer.recognitionTask(with: req) { [weak self] result, error in
                    let phrase = result?.bestTranscription.formattedString.lowercased() ?? ""
                    let finished = result?.isFinal == true || error != nil
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        var action = ""
                        if phrase == "готово" { action = "done" }
                        if phrase.contains("добав") && ["2,5","2.5","половин"].contains(where: { phrase.contains($0) }) { action = "add" }
                        if phrase.contains("30") || phrase.contains("тридцать") { action = "rest" }
                        guard finished || !action.isEmpty else { return }
                        self.stop()
                        self.message = action.isEmpty ? "Повтори команду" : phrase
                        command(action)
                    }
                }
                try? await Task.sleep(for: .seconds(10))
                if generation == token { stop(); message = "Микрофон выключен" }
            } catch {
                stop()
                message = "Микрофон недоступен."
            }
        }
    }
}

struct StrainLive: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RestTimer.self) private var timer
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @StateObject private var voice = LiveCommands()
    @Bindable var profile: ProgramProfile
    @Bindable private var manager = WorkoutSessionManager.shared
    @State private var trophy = false
    @State private var recent: UUID?
    private var next: (Int, Int)? {
        for (i, exercise) in manager.exercises.enumerated() {
            if let j = exercise.sets.firstIndex(where: { !$0.isDone }) { return (i, j) }
        }
        return nil
    }
    private var minutes: Int {
        let seconds = manager.exercises.reduce(0) { total, exercise in
            total + exercise.sets.filter { !$0.isDone }.count * (40 + exercise.restSeconds)
        }
        let last = manager.exercises.last(where: { $0.sets.contains(where: { !$0.isDone }) })
        return max(0, seconds - (last?.restSeconds ?? 0) + Int(timer.remaining) + 59) / 60
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if trophy {
                        Label("Личный рекорд", systemImage: "trophy.fill")
                            .font(.title2.bold()).foregroundStyle(Theme.accent)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if let (i, j) = next {
                        exerciseView(i, j)
                    } else {
                        ContentUnavailableView("Подходы закончены", systemImage: "checkmark.circle.fill",
                            description: Text("Вернись в список, чтобы проверить записи и завершить тренировку."))
                        Button("К итогам") { dismiss() }.buttonStyle(.borderedProminent)
                    }
                    if let recent {
                        Button("Отменить последний подход") { undo(recent) }
                    }
                }.padding()
            }
            .navigationTitle("STRAIN LIVE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("К списку") { dismiss() } }
        }
        .onDisappear { voice.stop() }
        .onChange(of: phase) { _, value in if value != .active { voice.stop() } }
        .tint(Theme.accent)
    }

    @ViewBuilder private func exerciseView(_ i: Int, _ j: Int) -> some View {
        let ex = manager.exercises[i]
        let set = ex.sets[j]
        Text("Подход \(j+1) из \(ex.sets.count)  ·  Осталось ≈ \(minutes) мин").foregroundStyle(.secondary)
        ExerciseThumb(name: ex.prescription.name, size: 96)
        Text(ex.prescription.name).font(.title.bold()).multilineTextAlignment(.center)
        if ex.beatsRecord(set) { Label("Шанс на рекорд", systemImage: "bolt.fill").foregroundStyle(Theme.accent) }
        if set.previous != nil {
            Button("Повторить прошлый подход · \(set.previousText)") {
                manager.applyPrevious(exIdx: i, sIdx: j, profile: profile)
            }
        }
        control("\(WeightFormat.plain(set.weight)) кг") { direction in
            adjust(direction * profile.weightStep(for: ex.prescription.name))
        }
        control("\(set.reps) повт.") { direction in
            manager.setReps(min(999, max(1, set.reps + Int(direction))), exIdx: i, sIdx: j, profile: profile)
        }
        if timer.isRunning {
            HStack {
                Text(timer.remainingText).font(.title2.monospacedDigit())
                Button("+30 сек") { timer.add(30) }
                Button("Пропустить") { timer.stop() }
            }
        }
        Button { complete() } label: {
            Text("Готово").font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
        }.buttonStyle(.borderedProminent).disabled(set.reps < 1)
        Button {
            if voice.listening { voice.stop(); voice.message = "" }
            else {
                voice.listen { action in
                    guard next?.0 == i, next?.1 == j else { return }
                    switch action {
                    case "done": complete()
                    case "add": adjust(2.5)
                    case "rest": if timer.isRunning { timer.add(30) } else { voice.message = "Таймер отдыха не запущен" }
                    default: break
                    }
                }
            }
        } label: {
            Label(voice.listening ? "Слушаю…" : "Голосовая команда", systemImage: "mic.fill")
        }.buttonStyle(.bordered)
        Text(voice.message.isEmpty ? "«Готово» · «Добавь 2,5 кг» · «Ещё 30 секунд»" : voice.message)
            .font(.footnote).foregroundStyle(.secondary)
    }
    private func control(_ text: String, change: @escaping (Double) -> Void) -> some View {
        HStack {
            Button { change(-1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
            Spacer()
            Text(text).font(.largeTitle.bold().monospacedDigit()).minimumScaleFactor(0.55).lineLimit(1)
            Spacer()
            Button { change(1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
        }.buttonStyle(.bordered)
    }
    private func adjust(_ amount: Double) {
        guard let (i,j) = next else { return }
        let weight = manager.exercises[i].sets[j].weight
        manager.setWeight(max(0, min(1500, weight + amount)), exIdx: i, sIdx: j, profile: profile)
    }
    private func complete() {
        guard let (i,j) = next, manager.exercises[i].sets[j].reps > 0 else { return }
        voice.stop()
        recent = manager.exercises[i].sets[j].id
        manager.toggleSetDone(exIdx: i, sIdx: j, profile: profile, restTimer: timer)
        withAnimation(reduce ? nil : .spring()) { trophy = manager.exercises[i].sets[j].isRecord }
        if next == nil { timer.stop() }
    }
    private func undo(_ id: UUID) {
        voice.stop()
        for (i,ex) in manager.exercises.enumerated() {
            if let j = ex.sets.firstIndex(where: { $0.id == id && $0.isDone }) {
                manager.toggleSetDone(exIdx: i, sIdx: j, profile: profile, restTimer: timer)
                timer.stop()
                recent = nil
                trophy = false
                return
            }
        }
    }
}
