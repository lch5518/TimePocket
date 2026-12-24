import Foundation

enum ReportExporter {
    static func csvField(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r") {
            let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return raw
    }

    static func csv(
        history: FocusHistory,
        ledger: Ledger,
        now: Date,
        language: AppLanguage = .current,
        includeBOM: Bool = true,
        calendar: Calendar = .current
    ) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = calendar.timeZone
        formatter.formatOptions = [.withInternetDateTime]

        let dayFormatter = DateFormatter()
        dayFormatter.calendar = calendar
        dayFormatter.timeZone = calendar.timeZone
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var lines: [String] = [
            "type,project,date,start,end,duration_seconds,duration_hms,note"
        ]

        for session in history.rows {
            let projectName = ledger.name(session.project)
            let clippedSeconds = Int(round(session.seconds(at: now, in: history.range)))
            let firstStart = session.spans.first?.start ?? now
            let lastEnd = session.spans.last?.end
            let endString = lastEnd.map { formatter.string(from: $0) } ?? language.choose("in_progress", "진행중")
            let row = [
                "session",
                csvField(projectName),
                dayFormatter.string(from: firstStart),
                formatter.string(from: firstStart),
                csvField(endString),
                String(clippedSeconds),
                Clock.full(Double(max(0, clippedSeconds))),
                csvField(session.note)
            ].joined(separator: ",")
            lines.append(row)
        }

        for adjustment in history.adjustmentRows {
            let projectName = ledger.name(adjustment.project)
            let signedSeconds = Int(round(adjustment.seconds))
            let sign = signedSeconds < 0 ? "-" : "+"
            let row = [
                "adjustment",
                csvField(projectName),
                dayFormatter.string(from: adjustment.date),
                "",
                "",
                String(signedSeconds),
                sign + Clock.full(Double(abs(signedSeconds))),
                csvField(adjustment.note)
            ].joined(separator: ",")
            lines.append(row)
        }

        let body = lines.joined(separator: "\n") + "\n"
        return includeBOM ? "\u{FEFF}" + body : body
    }

    static func summary(
        history: FocusHistory,
        ledger: Ledger,
        period: Period,
        anchor: Date,
        scope: HistoryScope,
        language: AppLanguage = .current
    ) -> String {
        let scopeTitle: String
        if case .project(let id) = scope {
            scopeTitle = ledger.name(id)
        } else {
            scopeTitle = language.choose("All projects", "전체 프로젝트")
        }
        let periodLabel = period.title(anchor, language: language)
        let totalText = Clock.brief(history.totals.seconds, language: language)
        let sessionsText = language.sessions(history.totals.count)
        let avgText = Clock.brief(history.average, language: language)

        var lines: [String] = []
        lines.append("# Time Pocket · \(periodLabel) (\(scopeTitle))")
        if history.totals.count > 0 {
            lines.append(language.choose(
                "- Total focus: \(totalText) (\(sessionsText), avg \(avgText))",
                "- 총 몰입 시간: \(totalText) (\(sessionsText), 평균 \(avgText))"
            ))
        } else {
            lines.append(language.choose(
                "- Total focus: \(totalText)",
                "- 총 몰입 시간: \(totalText)"
            ))
        }

        let sortedProjects = history.totals.byProject.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            return ledger.name(a.key) < ledger.name(b.key)
        }
        if !sortedProjects.isEmpty {
            lines.append("")
            lines.append(language.choose("## By Project", "## 프로젝트별 시간"))
            let denom = max(history.totals.projectSeconds, 1)
            for (projectID, seconds) in sortedProjects {
                let pct = Int(round((seconds / denom) * 100))
                let dur = Clock.brief(seconds, language: language)
                lines.append("- \(ledger.name(projectID)): \(dur) (\(pct)%)")
            }
        }

        var noteLines: [String] = []
        for session in history.rows where !session.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let clean = session.note.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            noteLines.append("- [\(ledger.name(session.project))] \(clean)")
        }
        for adjustment in history.adjustmentRows {
            let signed = L10n.signedDuration(adjustment.seconds, language: language)
            let clean = adjustment.note.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                noteLines.append("- [\(ledger.name(adjustment.project))] (\(signed))")
            } else {
                noteLines.append("- [\(ledger.name(adjustment.project))] (\(signed)) \(clean)")
            }
        }
        if !noteLines.isEmpty {
            lines.append("")
            lines.append(language.choose("## Notes & Adjustments", "## 메모 및 수동 조정"))
            lines.append(contentsOf: noteLines)
        }

        return lines.joined(separator: "\n")
    }
}
