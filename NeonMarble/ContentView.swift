import SpriteKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var isEnteringSeed = false
    @State private var seedEntry = ""
    @State private var isShowingFavorites = false

    var body: some View {
        ZStack {
            backdrop
                .ignoresSafeArea()

            // The 4:3 arena takes the full height; the HUD lives in the bars beside it.
            HStack(spacing: 0) {
                leftColumn
                    .frame(minWidth: 76, maxWidth: .infinity, maxHeight: .infinity)

                SpriteView(scene: viewModel.scene)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .layoutPriority(1)

                rightColumn
                    .frame(minWidth: 76, maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(edges: .vertical)

            if viewModel.phase != .playing {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
            }

            if isShowingFavorites {
                overlayPanel {
                    FavoritesView(viewModel: viewModel) { isShowingFavorites = false }
                }
            } else if viewModel.phase == .ready {
                introOverlay
            } else if viewModel.phase == .paused {
                pauseOverlay
            } else if viewModel.phase == .won || viewModel.phase == .lost {
                resultOverlay
            }
        }
        .alert("Enter a seed", isPresented: $isEnteringSeed) {
            TextField("Seed", text: $seedEntry)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Load") { viewModel.enterSeed(seedEntry) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Up to \(Level.maximumSeedLength) letters or numbers.")
        }
        .onDisappear {
            viewModel.motion.stop()
        }
    }

    private var backdrop: some View {
        ZStack {
            Color(red: 0.012, green: 0.016, blue: 0.05)
            LinearGradient(
                colors: [.purple.opacity(0.28), .clear, .cyan.opacity(0.18)],
                startPoint: .bottomLeading,
                endPoint: .topTrailing
            )
        }
    }

    private var leftColumn: some View {
        VStack(spacing: 10) {
            hudBlock(label: "TIME", accent: isTimeLow ? .pink : .cyan) {
                hudValue(String(format: "%.1f", viewModel.timeRemaining))
                    .foregroundStyle(isTimeLow ? .pink : .white)
                timeBar
            }
            hudBlock(label: "SCORE", accent: .cyan) {
                hudValue("\(viewModel.score)")
            }
            hudBlock(label: "SEED", accent: .purple) {
                Text(viewModel.seed)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.white)
            }

            Spacer(minLength: 0)

            controlButton("II") { viewModel.pause() }
                .accessibilityLabel("Pause")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 22)
    }

    private var rightColumn: some View {
        VStack(spacing: 10) {
            hudBlock(label: "UPLINK", accent: .yellow) {
                pips(filled: viewModel.checkpoints, total: viewModel.totalCheckpoints, symbol: "hexagon", color: .yellow)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Uplinks: \(viewModel.checkpoints) of \(viewModel.totalCheckpoints)")

            hudBlock(label: "LIVES", accent: .pink) {
                pips(filled: viewModel.lives, total: 3, symbol: "diamond", color: .pink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lives: \(viewModel.lives)")

            Spacer(minLength: 0)

            Text(viewModel.message)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.cyan)
                .shadow(color: .cyan.opacity(0.8), radius: 6)

            Spacer(minLength: 0)

            controlButton("CAL") { viewModel.calibrate() }
                .accessibilityLabel("Calibrate tilt")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 22)
    }

    private var isTimeLow: Bool {
        viewModel.timeRemaining <= 15
    }

    private var timeBar: some View {
        Capsule()
            .fill(.white.opacity(0.14))
            .overlay {
                Capsule()
                    .fill(isTimeLow ? .pink : .cyan)
                    .scaleEffect(x: max(0, min(1, viewModel.timeRemaining / 75)), anchor: .leading)
            }
            .frame(height: 3)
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
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)

            seedLabel

            primaryButton("JACK IN") {
                viewModel.start()
            }
            HStack(spacing: 28) {
                secondaryButton("SHUFFLE") { viewModel.shuffleLayout() }
                enterSeedButton
                favoritesButton
            }
        }
    }

    private var pauseOverlay: some View {
        overlayPanel {
            Text("PAUSED")
                .font(.system(size: 34, weight: .black, design: .monospaced))
                .tracking(6)
                .foregroundStyle(.cyan)
            seedLabel
            primaryButton("RESUME") {
                viewModel.resume()
            }
            HStack(spacing: 28) {
                secondaryButton("REBOOT") { viewModel.restart() }
                secondaryButton("NEW LAYOUT") { viewModel.startNewLayout() }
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
            seedLabel
            primaryButton("NEW LAYOUT") {
                viewModel.startNewLayout()
            }
            HStack(spacing: 28) {
                secondaryButton("REPLAY THIS ONE") { viewModel.restart() }
                enterSeedButton
                favoritesButton
            }
        }
    }

    private var seedLabel: some View {
        HStack(spacing: 8) {
            Text("SEED")
                .foregroundStyle(.white.opacity(0.6))
            Text(viewModel.seed)
                .foregroundStyle(.yellow)
                .textSelection(.enabled)
            // Keeps the full tap area without making the row taller.
            FavoriteButton(viewModel: viewModel, seed: viewModel.seed)
                .padding(.vertical, -8)
        }
        .font(.system(size: 16, weight: .bold, design: .monospaced))
    }

    private var favoritesButton: some View {
        secondaryButton("FAVORITES") { isShowingFavorites = true }
    }

    private var enterSeedButton: some View {
        secondaryButton("ENTER SEED") {
            seedEntry = ""
            isEnteringSeed = true
        }
    }

    private func overlayPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10) {
            content()
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 20)
        .background(
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.09, blue: 0.20), Color(red: 0.02, green: 0.03, blue: 0.09)],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(0.94),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    LinearGradient(colors: [.cyan, .pink], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5
                )
                .shadow(color: .cyan.opacity(0.8), radius: 7)
        }
        .frame(maxWidth: 500)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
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
            .padding(.vertical, 6)
            .contentShape(Rectangle())
    }

    private func hudBlock<Content: View>(
        label: String,
        accent: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(accent.opacity(0.85))
            content()
        }
        .lineLimit(1)
        .frame(maxWidth: 96, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .stroke(
                    LinearGradient(colors: [accent.opacity(0.7), accent.opacity(0.1)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        }
    }

    private func hudValue(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 18, weight: .black, design: .monospaced))
            .minimumScaleFactor(0.6)
            .shadow(color: .cyan.opacity(0.6), radius: 5)
    }

    private func pips(filled: Int, total: Int, symbol: String, color: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { index in
                Image(systemName: index < filled ? "\(symbol).fill" : symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(index < filled ? color : .white.opacity(0.25))
                    .shadow(color: index < filled ? color : .clear, radius: 5)
            }
        }
    }

    private func controlButton(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12, weight: .black, design: .monospaced))
                .foregroundStyle(.cyan)
                .frame(width: 60, height: 44)
                .background(.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.cyan.opacity(0.6), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .opacity(viewModel.phase == .playing ? 1 : 0)
        .disabled(viewModel.phase != .playing)
    }
}
