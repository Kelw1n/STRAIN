import Foundation

/// Выгрузка записанных подходов таблицей.
///
/// Резервная копия в JSON нужна, чтобы перенести всё на другой телефон, — глазами
/// её не почитаешь. Здесь наоборот: файл, который открывается в Excel и годится,
/// чтобы посчитать своё.
enum CSVExport {

    static let fileName = "strain-log.csv"

    /// Разделитель — точка с запятой, а не запятая.
    ///
    /// В русской локали Excel запятая занята под десятичный знак, и файл с ней
    /// открывается одной колонкой. Вес пишем тоже с запятой — так его сразу
    /// видно числом, а не текстом.
    private static let separator = ";"

    static func text(for profiles: [ProgramProfile]) -> String {
        var rows = [L("Профиль;Программа;Цикл;Неделя;День;Упражнение;Подход;Повторы;Вес;Тоннаж")]

        for profile in profiles {
            var groups = profile.groupedEntries()
            func append(_ entries: [(index: Int, entry: SetEntry)], program: String, cycle: String, week: Int, day: Int, name: String) {
                for (index, entry) in entries {
                    rows.append([escape(profile.name), escape(program), cycle, String(week), String(day),
                                 escape(name), String(Int64(index) + 1), String(entry.reps),
                                 number(entry.weight), number(entry.tonnage)].joined(separator: separator))
                }
            }
            for week in profile.historyWeeks {
                for day in week.days {
                    for exercise in day.exercises {
                        let key = profile.dayKey(week: week.number, day: day.number) + "|" + exercise.id
                        guard let entries = groups.removeValue(forKey: key) else { continue }
                        append(entries, program: profile.programKind.rawValue, cycle: String(profile.cycleNumber),
                               week: week.number, day: day.number, name: exercise.name)
                    }
                }
            }
            // A previous program's name wasn't stored. Keep its recorded sets and leave that column empty.
            for key in groups.keys.sorted() {
                guard let bar = key.firstIndex(of: "|") else { continue }
                let dayKey = String(key[..<bar])
                guard let slot = profile.noteSlot(for: dayKey) ?? profile.previousDaySlot(for: dayKey) else { continue }
                let exercise = String(key[key.index(after: bar)...])
                let prefix = dayKey.prefix { $0 != "-" }
                let cycle = prefix.first == "c" ? String(prefix.dropFirst()) : "1"
                append(groups[key] ?? [], program: "", cycle: cycle, week: slot.week, day: slot.day,
                       name: profile.pastExerciseNames?[exercise] ?? exercise)
            }
        }

        return rows.joined(separator: "\r\n") + "\r\n"
    }

    static func writeTemporaryFile(_ profiles: [ProgramProfile]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        // Без метки кодировки Excel на Windows читает кириллицу как мусор.
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(text(for: profiles).utf8))
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func number(_ value: Double) -> String {
        var text = String(format: "%.2f", value)
        if text.hasSuffix(".00") { text.removeLast(3) }
        else if text.hasSuffix("0") { text.removeLast() }
        return text.replacingOccurrences(of: ".", with: ",")
    }

    /// Excel читает формулы даже внутри кавычек CSV. Названия должны оставаться текстом.
    private static func escape(_ raw: String) -> String {
        let first = raw.drop(while: { $0 == " " }).first
        let text = first.map { "=+-@".contains($0) || $0 == "\t" || $0.isNewline } == true ? "'" + raw : raw
        guard text.contains(separator) || text.contains("\"") || text.contains(where: { $0.isNewline }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
