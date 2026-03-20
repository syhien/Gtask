//
//  SmartDateFormatter.swift
//  Gtask
//
//  智能日期格式化：根据日期远近显示不同格式
//

import Foundation

enum SmartDateFormatter {
    /// 智能格式化日期
    /// - Parameters:
    ///   - date: 要格式化的日期
    ///   - hasTime: 是否包含具体时间（非 00:00 UTC）
    ///   - compact: 是否紧凑模式（Widget 使用）
    /// - Returns: 格式化后的字符串
    static func format(date: Date, hasTime: Bool, compact: Bool = false) -> String {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)

        let timeString = hasTime ? " \(formatTime(date))" : ""

        // 今天
        if calendar.isDateInToday(date) {
            return "今天" + timeString
        }

        // 明天
        if calendar.isDateInTomorrow(date) {
            return "明天" + timeString
        }

        // 昨天
        if calendar.isDateInYesterday(date) {
            return "昨天" + timeString
        }

        let dayDiff = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: date)).day ?? 0

        // 未来 2~6 天：显示周几
        if dayDiff > 1 && dayDiff <= 6 {
            let weekday = weekdayName(date)
            if compact {
                return "\(weekday)" + timeString
            } else {
                return "\(weekday) \(formatMonthDay(date))" + timeString
            }
        }

        // 过去 2~7 天
        if dayDiff < -1 && dayDiff >= -7 {
            if compact {
                return formatMonthDay(date) + timeString
            } else {
                return "\(weekdayName(date)) \(formatMonthDay(date))" + timeString
            }
        }

        // 同年：M/d
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return formatMonthDay(date) + timeString
        }

        // 跨年：yyyy/M/d
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/M/d"
        return formatter.string(from: date) + timeString
    }

    private static func formatMonthDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d"
        return formatter.string(from: date)
    }

    private static func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func weekdayName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE" // 周一、周二…
        return formatter.string(from: date)
    }
}
