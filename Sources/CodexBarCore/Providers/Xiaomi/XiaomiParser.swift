import Foundation

public enum XiaomiParser {
    public static func parse(html: String, now: Date = Date()) throws -> XiaomiUsageSnapshot {
        let planName = self.extractPlanName(from: html)
        let (validUntil, validUntilDescription) = self.extractValidity(from: html)
        let (used, total, percent) = try self.extractCredits(from: html)

        return XiaomiUsageSnapshot(
            planName: planName,
            validUntil: validUntil,
            validUntilDescription: validUntilDescription,
            usedCredits: used,
            totalCredits: total,
            usedPercent: percent,
            updatedAt: now)
    }

    // MARK: - Plan name extraction

    static func extractPlanName(from html: String) -> String? {
        let patterns = [
            #"(?i)plan[^>]*>\s*([A-Za-z][A-Za-z0-9 _-]*?)\s*(?:<|plan|tier)"#,
            #"(?i)"planName"\s*:\s*"([^"]+)""#,
            #"(?i)'planName'\s*:\s*'([^']+)'"#,
            #"(?i)class="[^"]*plan[^"]*"[^>]*>\s*([A-Za-z][A-Za-z0-9 _-]*?)\s*<"#,
            #"(?i)(Standard|Pro|Enterprise|Basic|Premium|Free)\s+Plan"#,
        ]
        for pattern in patterns {
            if let match = self.firstCapture(pattern: pattern, in: html) {
                let name = match.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, name.count < 50 {
                    return name
                }
            }
        }
        return nil
    }

    // MARK: - Validity extraction

    static func extractValidity(from html: String) -> (Date?, String?) {
        let patterns = [
            #"(?i)valid\s+until\s+(\d{4}-\d{2}-\d{2}[T\s]\d{2}:\d{2}(?::\d{2})?(?:\s*\(UTC\))?)"#,
            #"(?i)expir[eys]+\s+(?:on\s+)?(\d{4}-\d{2}-\d{2})"#,
            #"(?i)"expireTime"\s*:\s*"(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[^"]*)"#,
            #"(?i)"validUntil"\s*:\s*"(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[^"]*)"#,
            #"(?i)(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\s*\(UTC\)"#,
        ]
        for pattern in patterns {
            if let raw = self.firstCapture(pattern: pattern, in: html) {
                let desc = "Valid until \(raw.trimmingCharacters(in: .whitespacesAndNewlines))"
                let date = self.parseDate(raw)
                return (date, desc)
            }
        }
        return (nil, nil)
    }

    // MARK: - Credits extraction

    static func extractCredits(from html: String) throws -> (used: Int, total: Int, percent: Double) {
        // JSON-style: "used":1234,"total":5000
        let jsonPatterns = [
            #"(?i)"used"\s*:\s*(\d+)\s*,\s*"total"\s*:\s*(\d+)"#,
            #"(?i)"usedCredits"\s*:\s*(\d+)\s*,\s*"totalCredits"\s*:\s*(\d+)"#,
            #"(?i)"consumedTokens"\s*:\s*(\d+)\s*,\s*"totalTokens"\s*:\s*(\d+)"#,
        ]
        for pattern in jsonPatterns {
            if let (used, total) = self.extractUsedTotal(pattern: pattern, in: html) {
                let pct = total > 0 ? Double(used) / Double(total) * 100 : 0
                return (used, total, pct)
            }
        }

        // Fraction patterns: "1,234 / 5,000" or "1234/5000"
        let fractionPatterns = [
            #"([\d,]+)\s*/\s*([\d,]+)\s*(?:credits|tokens|quota)"#,
            #"(?i)used\s*[:\s]\s*([\d,]+)\s*/\s*([\d,]+)"#,
        ]
        for pattern in fractionPatterns {
            if let (used, total) = self.extractUsedTotal(pattern: pattern, in: html) {
                let pct = total > 0 ? Double(used) / Double(total) * 100 : 0
                return (used, total, pct)
            }
        }

        // Percent only: "74%"
        let percentPatterns = [
            #"(?i)"usedPercent"\s*:\s*([\d.]+)"#,
            #"([\d.]+)%\s*(?:used|consumed)"#,
        ]
        for pattern in percentPatterns {
            if let pctStr = self.firstCapture(pattern: pattern, in: html),
               let pct = Double(pctStr)
            {
                return (0, 0, min(100, max(0, pct)))
            }
        }

        throw XiaomiUsageError.parseFailed("Could not extract usage data from page")
    }

    // MARK: - Helpers

    private static func extractUsedTotal(pattern: String, in html: String) -> (Int, Int)? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: html, range: NSRange(html.startIndex..., in: html)),
              match.numberOfRanges >= 3,
              let r1 = Range(match.range(at: 1), in: html),
              let r2 = Range(match.range(at: 2), in: html)
        else {
            return nil
        }
        let usedStr = String(html[r1]).replacingOccurrences(of: ",", with: "")
        let totalStr = String(html[r2]).replacingOccurrences(of: ",", with: "")
        guard let used = Int(usedStr), let total = Int(totalStr), total > 0 else {
            return nil
        }
        return (used, total)
    }

    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges >= 2,
              let captureRange = Range(match.range(at: 1), in: text)
        else {
            return nil
        }
        return String(text[captureRange])
    }

    private static func parseDate(_ raw: String) -> Date? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " (UTC)", with: "")
            .replacingOccurrences(of: "(UTC)", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: cleaned) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: cleaned) { return d }

        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "UTC")
        for fmt in formats {
            df.dateFormat = fmt
            if let d = df.date(from: cleaned) { return d }
        }
        return nil
    }
}
