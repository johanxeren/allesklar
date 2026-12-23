import Photos
import PhotosUI
import SwiftUI

struct MonthListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                if model.hasLimitedAccess {
                    LimitedAccessRow()
                }
                if model.totals.deletedCount > 0 {
                    Section {
                        LabeledContent(
                            "Bisher aufgeräumt",
                            value: "\(Format.items(model.totals.deletedCount)), \(Format.bytes(model.totals.freedBytes))"
                        )
                    }
                }
                Section {
                    ForEach(model.months, id: \.month) { summary in
                        NavigationLink(value: Destination.month(summary.month)) {
                            MonthRow(summary: summary)
                        }
                    }
                }
            }
            .overlay {
                if model.months.isEmpty {
                    ContentUnavailableView("Keine Fotos", systemImage: "photo")
                }
            }
            .navigationTitle("Aufräumen")
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .month(let month): SwipeView(month: month)
                case .review: ReviewView()
                }
            }
            .safeAreaInset(edge: .bottom) {
                if model.marked.count > 0 {
                    ReviewButton().padding()
                }
            }
        }
    }
}

enum Destination: Hashable {
    case month(UInt32)
    case review
}

/// Leads to the deletion list.
struct ReviewButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: Destination.review) {
            Label(
                "\(Format.items(UInt64(model.marked.count))) prüfen, \(Format.size(model.marked))",
                systemImage: "trash"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

private struct MonthRow: View {
    let summary: MonthSummary

    private var isDone: Bool { summary.reviewed == summary.total }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Format.month(summary.month)).font(.headline)
                Spacer()
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel("Fertig")
                } else {
                    Text("\(summary.reviewed) von \(summary.total)")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: Double(summary.reviewed), total: Double(summary.total))
                .tint(isDone ? .green : .accentColor)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private struct LimitedAccessRow: View {
    var body: some View {
        Section {
            Button("Weitere Fotos freigeben") {
                let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
                if let controller = scene?.keyWindow?.rootViewController {
                    PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
                }
            }
        } footer: {
            Text("Die App sieht nur die Fotos, die du freigegeben hast.")
        }
    }
}
