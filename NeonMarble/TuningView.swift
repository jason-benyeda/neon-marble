#if DEBUG
import SwiftUI

struct TuningView: View {
    @Binding var settings: Physics
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Steering").foregroundStyle(.cyan).bold()
                        slider("Acceleration", $settings.acceleration, 25...200, step: 5)
                        slider("Sensitivity", $settings.sensitivity, 25...250, step: 5)
                        slider("Dead zone", $settings.deadZone, 0...40)
                        Text("Dead zone ignores small tilts and drags near neutral.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tint(.cyan)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Marble").foregroundStyle(.purple).bold()
                        slider("Rolling resistance", $settings.damping, 0...200, step: 5)
                        slider("Wall bounce", $settings.bounce, 0...80)
                        slider("Jump strength", $settings.jumpStrength, 50...150, step: 5)
                        Text("Vortexes").foregroundStyle(.pink).bold()
                        slider("Vortex pull", $settings.pull, 0...40).tint(.pink)
                        slider("Pull radius", $settings.reach, 55...200, step: 5, unit: " pt").tint(.pink)
                    }
                    .tint(.purple)
                }
                .font(.subheadline)
                .padding()
            }
            .background(Color(red: 0.035, green: 0.04, blue: 0.12))
            .navigationTitle("Physics lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset defaults") { settings = Physics() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func slider(_ label: String, _ value: Binding<CGFloat>, _ range: ClosedRange<CGFloat>,
                        step: CGFloat = 1, unit: String = "%") -> some View {
        let display = "\(Int(value.wrappedValue.rounded()))\(unit)"
        return VStack(spacing: 1) {
            HStack {
                Text(label)
                Spacer()
                Text(display).monospacedDigit().bold()
            }
            .accessibilityHidden(true)
            Slider(value: value, in: range, step: step)
                .accessibilityLabel(label)
                .accessibilityValue(display)
        }
    }
}
#endif
