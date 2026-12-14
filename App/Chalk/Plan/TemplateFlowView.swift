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
                VStack(alignment: .leading, spacing: 0) {
                    StepEyebrow(step: 1)
                    ScreenTitle(text: "Start from a template")
                        .padding(.top, 2)
                    Text("Each template is one week that repeats. You pick the days next, and see the week before anything changes.")
                        .font(.subheadline).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    VStack(spacing: Metrics.cardGap) {
                        ForEach(Array(PlanTemplate.allCases.enumerated()), id: \.element.id) { i, template in
                            Button { path.append(.days(template)) } label: {
                                TemplateCard(template: template)
                            }
                            .buttonStyle(PressScaleStyle())
                            .entrance(i + 1)
                        }
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .screenBackground()
            .inlineTitle()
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

/// "Step 2 of 3", over each step's title.
private struct StepEyebrow: View {
    let step: Int
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { i in
                    Capsule()
                        .fill(i < step ? Color.ink.opacity(0.55) : i == step ? Color.accent : Color.line)
                        .frame(width: i == step ? 18 : 8, height: 5)
                }
            }
            .accessibilityHidden(true)
            Eyebrow(text: ["Step \(step) of 3", detail].compactMap { $0 }.joined(separator: " · "))
        }
    }
}

/// A template as a card: how many days, its name and what the week is.
private struct TemplateCard: View {
    let template: PlanTemplate

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(spacing: -2) {
                Text("\(template.dayCount)")
                    .font(.numerals(38, relativeTo: .title).monospacedDigit())
                    .foregroundStyle(Color.ink)
                Text("days").font(.caption.weight(.semibold)).foregroundStyle(Color.mute)
            }
            .frame(width: 56, height: 64)
            .background(Color.tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(template.name)
                    .font(.displayBold(21, relativeTo: .title3)).tracking(-0.3)
                    .foregroundStyle(Color.ink)
                Text(template.summary).font(.footnote).foregroundStyle(Color.mute)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.mute.opacity(0.7))
                .accessibilityHidden(true)
        }
        .touchHeight()
        .card(padding: 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
                StepEyebrow(step: 2, detail: template.name)
                ScreenTitle(text: "Which days do you train?")
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                Text("Pick \(template.dayCount). Sessions fill them in order, with the hard finger days kept apart.")
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                FlowRow(spacing: 8) {
                    ForEach(0..<7, id: \.self) { day in
                        let on = days.contains(day)
                        Button {
                            withAnimation(Motion.snappy) {
                                if on { days.remove(day) } else { days.insert(day) }
                            }
                        } label: {
                            Text(PlanText.weekday(day, short: true))
                                .font(.subheadline.weight(on ? .semibold : .medium))
                                .foregroundStyle(on ? Color.paper : Color.ink)
                                .padding(.horizontal, 16)
                                .frame(minWidth: 60, minHeight: 44)
                                .background(on ? Color.ink : Color.tint, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(PlanText.weekday(day))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: days)
                .padding(.top, 24)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(days.count)")
                        .font(.numerals(30, relativeTo: .title2).monospacedDigit())
                        .foregroundStyle(days.count == template.dayCount ? Color.ink : Color.mute)
                        .contentTransition(.numericText())
                        .animation(Motion.snappy, value: days.count)
                        .accessibilityHidden(true)
                    Text(countLine)
                        .font(.footnote.monospacedDigit()).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 18)

                Button("Preview the week") { onNext(days.sorted()) }
                    .buttonStyle(.primary)
                    .disabled(days.count != template.dayCount)
                    .padding(.top, 24)
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationTitle(template.name)
        .inlineTitle()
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
    @State private var applied = 0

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
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationTitle("Preview")
        .inlineTitle()
        .sensoryFeedback(.success, trigger: applied)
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
        StepEyebrow(step: 3)
        ScreenTitle(text: draft.planName)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 2)
        Text(draft.focus + ".")
            .font(.subheadline).foregroundStyle(Color.mute)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)

        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Your week")
            VStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { day in
                    if day > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                    PreviewDayRow(day: day, session: draft.trainingSessions.first { $0.dayOffset == day })
                }
            }
            .ruled()
        }
        .entrance(1)

        if let minimum = draft.minimum {
            SectionTitle(text: "When you're short on time")
            HStack(spacing: 14) {
                PlanKindTile(kind: .minimum)
                VStack(alignment: .leading, spacing: 2) {
                    Text(minimum.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    Text("Shoulder prehab and mobility. Always counts.").font(.footnote).foregroundStyle(Color.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .card(padding: 16)
            .accessibilityElement(children: .combine)
        }

        Text(replaceLine)
            .font(.footnote).foregroundStyle(Color.mute)
            .fixedSize(horizontal: false, vertical: true)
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
            applied += 1
            let store = store
            Task { await Reminders.rebuild(store: store) }
            onDone()
        } catch {
            self.error = error.localizedDescription
            self.draft = nil
        }
    }
}

/// A day of the proposed week, in the same shape as the Plan tab's split.
private struct PreviewDayRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: Int
    let session: SessionDraft?

    var body: some View {
        let accessible = typeSize.isAccessibilitySize
        HStack(alignment: .center, spacing: 14) {
            if !accessible {
                Text(PlanText.weekday(day, short: true))
                    .font(.displayBold(19, relativeTo: .headline)).tracking(-0.3)
                    .foregroundStyle(session == nil ? Color.mute : Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 44, alignment: .leading)
                if let session {
                    PlanKindTile(kind: session.kind, size: 40)
                } else {
                    PlanRestTile(size: 40)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                if accessible {
                    Text(PlanText.weekday(day))
                        .font(.displayBold(17, relativeTo: .headline))
                        .foregroundStyle(session == nil ? Color.mute : Color.ink)
                }
                if let session {
                    Text(session.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                    if !session.detail.isEmpty {
                        Text(session.detail.prefix(1).uppercased() + session.detail.dropFirst())
                            .font(.footnote).foregroundStyle(Color.mute)
                    }
                    if accessible {
                        Text(Format.minutes(session.estimatedMinutes)).font(.footnote).foregroundStyle(Color.mute)
                    }
                } else {
                    Text("Rest").foregroundStyle(Color.mute)
                }
            }
            Spacer(minLength: 6)
            if let session, !accessible {
                Text(Format.minutes(session.estimatedMinutes))
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.ink.opacity(0.8))
                    .fixedSize()
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}
