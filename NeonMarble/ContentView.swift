import SpriteKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(red: 0.008, green: 0.015, blue: 0.04)
                    .ignoresSafeArea()

                SpriteView(scene: viewModel.scene, transition: .crossFade(withDuration: 0.3))
                    .ignoresSafeArea()

                VStack {
                    HStack(alignment: .top) {
                        hudBlock(label: "TIME", value: String(format: "%05.1f", viewModel.timeRemaining))
                        hudBlock(label: "SCORE", value: "\(viewModel.score)")

                        Spacer()

                        hudBlock(label: "UPLINK", value: "\(viewModel.checkpoints)/\(viewModel.totalCheckpoints)")
                        hudBlock(label: "LIVES", value: String(repeating: "◆", count: viewModel.lives))
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                    Spacer()

                    Text(viewModel.message)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .tracking(3)
                        .foregroundStyle(.cyan)
                        .shadow(color: .cyan, radius: 8)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.72), in: Capsule())
                        .padding(.bottom, 12)
                }

                if viewModel.phase == .ready {
                    introOverlay
                } else if viewModel.phase == .paused {
                    pauseOverlay
                } else if viewModel.phase == .won || viewModel.phase == .lost {
                    resultOverlay
                }

                VStack {
                    Spacer()
                    HStack {
                        if viewModel.phase == .playing {
                            Button {
                                viewModel.pause()
                            } label: {
                                controlLabel("II")
                            }
                        }

                        Spacer()

                        if viewModel.phase == .playing {
                            Button {
                                viewModel.calibrate()
                            } label: {
                                controlLabel("CAL")
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .onDisappear {
            viewModel.motion.stop()
        }
    }

    private var introOverlay: some View {
        overlayPanel {
            Text("NEON")
                .font(.system(size: 30, weight: .black, design: .monospaced))
                .foregroundStyle(.pink)
                .shadow(color: .pink, radius: 12)
            Text("MARBLE")
                .font(.system(size: 42, weight: .black, design: .monospaced))
                .tracking(8)
                .foregroundStyle(.cyan)
                .shadow(color: .cyan, radius: 12)

            Text("Tilt to roll. Sync all uplinks. Reach the exit.")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)

            primaryButton("JACK IN") {
                viewModel.start()
            }
        }
    }

    private var pauseOverlay: some View {
        overlayPanel {
            Text("PAUSED")
                .font(.system(size: 34, weight: .black, design: .monospaced))
                .tracking(6)
                .foregroundStyle(.cyan)
            primaryButton("RESUME") {
                viewModel.resume()
            }
            secondaryButton("REBOOT") {
                viewModel.restart()
            }
        }
    }

    private var resultOverlay: some View {
        overlayPanel {
            Text(viewModel.phase == .won ? "SECTOR CLEAR" : "RUN TERMINATED")
                .font(.system(size: 30, weight: .black, design: .monospaced))
                .tracking(4)
                .foregroundStyle(viewModel.phase == .won ? .cyan : .pink)
                .shadow(color: viewModel.phase == .won ? .cyan : .pink, radius: 10)
            Text("SCORE \(viewModel.score)")
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
            primaryButton("RUN AGAIN") {
                viewModel.restart()
            }
        }
    }

    private func overlayPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 14) {
            content()
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 28)
        .background(.ultraThinMaterial.opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    LinearGradient(colors: [.cyan, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5
                )
                .shadow(color: .cyan.opacity(0.8), radius: 7)
        }
        .frame(maxWidth: 500)
        .padding(24)
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .black, design: .monospaced))
                .tracking(3)
                .foregroundStyle(.black)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(.cyan, in: Capsule())
                .shadow(color: .cyan, radius: 10)
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .tracking(2)
            .foregroundStyle(.pink)
    }

    private func hudBlock(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(.gray)
            Text(value)
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
                .shadow(color: .cyan.opacity(0.6), radius: 5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 5))
    }

    private func controlLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .black, design: .monospaced))
            .foregroundStyle(.cyan)
            .frame(minWidth: 42, minHeight: 32)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .stroke(.cyan.opacity(0.6), lineWidth: 1)
            }
    }
}
