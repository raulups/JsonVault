// SkeletonRow — shimmer placeholder block, used by sidebar, panes and popover
// while async data is loading or while the cleaner is debouncing.
import SwiftUI

struct SkeletonRow: View {
    let width: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 4

    @State private var pulse = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color.vaultBgCard)
            .frame(width: width, height: height)
            .opacity(pulse ? 0.6 : 0.3)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

// Sidebar entry skeleton: title bar + meta bar stacked
struct SidebarSkeletonRow: View {
    var body: some View {
        HStack(spacing: 6) {
            SkeletonRow(width: 12, height: 12, cornerRadius: 6)
            VStack(alignment: .leading, spacing: 4) {
                SkeletonRow(width: 120, height: 12)
                SkeletonRow(width: 60, height: 10)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

// Tree-shaped skeleton for the pane content
struct TreeSkeletonStack: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(indent: 0,  width: 0.60)
            row(indent: 1,  width: 0.40)
            row(indent: 1,  width: 0.80)
            row(indent: 2,  width: 0.50)
            row(indent: 2,  width: 0.70)
            row(indent: 0,  width: 0.30)
            row(indent: 1,  width: 0.90)
            row(indent: 1,  width: 0.45)
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func row(indent: Int, width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if indent > 0 { Spacer().frame(width: CGFloat(indent) * 18) }
            GeometryReader { geo in
                SkeletonRow(
                    width: max(60, geo.size.width * width),
                    height: 12
                )
            }
            .frame(height: 12)
        }
    }
}

// Popover preview skeleton (3 short lines for the 180ms debounce window)
struct PopoverPreviewSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SkeletonRow(width: 160, height: 10)
            SkeletonRow(width: 220, height: 10)
            SkeletonRow(width: 110, height: 10)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
