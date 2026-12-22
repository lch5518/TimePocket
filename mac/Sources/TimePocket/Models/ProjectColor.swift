import AppKit
import SwiftUI

enum ProjectColor: String, Codable, CaseIterable, Identifiable {
    case orange
    case amber
    case coral
    case rose
    case purple
    case blue
    case teal
    case green

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .orange: return .orange
        case .amber:  return Self.adaptive(light: (0.82, 0.56, 0.04), dark: (0.98, 0.74, 0.16))
        case .coral:  return Self.adaptive(light: (0.90, 0.34, 0.24), dark: (0.99, 0.47, 0.37))
        case .rose:   return .pink
        case .purple: return .purple
        case .blue:   return .blue
        case .teal:   return .teal
        case .green:  return .green
        }
    }

    private static func adaptive(light: (CGFloat, CGFloat, CGFloat),
                                 dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        })
    }

    func label(in language: AppLanguage) -> String {
        switch self {
        case .orange: return language.choose("Orange", "주황")
        case .amber:  return language.choose("Amber", "앰버")
        case .coral:  return language.choose("Coral", "코랄")
        case .rose:   return language.choose("Rose", "로즈")
        case .purple: return language.choose("Purple", "보라")
        case .blue:   return language.choose("Blue", "파랑")
        case .teal:   return language.choose("Teal", "청록")
        case .green:  return language.choose("Green", "초록")
        }
    }

    static func nextAuto(for projects: [Project]) -> ProjectColor {
        let palette = allCases
        var counts = Dictionary(uniqueKeysWithValues: palette.map { ($0, 0) })
        for (index, project) in projects.enumerated() {
            let resolved = project.color ?? palette[index % palette.count]
            counts[resolved, default: 0] += 1
        }
        return palette.min { (counts[$0] ?? 0) < (counts[$1] ?? 0) } ?? .orange
    }
}
