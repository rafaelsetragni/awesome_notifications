import Foundation
import IosAwnCore

/// The schedules the app created (0.12.1 `ScheduleManager`): once fired, the
/// system forgets a request, and the user may have removed its notification.
/// They tell which displayed events the app missed while it wasn't running.
final class ScheduleStore: NotificationRemovalListener {
    static let shared = ScheduleStore()

    private static let key = "awn.schedules"
    private let lock = NSLock()
    private let builder = NotificationBuilder.newInstance()
    var defaults = UserDefaults.standard

    private func id(of model: [String: Any]) -> Int? {
        let id = builder.contentMap(fromModel: model)[Definitions.NOTIFICATION_ID]
        return (id as? NSNumber)?.intValue
    }

    func save(_ model: [String: Any]) {
        guard let id = id(of: model) else { return }
        update { $0.filter { self.id(of: $0) != id } + [model] }
    }

    /// An immediate notification reusing an id replaces its pending request.
    func remove(sameIdAs model: [String: Any]) {
        if let id = id(of: model) { remove(id: id) }
    }

    func remove(id: Int) { update { $0.filter { self.id(of: $0) != id } } }

    func removeAll() { update { _ in [] } }

    func remove(where key: String, is value: String) {
        update { models in
            models.filter { self.builder.contentMap(fromModel: $0)[key] as? String != value }
        }
    }

    // MARK: - NotificationRemovalListener

    func onNotificationsRemoved(_ removal: NotificationRemoval, cancel: Bool) {
        guard cancel else { return } // dismiss* keeps the schedule
        switch removal {
        case .id(let id): remove(id: id)
        case .all: removeAll()
        case .channelKey(let key): remove(where: Definitions.NOTIFICATION_CHANNEL_KEY, is: key)
        case .groupKey(let key): remove(where: Definitions.NOTIFICATION_GROUP_KEY, is: key)
        }
    }

    // MARK: - Displayed while the app was away

    /// 0.12.1 `reloadLostSchedulesDisplayed`; forgets the schedules that ended.
    func displayed(from: Date, to: Date) -> [(date: Date, content: [String: Any])] {
        var shown: [(date: Date, content: [String: Any])] = []
        update { models in
            models.filter { model in
                guard let map = model[ScheduleKeys.schedule] as? [String: Any],
                      let schedule = ScheduleModels.from(scheduleMap: map) else { return false }
                let content = self.builder.contentMap(fromModel: model)
                shown += self.dates(of: schedule, from: from, to: to).map { ($0, content) }
                return !self.hasEnded(schedule, at: to)
            }
        }
        return shown
    }

    private func dates(of schedule: ScheduleModel, from: Date, to: Date) -> [Date] {
        var dates: [Date] = []
        var current = from
        repeat {
            let reference = ScheduleDateTime(
                fromDate: current, inTimeZone: ScheduleDateTime.utcTimeZone)
            guard let next = schedule.getNextValidDate(referenceDate: reference)?.date else { break }
            if next <= to && next >= current { dates.append(next) }
            if !schedule.isRepeating || next == current { break }
            current = next
        } while current < to && dates.count < Self.limit
        return dates
    }

    /// The most events of one schedule.
    static let limit = 100

    /// A schedule that doesn't repeat ends at its first date.
    private func hasEnded(_ schedule: ScheduleModel, at date: Date) -> Bool {
        if schedule.isRepeating { return false }
        guard let created = schedule.createdDate,
              let first = schedule.getNextValidDate(referenceDate: created)?.date
        else { return true }
        return first <= date
    }

    // MARK: - Storage (JSON, so null fields survive)

    private func update(_ change: ([[String: Any]]) -> [[String: Any]]) {
        lock.lock(); defer { lock.unlock() }
        var models: [[String: Any]] = []
        if let data = defaults.data(forKey: Self.key) {
            models = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        }
        let changed = change(models).filter { JSONSerialization.isValidJSONObject($0) }
        if changed.isEmpty && models.isEmpty { return }
        if let data = try? JSONSerialization.data(withJSONObject: changed) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
