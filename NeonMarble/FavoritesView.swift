import SwiftUI

/// Saved layouts, shown as small maps. Tap one to play it.
struct FavoritesView: View {
    @ObservedObject var viewModel: GameViewModel
    let close: () -> Void

    /// Captured on opening, so a layout unstarred by mistake stays here to be starred again.
    @State private var seeds: [String]

    init(viewModel: GameViewModel, close: @escaping () -> Void) {
        self.viewModel = viewModel
        self.close = close
        _seeds = State(initialValue: viewModel.favorites)
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("FAVORITES")
                .font(.system(size: 24, weight: .black, design: .monospaced))
                .tracking(4)
                .foregroundStyle(.cyan)
                .shadow(color: .cyan, radius: 10)

            if seeds.isEmpty {
                Text("Tap the star next to a seed to save its layout here.")
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 24)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 14) {
                        ForEach(seeds, id: \.self, content: card)
                    }
                    .padding(.horizontal, 4)
                }
                .frame(height: 172)
            }

            Button(action: close) {
                Text("CLOSE")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(.pink)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func card(_ seed: String) -> some View {
        VStack(spacing: 2) {
            Button {
                close()
                viewModel.play(seed: seed)
            } label: {
                LevelMap(level: Level(seed: seed))
                    .frame(width: 164, height: 123)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(.cyan.opacity(0.7), lineWidth: 1.5)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play layout \(seed)")

            HStack(spacing: 0) {
                Text(seed)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                Spacer()
                FavoriteButton(viewModel: viewModel, seed: seed)
            }
            .frame(width: 164)
        }
    }
}

struct FavoriteButton: View {
    @ObservedObject var viewModel: GameViewModel
    let seed: String

    var body: some View {
        let isFavorite = viewModel.favorites.contains(seed)
        Button {
            viewModel.toggleFavorite(seed)
        } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(isFavorite ? .yellow : .white.opacity(0.6))
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? "Remove \(seed) from favorites" : "Add \(seed) to favorites")
    }
}

/// A simplified overhead map of a layout.
private struct LevelMap: View {
    let level: Level

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Level.size.width
            // Level coordinates have y pointing up.
            func dot(_ point: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(
                    x: (point.x - radius) * scale,
                    y: (Level.size.height - point.y - radius) * scale,
                    width: radius * 2 * scale,
                    height: radius * 2 * scale
                ))
            }

            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.04, green: 0.05, blue: 0.14)))
            for wall in level.walls {
                let rect = CGRect(
                    x: wall.minX * scale,
                    y: (Level.size.height - wall.maxY) * scale,
                    width: wall.width * scale,
                    height: wall.height * scale
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(.cyan))
            }
            for hazard in level.hazards {
                context.fill(dot(hazard.position, hazard.radius), with: .color(.pink))
            }
            for uplink in level.uplinks {
                context.fill(dot(uplink, 26), with: .color(.yellow))
            }
            context.stroke(dot(level.exit, 38), with: .color(.cyan), lineWidth: 2)
            context.fill(dot(level.spawn, 24), with: .color(.white))
        }
    }
}
