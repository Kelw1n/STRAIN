import Foundation

/// Кэш последнего результата расчёта.
///
/// Планы тренировок раньше пересобирались при каждом обращении к `workoutPlan`,
/// то есть по несколько раз за один проход `body`. Здесь результат переиспользуется,
/// пока не изменились входные максимумы.
final class PlanMemo<Key: Equatable, Value> {
    private let lock = NSLock()
    private var key: Key?
    private var value: Value?

    func resolve(_ newKey: Key, build: (Key) -> Value) -> Value {
        lock.lock()
        if let key, let value, key == newKey {
            lock.unlock()
            return value
        }
        lock.unlock()
        let built = build(newKey)
        lock.lock()
        key = newKey
        value = built
        lock.unlock()
        return built
    }

    func clear() {
        lock.lock()
        key = nil
        value = nil
        lock.unlock()
    }
}
