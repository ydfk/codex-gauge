import Foundation

public struct QuotaNotificationConfig: Codable, Equatable, Sendable {
    public var enabled = false
    public var botURL = ""
    public var userID = ""
    public var fiveHourThreshold = 3
    public var sevenDayThreshold = 3

    public init() {}
}

public enum QuotaPeriod: String, Codable, Sendable {
    case fiveHour = "5h"
    case sevenDay = "7d"

    var title: String {
        switch self {
        case .fiveHour: "5h｜5 小时额度"
        case .sevenDay: "7d｜7 天额度"
        }
    }
}

public struct QuotaRecovery: Equatable, Sendable {
    public let period: QuotaPeriod
    public let remaining: Double

    public var text: String {
        """
        *Codex Gauge · 额度已恢复*

        *\(period.title)*
        当前剩余：*\(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), remaining))%*

        > 已回升至你设置的通知阈值以上。
        > 5h 与 7d 分别监测、独立通知。
        """
    }
}

public struct QuotaNotificationState: Codable, Equatable, Sendable {
    public var fiveHourArmed = false
    public var sevenDayArmed = false

    public init() {}

    public mutating func reconfigure(from previous: QuotaNotificationConfig, to current: QuotaNotificationConfig) {
        if previous.enabled != current.enabled || previous.botURL != current.botURL || previous.userID != current.userID {
            self = .init()
            return
        }
        if previous.fiveHourThreshold != current.fiveHourThreshold { fiveHourArmed = false }
        if previous.sevenDayThreshold != current.sevenDayThreshold { sevenDayArmed = false }
    }

    public mutating func observe(
        _ snapshot: CodexUsageSnapshot, config: QuotaNotificationConfig
    ) -> [QuotaRecovery] {
        guard config.enabled else {
            self = .init()
            return []
        }
        // 只接受本次查询的有效数值，不用缓存或重置倒计时推断恢复。
        guard snapshot.status == .ok else { return [] }
        var recoveries: [QuotaRecovery] = []
        if snapshot.primaryWindowUnlimited {
            fiveHourArmed = false
        } else if let event = observeWindow(
            snapshot.primaryWindow, period: .fiveHour,
            threshold: config.fiveHourThreshold, armed: &fiveHourArmed
        ) {
            recoveries.append(event)
        }
        if let event = observeWindow(
            snapshot.secondaryWindow, period: .sevenDay,
            threshold: config.sevenDayThreshold, armed: &sevenDayArmed
        ) {
            recoveries.append(event)
        }
        return recoveries
    }

    public mutating func acknowledge(_ period: QuotaPeriod) {
        switch period {
        case .fiveHour: fiveHourArmed = false
        case .sevenDay: sevenDayArmed = false
        }
    }
}

private func observeWindow(
    _ window: UsageWindow?, period: QuotaPeriod, threshold: Int, armed: inout Bool
) -> QuotaRecovery? {
    guard let remaining = window?.remainingPercent,
          remaining.isFinite, (0...100).contains(remaining) else { return nil }
    if remaining <= Double(min(99, max(0, threshold))) {
        armed = true
        return nil
    }
    return armed ? QuotaRecovery(period: period, remaining: remaining) : nil
}
