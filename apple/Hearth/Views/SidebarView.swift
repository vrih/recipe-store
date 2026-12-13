import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarItem?

    @State private var newPlaylistName = ""
    @State private var showingNewPlaylist = false
    @State private var renaming: PlaylistSummary?
    @State private var renameText = ""
    @State private var showingSettings = false
    @State private var tagsExpanded = false

    var body: some View {
        List(selection: $selection) {
            Section {
                Label("All Recipes", systemImage: "book").tag(SidebarItem.all)
                Label("Favourites", systemImage: "heart").tag(SidebarItem.favorites)
                Label("Want to Cook", systemImage: "bookmark").tag(SidebarItem.wantToCook)
                Label("Cooking Now", systemImage: "frying.pan").tag(SidebarItem.cooking)
            }

            Section("Playlists") {
                ForEach(model.playlists) { playlist in
                    Label(playlist.name, systemImage: "list.bullet.rectangle")
                        .badge(playlist.count)
                        .tag(SidebarItem.playlist(playlist.id))
                        .contextMenu {
                            Button("Rename…") {
                                renameText = playlist.name
                                renaming = playlist
                            }
                            Button("Delete", role: .destructive) { delete(playlist) }
                        }
                }
                Button {
                    newPlaylistName = ""
                    showingNewPlaylist = true
                } label: {
                    Label("New Playlist", systemImage: "plus")
                }
                .buttonStyle(.borderless)
            }

            if !model.tags.isEmpty {
                Section("Tags", isExpanded: $tagsExpanded) {
                    ForEach(model.tags) { tag in
                        Label(tag.name, systemImage: "tag")
                            .badge(tag.count)
                            .tag(SidebarItem.tag(tag.name))
                    }
                }
            }

            if let error = model.sidebarError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Hearth")
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        #else
        .toolbar {
            ToolbarItem {
                Button("Settings", systemImage: "gear") { showingSettings = true }
            }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack { SettingsView() }
        }
        #endif
        .refreshable { await model.refreshSidebar() }
        .alert("New Playlist", isPresented: $showingNewPlaylist) {
            TextField("Name", text: $newPlaylistName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { create() }
        }
        .alert("Rename Playlist", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { rename() }
        }
    }

    private func create() {
        let name = newPlaylistName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let client = model.client else { return }
        Task {
            if let created = try? await client.createPlaylist(name: name) {
                await model.refreshSidebar()
                selection = .playlist(created.id)
            }
        }
    }

    private func rename() {
        guard let playlist = renaming, let client = model.client else { return }
        Task {
            try? await client.renamePlaylist(playlist.id, name: renameText)
            await model.refreshSidebar()
        }
    }

    private func delete(_ playlist: PlaylistSummary) {
        guard let client = model.client else { return }
        if selection == .playlist(playlist.id) { selection = .all }
        Task {
            try? await client.deletePlaylist(playlist.id)
            await model.refreshSidebar()
        }
    }
}
