import SwiftUI
import PhotosUI

struct BetaBody: View {
    @Bindable var profile: ProgramProfile
    @State private var map = false
    @State private var measures = false
    @State private var before: UIImage?
    @State private var after: UIImage?
    @State private var first: PhotosPickerItem?
    @State private var second: PhotosPickerItem?
    @State private var split = 0.5
    @State private var problem = ""
    @State private var deleting = false

    private func path(_ side: Int) -> URL {
        URL.applicationSupportDirectory.appending(path: "shape-\(profile.profileID)-\(side).jpg")
    }
    private func load(_ item: PhotosPickerItem?, side: Int) async {
        guard let item else { return }
        do {
            guard let raw = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: raw),
                  let small = await image.byPreparingThumbnail(ofSize: CGSize(width: 1280, height: 1600)),
                  let data = small.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileReadCorruptFile) }
            try Task.checkCancellation()
            try data.write(to: path(side), options: [.atomic, .completeFileProtection])
            if side == 0 { before = small } else { after = small }
            problem = ""
        } catch { if !Task.isCancelled { problem = "Не удалось сохранить фото" } }
    }
    var body: some View {
        List {
            Section("Тело и нагрузка") {
                Button("Карта мышц · спереди и сзади") { map = true }
                Button("Записать вес и обхваты") { measures = true }
                let states = MuscleRecoveryEngine.snapshot(for: profile).orderedStates
                if !profile.completionLog.isEmpty {
                    ForEach(Array(states.filter { $0.weeklySets < Double($0.region.optimalWeeklyRange.lowerBound) && !$0.inTodayPlan && $0.recoveryPercent >= 85 }.prefix(2))) { item in
                        Text("\(item.region.title) · \(item.weeklySetsRounded) подх. за 7 дней. Если это твой приоритет, добавь упражнение в следующий план.").font(.footnote)
                    }
                }
            }
            Section("Фото формы") {
                HStack {
                    PhotosPicker("До", selection: $first, matching: .images)
                    Spacer()
                    PhotosPicker("После", selection: $second, matching: .images)
                }.buttonStyle(.borderless)
                if before != nil || after != nil {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            if let photo = after ?? before { frame(photo, geo.size) }
                            if let before, after != nil {
                                frame(before, geo.size).mask(alignment: .leading) { Rectangle().frame(width: geo.size.width * split) }
                                Rectangle().fill(.white).frame(width: 2).offset(x: geo.size.width * split)
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 16))
                    }.frame(height: 340)
                    if before != nil && after != nil { Slider(value: $split).accessibilityLabel("Разделитель фото") }
                    Button("Удалить фото", role: .destructive) { deleting = true }
                }
                Text("Два снимка хранятся в приложении на этом устройстве. Новый снимок заменяет выбранный.").font(.footnote)
                if !problem.isEmpty { Text(problem) }
            }
            Section("Плечи / талия") {
                let items = profile.bodyMeasurementSeries.filter { ($0.shoulders ?? 0) > 0 && ($0.waist ?? 0) > 0 }
                if items.isEmpty {
                    Text("Запиши обхват плеч и талии в один день, чтобы сравнить пропорции.").font(.footnote)
                }
                ForEach(items.reversed()) { entry in
                    let ratio = (entry.shoulders ?? 0) / (entry.waist ?? 1)
                    HStack {
                        Text(entry.date, style: .date)
                        Spacer()
                        Text(ratio, format: .number.precision(.fractionLength(2))).bold()
                    }
                }
            }
            Section("История обхватов · см") {
                ForEach(profile.bodyMeasurementSeries.reversed()) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.date, style: .date).bold()
                        Text(details(entry)).font(.subheadline)
                    }
                }
            }
        }
        .sheet(isPresented: $map) { BodyRecoverySheet(profile: profile) }
        .sheet(isPresented: $measures) { BodyWeightScreen(profile: profile) }
        .task {
            before = UIImage(contentsOfFile: path(0).path)
            after = UIImage(contentsOfFile: path(1).path)
        }
        .task(id: first) { await load(first, side: 0) }
        .task(id: second) { await load(second, side: 1) }
        .confirmationDialog("Удалить оба снимка?", isPresented: $deleting) {
            Button("Удалить", role: .destructive) {
                first = nil
                second = nil
                for side in 0...1 where FileManager.default.fileExists(atPath: path(side).path) {
                    do {
                        try FileManager.default.removeItem(at: path(side))
                        if side == 0 { before = nil } else { after = nil }
                    } catch { problem = "Не удалось удалить снимок" }
                }
            }
        }
    }
    private func frame(_ photo: UIImage, _ size: CGSize) -> some View {
        Image(uiImage: photo).resizable().scaledToFit().frame(width: size.width, height: size.height).background(Color.black)
    }
    private func details(_ e: BodyMeasurementEntry) -> String {
        let pairs = [("Плечи",e.shoulders),("Грудь",e.chest),("Талия",e.waist),("Бицепс",e.biceps),("Бедро",e.thigh)]
        return pairs.compactMap { name, value in value.map { name + " " + WeightFormat.plain($0) } }.joined(separator: " · ")
    }
}
