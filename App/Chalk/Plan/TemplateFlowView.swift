import SwiftUI
import SwiftData
import ChalkKit

/// Start a new plan from a template: pick one, pick the days, see the week, confirm.
/// The week comes from a `PlanAuthor`, so another author can stand in later.
struct TemplateFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []

    enum Step: Hashable {
        case days(PlanTemplate)
        case preview(PlanTemplate, [Int])
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.cardGap) {
                    Text("Each template is one week that repeats. You pick the days next, and see the week before anything changes.")
                        .font(.subheadline).foregroundStyle(Color.mute)
                        .padding(.bottom, 4)
                    ForEach(PlanTemplate.allCases) { template in
                        Button { path.append(.days(template)) } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(template.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                                    Text(template.summary).font(.footnote).foregroundStyle(Color.mute)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 6)
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mute)
                            }
                            .frame(minHeight: 44)
                            .card()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 12)
            }
            .screenBackground()
            .navigationTitle("Start from a template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .days(let template):
                    DaysStep(template: template) { path.append(.preview(template, $0)) }
                case .preview(let template, let days):
                    PreviewStep(author: TemplateAuthor(template: template), days: days) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Days

private struct DaysStep: View {
    let template: PlanTemplate
    let onNext: ([Int]) -> Void
    @State private var days: Set<Int> = []
    @State private var ready = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Which days do you train?")
                Text("Pick \(template.dayCount). Sessions fill them in order, with the hard finger days kept apart.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .padding(.top, 6)

                FlowRow(spacing: 8) {
                    ForEach(0..<7, id: \.self) { day in
                        let on = days.contains(day)
                        Button {
                            if on { days.remove(day) } else { days.insert(day) }
                        } label: {
                            Text(PlanText.weekday(day, short: true))
                                .font(.body.weight(on ? .semibold : .regular))
                                .foregroundStyle(on ? Color.paper : Color.ink)
                                .padding(.horizontal, 16)
                                .frame(minWidth: 56, minHeight: 44)
                                .background(on ? Color.ink : Color.clear, in: Capsule())
                                .overlay(Capsule().stroke(on ? Color.ink : Color.line, lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(PlanText.weekday(day))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.top, 20)

                Text(countLine)
                    .font(.footnote.monospacedDigit()).foregroundStyle(Color.mute)
                    .padding(.top, 14)

                Button("Preview the week") { onNext(days.sorted()) }
                    .buttonStyle(.primary)
                    .disabled(days.count != template.dayCount)
                    .padding(.top, 24)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 12)
        }
        .screenBackground()
        .navigationTitle(template.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !ready else { return }
            ready = true
            days = Set(template.defaultWeekdays)
        }
    }

    private var countLine: String {
        let n = days.count, needed = template.dayCount
        if n == needed { return "\(n) of \(needed) days picked." }
        if n < needed { return "\(n) of \(needed) days picked. Pick \(needed - n) more." }
        return "\(n) days picked. This template has \(needed); take \(n - needed) off."
    }
}

// MARK: - Preview and confirm

private struct PreviewStep: View {
    @Environment(\.modelContext) private var context
    let author: any PlanAuthor
    let days: [Int]
    let onDone: () -> Void

    @State private var draft: WeekDraft?
    @State private var error: String?

    private var store: Store { Store(context: context) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let draft {
                    content(draft)
                } else if let error {
                    Text(error).foregroundStyle(Color.ink)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 12)
        }
        .screenBackground()
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard draft == nil else { return }
            let context = PlanContext(weekdays: days, libraryNames: Set(store.exercises().map(\.name)))
            do {
                draft = try await author.proposeWeek(context: context)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    @ViewBuilder private func content(_ draft: WeekDraft) -> some View {
        ScreenTitle(text: draft.planName)
        Text(draft.focus + ".")
            .font(.subheadline).foregroundStyle(Color.mute)
            .padding(.top, 6)

        SectionTitle(text: "Your week")
        VStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { day in
                PreviewDayRow(day: day, session: draft.trainingSessions.first { $0.dayOffset == day })
            }
        }

        if let minimum = draft.minimum {
            SectionTitle(text: "When you're short on time")
            VStack(alignment: .leading, spacing: 2) {
                Text(minimum.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text("Shoulder prehab and mobility. Always counts.").font(.footnote).foregroundStyle(Color.mute)
            }
            .card()
        }

        Text(replaceLine)
            .font(.footnote).foregroundStyle(Color.mute)
            .padding(.top, 24)

        Button(store.activePlan() == nil ? "Start this plan" : "Replace the current plan") { apply(draft) }
            .buttonStyle(.primary)
            .padding(.top, 14)
    }

    private var replaceLine: String {
        let lead = store.activePlan().map { "This replaces \($0.name) from this week. " } ?? "This plan starts this week. "
        return lead + "The old plan stays in your history, sessions you've done this week stay as they are, and Claude can still change the new plan. Your shoulder prehab carries on where it is."
    }

    private func apply(_ draft: WeekDraft) {
        do {
            try store.apply(draft)
            let store = store
            Task { await Reminders.rebuild(store: store) }
            onDone()
        } catch {
            self.error = error.localizedDescription
            self.draft = nil
        }
    }
}

private struct PreviewDayRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: Int
    let session: SessionDraft?

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        layout {
            Text(PlanText.weekday(day, short: !typeSize.isAccessibilitySize))
                .font(.body.weight(.bold))
                .frame(minWidth: typeSize.isAccessibilitySize ? nil : 44, alignment: .leading)
            if let session {
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.name).fontWeight(.semibold)
                    Text([session.detail, Format.minutes(session.estimatedMinutes)].filter { !$0.isEmpty }.joined(separator: ", "))
                        .font(.footnote).foregroundStyle(Color.mute)
                }
            } else {
                Text("Rest").foregroundStyle(Color.mute)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .background(session == nil ? Color.clear : Color.surface,
                    in: RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous))
        .overlay {
            if session == nil {
                RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                    .strokeBorder(Color.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
