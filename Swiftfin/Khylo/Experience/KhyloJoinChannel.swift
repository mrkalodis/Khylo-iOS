//
// Khylo
//

import Foundation
import Get
import JellyfinAPI
import SwiftUI

/// The TV service has no stream left for another channel.
struct KhyloLiveTVBusy: LocalizedError {
    var errorDescription: String? { "Your TV service is busy with other channels." }
}

/// When the TV service has no stream left, everyone watching the same channel shares one,
/// so offer the channels that are on: joining one always works.
@MainActor
final class KhyloJoinChannel: ObservableObject {

    static let shared = KhyloJoinChannel()

    @Published var channels: [BaseItemDto] = []
    @Published var isPresented = false

    /// Looks up what's on. With nothing to offer (or an older server) nothing is shown.
    func offer() {
        Task {
            guard let session = KhyloAPI.session else { return }
            let request = Request<[BaseItemDto]>(path: "/LiveTv/OnNow")
            let list = (try? await session.client.send(request).value) ?? []
            guard !list.isEmpty else { return }
            channels = list
            isPresented = true
        }
    }

    func join(_ channel: BaseItemDto) {
        isPresented = false
        // The server plays it, never the provider's own address.
        guard let provider = channel.getPlaybackItemProvider(userSession: KhyloAPI.session) else { return }
        // Let the sheet finish closing before the player opens.
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            KhyloPageRelay.shared.open(.videoPlayer(provider: provider, queue: nil))
        }
    }
}

struct KhyloJoinChannelSheet: View {

    @ObservedObject private var join = KhyloJoinChannel.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(join.channels, id: \.id) { channel in
                        Button {
                            join.join(channel)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(channel.name ?? "Channel")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                                if let program = channel.currentProgram?.name {
                                    Text(program)
                                        .font(.system(size: 13))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("Join one that's on:")
                } footer: {
                    Text("Everyone on the same channel shares one stream.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(KhyloStyle.canvas.ignoresSafeArea())
            .navigationTitle("Your TV service is busy with other channels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { join.isPresented = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(KhyloStyle.accent)
        .presentationDetents([.medium, .large])
    }
}
