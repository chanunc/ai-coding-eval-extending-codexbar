import Foundation

public enum XiaomiParser {
    public enum ParseError: LocalizedError, Sendable {
        case noUsageData

        public var errorDescription: String? {
            switch self {
            case .noUsageData:
                "Xiaomi MiMo usage data not found."
            }
        }
    }

    public static func parse(html: String, now: Date = Date()) throws -> XiaomiUsageSnapshot {
        let text = Self.plainText(fromHTML: html)
        return try self.parse(bodyText: text, html: html, now: now)
    }

    public static func parse(bodyText: String, html: String? = nil, now: Date = Date()) throws -> XiaomiUsageSnapshot {
        let text = bodyText.replacingOccurrences(of: "\r", with: "\n")
        let lines = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let planName = Self.parsePlanName(lines: lines, text: text)
        let validityText = Self.parseValidityText(lines: lines, text: text)
        let usedPercent = Self.parseUsedPercent(lines: lines, text: text)
        let usage = Self.parseUsageNumbers(lines: lines, text: text)
        let resetsAt = Self.parseValidityDate(validityText)

        guard usedPercent != nil || usage.usedCredits != nil || usage.totalCredits != nil else {
            throw ParseError.noUsageData
        }

        return XiaomiUsageSnapshot(
            planName: planName,
            validityText: validityText,
            usedCredits: usage.usedCredits,
            totalCredits: usage.totalCredits,
            usedPercent: usedPercent,
            resetsAt: resetsAt,
            updatedAt: now)
    }

    private static func parsePlanName(lines: [String], text _: String) -> String? {
        if let matched = lines.enumerated().compactMap({ index, line -> String? in
            guard Self.isPlanLabel(line) else { return nil }
            return Self.firstSignificantLine(after: index, in: lines)
        }).first {
            return matched
        }

        let candidatePatterns = [
            #"(?i)\b(plan|tier)\b[:：]?\s*([A-Za-z0-9][A-Za-z0-9 ./_-]{1,80})"#,
        ]
        for pattern in candidatePatterns {
            if let match = Self.firstCapture(pattern: pattern, text: lines.joined(separator: "\n"), group: 2) {
                return match
            }
        }
        return nil
    }

    private static func parseValidityText(lines: [String], text: String) -> String? {
        let joined = lines.joined(separator: "\n")
        let patterns = [
            #"(?i)valid\s+until\s+([0-9]{4}[-/][0-9]{2}[-/][0-9]{2}[^\n]*?\(UTC\))"#,
            #"(?i)valid\s+until\s+([0-9]{4}[-/][0-9]{2}[-/][0-9]{2}[^\n]*)"#,
            #"(?i)valid\s+until\s+([^\n]+)"#,
            #"(?i)expiry\s*[:：]\s*([^\n]+)"#,
            #"(?i)expires?\s*[:：]\s*([^\n]+)"#,
        ]
        for pattern in patterns {
            if let match = Self.firstCapture(pattern: pattern, text: joined, group: 1) {
                return Self.normalizeValidityText(match)
            }
        }
        return Self.firstLineContainingKeywords(lines: lines, keywords: ["valid until", "expiry", "expires"])
    }

    private static func parseUsedPercent(lines: [String], text: String) -> Double? {
        let joined = text
        let patterns = [
            #"(?i)(?:used|consumed|usage)[^0-9%]{0,40}([0-9]{1,3}(?:\.[0-9]+)?)\s*%"#,
            #"(?i)([0-9]{1,3}(?:\.[0-9]+)?)\s*%\s*(?:used|consumed|usage)"#,
            #"(?i)\b([0-9]{1,3}(?:\.[0-9]+)?)\s*%"#,
        ]
        for pattern in patterns {
            if let value = Self.firstNumber(pattern: pattern, text: joined) {
                return max(0, min(100, value))
            }
        }

        if let usageLine = lines.first(where: { Self.looksLikeUsageLine($0) }),
           let percent = Self.firstNumber(pattern: #"([0-9]{1,3}(?:\.[0-9]+)?)\s*%"#, text: usageLine)
        {
            return max(0, min(100, percent))
        }

        return nil
    }

    private static func parseUsageNumbers(lines: [String], text: String) -> (usedCredits: Double?, totalCredits: Double?) {
        let joined = text
        let patterns = [
            #"(?i)(?:used|consumed)?\s*([0-9][0-9,._]*)\s*/\s*([0-9][0-9,._]*)\s*credits?"#,
            #"(?i)([0-9][0-9,._]*)\s*/\s*([0-9][0-9,._]*)\s*credits?"#,
            #"(?i)credit\s*balance[^0-9]*([0-9][0-9,._]*)[^0-9]+([0-9][0-9,._]*)\s*credits?"#,
        ]
        for pattern in patterns {
            if let match = Self.firstTwoNumbers(pattern: pattern, text: joined) {
                return match
            }
        }

        for line in lines where Self.looksLikeUsageLine(line) {
            if let match = Self.firstTwoNumbers(pattern: #"([0-9][0-9,._]*)\s*/\s*([0-9][0-9,._]*)"#, text: line) {
                return match
            }
        }
        return (nil, nil)
    }

    private static func parseValidityDate(_ validityText: String?) -> Date? {
        guard let validityText else { return nil }
        let patterns = [
            #"(?i)valid\s+until\s+([0-9]{4}[-/][0-9]{2}[-/][0-9]{2}\s+[0-9]{2}:[0-9]{2}(?::[0-9]{2})?)\s*\(UTC\)"#,
            #"(?i)valid\s+until\s+([0-9]{4}[-/][0-9]{2}[-/][0-9]{2}\s+[0-9]{2}:[0-9]{2}(?::[0-9]{2})?)"#,
        ]
        for pattern in patterns {
            guard let value = Self.firstCapture(pattern: pattern, text: validityText, group: 1) else { continue }
            if let date = Self.parseUTCDate(value) {
                return date
            }
        }
        return nil
    }

    private static func parseUTCDate(_ raw: String) -> Date? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatters = Self.utcDateFormatters()
        for formatter in formatters {
            if let date = formatter.date(from: cleaned) {
                return date
            }
        }
        return nil
    }

    private static func utcDateFormatters() -> [DateFormatter] {
        let formats = [
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd HH:mm",
        ]
        return formats.map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            return formatter
        }
    }

    private static func firstLineContainingKeywords(lines: [String], keywords: [String]) -> String? {
        for line in lines {
            let lower = line.lowercased()
            if keywords.contains(where: { lower.contains($0) }) {
                return Self.normalizeValidityText(line)
            }
        }
        return nil
    }

    private static func normalizeValidityText(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeUsageLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("credit") || lower.contains("used")
    }

    private static func isPlanLabel(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower == "plan" || lower == "plan heading" || lower.contains("plan usage") || lower.contains("plan remaining")
    }

    private static func firstSignificantLine(after index: Int, in lines: [String]) -> String? {
        guard index + 1 < lines.count else { return nil }
        for candidate in lines[(index + 1)...] {
            if candidate.isEmpty { continue }
            let lower = candidate.lowercased()
            if lower == "plan" || lower == "credits" || lower.contains("valid until") {
                continue
            }
            if candidate.range(of: #"^[0-9%/.\s,]+$"#, options: .regularExpression) != nil {
                continue
            }
            return candidate
        }
        return nil
    }

    private static func firstNumber(pattern: String, text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 2,
              let r = Range(match.range(at: 1), in: text)
        else {
            return nil
        }
        return Self.parseNumber(String(text[r]))
    }

    private static func firstTwoNumbers(pattern: String, text: String) -> (usedCredits: Double?, totalCredits: Double?)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 3,
              let usedRange = Range(match.range(at: 1), in: text),
              let totalRange = Range(match.range(at: 2), in: text)
        else {
            return nil
        }
        return (
            usedCredits: Self.parseNumber(String(text[usedRange])),
            totalCredits: Self.parseNumber(String(text[totalRange])))
    }

    private static func firstCapture(pattern: String, text: String, group: Int) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > group,
              let r = Range(match.range(at: group), in: text)
        else {
            return nil
        }
        return String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseNumber(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "_", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }

    private static func plainText(fromHTML html: String) -> String {
        let scrubbed = html
            .replacingOccurrences(of: #"(?is)<script\b[^>]*>.*?</script>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?is)<style\b[^>]*>.*?</style>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?is)<[^>]+>"#, with: "\n", options: .regularExpression)
        return Self.decodeHTMLEntities(scrubbed)
            .replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }
}
