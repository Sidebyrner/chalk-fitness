import SwiftUI
import SwiftData
import ChalkKit

/// Type in today's recovery, for example the score from the Whoop app until the
/// Whoop import arrives (Phase 4). A typed score wins over an estimate from Health.
struct RecoverySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let day: Date

    @State private var score = 60
    @State private var sleep = 7.0
    @State private var hasSleep = true
    @State private var ready = false

    private var store: Store { Store(context: context) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                let band = store.thresholds().band(score)
                HStack(spacing: 14) {
                    RecoveryDial(score: score, band: band)
                    Text(band.label).font(.headline).foregroundStyle(Color.ink)
                }
                BigStepper(value: "\(score)%", caption: "Recovery",
                           decrement: { score = max(0, score - 1) }, increment: { score = min(100, score + 1) },
                           decrementLabel: "Lower", incrementLabel: "Higher")
                Slider(value: Binding(get: { Double(score) }, set: { score = Int($0.rounded()) }), in: 0...100)
                    .tint(band.color)
                    .accessibilityLabel("Recovery score")
                Toggle("I know how long I slept", isOn: $hasSleep)
                    .font(.subheadline.weight(.semibold))
                if hasSleep {
                    BigStepper(value: Format.hoursMinutes(sleep), caption: "Sleep",
                               decrement: { sleep = max(0, sleep - 0.25) }, increment: { sleep = min(14, sleep + 0.25) },
                               decrementLabel: "Less sleep", incrementLabel: "More sleep")
                }
                Text("Under \(Format.hoursMinutes(store.thresholds().shortSleepHours)) of sleep eases the day whatever the score.")
                    .font(.footnote).foregroundStyle(Color.mute)
                Spacer()
                Button("Save") {
                    store.saveRecovery(score: score, sleepHours: hasSleep ? sleep : nil, source: .manual, on: day)
                    Adapter(store: store).run(now: .now)
                    dismiss()
                }
                .buttonStyle(.primary)
            }
            .padding(Metrics.margin)
            .screenBackground()
            .navigationTitle("Today's recovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                guard !ready else { return }
                ready = true
                if let r = store.reading(on: day) {
                    score = r.score
                    if let s = r.sleepHours { sleep = s } else { hasSleep = false }
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// Set or clear the time of one scheduled session. Reminders fire from it.
struct TimeSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let scheduled: ScheduledSession

    @State private var time = Date.now
    @State private var ready = false
    @State private var remindersOff = false

    private var store: Store { Store(context: context) }

    var body: some View {
        let planned = store.plannedSession(scheduled.plannedSessionId)
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("\(planned?.name ?? "Session"), \(scheduled.date.formatted(.dateTime.weekday(.wide).day().month()))")
                    .font(.headline).foregroundStyle(Color.ink)
                DatePicker("Start", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                if remindersOff {
                    Text("Reminders are off. Turn them on in Settings to get a nudge \(store.settings().reminderLeadMinutes) minutes before.")
                        .font(.footnote).foregroundStyle(Color.mute)
                } else {
                    Text("You'll get a reminder \(store.settings().reminderLeadMinutes) minutes before.")
                        .font(.footnote).foregroundStyle(Color.mute)
                }
                Spacer()
                Button("Save time") { save(planned) }
                    .buttonStyle(.primary)
                if scheduled.startAt != nil {
                    Button("Clear the time") {
                        scheduled.startAt = nil
                        scheduled.endAt = nil
                        scheduled.updatedAt = .now
                        store.save()
                        dismiss()
                    }
                    .buttonStyle(.secondary)
                }
            }
            .padding(Metrics.margin)
            .screenBackground()
            .navigationTitle("Set a time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                guard !ready else { return }
                ready = true
                remindersOff = !Reminders.enabled
                time = scheduled.startAt ?? store.calendar.date(bySettingHour: 14, minute: 0, second: 0, of: scheduled.date) ?? .now
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save(_ planned: PlannedSession?) {
        let cal = store.calendar
        let parts = cal.dateComponents([.hour, .minute], from: time)
        let start = cal.date(bySettingHour: parts.hour ?? 14, minute: parts.minute ?? 0, second: 0, of: scheduled.date) ?? time
        scheduled.startAt = start
        scheduled.endAt = start.addingTimeInterval(TimeInterval((planned?.estimatedMinutes ?? 60) * 60))
        scheduled.updatedAt = .now
        store.save()
        dismiss()
    }
}
