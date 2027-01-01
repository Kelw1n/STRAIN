import Observation
import UIKit

/// Картинки упражнений.
///
/// Стандартная берётся из набора иллюстраций по ключевым словам в названии:
/// так картинку получают и упражнения, которые человек вписал сам. Поверх
/// стандартной можно поставить свою из галереи — она хранится по названию
/// упражнения, поэтому одна и та же во всех днях и неделях.
@Observable
final class ExerciseArt {
    static let shared = ExerciseArt()

    /// Растёт при каждой смене своей картинки: экраны, которые его читают,
    /// перерисуются сами.
    private(set) var revision = 0

    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()
    @ObservationIgnored private let fileManager = FileManager.default
    /// Файлы своих картинок, которых нет. Миниатюра упражнения рисуется в каждой
    /// карточке ленты, тренировки и рекордов, и без этого списка каждая
    /// перерисовка заново искала на диске файл, которого нет.
    @ObservationIgnored private let missingLock = NSLock()
    @ObservationIgnored private var missingCustom: Set<String> = []
    @ObservationIgnored private let customDirectory: URL

    private init() {
        cache.countLimit = 80
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        customDirectory = base.appendingPathComponent("ExerciseImages", isDirectory: true)
    }

    // MARK: - Подбор стандартной картинки

    /// Правила проверяются по порядку: узкие раньше общих. «Тяга в наклоне»
    /// должна стать тягой раньше, чем «наклон» сделает её наклонным жимом.
    private static let rules: [(key: String, match: (String) -> Bool)] = [
        ("deadlift", { $0 == "тяга" }),
        ("ab_wheel", { $0.contains("ролик") || $0.contains("колес") || $0.contains("ab wheel") }),
        ("wrist_curl", { $0.contains("запяст") || ($0.contains("предплеч") && $0.contains("сгибани")) || $0.contains("wrist") }),
        ("nordic_curl", { $0.contains("нордическ") || $0.contains("nordic") }),
        ("leg_extension", { $0.contains("разгибани") && ($0.contains(" ног") || $0.contains("голен")) }),
        ("leg_curl", { $0.contains("сгибани") && ($0.contains(" ног") || $0.contains("голен")) }),
        ("calf", { $0.contains("носк") || $0.contains("икр") }),
        ("skull_crusher", { $0.contains("французск") || $0.contains("skull") }),
        ("preacher_curl", { $0.contains("скотт") || $0.contains("preacher") }),
        ("pushdown", { $0.contains("разгибани") && ($0.contains("блок") || $0.contains("рук") || $0.contains("в тренажере") || $0.contains("из-за головы")) }),
        ("curl", { $0.contains("концентрирован") || ($0.contains("сгибани") && ($0.contains("рук") || $0.contains("блок") || $0.contains("гантел") || $0.contains("штанг") || $0.contains("бицепс"))) }),
        ("step_up", { $0.contains("зашагиван") || $0.contains("step up") || $0.contains("step-up") }),
        ("kettlebell_swing", { ($0.contains("мах") && $0.contains("гир")) || $0.contains("swing") }),
        ("mountain_climber", { $0.contains("скалолаз") || $0.contains("climber") }),
        ("burpee", { $0.contains("берпи") || $0.contains("burpee") }),
        ("side_plank", { ($0.contains("боков") && $0.contains("планк")) || $0.contains("копенгагенск") || $0.contains("side plank") }),
        ("hip_abduction", { ($0.contains("разведен") && $0.contains("ног")) || ($0.contains("отведени") && $0.contains("бедр")) || $0.contains("abduction") }),
        ("hip_adduction", { ($0.contains("сведен") && $0.contains("ног")) || ($0.contains("приведени") && $0.contains("бедр")) || $0.contains("adduction") }),
        ("cable_kickback", { $0.contains("отведение ноги") || $0.contains("между ног") || $0.contains("кикбэк") || $0.contains("kickback") || $0.contains("pull through") || $0.contains("протяжка на блоке") }),
        ("rear_delt_fly", { ($0.contains("разведен") && $0.contains("в наклон")) || $0.contains("обратная бабочка") || ($0.contains("задн") && $0.contains("дельт")) || $0.contains("к лицу") || $0.contains("face pull") || $0.contains("reverse pec") }),
        ("front_raise", { $0.contains("перед собой") || $0.contains("front raise") }),
        ("db_pullover", { $0.contains("пуловер") || $0.contains("pullover") }),
        ("cable_crossover", { ($0.contains("кроссовер") && !$0.contains("мах")) || ($0.contains("сведен") && !$0.contains("ног")) || ($0.contains("бабочк") && !$0.contains("обратн")) || $0.contains("pec deck") }),
        ("db_incline_fly", { ($0.contains("разведен") || $0.contains("разводк")) && $0.contains("на наклон") }),
        ("chest_fly", { ($0.contains("разведен") && ($0.contains("леж") || $0.contains("груд") || $0.contains("скам"))) || $0.contains("разводк") }),
        ("ohp", { ($0.hasPrefix("жим") && $0.contains("стоя")) || $0.contains("жим гантели стоя") }),
        ("front_squat", { $0.contains("фронтальн") || $0.contains("зерчер") }),
        ("goblet", { $0.contains("гоблет") || ($0.contains("присед") && ($0.contains("гир") || $0.contains("гантел") || $0.contains("колодец"))) }),
        ("lunge", { $0.contains("выпад") || $0.contains("болгар") }),
        ("leg_press", { $0.contains("жим ног") || $0.contains("жим платформ") }),
        ("squat", { $0.contains("присед") || $0.contains("squat") }),
        ("rdl", { $0.contains("румынск") || $0.contains("прямых ног") || $0.contains("гуд монинг") || $0.contains("rdl") }),
        ("deadlift", { $0.contains("станов") || $0.contains("трэп") || $0.contains("плинт") || $0.contains("deadlift") }),
        ("hip_thrust", { $0.contains("мост") || $0.contains("ягодичн") || $0.contains("thrust") }),
        ("hyperext", { $0.contains("гиперэкстенз") || $0.contains("glute ham") || $0.contains("ghr") }),
        ("pullup", { $0.contains("подтяг") || $0.contains("pull-up") || $0.contains("pullup") }),
        ("row", { $0.contains("тяг") && $0.contains("наклон") }),
        ("pulldown", { ($0.contains("тяг") && ($0.contains("верхн") || $0.contains("вертикальн") || $0.contains("хамер"))) || $0.contains("pulldown") }),
        ("cable_row", { $0.contains("тяг") && ($0.contains("сидя") || $0.contains("горизонтальн") || $0.contains("блок")) }),
        ("row", { $0.contains("тяг") || $0.contains("row") }),
        ("dips", { $0.contains("брусь") || $0.contains("dips") }),
        ("ohp", { $0.contains("отжиман") && $0.contains("стойке") }),
        ("pushup", { $0.contains("отжиман") || $0.contains("push-up") }),
        ("seated_press", { $0.contains("арнольд") }),
        ("decline_bench_press", { $0.contains("жим") && $0.contains("обратн") && $0.contains("наклон") }),
        ("close_grip_bench", { $0.contains("жим") && $0.contains("узк") }),
        ("db_incline_press", { $0.contains("жим") && $0.contains("гантел") && $0.contains("наклон") }),
        ("db_bench_press", { $0.contains("жим") && $0.contains("гантел") && $0.contains("леж") }),
        ("incline", { $0.contains("жим") && $0.contains("наклон") }),
        ("bench", { $0.contains("жим") && $0.contains("леж") }),
        ("seated_press", { $0.contains("жим") && ($0.contains("сидя") || $0.contains("гантел")) }),
        ("ohp", { $0.contains("жим") && ($0.contains("стоя") || $0.contains("армейск") || $0.contains("вертикальн") || $0.contains("z-жим") || $0.contains("гир") || $0.contains("над голов")) }),
        ("bench", { $0.contains("жим") || $0.contains("bench") }),
        ("lateral_raise", { $0.contains("мах") || $0.contains("разведен") || $0.contains("дельт") }),
        ("calf", { $0.contains("носк") || $0.contains("икр") || $0.contains("голен") }),
        ("curl", { $0.contains("бицепс") || $0.contains("сгибание рук") || $0.contains("молот") || $0.contains("curl") }),
        ("pushdown", { $0.contains("трицепс") || $0.contains("разгибание рук") }),
        ("leg_curl", { $0.contains("сгибание ног") }),
        ("leg_extension", { $0.contains("разгибание ног") }),
        ("plank", { $0.contains("планк") || $0.contains("plank") }),
        ("hanging_raise", { $0.contains("вис") || $0.contains("подъем ног") }),
        ("crunch", { $0.contains("скруч") || $0.contains("пресс") || $0.contains("кранч") || $0.contains("молитв") || ($0.contains("мертв") && $0.contains("жук")) }),
        ("shrug", { $0.contains("шраг") || $0.contains("фермер") || $0.contains("трапец") || $0.contains("предплеч") || $0.contains("шея") }),
    ]

    /// Ключ стандартной иллюстрации для названия упражнения.
    static func key(for name: String) -> String {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "ё", with: "е")
        return rules.first { $0.match(text) }?.key ?? "generic"
    }

    // MARK: - Картинка

    /// Своя картинка, если поставлена, иначе стандартная.
    func image(for name: String) -> UIImage? {
        _ = revision
        if let custom = customImage(for: name) { return custom }
        return bundled(Self.key(for: name))
    }

    func hasCustomImage(for name: String) -> Bool {
        _ = revision
        return fileManager.fileExists(atPath: customURL(for: name).path)
    }

    private func bundled(_ key: String) -> UIImage? {
        let id = "ex_" + key
        if let hit = cache.object(forKey: id as NSString) { return hit }
        // Синхронизированная папка проекта кладёт ресурсы в корень бандла,
        // но на случай сохранённой структуры ищем и в подпапке.
        let path = Bundle.main.path(forResource: id, ofType: "png")
            ?? Bundle.main.path(forResource: id, ofType: "png", inDirectory: "Exercises")
            ?? Bundle.main.path(forResource: id, ofType: "png", inDirectory: "Resources/Exercises")
        guard let path, let raw = UIImage(contentsOfFile: path) else { return nil }
        let image = Self.stripLightBackdrop(raw)
        cache.setObject(image, forKey: id as NSString)
        return image
    }

    /// Убирает светло-серый фон старых иконок. Если углы уже прозрачные (готовый RGBA-арт),
    /// картинка возвращается без обработки, чтобы сохранить светлые студийные блики.
    private static func stripLightBackdrop(_ image: UIImage) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let width = cg.width, height = cg.height
        guard width > 0, height > 0 else { return image }
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              )
        else { return image }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let corners = [
            3,
            (width - 1) * 4 + 3,
            (height - 1) * bytesPerRow + 3,
            (height - 1) * bytesPerRow + (width - 1) * 4 + 3
        ]
        if corners.allSatisfy({ pixels[$0] < 10 }) {
            return image
        }
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[offset])
            let g = Int(pixels[offset + 1])
            let b = Int(pixels[offset + 2])
            let a = Int(pixels[offset + 3])
            guard a > 0 else { continue }
            let hi = max(r, max(g, b))
            let lo = min(r, min(g, b))
            if hi > 188 && (hi - lo) < 24 {
                let factor: Int
                if hi >= 205 {
                    factor = 0
                } else {
                    factor = max(0, min(255, ((205 - hi) * 255) / 17))
                }
                let newAlpha = (a * factor) / 255
                pixels[offset] = UInt8(clamping: (r * factor) / 255)
                pixels[offset + 1] = UInt8(clamping: (g * factor) / 255)
                pixels[offset + 2] = UInt8(clamping: (b * factor) / 255)
                pixels[offset + 3] = UInt8(clamping: newAlpha)
            }
        }
        guard let out = ctx.makeImage() else { return image }
        return UIImage(cgImage: out, scale: image.scale, orientation: image.imageOrientation)
    }

    // MARK: - Своя картинка

    private func customURL(for name: String) -> URL {
        // Имя файла — из названия без символов, которые нельзя в пути.
        let safe = name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "_")
        return customDirectory.appendingPathComponent((safe.isEmpty ? "exercise" : safe) + ".jpg")
    }

    private func customImage(for name: String) -> UIImage? {
        let url = customURL(for: name)
        let file = url.lastPathComponent
        let id = "custom:" + file
        if let hit = cache.object(forKey: id as NSString) { return hit }
        missingLock.lock()
        let isMissing = missingCustom.contains(file)
        missingLock.unlock()
        guard !isMissing else { return nil }
        guard let image = UIImage(contentsOfFile: url.path) else {
            missingLock.lock()
            missingCustom.insert(file)
            missingLock.unlock()
            return nil
        }
        cache.setObject(image, forKey: id as NSString)
        return image
    }

    /// Сохраняет свою картинку квадратом 480×480: больше на экране не нужно,
    /// а полноразмерное фото из галереи весило бы мегабайты.
    func setCustomImage(_ image: UIImage, for name: String) {
        let square = Self.squareThumbnail(image, side: 480)
        guard let data = square.jpegData(compressionQuality: 0.82) else { return }
        try? fileManager.createDirectory(at: customDirectory, withIntermediateDirectories: true)
        let url = customURL(for: name)
        try? data.write(to: url, options: .atomic)
        cache.removeObject(forKey: ("custom:" + url.lastPathComponent) as NSString)
        missingLock.lock()
        missingCustom.remove(url.lastPathComponent)
        missingLock.unlock()
        revision += 1
    }

    func removeCustomImage(for name: String) {
        let url = customURL(for: name)
        try? fileManager.removeItem(at: url)
        cache.removeObject(forKey: ("custom:" + url.lastPathComponent) as NSString)
        missingLock.lock()
        missingCustom.insert(url.lastPathComponent)
        missingLock.unlock()
        revision += 1
    }

    // MARK: - Для Live Activity

    /// Кладёт уменьшенную картинку в общий контейнер, откуда её читает
    /// Dynamic Island. Возвращает имя файла — его передают в состоянии активности.
    func publishForLiveActivity(name: String) -> String? {
        guard let image = image(for: name),
              let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: WidgetStore.appGroup)
        else { return nil }
        let suffix = hasCustomImage(for: name) ? "-custom-\(customURL(for: name).deletingPathExtension().lastPathComponent)-\(revision)" : ""
        let file = "rest-art-" + Self.key(for: name) + suffix + ".png"
        let url = container.appendingPathComponent(file)
        if !fileManager.fileExists(atPath: url.path) {
            if let oldFiles = try? fileManager.contentsOfDirectory(at: container, includingPropertiesForKeys: nil) {
                for old in oldFiles where old.lastPathComponent.hasPrefix("rest-art-") && old.lastPathComponent != file {
                    try? fileManager.removeItem(at: old)
                }
            }
            let small = Self.squareThumbnail(image, side: 120)
            guard let data = small.pngData() else { return nil }
            try? data.write(to: url, options: .atomic)
        }
        return file
    }

    static func squareThumbnail(_ image: UIImage, side: CGFloat) -> UIImage {
        let size = image.size
        let edge = min(size.width, size.height)
        guard edge > 0, side > 0 else { return image }
        let crop = CGRect(x: (size.width - edge) / 2, y: (size.height - edge) / 2, width: edge, height: edge)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let scale = side / edge
            image.draw(in: CGRect(
                x: -crop.minX * scale,
                y: -crop.minY * scale,
                width: size.width * scale,
                height: size.height * scale
            ))
        }
    }
}
