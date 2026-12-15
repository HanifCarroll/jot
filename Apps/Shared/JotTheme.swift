import JotCore
import SwiftUI

public enum JotTheme {
    public static let canvas = Color(red: 0.949, green: 0.949, blue: 0.969)
    public static let surface = Color.white
    public static let surfaceSubtle = Color(red: 0.949, green: 0.949, blue: 0.969)
    public static let surfaceTrack = Color(red: 0.898, green: 0.898, blue: 0.918)
    public static let surfaceSidebar = Color(red: 0.925, green: 0.925, blue: 0.941)
    public static let surfaceSelected = Color.white
    public static let border = Color(red: 0.898, green: 0.898, blue: 0.918)
    public static let borderStrong = Color(red: 0.820, green: 0.820, blue: 0.839)

    public static let textPrimary = Color(red: 0.110, green: 0.110, blue: 0.118)
    public static let textSecondary = Color(red: 0.388, green: 0.388, blue: 0.400)
    public static let textTertiary = Color(red: 0.557, green: 0.557, blue: 0.576)

    public static let accent = Color(red: 0.000, green: 0.478, blue: 1.000)
    public static let accentSoft = Color(red: 0.000, green: 0.478, blue: 1.000).opacity(0.11)
    public static let accentBorder = Color(red: 0.000, green: 0.478, blue: 1.000).opacity(0.22)

    public static let indigo = Color(red: 0.345, green: 0.337, blue: 0.839)
    public static let indigoSoft = Color(red: 0.345, green: 0.337, blue: 0.839).opacity(0.11)

    public static let recording = Color(red: 1.000, green: 0.231, blue: 0.188)
    public static let recordingSoft = Color(red: 1.000, green: 0.231, blue: 0.188).opacity(0.11)

    public static let success = Color(red: 0.118, green: 0.557, blue: 0.243)
    public static let successDot = Color(red: 0.204, green: 0.780, blue: 0.349)
    public static let successSoft = Color(red: 0.204, green: 0.780, blue: 0.349).opacity(0.14)

    public static let warning = Color(red: 1.000, green: 0.584, blue: 0.000)
    public static let warningSoft = Color(red: 1.000, green: 0.584, blue: 0.000).opacity(0.12)
}

public struct JotCardStyle: ViewModifier {
    let padding: CGFloat
    let cornerRadius: CGFloat

    public init(padding: CGFloat = 16, cornerRadius: CGFloat = 18) {
        self.padding = padding
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                JotTheme.surface,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.045), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.055), radius: 10, x: 0, y: 3)
    }
}

public extension View {
    func jotCard(padding: CGFloat = 16, cornerRadius: CGFloat = 18) -> some View {
        modifier(JotCardStyle(padding: padding, cornerRadius: cornerRadius))
    }
}

public struct JotHairlineDivider: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(JotTheme.border)
            .frame(height: 0.5)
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
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(JotTheme.accent)
            }
            Text(title)
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(JotTheme.textPrimary)
        }
    }
}

public struct JotStatusPill: View {
    let state: ImportState

    public init(state: ImportState) {
        self.state = state
    }

    public var body: some View {
        let (label, dotColor, fgColor, bg): (String, Color, Color, Color) = switch state {
        case .pending: ("Pending", JotTheme.textTertiary, JotTheme.textSecondary, JotTheme.surfaceSubtle)
        case .importing: ("Importing", JotTheme.accent, JotTheme.accent, JotTheme.accentSoft)
        case .imported: ("Imported", JotTheme.successDot, JotTheme.success, JotTheme.successSoft)
        case .failed: ("Failed", JotTheme.recording, JotTheme.recording, JotTheme.recordingSoft)
        }

        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(fgColor)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(bg, in: Capsule())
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
                    .font(.system(size: 10.5, weight: .medium))
            }
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
        }
        .foregroundStyle(tint ?? JotTheme.textSecondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            tint?.opacity(0.11) ?? JotTheme.surfaceSubtle,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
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
        .background(JotTheme.surfaceTrack, in: Capsule())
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
                    .font(.system(size: 12.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 13.5, weight: .semibold))
            }
            .foregroundStyle(isSelected ? JotTheme.textPrimary : JotTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7.5)
            .background {
                if isSelected {
                    Capsule()
                        .fill(JotTheme.surface)
                        .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
