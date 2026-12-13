import Foundation

/// A recipe as it appears in lists.
struct RecipeCard: Codable, Identifiable, Hashable {
    let eid: String
    var title: String
    var favorite: Bool
    var wantToCook: Bool
    var thumb: String?

    var id: String { eid }
}

struct RecipePage: Codable {
    let recipes: [RecipeCard]
    let nextOffset: Int?
}

struct Tag: Codable, Identifiable, Hashable {
    let name: String
    let count: Int
    var id: String { name }
}

struct TagList: Codable { let tags: [Tag] }

struct RecipeImage: Codable, Hashable {
    let url: String
    let thumb: String
}

/// One ingredient line or a section header (`# Sauce`).
struct Ingredient: Codable, Hashable {
    let type: String
    let key: String
    let text: String
    var isHeader: Bool { type == "header" }
    var progressKey: String { "ingredient:\(key)" }
}

/// A duration the server spotted in a step ("simmer 20 minutes").
struct DetectedTime: Codable, Hashable {
    let label: String
    let seconds: Int
}

/// One method step or a section header.
struct Step: Codable, Hashable {
    let type: String
    let key: String
    let text: String
    let timers: [DetectedTime]
    var isHeader: Bool { type == "header" }
    var progressKey: String { "step:\(key)" }
}

struct RecipeDetail: Codable, Identifiable {
    let eid: String
    let title: String
    let text: String
    let yield: String
    let prepTime: String
    let cookTime: String
    let totalTime: String
    let link: String
    let notes: String
    let nutrition: String
    var favorite: Bool
    var wantToCook: Bool
    let version: Int
    let updatedAt: Double
    let tags: [String]
    let images: [RecipeImage]
    let ingredients: [Ingredient]
    let steps: [Step]
    let ingredientsText: String
    let instructionsText: String
    /// Completed cook-mode items as `kind:key`.
    var done: [String]
    var playlistIds: [Int]

    var id: String { eid }
}

struct RecipeFlags: Codable {
    var favorite: Bool
    var wantToCook: Bool
}

struct PlaylistSummary: Codable, Identifiable, Hashable {
    let id: Int
    var name: String
    var count: Int
}

struct PlaylistList: Codable { let playlists: [PlaylistSummary] }
struct CreatedPlaylist: Codable { let playlist: PlaylistSummary }

struct PlaylistRecipe: Codable, Identifiable, Hashable {
    let eid: String
    let title: String
    let thumb: String?
    var id: String { eid }
}

struct PlaylistDetail: Codable {
    let id: Int
    let name: String
    var recipes: [PlaylistRecipe]
}

struct ActiveCook: Codable, Identifiable, Hashable {
    let eid: String
    let title: String
    let stepsDone: Int
    let stepsTotal: Int
    let playlistId: Int?
    var id: String { eid }
}

struct CookList: Codable { let cooks: [ActiveCook] }

struct Health: Codable {
    let status: String
    let recipeCount: Int

    enum CodingKeys: String, CodingKey {
        case status
        case recipeCount = "recipe_count"
    }
}

struct OK: Codable { let ok: Bool }

enum SortOrder: String, CaseIterable, Identifiable {
    case created, updated, title
    var id: String { rawValue }
    var label: String {
        switch self {
        case .created: "Recently added"
        case .updated: "Recently updated"
        case .title: "Title"
        }
    }
}

/// Filters for the recipe list, mirroring the web index's query string.
struct RecipeQuery: Hashable {
    var text = ""
    var tags: [String] = []
    var favorite = false
    var wantToCook = false
    var sort: SortOrder = .created
}

struct TimerFavorite: Codable, Identifiable, Hashable {
    let id: Int
    let label: String
    let seconds: Int
}

struct TimerFavoriteList: Codable { let favorites: [TimerFavorite] }
struct CreatedTimerFavorite: Codable { let favorite: TimerFavorite }

/// Everything the editor sends when saving or creating a recipe.
struct RecipeDraft: Codable, Equatable {
    var title = ""
    var text = ""
    var yield = ""
    var prepTime = ""
    var cookTime = ""
    var totalTime = ""
    var ingredients = ""
    var instructions = ""
    var notes = ""
    var nutrition = ""
    var link = ""
    var favorite = false
    var wantToCook = false
    var tags: [String] = []
}

extension RecipeDraft {
    init(_ r: RecipeDetail) {
        self.init(
            title: r.title, text: r.text, yield: r.yield,
            prepTime: r.prepTime, cookTime: r.cookTime, totalTime: r.totalTime,
            ingredients: r.ingredientsText, instructions: r.instructionsText,
            notes: r.notes, nutrition: r.nutrition, link: r.link,
            favorite: r.favorite, wantToCook: r.wantToCook, tags: r.tags
        )
    }
}

struct SavedVersion: Codable { let version: Int }
struct CreatedRecipe: Codable { let eid: String }
struct ImageList: Codable {
    struct Item: Codable, Hashable { let position: Int; let url: String }
    let images: [Item]
}
