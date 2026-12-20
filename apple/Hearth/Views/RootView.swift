import SwiftUI

enum SidebarItem: Hashable {
    case all, favorites, wantToCook, cooking
    case tag(String)
    case playlist(Int)
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var sidebar: SidebarItem? = .all
    @State private var recipe: String?

    var body: some View {
        if model.serverURL == nil {
            ServerSetupView()
        } else {
            NavigationSplitView {
                SidebarView(selection: $sidebar)
            } content: {
                content
            } detail: {
                if let recipe {
                    RecipeDetailView(eid: recipe, onDeleted: { self.recipe = nil })
                        .id(recipe)
                } else {
                    ContentUnavailableView("Pick a recipe", systemImage: "fork.knife")
                }
            }
            .task(id: model.serverURL) { await model.refreshSidebar() }
            .onChange(of: sidebar) { recipe = nil }
            .safeAreaInset(edge: .bottom, spacing: 0) { TimerStrip() }
        }
    }

    @ViewBuilder private var content: some View {
        switch sidebar ?? .all {
        case .all:
            RecipeListView(title: "All Recipes", base: RecipeQuery(), selection: $recipe)
        case .favorites:
            RecipeListView(title: "Favourites", base: RecipeQuery(favorite: true), selection: $recipe)
        case .wantToCook:
            RecipeListView(title: "Want to Cook", base: RecipeQuery(wantToCook: true), selection: $recipe)
        case .tag(let name):
            RecipeListView(title: name, base: RecipeQuery(tags: [name]), selection: $recipe)
                .id(name)
        case .cooking:
            CookingNowView(selection: $recipe)
        case .playlist(let id):
            PlaylistView(playlistID: id, selection: $recipe)
                .id(id)
        }
    }
}
