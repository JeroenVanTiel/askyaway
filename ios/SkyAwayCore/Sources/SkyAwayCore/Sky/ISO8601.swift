// Small, locale-independent ISO 8601 helpers (Foundation formatters differ across platforms).
import Foundation

/// Days since 1970-01-01 for a proleptic Gregorian date (Howard Hinnant's algorithm).
func daysFromCivil(_ y: Int, _ m: Int, _ d: Int) -> Int {
    let yy = m <= 2 ? y - 1 : y
    let era = (yy >= 0 ? yy : yy - 399) / 400
    let yoe = yy - era * 400
    let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
}

func civilFromDays(_ z0: Int) -> (y: Int, m: Int, d: Int) {
    let z = z0 + 719468
    let era = (z >= 0 ? z : z - 146096) / 146097
    let doe = z - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let d = doy - (153 * mp + 2) / 5 + 1
    let m = mp < 10 ? mp + 3 : mp - 9
    return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
}

/// Parses `yyyy-MM-ddTHH:mm:ss[.fff](Z|+HH:MM|-HH:MM)` to Unix milliseconds; nil if malformed.
public func parseISO8601Millis(_ s: String) -> Double? {
    let c = Array(s.utf8)
    func num(_ from: Int, _ len: Int) -> Int? {
        guard from + len <= c.count else { return nil }
        var v = 0
        for i in from..<(from + len) {
            guard c[i] >= 48 && c[i] <= 57 else { return nil }
            v = v * 10 + Int(c[i] - 48)
        }
        return v
    }
    guard c.count >= 20, c[4] == 45, c[7] == 45, c[10] == 84 || c[10] == 32, c[13] == 58, c[16] == 58,
          let y = num(0, 4), let mo = num(5, 2), let d = num(8, 2),
          let h = num(11, 2), let mi = num(14, 2), let sec = num(17, 2),
          (1...12).contains(mo), (1...31).contains(d), h < 24, mi < 60, sec < 61 else { return nil }
    var i = 19
    var millis = 0.0
    if i < c.count, c[i] == 46 {
        i += 1
        var scale = 100.0
        var any = false
        while i < c.count, c[i] >= 48, c[i] <= 57 {
            millis += Double(c[i] - 48) * scale
            scale /= 10
            i += 1
            any = true
        }
        guard any else { return nil }
        millis = floor(millis)
    }
    var offsetMin = 0
    if i < c.count, c[i] == 90 || c[i] == 122 {
        i += 1
    } else if i + 6 == c.count, c[i] == 43 || c[i] == 45, c[i + 3] == 58,
              let oh = num(i + 1, 2), let om = num(i + 4, 2) {
        offsetMin = (oh * 60 + om) * (c[i] == 45 ? -1 : 1)
        i += 6
    } else {
        return nil
    }
    guard i == c.count else { return nil }
    let days = Double(daysFromCivil(y, mo, d))
    return days * 86_400_000 + Double(h) * 3_600_000 + Double(mi) * 60_000 + Double(sec) * 1000 + millis
        - Double(offsetMin) * 60_000
}

/// `yyyy-MM-ddTHH:mm:ssZ` for whole-second Unix milliseconds (milliseconds are appended when non-zero).
public func formatISO8601Seconds(_ ms: Double) -> String {
    let total = Int(floor(ms))
    var days = total / 86_400_000
    var rem = total % 86_400_000
    if rem < 0 { rem += 86_400_000; days -= 1 }
    let (y, m, d) = civilFromDays(days)
    let h = rem / 3_600_000
    let mi = (rem % 3_600_000) / 60_000
    let s = (rem % 60_000) / 1000
    let frac = rem % 1000
    func p(_ v: Int, _ w: Int) -> String {
        let t = String(v)
        return String(repeating: "0", count: max(0, w - t.count)) + t
    }
    let base = "\(p(y, 4))-\(p(m, 2))-\(p(d, 2))T\(p(h, 2)):\(p(mi, 2)):\(p(s, 2))"
    return frac == 0 ? base + "Z" : base + "." + p(frac, 3) + "Z"
}
