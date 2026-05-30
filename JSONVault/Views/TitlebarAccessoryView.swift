

import SwiftUI
import AppKit

// MARK: - Leading: sidebar toggle + {} logo + "JSON Vault"

struct TitlebarLeadingView: View {
    @Binding var sidebarVisible: Bool

    var body: some View {
        HStack(spacing: 8) {
            TitlebarSidebarToggle(
                isVisible: sidebarVisible,
                action: {
                    withAnimation(.spring(duration: 0.3)) { sidebarVisible.toggle() }
                }
            )
            .keyboardShortcut("l", modifiers: [.command, .shift])

            Image(systemName: "curlybraces")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.vaultPrimary)
            Text(String(localized: "JSON Vault", comment: "Window title"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)
        }
        .padding(.leading, 8)
        
        
        .frame(height: 40)
        
        
        .background(Color.clear)
    }
}

// MARK: - Shared buttons (extracted verbatim from the old customTitlebar)

private struct TitlebarSidebarToggle: View {
    let isVisible: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            
            
            Image(systemName: isVisible ? "menubar.rectangle" : "sidebar.left")
                .font(.system(size: isVisible ? 15 : 16, weight: .medium))
                .foregroundStyle(foregroundColor)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .help(String(localized: "Toggle sidebar (⌘⇧L)", comment: "Titlebar tooltip"))
        .onHover { hovered = $0 }
    }

    private var foregroundColor: Color {
        hovered ? Color.vaultText : Color.vaultTextDim
    }
}

private struct TitlebarAccessoryIconButton: View {
    let systemName: String
    let tooltip: String
    let isActive: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(foregroundColor)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(borderColor, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovered = $0 }
    }

    private var foregroundColor: Color {
        if isActive { return Color.vaultPrimary }
        return hovered ? Color.vaultText : Color.vaultTextDim
    }

    private var borderColor: Color {
        if isActive { return Color.vaultPrimary.opacity(0.5) }
        return hovered ? Color.vaultBorderHi : Color.vaultBorder
    }
}
