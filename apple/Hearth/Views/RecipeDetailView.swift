import SwiftUI

struct RecipeDetailView: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    let eid: String
    /// Called after the recipe is deleted from the editor.
    var onDeleted: () -> Void = {}

    @State private var recipe: RecipeDetail?
    @State private var editing = false
    @State private var error: String?
    @State private var width: CGFloat = 0
    @State private var cooking = false

    var body: some View {
        Group {
            if let recipe {
                content(recipe)
            } else if let error {
                ContentUnavailableView {
                    Label("Can't load recipe", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        .task { await load() }
        .onChange(of: model.changeToken) { Task { await load() } }
        .sheet(isPresented: $editing) {
            if let recipe {
                RecipeEditorView(mode: .edit(recipe), onSaved: { _ in Task { await load() } }, onDeleted: onDeleted)
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $cooking, onDismiss: { Task { await load() } }) {
            CookView(eid: eid)
        }
        #endif
    }

    private func content(_ recipe: RecipeDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !recipe.images.isEmpty { ImageCarousel(images: recipe.images) }

                VStack(alignment: .leading, spacing: 12) {
                    Text(recipe.title)
                        .font(.largeTitle.bold())
                        .textSelection(.enabled)
                    MetaRow(recipe: recipe)
                    if !recipe.tags.isEmpty { TagRow(tags: recipe.tags) }
                    if !recipe.text.isEmpty {
                        MarkdownText(recipe.text).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)

                // Side by side when there's room (iPad, Mac); stacked on iPhone.
                if width > 700 {
                    HStack(alignment: .top, spacing: 32) {
                        IngredientsSection(ingredients: recipe.ingredients).frame(width: min(340, width * 0.38))
                        StepsSection(steps: recipe.steps)
                    }
                    .padding(.horizontal)
                } else {
                    VStack(alignment: .leading, spacing: 24) {
                        IngredientsSection(ingredients: recipe.ingredients)
                        StepsSection(steps: recipe.steps)
                    }
                    .padding(.horizontal)
                }

                if !recipe.notes.isEmpty { TextSection(title: "Notes", markdown: recipe.notes) }
                if !recipe.nutrition.isEmpty { TextSection(title: "Nutrition", markdown: recipe.nutrition) }
                if let link = URL(string: recipe.link), link.scheme?.hasPrefix("http") == true {
                    Link(destination: link) {
                        Label(link.host() ?? recipe.link, systemImage: "link")
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 32)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle(recipe.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar(recipe) }
    }

    @ToolbarContentBuilder
    private func toolbar(_ recipe: RecipeDetail) -> some ToolbarContent {
        ToolbarItemGroup {
            Button {
                setFlags(favorite: !recipe.favorite)
            } label: {
                Label("Favourite", systemImage: recipe.favorite ? "heart.fill" : "heart")
            }
            Button {
                setFlags(wantToCook: !recipe.wantToCook)
            } label: {
                Label("Want to Cook", systemImage: recipe.wantToCook ? "bookmark.fill" : "bookmark")
            }
            PlaylistMenu(eid: recipe.eid, memberOf: recipe.playlistIds) { await load() }
            Button("Edit", systemImage: "pencil") { editing = true }
                .keyboardShortcut("e", modifiers: .command)
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                #if os(macOS)
                openWindow(id: "cook", value: recipe.eid)
                #else
                cooking = true
                #endif
            } label: {
                Label("Cook", systemImage: "frying.pan")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            recipe = try await client.recipe(eid)
            error = nil
        } catch {
            if recipe == nil { self.error = error.localizedDescription }
        }
    }

    private func setFlags(favorite: Bool? = nil, wantToCook: Bool? = nil) {
        guard let client = model.client else { return }
        // Optimistic: flip locally, then confirm with the server's answer.
        if let favorite { recipe?.favorite = favorite }
        if let wantToCook { recipe?.wantToCook = wantToCook }
        Task {
            if let flags = try? await client.setFlags(eid, favorite: favorite, wantToCook: wantToCook) {
                recipe?.favorite = flags.favorite
                recipe?.wantToCook = flags.wantToCook
                model.noteChange()
            } else {
                await load()
            }
        }
    }
}

// MARK: - Pieces

private struct ImageCarousel: View {
    let images: [RecipeImage]

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(images, id: \.url) { image in
                    RemoteImage(path: image.url)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(images.count > 1 ? .automatic : .hidden)
        .frame(height: 320)
    }
}

private struct MetaRow: View {
    let recipe: RecipeDetail

    var body: some View {
        let items: [(String, String, String)] = [
            ("Serves", recipe.yield, "person.2"),
            ("Prep", recipe.prepTime, "timer"),
            ("Cook", recipe.cookTime, "flame"),
            ("Total", recipe.totalTime, "clock"),
        ].filter { !$0.1.isEmpty }
        if !items.isEmpty {
            HStack(spacing: 20) {
                ForEach(items, id: \.0) { label, value, icon in
                    VStack(alignment: .leading, spacing: 2) {
                        Label(label, systemImage: icon)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(value).font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }
}

private struct TagRow: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(tags, id: \.self) { tag in
                    Text(tag)
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.tint.opacity(0.12), in: .capsule)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct IngredientsSection: View {
    let ingredients: [Ingredient]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ingredients").font(.title2.bold())
            ForEach(Array(ingredients.enumerated()), id: \.offset) { _, item in
                if item.isHeader {
                    Text(item.text).font(.headline).padding(.top, 8)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.tint)
                        MarkdownText(item.text)
                    }
                }
            }
        }
    }
}

struct StepsSection: View {
    let steps: [Step]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Method").font(.title2.bold())
            ForEach(Array(numbered(steps).enumerated()), id: \.offset) { _, entry in
                if entry.step.isHeader {
                    Text(entry.step.text).font(.headline).padding(.top, 8)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(entry.number)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.tint)
                            .frame(minWidth: 22, alignment: .trailing)
                        MarkdownText(entry.step.text)
                    }
                }
            }
        }
    }
}

/// Pair each step with its 1-based number, skipping section headers.
func numbered(_ steps: [Step]) -> [(number: Int, step: Step)] {
    var n = 0
    return steps.map { step in
        if !step.isHeader { n += 1 }
        return (n, step)
    }
}

private struct TextSection: View {
    let title: String
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title2.bold())
            MarkdownText(markdown)
        }
        .padding(.horizontal)
    }
}

/// Add to / remove from playlists, or start a new one with this recipe.
struct PlaylistMenu: View {
    @Environment(AppModel.self) private var model
    let eid: String
    let memberOf: [Int]
    var onChange: () async -> Void

    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Menu {
            ForEach(model.playlists) { playlist in
                let isMember = memberOf.contains(playlist.id)
                Button {
                    toggle(playlist.id, isMember: isMember)
                } label: {
                    if isMember {
                        Label(playlist.name, systemImage: "checkmark")
                    } else {
                        Text(playlist.name)
                    }
                }
            }
            Divider()
            Button("New Playlist…", systemImage: "plus") {
                name = ""
                naming = true
            }
        } label: {
            Label("Playlists", systemImage: "text.badge.plus")
        }
        .alert("New Playlist", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Create") { create() }
        }
    }

    private func toggle(_ id: Int, isMember: Bool) {
        guard let client = model.client else { return }
        Task {
            if isMember {
                try? await client.removeFromPlaylist(id, eid: eid)
            } else {
                try? await client.addToPlaylist(id, eid: eid)
            }
            await model.refreshSidebar()
            await onChange()
        }
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let client = model.client else { return }
        Task {
            _ = try? await client.createPlaylist(name: trimmed, seedEid: eid)
            await model.refreshSidebar()
            await onChange()
        }
    }
}
