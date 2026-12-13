import SwiftUI

struct PlaylistView: View {
    @Environment(AppModel.self) private var model
    let playlistID: Int
    @Binding var selection: String?

    @State private var playlist: PlaylistDetail?
    @State private var error: String?

    var body: some View {
        List(selection: $selection) {
            ForEach(playlist?.recipes ?? []) { recipe in
                HStack(spacing: 12) {
                    RemoteImage(path: recipe.thumb)
                        .frame(width: 56, height: 56)
                        .clipShape(.rect(cornerRadius: 8))
                    Text(recipe.title).lineLimit(2)
                }
                .tag(recipe.eid)
                .contextMenu {
                    Button("Remove from Playlist", systemImage: "minus.circle", role: .destructive) {
                        remove(recipe.eid)
                    }
                }
            }
            .onMove(perform: move)
            .onDelete { offsets in
                for i in offsets { if let eid = playlist?.recipes[i].eid { remove(eid) } }
            }
        }
        .overlay {
            if let playlist, playlist.recipes.isEmpty {
                ContentUnavailableView(
                    "Empty playlist",
                    systemImage: "list.bullet.rectangle",
                    description: Text("Add recipes from a recipe's Playlists menu.")
                )
            } else if playlist == nil, let error {
                ContentUnavailableView("Can't load playlist", systemImage: "wifi.exclamationmark", description: Text(error))
            }
        }
        .navigationTitle(playlist?.name ?? "Playlist")
        #if os(iOS)
        .toolbar { EditButton() }
        #endif
        .task { await load() }
        .onChange(of: model.playlists) { Task { await load() } }
        .refreshable { await load() }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            playlist = try await client.playlist(playlistID)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        guard let client = model.client, playlist != nil else { return }
        playlist!.recipes.move(fromOffsets: source, toOffset: destination)
        let order = playlist!.recipes.map(\.eid)
        Task { try? await client.reorderPlaylist(playlistID, order: order) }
    }

    private func remove(_ eid: String) {
        guard let client = model.client else { return }
        playlist?.recipes.removeAll { $0.eid == eid }
        if selection == eid { selection = nil }
        Task {
            try? await client.removeFromPlaylist(playlistID, eid: eid)
            await model.refreshSidebar()
        }
    }
}
