import SwiftUI
import ChalkKit

// Controls for the session builder's trays: quick choices as pills with a fine stepper
// beside them, a number you can tap to type, and the undo banner. Sized for thumbs at
// the gym, on paper like the rest of the Plan screens (DESIGN.md §3 and §5).

/// A small caption over a tray's control.
struct TrayLabel: View {
    let text: String
    var trailing: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest sizes the trailing note goes under the label rather than cutting both.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.mute)
                .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            if let trailing {
                Text(trailing).font(.footnote).foregroundStyle(Color.mute)
            }
        }
    }
}

/// One-tap choices. The selected one is ink; a value that matches none shows no selection,
/// so a typed-in number never pretends to be a preset.
struct TrayPills<Value: Hashable>: View {
    let options: [Value]
    let selection: Value?
    let label: (Value) -> String
    let choose: (Value) -> Void

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button(label(option)) {
                    withAnimation(Motion.snappy) { choose(option) }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(selected ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(selected ? Color.paper : Color.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .contentShape(Capsule())
                .background(selected ? Color.ink : Color.tint, in: Capsule())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Minus, a number you can tap and type, plus. `step` is the fine step; the pills beside
/// it do the big jumps.
struct TrayStepper: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step = 1
    /// How the number reads when not being typed: "1:30", "45 sec".
    var format: ((Int) -> String)? = nil

    @FocusState private var typing: Bool
    @State private var text = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest text sizes the title takes its own line and the number the width.
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) { controls(stretch: stacked) }
        }
        #if os(iOS)
        .toolbar {
            if typing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }.fontWeight(.semibold)
                }
            }
        }
        #endif
        .onAppear { text = "\(value)" }
        .onChange(of: value) { _, new in if !typing { text = "\(new)" } }
        .onChange(of: typing) { _, now in
            if now { text = "\(value)" } else { commit() }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    /// The round buttons grow with the text so the glyph never outgrows its circle.
    @ScaledMetric(relativeTo: .body) private var roundSize: CGFloat = 40

    @ViewBuilder private func controls(stretch: Bool) -> some View {
        round("minus", "Less") { set(value - step) }
            .disabled(value <= range.lowerBound)
        ZStack {
            if typing || format == nil {
                TextField("", text: $text)
                    .multilineTextAlignment(.center)
                    .focused($typing)
                    .numberKeyboard()
                    .onSubmit { commit() }
                    .accessibilityLabel(title)
            } else {
                Button { typing = true } label: {
                    Text(format?(value) ?? "\(value)")
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(format?(value) ?? "\(value)")
                .accessibilityHint("Double-tap to type a number")
            }
        }
        .font(.numerals(22, relativeTo: .title3).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(Color.ink)
        .frame(minWidth: format == nil ? 52 : 64, maxWidth: stretch ? .infinity : (format == nil ? 52 : 64), minHeight: roundSize)
        .background(Color.tint.opacity(typing ? 1 : 0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        round("plus", "More") { set(value + step) }
            .disabled(value >= range.upperBound)
    }

    private func set(_ new: Int) {
        let clamped = min(max(new, range.lowerBound), range.upperBound)
        guard clamped != value else { return }
        withAnimation(Motion.snappy) { value = clamped }
    }

    private func commit() {
        if let typed = Int(text.trimmingCharacters(in: .whitespaces)) { set(typed) }
        text = "\(value)"
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .frame(width: roundSize, height: roundSize)
                .background(Color.tint, in: Circle())
                .contentShape(Circle().inset(by: -4))
        }
        .buttonStyle(PressScaleStyle())
        .foregroundStyle(Color.ink)
        .accessibilityLabel("\(label) \(title.lowercased())")
    }
}

extension View {
    @ViewBuilder func numberKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.numberPad)
        #else
        self
        #endif
    }
}

/// "Squat removed" with Undo, over the add bar for a few seconds.
struct UndoBanner: View {
    let text: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Undo", action: undo)
                .buttonStyle(.plain)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.accent)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .background(Color.stone, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// A button in the builder's add bar: a symbol over a short label. The first one, moves,
/// is the amber one: it is what you press most.
struct AddBarLabel: View {
    let title: String
    let symbol: String
    var prominent = false

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(height: 22)
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(prominent ? Color.onAccent : Color.ink)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(prominent ? Color.accent : Color.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        // The bar caps its text size; a long press shows the label large instead.
        .accessibilityShowsLargeContentViewer {
            Label(title, systemImage: symbol)
        }
    }
}

/// A small fact in the builder's summary: "Legs 2".
struct CoverageChip: View {
    let text: String
    var faint = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(faint ? Color.mute : Color.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                if faint {
                    Capsule().strokeBorder(Color.mute.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                } else {
                    Capsule().fill(Color.tint)
                }
            }
    }
}
