import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject var band: BandManager
    @State private var label = ""
    @State private var workouts: [WorkoutRow] = []

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if band.activeWorkoutId == nil {
                    HStack {
                        TextField("Label (e.g. Push day)", text: $label)
                            .textFieldStyle(.roundedBorder)
                        Button("Start") {
                            band.startWorkout(label: label.isEmpty ? "Workout" : label)
                            label = ""
                            reload()
                        }
                    }
                    .padding()
                } else {
                    Button(role: .destructive) {
                        band.stopWorkout()
                        reload()
                    } label: {
                        Text("Stop workout").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding()
                }

                List(workouts) { w in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.label).bold()
                        Text("\(w.samples) samples · avg \(w.avg) bpm")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Workouts")
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        workouts = Database.shared.listWorkouts()
    }
}
