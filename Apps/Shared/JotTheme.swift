import JotCore
import SwiftUI

public enum JotTheme {
    public static let canvas = Color(red: 0.980, green: 0.980, blue: 0.984)
    public static let surface = Color.white
    public static let surfaceSubtle = Color(red: 0.957, green: 0.961, blue: 0.973)
    public static let surfaceSelected = Color(red: 0.925, green: 0.933, blue: 0.953)
    public static let border = Color(red: 0.902, green: 0.910, blue: 0.925)
    public static let borderStrong = Color(red: 0.831, green: 0.847, blue: 0.878)

    public static let textPrimary = Color(red: 0.067, green: 0.075, blue: 0.094)
    public static let textSecondary = Color(red: 0.369, green: 0.400, blue: 0.451)
    public static let textTertiary = Color(red: 0.553, green: 0.584, blue: 0.639)

    public static let accent = Color(red: 0.369, green: 0.416, blue: 0.824)
    public static let accentSoft = Color(red: 0.369, green: 0.416, blue: 0.824).opacity(0.10)
    public static let accentBorder = Color(red: 0.369, green: 0.416, blue: 0.824).opacity(0.28)

    public static let recording = Color(red: 0.898, green: 0.282, blue: 0.302)
    public static let recordingSoft = Color(red: 0.898, green: 0.282, blue: 0.302).opacity(0.10)

    public static let success = Color(red: 0.086, green: 0.639, blue: 0.290)
    public static let successSoft = Color(red: 0.086, green: 0.639, blue: 0.290).opacity(0.10)

    public static let warning = Color(red: 0.851, green: 0.467, blue: 0.024)
    public static let warningSoft = Color(red: 0.851, green: 0.467, blue: 0.024).opacity(0.10)
}

public struct JotCardStyle: ViewModifier {
    let padding: CGFloat
    let cornerRadius: CGFloat

    public init(padding: CGFloat = 14, cornerRadius: CGFloat = 10) {
        self.padding = padding
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JotTheme.surface, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(JotTheme.border, lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.03), radius: 2, x: 0, y: 1)
    }
}

public extension View {
    func jotCard(padding: CGFloat = 14, cornerRadius: CGFloat = 10) -> some View {
        modifier(JotCardStyle(padding: padding, cornerRadius: cornerRadius))
    }
}

public struct JotHairlineDivider: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(JotTheme.border)
            .frame(height: 0.75)
    }
}

public struct JotSectionLabel: View {
    let title: String
    let systemImage: String?

    public init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
            }
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
        }
        .foregroundStyle(JotTheme.textSecondary)
    }
}

public struct JotStatusPill: View {
    let state: ImportState

    public init(state: ImportState) {
        self.state = state
    }

    public var body: some View {
        let (label, fg, bg): (String, Color, Color) = switch state {
        case .pending: ("Pending", JotTheme.textSecondary, JotTheme.surfaceSubtle)
        case .importing: ("Importing", JotTheme.accent, JotTheme.accentSoft)
        case .imported: ("Imported", JotTheme.success, JotTheme.successSoft)
        case .failed: ("Failed", JotTheme.recording, JotTheme.recordingSoft)
        }

        HStack(spacing: 5) {
            Circle()
                .fill(fg)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(fg)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(bg, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(fg.opacity(0.18), lineWidth: 0.75)
        )
    }
}

public struct JotMetaChip: View {
    let text: String
    let systemImage: String?
    let tint: Color?

    public init(_ text: String, systemImage: String? = nil, tint: Color? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .medium))
            }
            Text(text)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(tint ?? JotTheme.textSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(tint?.opacity(0.08) ?? JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(tint?.opacity(0.20) ?? JotTheme.border, lineWidth: 0.75)
        )
    }
}

public struct JotModeSwitch: View {
    @Binding var mode: CaptureKind
    let disabled: Bool

    public init(mode: Binding<CaptureKind>, disabled: Bool = false) {
        self._mode = mode
        self.disabled = disabled
    }

    public var body: some View {
        HStack(spacing: 3) {
            modeButton(kind: .voice, label: "Voice", icon: "mic.fill")
            modeButton(kind: .text, label: "Text", icon: "text.alignleft")
        }
        .padding(3)
        .background(JotTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(JotTheme.border, lineWidth: 0.75)
        )
        .opacity(disabled ? 0.65 : 1.0)
        .allowsHitTesting(!disabled)
    }

    private func modeButton(kind: CaptureKind, label: String, icon: String) -> some View {
        let isSelected = mode == kind
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                mode = kind
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                Text(label)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(isSelected ? JotTheme.textPrimary : JotTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(JotTheme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(JotTheme.border, lineWidth: 0.75)
                        )
                        .shadow(color: Color.black.opacity(0.04), radius: 1.5, x: 0, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
