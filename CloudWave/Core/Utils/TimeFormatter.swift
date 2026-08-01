import Foundation

enum TimeFormatter {

    /// Длительность в виде `3:34` или `1:02:11`.
    ///
    /// Если бекенд не прислал длительность (в базе `duration_secs` пустой),
    /// возвращается пустая строка: прочерк в списке треков выглядит как ошибка
    /// приложения, хотя дело в данных.
    static func clock(seconds: Int?) -> String {
        guard let seconds, seconds > 0 else { return "" }
        return clock(seconds: Double(seconds))
    }

    static func clock(seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—:—" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    /// Отрицательное время до конца трека — как в плеере Apple Music.
    static func remaining(elapsed: Double, duration: Double) -> String {
        let left = max(0, duration - elapsed)
        guard duration > 0 else { return "—:—" }
        return "-" + clock(seconds: left)
    }

    /// Суммарная длительность коллекции: `1 ч 12 мин` или `42 мин`.
    static func summary(totalSeconds: Int) -> String {
        guard totalSeconds > 0 else { return "" }
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        if hours > 0 {
            return String(localized: "\(hours) ч \(minutes) мин", comment: "Длительность коллекции")
        }
        return String(localized: "\(max(1, minutes)) мин", comment: "Длительность коллекции в минутах")
    }
}
