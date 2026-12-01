import SwiftUI

// Loading placeholders in the shape of what's coming, in place of spinners.
// Blocks pulse together; with Reduce Motion on they hold still.

/// A grey bar or block standing in for text, a photo or a control.
struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat = 14
    var cornerRadius: CGFloat = 6

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.quaternary)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

private struct Pulse: ViewModifier {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if !active {
            content
        } else if reduceMotion {
            content.opacity(0.6)
        } else {
            content.phaseAnimator([false, true]) { view, dim in
                view.opacity(dim ? 0.4 : 1)
            } animation: { _ in
                .easeInOut(duration: 0.8)
            }
        }
    }
}

extension View {
    /// Pulses a placeholder, and reads to VoiceOver as one "Loading" element.
    func skeleton() -> some View {
        modifier(Pulse(active: true))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
    }

    /// While an action runs, its button pulses and can't be tapped again.
    func busy(_ isBusy: Bool) -> some View {
        modifier(Pulse(active: isBusy))
            .disabled(isBusy)
            .accessibilityValue(isBusy ? Text("Loading") : Text(verbatim: ""))
    }
}

/// A list row: an optional thumbnail, then a title line and a shorter one.
struct SkeletonRow: View {
    enum Leading { case none, circle, square }
    var leading: Leading = .none
    var titleWidth: CGFloat = 160
    var subtitleWidth: CGFloat? = 100

    var body: some View {
        HStack(spacing: 12) {
            switch leading {
            case .none: EmptyView()
            case .circle: Circle().fill(.quaternary).frame(width: 36, height: 36)
            case .square: SkeletonBlock(width: 44, height: 44, cornerRadius: 8)
            }
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: titleWidth, height: 14)
                if let subtitleWidth { SkeletonBlock(width: subtitleWidth, height: 11) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

/// Placeholder sections to drop into a list that is partly loaded.
struct SkeletonSections: View {
    var sections = 2
    var rows = 3
    var leading: SkeletonRow.Leading = .none

    var body: some View {
        ForEach(0..<sections, id: \.self) { section in
            Section {
                ForEach(0..<rows, id: \.self) { row in
                    SkeletonRow(leading: leading, titleWidth: row.isMultiple(of: 2) ? 170 : 130)
                        .skeleton()
                }
            } header: {
                SkeletonBlock(width: section.isMultiple(of: 2) ? 90 : 70, height: 10)
                    .skeleton()
            }
        }
    }
}

/// A grouped list of placeholder rows, for list screens still loading.
struct SkeletonList: View {
    var sections = 2
    var rows = 3
    var leading: SkeletonRow.Leading = .none

    var body: some View {
        ThemedList {
            SkeletonSections(sections: sections, rows: rows, leading: leading)
        }
    }
}

/// A form's sections with label-and-value rows, for editors still loading.
struct SkeletonForm: View {
    var sections = 2
    var rows = 3

    var body: some View {
        ThemedForm {
            ForEach(0..<sections, id: \.self) { _ in
                Section {
                    ForEach(0..<rows, id: \.self) { row in
                        SkeletonField(labelWidth: row.isMultiple(of: 2) ? 90 : 70)
                    }
                }
            }
        }
    }
}

/// A form row: a label on the left and its value on the right.
struct SkeletonField: View {
    var labelWidth: CGFloat = 90

    var body: some View {
        HStack {
            SkeletonBlock(width: labelWidth)
            Spacer()
            SkeletonBlock(width: 60)
        }
        .padding(.vertical, 4)
        .skeleton()
    }
}

/// The shape of a community post card: author, photo, title and counts.
struct PostCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(.quaternary).frame(width: 28, height: 28)
                SkeletonBlock(width: 110)
                Spacer(minLength: 0)
                SkeletonBlock(width: 52, height: 20, cornerRadius: 10)
            }
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: 220, height: 18)
                SkeletonBlock(width: 140, height: 12)
            }
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.quaternary)
                .aspectRatio(4 / 3, contentMode: .fit)
            HStack(spacing: 8) {
                SkeletonBlock(width: 64, height: 34, cornerRadius: 17)
                SkeletonBlock(width: 64, height: 34, cornerRadius: 17)
                Spacer(minLength: 0)
                SkeletonBlock(width: 44, height: 34, cornerRadius: 17)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// A plain feed of post card placeholders.
struct FeedSkeleton: View {
    var count = 2

    var body: some View {
        ThemedList(rows: .page) {
            ForEach(0..<count, id: \.self) { _ in PostCardSkeleton().skeleton().postCardRow() }
        }
        .listStyle(.plain)
    }
}
