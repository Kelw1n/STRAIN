import ActivityKit
import Foundation

/// Данные Live Activity таймера отдыха.
///
/// Файл общий для приложения и расширения-виджета: ActivityKit сопоставляет
/// активность по типу атрибутов, поэтому объявление должно быть ровно одно.
struct RestActivityAttributes: ActivityAttributes {
    /// Меняющаяся часть состояния.
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var endsAt: Date
        var exerciseName: String = ""
        var setDetails: String = ""
        var completedSets: Int = 0
        var totalSets: Int = 0
        /// Картинка упражнения в общем контейнере. Необязательная: без неё
        /// остров берёт встроенную иконку по `artKey`.
        var imageFile: String?
        /// Ключ встроенной иконки упражнения (`squat`, `incline`, …): работает
        /// в Dynamic Island даже без App Group (например, при установке через Sideloadly).
        var artKey: String? = nil

        // Optional for activities restored after an app update.
        var workoutStart: Date? = nil
        var elapsedRange: ClosedRange<Date> {
            min(workoutStart ?? startedAt, startedAt)...range.upperBound
        }

        var range: ClosedRange<Date> { startedAt...max(endsAt, startedAt.addingTimeInterval(1)) }
    }

    /// Постоянная часть — на будущее, если появятся разные типы таймеров.
    var title: String = "Отдых"
}
