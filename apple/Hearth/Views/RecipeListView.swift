import SwiftUI

struct RecipeListView: View {
    @Environment(AppModel.self) private var model
    let title: String
    let base: RecipeQuery
    @Binding var selection: String?

    @State private var search = ""
    @State private var sort: SortOrder = .created
    @State private var recipes: [RecipeCard] = []
    @State private var nextOffset: Int?
    @State private var loading = false
    @State private var error: String?
    @State private var creating = false

    private var query: RecipeQuery {
        var q = base
        q.text = search
        q.sort = sort
        return q
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(recipes) { recipe in
                RecipeRow(recipe: recipe)
                    .tag(recipe.eid)
                    .onAppear {
                        if recipe.eid == recipes.last?.eid { Task { await loadMore() } }
                    }
            }
            if loading && !recipes.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .overlay { overlay }
        .navigationTitle(title)
        .searchable(text: $search, prompt: "Search recipes")
        .toolbar {
            ToolbarItem {
                Button("New Recipe", systemImage: "plus") { creating = true }
                    .keyboardShortcut("n", modifiers: .command)
            }
            ToolbarItem {
                Menu("Sort", systemImage: "arrow.up.arrow.down") {
                    Picker("Sort", selection: $sort) {
                        ForEach(SortOrder.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                }
            }
        }
        // Debounce typing: the task restarts on each keystroke.
        .task(id: query) {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            await reload()
        }
        .onChange(of: model.changeToken) { Task { await reload() } }
        .refreshable { await reload() }
        .sheet(isPresented: $creating) {
            RecipeEditorView(mode: .create, onSaved: { eid in selection = eid })
        }
    }

    @ViewBuilder private var overlay: some View {
        if recipes.isEmpty {
            if let error {
                ContentUnavailableView {
                    Label("Can't load recipes", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try Again") { Task { await reload() } }
                }
            } else if loading {
                ProgressView()
            } else if !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                ContentUnavailableView("No recipes", systemImage: "fork.knife")
            }
        }
    }

    private func reload() async {
        guard let client = model.client else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await client.recipes(query)
            recipes = page.recipes
            nextOffset = page.nextOffset
            error = nil
        } catch is CancellationError {
        } catch let e as URLError where e.code == .cancelled {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard let client = model.client, let offset = nextOffset, !loading else { return }
        loading = true
        defer { loading = false }
        if let page = try? await client.recipes(query, offset: offset) {
            let seen = Set(recipes.map(\.eid))
            recipes += page.recipes.filter { !seen.contains($0.eid) }
            nextOffset = page.nextOffset
        }
    }
}

struct RecipeRow: View {
    let recipe: RecipeCard

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(path: recipe.thumb)
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 8))
            Text(recipe.title)
                .lineLimit(2)
            Spacer(minLength: 0)
            if recipe.favorite {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .imageScale(.small)
                    .accessibilityLabel("Favourite")
            }
        }
        .padding(.vertical, 2)
    }
}
