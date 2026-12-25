import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject var band: BandManager
    @State private var workouts: [Workout] = []
    @State private var showStart = false
    @State private var newLabel = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Workouts").font(.title3.weight(.semibold))
                        Spacer()
                        if band.currentWorkoutId == nil {
                            Button { showStart = true } label: {
                                Label("Start", systemImage: "play.fill").font(.subheadline)
                            }
                        } else {
                            Button(role: .destructive) {
                                band.stopWorkout(); reload()
                            } label: {
                                Label("Stop", systemImage: "stop.fill").font(.subheadline)
                            }
                        }
                    }
                    if let lbl = band.currentWorkoutLabel {
                        Text("Recording: \(lbl)").font(.footnote).foregroundColor(.green)
                    }

                    ForEach(workouts) { w in
                        NavigationLink(value: w) {
                            let am = Database.shared.workoutAvgMax(w)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(w.label).foregroundColor(.white)
                                    Spacer()
                                    Text(w.durationText).font(.footnote).foregroundColor(.gray)
                                }
                                Text("avg \(am.0) · max \(am.1)").font(.caption).foregroundColor(.gray)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(white: 0.07)).cornerRadius(12)
                        }
                    }
                    if workouts.isEmpty {
                        Text("No workouts yet. Tap Start to record one.")
                            .font(.footnote).foregroundColor(.gray).padding(.top, 8)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 10)
            }
            .navigationBarHidden(true)
            .navigationDestination(for: Workout.self) { w in
                WorkoutDetailView(workout: w, onChange: reload)
            }
            .alert("Start workout", isPresented: $showStart) {
                TextField("Label (e.g. Push day)", text: $newLabel)
                Button("Start") {
                    band.startWorkout(label: newLabel.isEmpty ? "Workout" : newLabel)
                    newLabel = ""; reload()
                }
                Button("Cancel", role: .cancel) { }
            }
        }
        .onAppear { reload() }
    }

    private func reload() { workouts = Database.shared.listWorkouts() }
}

struct WorkoutDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("maxHR") private var maxHR = 190
    let workout: Workout
    var onChange: () -> Void
    @State private var label: String
    @State private var zones: [Double] = []

    init(workout: Workout, onChange: @escaping () -> Void) {
        self.workout = workout
        self.onChange = onChange
        _label = State(initialValue: workout.label)
    }

    private let zColors: [Color] = [.blue, .green, .yellow, .orange, .red]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let am = Database.shared.workoutAvgMax(workout)
                Text("\(workout.durationText) · avg \(am.0) · max \(am.1)")
                    .font(.footnote).foregroundColor(.gray)

                SectionCard(title: "Time in zones") {
                    VStack(spacing: 7) {
                        ForEach(0..<5, id: \.self) { i in
                            HStack(spacing: 8) {
                                Text("Z\(i + 1)").font(.caption).foregroundColor(.gray).frame(width: 22, alignment: .leading)
                                GeometryReader { g in
                                    Capsule().fill(zColors[i])
                                        .frame(width: g.size.width * CGFloat((zones.count > i ? zones[i] : 0) / 100))
                                }
                                .frame(height: 10)
                                Text("\(Int(zones.count > i ? zones[i] : 0))%").font(.caption).foregroundColor(.gray)
                            }
                        }
                    }
                }

                SectionCard(title: "Label") {
                    HStack {
                        TextField("Label", text: $label)
                        Button("Save") {
                            Database.shared.renameWorkout(id: workout.id, label: label)
                            onChange()
                        }.font(.subheadline)
                    }
                }

                Button(role: .destructive) {
                    Database.shared.deleteWorkout(id: workout.id); onChange(); dismiss()
                } label: {
                    Label("Delete workout", systemImage: "trash").frame(maxWidth: .infinity)
                }
                .padding(.vertical, 10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.5)))
            }
            .padding(18)
        }
        .navigationTitle(workout.label)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { zones = Database.shared.zones(for: workout, maxHR: maxHR) }
    }
}
