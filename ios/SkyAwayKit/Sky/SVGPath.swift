import SwiftUI

/// Parses the subset of SVG path data the sky assets use: absolute M, L, C and Z.
public enum SVGPath {
    public static func parse(_ d: String) -> Path {
        var path = Path()
        var tokens: [String] = []
        var current = ""
        for ch in d {
            if ch.isLetter {
                if !current.isEmpty { tokens.append(current); current = "" }
                tokens.append(String(ch))
            } else if ch == " " || ch == "," {
                if !current.isEmpty { tokens.append(current); current = "" }
            } else if ch == "-" && !current.isEmpty {
                tokens.append(current); current = "-"
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { tokens.append(current) }

        var i = 0
        var command = "M"
        func num() -> CGFloat {
            defer { i += 1 }
            return i < tokens.count ? CGFloat(Double(tokens[i]) ?? 0) : 0
        }
        while i < tokens.count {
            if let first = tokens[i].first, first.isLetter {
                command = tokens[i]
                i += 1
                if command == "Z" || command == "z" { path.closeSubpath(); continue }
            }
            switch command {
            case "M":
                path.move(to: CGPoint(x: num(), y: num()))
                command = "L" // implicit lineto after moveto
            case "L":
                path.addLine(to: CGPoint(x: num(), y: num()))
            case "C":
                let c1 = CGPoint(x: num(), y: num())
                let c2 = CGPoint(x: num(), y: num())
                path.addCurve(to: CGPoint(x: num(), y: num()), control1: c1, control2: c2)
            default:
                i += 1 // unsupported command: skip its operand
            }
        }
        return path
    }
}
