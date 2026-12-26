import SwiftUI
import PhotosUI

struct BetaBody: View {
    @Bindable var profile: ProgramProfile
    @Namespace private var bodyZoom
    @State private var map = false
    @State private var measures = false
    @State private var before: UIImage?
    @State private var after: UIImage?
    @State private var first: PhotosPickerItem?
    @State private var second: PhotosPickerItem?
    @State private var split = 0.5
    @State private var problem = ""
    @State private var deleting = false

    @State private var side = BodySide.front
    @State private var muscle = BodyRegion.chest
    @State private var measureIndex = 0
    @State private var gallery: [URL] = []
    private var folder: URL { URL.applicationSupportDirectory.appending(path: "gallery-\(profile.profileID)") }
    private func refreshGallery() {
        gallery = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    private func keep(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(Date.now.timeIntervalSince1970).jpg")
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        refreshGallery()
    }
    private func select(_ url: URL, side: Int) {
        do {
            let data = try Data(contentsOf: url)
            try data.write(to: path(side), options: [.atomic, .completeFileProtection])
            if side == 0 { before = UIImage(data: data) } else { after = UIImage(data: data) }
        } catch { problem = "Не удалось открыть снимок" }
    }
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
            try keep(data)
            try data.write(to: path(side), options: [.atomic, .completeFileProtection])
            if side == 0 { before = small } else { after = small }
            problem = ""
        } catch { if !Task.isCancelled { problem = "Не удалось сохранить фото" } }
    }
    var body: some View {
        BetaCanvas {
            anatomy
            measurements
            photos
            history
        }
        .zoomScreen(isPresented: $map, sourceID: "map", in: bodyZoom) { BodyRecoverySheet(profile: profile) }
        .zoomScreen(isPresented: $measures, sourceID: "measures", in: bodyZoom) { BodyWeightScreen(profile: profile) }
        .task {
            before = UIImage(contentsOfFile: path(0).path)
            after = UIImage(contentsOfFile: path(1).path)
            refreshGallery()
            if gallery.isEmpty {
                for side in 0...1 {
                    if let data = try? Data(contentsOf: path(side)) { try? keep(data) }
                }
            }
        }
        .task(id: first) { await load(first, side: 0) }
        .task(id: second) { await load(second, side: 1) }
        .confirmationDialog("Удалить все снимки формы?", isPresented: $deleting) {
            Button("Удалить все", role: .destructive) {
                first = nil
                second = nil
                do {
                    for url in [folder, path(0), path(1)] where FileManager.default.fileExists(atPath: url.path) {
                        try FileManager.default.removeItem(at: url)
                    }
                    before = nil
                    after = nil
                    refreshGallery()
                } catch { problem = "Не удалось удалить снимок" }
            }
        }
    }

    private var anatomy: some View {
        let snapshot = MuscleRecoveryEngine.snapshot(for: profile)
        let selected = snapshot.state(for: muscle)
        return VStack(spacing: 16) {
            Picker("Вид", selection: $side) {
                Text("Спереди").tag(BodySide.front)
                Text("Сзади").tag(BodySide.back)
            }.pickerStyle(.segmented)
            .onChange(of: side) { _, value in muscle = value == .front ? .chest : .back }
            HStack(spacing: 8) {
                AnatomicalBodyView(side: side, mode: .recovery(snapshot, selected: muscle), glowIntensity: 0.6, onSelect: { muscle = $0 })
                    .frame(maxWidth: 170).frame(height: 296)
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: muscle.title).font(.strain(.title3, weight: .bold))
                    Text("\(selected.recoveryPercent)%").font(.strain(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(Theme.accent).minimumScaleFactor(0.6).lineLimit(1)
                    Text("Восстановление").font(.strain(.caption)).foregroundStyle(.secondary)
                    Divider()
                    Text("\(selected.weeklySetsRounded) подх.").font(.strain(.title3, weight: .bold))
                    Text("За 7 дней").font(.strain(.caption)).foregroundStyle(.secondary)
                    if selected.weeklySets < Double(muscle.optimalWeeklyRange.lowerBound) && !selected.inTodayPlan && !profile.completionLog.isEmpty {
                        Text("Мало нагрузки. Если это приоритет, добавь упражнение.").font(.strain(.caption))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { map = true } label: {
                Label("Вся карта мышц", systemImage: "figure.arms.open").font(.strain(.subheadline, weight: .bold)).padding().betaGlass()
            }
            .zoomSource("map", in: bodyZoom)
        }.betaPanel()
    }

    private var measurements: some View {
        let fields: [KeyPath<BodyMeasurementEntry, Double?>] = [\.shoulders, \.chest, \.waist, \.biceps, \.thigh]
        let titles = ["Плечи","Грудь","Талия","Бицепс","Бедро"]
        let items = profile.bodyMeasurementSeries
        let values = items.compactMap { $0[keyPath: fields[measureIndex]] }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Мои замеры").font(.strain(.title2, weight: .bold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(titles.indices, id: \.self) { i in
                        Button {
                            measureIndex = i
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(verbatim: titles[i]).font(.strain(.caption, weight: .bold))
                                let v = items.compactMap { $0[keyPath: fields[i]] }.last
                                Text(verbatim: v.map { BetaFormat.number($0) + " см" } ?? "—").font(.strain(.headline))
                            }.frame(minWidth: 76, alignment: .leading).padding(14)
                                .background(measureIndex == i ? Theme.accent : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                                .foregroundStyle(measureIndex == i ? Color.black : Color.primary)
                        }
                    }
                }
            }
            if !values.isEmpty { BetaTrend(values: values, unit: "см") }
            Button { measures = true } label: { Label("Записать замеры", systemImage: "plus").betaAction() }
                .zoomSource("measures", in: bodyZoom)
        }
    }
    private var photos: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Фото формы").font(.strain(.title2, weight: .bold))
            HStack {
                PhotosPicker(selection: $first, matching: .images) { photoTile("До", before) }
                PhotosPicker(selection: $second, matching: .images) { photoTile("После", after) }
            }
            if !gallery.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack {
                        ForEach(gallery, id: \.self) { url in
                            Menu {
                                Button("Выбрать «До»") { select(url, side: 0) }
                                Button("Выбрать «После»") { select(url, side: 1) }
                            } label: {
                                BetaThumbnail(url: url)
                            }
                        }
                    }
                }
            }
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
                    Button("Удалить все снимки", role: .destructive) { deleting = true }
                }
            Text("Снимки хранятся на устройстве. Нажми миниатюру, чтобы выбрать фото для сравнения.").font(.strain(.footnote)).foregroundStyle(.secondary)
            if !problem.isEmpty { Text(verbatim: problem) }
        }.betaPanel(.secondary)
    }
    private func photoTile(_ label: String, _ photo: UIImage?) -> some View {
        ZStack {
            if let photo {
                GeometryReader { geo in
                    Image(uiImage: photo).resizable().scaledToFill().frame(width: geo.size.width, height: 110).clipped()
                }
            }
            Label(label, systemImage: "plus").font(.strain(.subheadline, weight: .bold)).padding(10).betaGlass()
        }.frame(maxWidth: .infinity).frame(height: 110).background(Color.secondary.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 16))
    }
    @ViewBuilder private var history: some View {
        let items = profile.bodyMeasurementSeries
        if !items.isEmpty {
            DisclosureGroup("История обхватов · см") {
                ForEach(items.reversed()) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: BetaFormat.date(entry.date)).bold()
                        Text(verbatim: details(entry)).font(.strain(.subheadline))
                        if let a = entry.shoulders, let b = entry.waist, b > 0 {
                            Text(verbatim: "Плечи / талия   " + BetaFormat.number(a / b)).foregroundStyle(Theme.accent)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                }
            }.betaPanel(.secondary)
        }
    }
    private func frame(_ photo: UIImage, _ size: CGSize) -> some View {
        Image(uiImage: photo).resizable().scaledToFit().frame(width: size.width, height: size.height).background(Color.black)
    }
    private func details(_ e: BodyMeasurementEntry) -> String {
        let pairs = [("Плечи",e.shoulders),("Грудь",e.chest),("Талия",e.waist),("Бицепс",e.biceps),("Бедро",e.thigh)]
        return pairs.compactMap { name, value in value.map { name + " " + BetaFormat.number($0) } }.joined(separator: " · ")
    }
}

private struct BetaThumbnail: View {
    let url: URL
    @State private var thumbnail: UIImage?
    var body: some View {
        ZStack {
            Color.secondary.opacity(0.12)
            if let thumbnail { Image(uiImage: thumbnail).resizable().scaledToFill() }
        }.frame(width: 64, height: 80).clipShape(RoundedRectangle(cornerRadius: 10))
        .task { thumbnail = await UIImage(contentsOfFile: url.path)?.byPreparingThumbnail(ofSize: CGSize(width: 180, height: 220)) }
    }
}
