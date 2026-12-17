//
//  Theme.swift
//  TVSteamo
//
//  Violet / purple visual language used across the app.
//

import SwiftUI

enum Theme {
    static let violet = Color(red: 0.58, green: 0.38, blue: 0.98)
    static let purple = Color(red: 0.46, green: 0.25, blue: 0.90)
    static let lilac = Color(red: 0.76, green: 0.66, blue: 1.0)
    static let magenta = Color(red: 0.70, green: 0.34, blue: 0.96)

    static let background = Color(red: 0.05, green: 0.04, blue: 0.09)
    static let surface = Color(red: 0.10, green: 0.09, blue: 0.17)
    static let surfaceElevated = Color(red: 0.15, green: 0.13, blue: 0.24)
    static let separator = Color.white.opacity(0.07)

    static let record = Color(red: 0.97, green: 0.27, blue: 0.36)
    static let live = Color(red: 0.35, green: 0.85, blue: 0.62)
}

/// Deep background with a soft violet glow, used by every screen.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.purple.opacity(0.30), Theme.purple.opacity(0.0)],
                center: .init(x: 0.1, y: -0.1),
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Theme.violet.opacity(0.14), Theme.violet.opacity(0.0)],
                center: .init(x: 1.0, y: 1.05),
                startRadius: 0,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

/// Rounded card surface used for rows, sections and banners.
struct CardBackground: ViewModifier {
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: 1)
            )
    }
}

extension View {
    func card(cornerRadius: CGFloat = 18) -> some View {
        modifier(CardBackground(cornerRadius: cornerRadius))
    }
}

/// Primary violet pill button.
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 13)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                Capsule(style: .continuous)
                    .fill(Theme.purple)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Quiet secondary pill button.
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.lilac)
            .padding(.vertical, 13)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                Capsule(style: .continuous)
                    .fill(Theme.surfaceElevated)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Theme.lilac.opacity(0.22), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Section label used above lists.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.bold))
            .tracking(1.1)
            .foregroundStyle(.secondary)
    }
}
