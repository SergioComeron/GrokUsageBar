//
//  UsagePace.swift
//  GrokUsageBar
//
//  Expected-vs-actual burn inside the account's weekly window, plus a
//  projection of when the current rate would reach 100%.
//

import Foundation

struct UsagePace: Equatable {
    var actualPercent: Double
    var expectedPercent: Double
    /// Usage percent at the window end if the rate since `periodStart` holds.
    var projectedPercentAtReset: Double?
    /// When the current rate reaches 100%. Nil when there is nothing to project.
    var projectedLimitDate: Date?
    var hitsBeforeReset: Bool
    var alreadyAtLimit: Bool
    var hasEnoughData: Bool
    var windowHasEnded: Bool
    var evaluatedAt: Date

    /// "46% used · 30% expected"
    var comparisonSentence: String {
        let actual = BillingUsage.formatPercent(actualPercent)
        let expected = BillingUsage.formatPercent(expectedPercent)
        return L("\(actual) used · \(expected) expected")
    }

    /// Localized projection. The weekday uses the chosen locale.
    func projectionSentence(
        calendar: Calendar = .current,
        locale: Locale = AppLanguage.currentLocale
    ) -> String {
        if windowHasEnded {
            if alreadyAtLimit {
                return L("You've already hit 100% this window.", locale: locale)
            }
            return L("This window has ended.", locale: locale)
        }
        if alreadyAtLimit {
            return L("You've already hit 100% this window.", locale: locale)
        }
        if !hasEnoughData {
            return L("Too early in the window to project pace.", locale: locale)
        }
        if actualPercent <= 0 {
            return L("No usage yet this window.", locale: locale)
        }
        if hitsBeforeReset, let date = projectedLimitDate {
            if calendar.isDate(date, inSameDayAs: evaluatedAt) {
                return L("At this pace you hit 100% today.", locale: locale)
            }
            let name = Self.weekdayName(date, calendar: calendar, locale: locale)
            return LFormat("At this pace you hit 100% on %@.", locale: locale, name)
        }
        if let projected = projectedPercentAtReset {
            return L("At this pace you finish near \(BillingUsage.formatPercent(projected)).", locale: locale)
        }
        return L("At this pace you stay under the limit.", locale: locale)
    }

    /// Same projection, phrased as a notification body.
    func notificationBody(
        calendar: Calendar = .current,
        locale: Locale = AppLanguage.currentLocale
    ) -> String {
        if windowHasEnded || alreadyAtLimit || !hasEnoughData || actualPercent <= 0 || !hitsBeforeReset {
            return projectionSentence(calendar: calendar, locale: locale)
        }
        if let date = projectedLimitDate {
            if calendar.isDate(date, inSameDayAs: evaluatedAt) {
                return L("At this pace you hit 100% today, before the reset.", locale: locale)
            }
            let name = Self.weekdayName(date, calendar: calendar, locale: locale)
            return LFormat("At this pace you hit 100% on %@, before the reset.", locale: locale, name)
        }
        return projectionSentence(calendar: calendar, locale: locale)
    }

    static func evaluate(
        actualPercent: Double,
        periodStart: Date,
        periodEnd: Date,
        now: Date,
        minimumElapsed: TimeInterval = 15 * 60,
        earlyUsagePercent: Double = 10
    ) -> UsagePace? {
        let duration = periodEnd.timeIntervalSince(periodStart)
        guard duration > 0 else { return nil }

        let elapsed = now.timeIntervalSince(periodStart)
        let windowHasEnded = now >= periodEnd
        let clampedElapsed = min(max(elapsed, 0), duration)
        let expected = (clampedElapsed / duration) * 100
        let already = actualPercent >= 100
        let hasEnoughData = !windowHasEnded && (
            elapsed >= minimumElapsed || (actualPercent >= earlyUsagePercent && elapsed >= 1)
        )

        var projectedAtReset: Double?
        var projectedDate: Date?
        var hitsBefore = false

        // Need a measurable elapsed slice so a tiny denominator doesn't
        // project "100% in the next second" off a rounding error.
        if elapsed > 1, actualPercent > 0, !already {
            let rate = actualPercent / elapsed
            let remaining = max(periodEnd.timeIntervalSince(now), 0)
            projectedAtReset = actualPercent + rate * remaining
            let secondsToLimit = (100 - actualPercent) / rate
            if secondsToLimit.isFinite, secondsToLimit >= 0 {
                let date = now.addingTimeInterval(secondsToLimit)
                projectedDate = date
                if hasEnoughData {
                    hitsBefore = date < periodEnd
                }
            }
        }

        return UsagePace(
            actualPercent: actualPercent,
            expectedPercent: expected,
            projectedPercentAtReset: projectedAtReset,
            projectedLimitDate: projectedDate,
            hitsBeforeReset: hitsBefore && !windowHasEnded,
            alreadyAtLimit: already,
            hasEnoughData: hasEnoughData,
            windowHasEnded: windowHasEnded,
            evaluatedAt: now
        )
    }

    private static func weekdayName(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        var cal = calendar
        cal.locale = locale
        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = locale
        formatter.dateFormat = "EEEE"
        let name = formatter.string(from: date)
        return name.isEmpty ? L("that day", locale: locale) : name
    }
}
