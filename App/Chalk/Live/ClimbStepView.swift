import SwiftUI
import ChalkKit

/// Climb by climb: style, grade, attempts, then send or not.
struct ClimbStepView: View {
    let model: LiveSessionModel
    let block: PlannedBlock

    @State private var discipline: ClimbDiscipline = .boulder
    @State private var grade = "V3"
    @State private var attempts = 1
    @State private var ready = false
    @State private var logged = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(block.targetMinutes.map { "About \($0) minutes" } ?? "Climbing")
                .font(.subheadline).foregroundStyle(Color.mute)
            ScreenTitle(text: block.type.label)
                .padding(.top, 2)
            if !block.notes.isEmpty {
                Text(block.notes)
                    .font(.subheadline).foregroundStyle(Color.mute)
                    .padding(.top, 6)
            }

            VStack(alignment: .leading, spacing: 14) {
                PillPicker(options: ClimbDiscipline.allCases, selection: $discipline) { $0.label }
                HStack(spacing: 12) {
                    BigStepper(value: grade, caption: "Grade",
                               decrement: { grade = Grades.step(grade, by: -1, in: discipline.gradeSystem) },
                               increment: { grade = Grades.step(grade, by: 1, in: discipline.gradeSystem) },
                               decrementLabel: "Easier grade", incrementLabel: "Harder grade")
                    BigStepper(value: "\(attempts)", caption: attempts == 1 ? "Attempt" : "Attempts",
                               decrement: { attempts = max(1, attempts - 1) }, increment: { attempts += 1 },
                               decrementLabel: "Fewer attempts", incrementLabel: "More attempts")
                }
                HStack(spacing: 10) {
                    Button("Log send") { log(sent: true) }
                        .buttonStyle(.primary)
                    Button("Log, not sent") { log(sent: false) }
                        .buttonStyle(.secondary)
                }
            }
            .card()
            .padding(.top, 16)
            .sensoryFeedback(.impact(weight: .light), trigger: logged)

            let climbs = model.climbs()
            if !climbs.isEmpty {
                SectionTitle(text: "This session")
                VStack(spacing: 0) {
                    ForEach(Array(climbs.reversed().enumerated()), id: \.element.id) { i, climb in
                        if i > 0 { Divider().overlay(Color.line) }
                        ClimbRow(climb: climb)
                            .padding(.vertical, 10)
                            .contextMenu {
                                Button("Delete climb", systemImage: "trash", role: .destructive) { model.delete(climb) }
                            }
                    }
                }
                .card()
                Text("Touch and hold a climb to delete it.")
                    .font(.footnote).foregroundStyle(Color.mute)
                    .padding(.top, 8)
            }
        }
        .onAppear(perform: setUp)
        .onChange(of: discipline) { _, new in
            if Grades.index(of: grade, in: new.gradeSystem) == nil {
                grade = lastGrade(in: new.gradeSystem) ?? Grades.defaultLabel(new.gradeSystem)
            }
        }
    }

    private func setUp() {
        guard !ready else { return }
        ready = true
        discipline = switch block.type {
        case .routes: .topRope
        case .board: .sprayWall
        default: .boulder
        }
        grade = lastGrade(in: discipline.gradeSystem)
            ?? block.targetGrade.flatMap { Grades.index(of: $0, in: discipline.gradeSystem) != nil ? $0 : nil }
            ?? Grades.defaultLabel(discipline.gradeSystem)
    }

    private func lastGrade(in system: GradeSystem) -> String? {
        if let here = model.climbs().last(where: { $0.discipline.gradeSystem == system }) { return here.gradeLabel }
        if let before = model.store.lastClimb(excluding: model.log.id), before.discipline.gradeSystem == system { return before.gradeLabel }
        return nil
    }

    private func log(sent: Bool) {
        model.logClimb(discipline: discipline, grade: grade, attempts: attempts, sent: sent)
        attempts = 1
        logged += 1
    }
}

struct ClimbRow: View {
    let climb: ClimbLog

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(climb.gradeLabel) \(climb.discipline.label.lowercased())")
                    .font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text("\(climb.attempts) attempt\(climb.attempts == 1 ? "" : "s")")
                    .font(.footnote).foregroundStyle(Color.mute)
            }
            Spacer()
            Chip(text: climb.sendStyle.label, tone: climb.sent ? .good : .neutral)
        }
        .accessibilityElement(children: .combine)
    }
}
