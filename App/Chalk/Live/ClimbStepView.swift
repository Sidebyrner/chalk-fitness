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
            VStack(alignment: .leading, spacing: 0) {
                LiveTitle(eyebrow: block.targetMinutes.map { "About \($0) minutes" } ?? "Climbing",
                          title: block.type.label,
                          notes: block.notes)

                PillPicker(options: ClimbDiscipline.allCases, selection: $discipline) { $0.label }
                    .padding(.top, 18)

                GradeStepper(grade: grade,
                             easier: { grade = Grades.step(grade, by: -1, in: discipline.gradeSystem) },
                             harder: { grade = Grades.step(grade, by: 1, in: discipline.gradeSystem) })
                    .padding(.top, 18)

                BigStepper(value: "\(attempts)", caption: attempts == 1 ? "Attempt" : "Attempts",
                           decrement: { attempts = max(1, attempts - 1) }, increment: { attempts += 1 },
                           decrementLabel: "Fewer attempts", incrementLabel: "More attempts")
                    .padding(.top, 8)

                ButtonPair {
                    Button("Log send") { log(sent: true) }
                        .buttonStyle(.primary)
                    Button("Log, not sent") { log(sent: false) }
                        .buttonStyle(.secondary)
                }
                .padding(.top, 18)
            }
            .stone(glow: Glow.climb, padding: 20)
            .sensoryFeedback(.impact(weight: .light), trigger: logged)

            let climbs = model.climbs()
            if !climbs.isEmpty {
                let sent = climbs.filter(\.sent).count
                HStack(alignment: .center, spacing: 14) {
                    ChalkTally(done: sent, target: climbs.count, height: 30, lineWidth: 3.5)
                    Text("\(climbs.count) logged, \(sent) sent.")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink.opacity(0.8))
                }
                .padding(.top, 18)
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)

                SectionTitle(text: "This session")
                ClimbList(climbs: Array(climbs.reversed())) { model.delete($0) }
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
        withAnimation(Motion.snappy) {
            model.logClimb(discipline: discipline, grade: grade, attempts: attempts, sent: sent, block: block)
        }
        attempts = 1
        logged += 1
    }
}

/// The climbs logged so far, newest first, in a card. Touch and hold to delete.
struct ClimbList: View {
    let climbs: [ClimbLog]
    let onDelete: (ClimbLog) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(climbs.enumerated()), id: \.element.id) { i, climb in
                if i > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                ClimbRow(climb: climb)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button("Delete climb", systemImage: "trash", role: .destructive) { onDelete(climb) }
                    }
                    .transition(.opacity)
            }
        }
        .card(padding: 16)
    }
}
