import Photos
import SwiftUI

struct SwipeView: View {
    let month: UInt32

    @Environment(AppModel.self) private var model
    /// The visible cards, topmost first.
    @State private var deck: [String] = []
    @State private var offset = CGSize.zero
    /// True while a card flies off the screen, so that it is decided only once.
    @State private var isFlying = false
    @State private var video: PHAsset?
    @State private var swipeCount = 0

    private let threshold: CGFloat = 110
    private let deckSize = 3

    private var summary: MonthSummary? {
        model.months.first { $0.month == month }
    }

    var body: some View {
        VStack(spacing: 16) {
            if let summary {
                ProgressView(value: Double(summary.reviewed), total: Double(summary.total))
                    .accessibilityLabel("\(summary.reviewed) von \(summary.total) durchgesehen")
            }
            if deck.isEmpty {
                MonthDoneView(month: month) { reload() }
            } else {
                cards
                controls
            }
        }
        .padding()
        .navigationTitle(Format.month(month))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Rückgängig", systemImage: "arrow.uturn.backward", action: undo)
                    .disabled(isFlying || !model.canUndo(in: month))
            }
        }
        .onAppear(perform: reload)
        .onChange(of: model.libraryVersion) {
            if !isFlying { reload() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
        .fullScreenCover(item: $video) { VideoPlayerView(asset: $0) }
    }

    private var cards: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(Array(deck.enumerated()).reversed(), id: \.element) { index, id in
                    if let asset = model.asset(id) {
                        let isTop = index == 0
                        CardView(
                            asset: asset,
                            size: geometry.size,
                            verdict: isTop ? offset.width / threshold : 0
                        ) { video = asset }
                        .scaleEffect(isTop ? 1 : 0.95)
                        .rotationEffect(.degrees(isTop ? offset.width / 25 : 0))
                        .offset(isTop ? offset : .zero)
                        .allowsHitTesting(isTop)
                        .accessibilityHidden(!isTop)
                    }
                }
            }
            .gesture(drag(width: geometry.size.width))
        }
    }

    private var controls: some View {
        HStack(spacing: 56) {
            RoundButton(title: "Löschen", icon: "xmark", color: .red) { fly(.delete) }
            RoundButton(title: "Behalten", icon: "heart.fill", color: .green) { fly(.keep) }
        }
        .disabled(isFlying)
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if !isFlying { offset = value.translation }
            }
            .onEnded { value in
                guard !isFlying else { return }
                let isFlick = abs(value.predictedEndTranslation.width) > width
                let isSameDirection = value.predictedEndTranslation.width * offset.width > 0
                if abs(offset.width) > threshold || (isFlick && isSameDirection) {
                    fly(offset.width < 0 ? .delete : .keep)
                } else {
                    withAnimation(.spring(duration: 0.3)) { offset = .zero }
                }
            }
    }

    private func fly(_ choice: Choice) {
        guard !isFlying, let id = deck.first else { return }
        isFlying = true
        swipeCount += 1
        withAnimation(.easeOut(duration: 0.22)) {
            offset.width = choice == .delete ? -1200 : 1200
        } completion: {
            model.decide(id, choice)
            offset = .zero
            isFlying = false
            reload()
        }
    }

    private func undo() {
        guard let id = model.undo(in: month) else { return }
        withAnimation(.spring(duration: 0.3)) {
            let others = model.undecided(in: month, limit: UInt32(deckSize)).filter { $0 != id }
            deck = [id] + others.prefix(deckSize - 1)
        }
    }

    private func reload() {
        deck = model.undecided(in: month, limit: UInt32(deckSize))
    }
}

extension PHAsset: @retroactive Identifiable {
    public var id: String { localIdentifier }
}

private struct CardView: View {
    let asset: PHAsset
    let size: CGSize
    /// From -1 (delete) to 1 (keep), 0 while the card rests.
    let verdict: CGFloat
    let onPlay: () -> Void

    var body: some View {
        AssetImage(asset: asset, pointSize: size, contentMode: .fit)
            .background(Color(.secondarySystemBackground))
            .overlay(alignment: .topLeading) { stamp("Behalten", .green, verdict) }
            .overlay(alignment: .topTrailing) { stamp("Löschen", .red, -verdict) }
            .overlay { if asset.mediaType == .video { playButton } }
            .overlay(alignment: .bottomLeading) { caption }
            .clipShape(.rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
    }

    private func stamp(_ text: String, _ color: Color, _ strength: CGFloat) -> some View {
        Text(text)
            .font(.title2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(color, in: .capsule)
            .padding(20)
            .opacity(min(max(strength, 0), 1))
            .accessibilityHidden(true)
    }

    private var playButton: some View {
        Button(action: onPlay) {
            Label(Format.duration(asset.duration), systemImage: "play.fill")
                .font(.headline)
                .padding(16)
                .background(.regularMaterial, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Video abspielen, \(Format.duration(asset.duration))")
    }

    private var caption: some View {
        HStack(spacing: 8) {
            if let date = asset.creationDate {
                Text(date.formatted(date: .abbreviated, time: .shortened))
            }
            if asset.isFavorite {
                Image(systemName: "star.fill").accessibilityLabel("Favorit")
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: .capsule)
        .padding(16)
    }
}

private struct RoundButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title.bold())
                .foregroundStyle(color)
                .frame(width: 72, height: 72)
                .background(color.opacity(0.15), in: .circle)
        }
        .accessibilityLabel(title)
    }
}

private struct MonthDoneView: View {
    let month: UInt32
    let onReset: () -> Void

    @Environment(AppModel.self) private var model
    @State private var isAskingToReset = false

    var body: some View {
        ContentUnavailableView {
            Label("Monat geschafft", systemImage: "checkmark.circle")
        } description: {
            Text(model.marked.count > 0
                ? "Prüfe jetzt, was gelöscht werden soll."
                : "Hier gibt es nichts mehr zu tun.")
        } actions: {
            if model.marked.count > 0 {
                ReviewButton()
            }
            Button("Monat neu durchsehen") { isAskingToReset = true }
        }
        .confirmationDialog(
            "Alle Entscheidungen für diesen Monat vergessen?",
            isPresented: $isAskingToReset,
            titleVisibility: .visible
        ) {
            Button("Neu durchsehen", role: .destructive) {
                model.resetMonth(month)
                onReset()
            }
        }
    }
}
