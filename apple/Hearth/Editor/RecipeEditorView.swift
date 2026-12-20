import PhotosUI
import SwiftUI

/// Create a new recipe or edit an existing one. Saves use the recipe's version
/// so two people editing at once can't silently overwrite each other.
struct RecipeEditorView: View {
    enum Mode {
        case create
        case edit(RecipeDetail)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let mode: Mode
    /// Called with the recipe's eid after a successful save or create.
    var onSaved: (String) -> Void = { _ in }
    var onDeleted: () -> Void = {}

    @State private var draft: RecipeDraft
    @State private var original: RecipeDraft
    @State private var version: Int
    @State private var images: [ImageList.Item]
    @State private var saving = false
    @State private var error: String?
    @State private var conflict = false
    @State private var confirmDiscard = false
    @State private var confirmDelete = false
    @State private var newTag = ""
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var uploading = 0

    init(mode: Mode, onSaved: @escaping (String) -> Void = { _ in }, onDeleted: @escaping () -> Void = {}) {
        self.mode = mode
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        switch mode {
        case .create:
            _draft = State(initialValue: RecipeDraft())
            _original = State(initialValue: RecipeDraft())
            _version = State(initialValue: 0)
            _images = State(initialValue: [])
        case .edit(let recipe):
            let d = RecipeDraft(recipe)
            _draft = State(initialValue: d)
            _original = State(initialValue: d)
            _version = State(initialValue: recipe.version)
            _images = State(initialValue: recipe.images.enumerated().map { .init(position: $0.offset, url: $0.element.url) })
        }
    }

    private var eid: String? {
        if case .edit(let recipe) = mode { recipe.eid } else { nil }
    }

    private var isDirty: Bool { draft != original }
    private var canSave: Bool { !draft.title.trimmingCharacters(in: .whitespaces).isEmpty && !saving }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title)
                        .font(.title3.weight(.semibold))
                    LabeledEditor(title: "Overview", text: $draft.text, minHeight: 60)
                }

                if let eid { imagesSection(eid) }

                Section("Details") {
                    TextField("Serves", text: $draft.yield)
                    TextField("Prep time", text: $draft.prepTime)
                    TextField("Cook time", text: $draft.cookTime)
                    TextField("Total time", text: $draft.totalTime)
                    TextField("Source link", text: $draft.link)
                        .textContentType(.URL)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                    Toggle("Favourite", isOn: $draft.favorite)
                    Toggle("Want to cook", isOn: $draft.wantToCook)
                }

                tagsSection

                Section {
                    LabeledEditor(title: "Ingredients", text: $draft.ingredients, minHeight: 180, monospaced: true)
                } footer: {
                    Text("One ingredient per line. Start a line with # for a section heading, e.g. “# Sauce”.")
                }

                Section {
                    LabeledEditor(title: "Method", text: $draft.instructions, minHeight: 240)
                } footer: {
                    Text("Separate steps with a blank line. Start a line with # for a section heading. Saving clears ticked-off cook progress.")
                }

                Section {
                    LabeledEditor(title: "Notes", text: $draft.notes, minHeight: 80)
                    LabeledEditor(title: "Nutrition", text: $draft.nutrition, minHeight: 60)
                }

                if eid != nil {
                    Section {
                        Button("Delete Recipe", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(eid == nil ? "New Recipe" : "Edit Recipe")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if isDirty { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(eid == nil ? "Create" : "Save") { Task { await save() } }
                            .disabled(!canSave)
                    }
                }
            }
            .interactiveDismissDisabled(isDirty || saving)
            .alert("Couldn't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .alert("Changed elsewhere", isPresented: $conflict) {
                Button("Save Mine Anyway", role: .destructive) { Task { await save(overwrite: true) } }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("Someone changed this recipe since you opened it. Saving yours will replace their changes.")
            }
            .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard) {
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
            .confirmationDialog("Delete “\(draft.title)”?", isPresented: $confirmDelete) {
                Button("Delete Recipe", role: .destructive) { Task { await delete() } }
            } message: {
                Text("This removes the recipe and its images from Hearth for everyone. It can't be undone.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 680, minHeight: 640, idealHeight: 820)
        #endif
    }

    // MARK: - Sections

    private var tagsSection: some View {
        Section("Tags") {
            if !draft.tags.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(draft.tags, id: \.self) { tag in
                            Button {
                                draft.tags.removeAll { $0 == tag }
                            } label: {
                                Label(tag, systemImage: "xmark")
                                    .labelStyle(TrailingIconLabelStyle())
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .accessibilityLabel("Remove tag \(tag)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            TextField("Add a tag", text: $newTag)
                .autocorrectionDisabled()
                .onSubmit { addTag(newTag) }
            let suggestions = tagSuggestions
            if !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(suggestions, id: \.self) { tag in
                            Button(tag) { addTag(tag) }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    /// Existing library tags matching what's typed, most used first.
    private var tagSuggestions: [String] {
        let typed = newTag.trimmingCharacters(in: .whitespaces).lowercased()
        guard !typed.isEmpty else { return [] }
        let have = Set(draft.tags.map { $0.lowercased() })
        return model.tags
            .filter { $0.name.lowercased().contains(typed) && !have.contains($0.name.lowercased()) }
            .sorted { $0.count > $1.count }
            .prefix(8)
            .map(\.name)
    }

    private func addTag(_ raw: String) {
        // Allow pasting "a, b, c".
        for part in raw.split(separator: ",") {
            let tag = part.trimmingCharacters(in: .whitespaces)
            if !tag.isEmpty, !draft.tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                draft.tags.append(tag)
            }
        }
        newTag = ""
    }

    private func imagesSection(_ eid: String) -> some View {
        Section {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(images, id: \.url) { image in
                        RemoteImage(path: image.url)
                            .frame(width: 110, height: 110)
                            .clipShape(.rect(cornerRadius: 10))
                            .overlay(alignment: .topTrailing) {
                                Button("Delete Image", systemImage: "xmark.circle.fill") {
                                    Task { await deleteImage(eid, position: image.position) }
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.plain)
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.6))
                                .padding(4)
                            }
                    }
                    if uploading > 0 {
                        ProgressView()
                            .frame(width: 110, height: 110)
                            .background(.fill.tertiary, in: .rect(cornerRadius: 10))
                    }
                }
            }
            .scrollIndicators(.hidden)
            PhotosPicker(selection: $photoItems, matching: .images) {
                Label("Add Photos", systemImage: "photo.badge.plus")
            }
            .onChange(of: photoItems) {
                let items = photoItems
                photoItems = []
                Task { await upload(items, to: eid) }
            }
        } header: {
            Text("Images")
        } footer: {
            Text("Images are saved straight away. The first one is the cover.")
        }
    }

    // MARK: - Actions

    private func save(overwrite: Bool = false) async {
        guard let client = model.client, canSave else { return }
        saving = true
        defer { saving = false }
        do {
            if let eid {
                if overwrite { version = try await client.recipe(eid).version }
                version = try await client.updateRecipe(eid, draft: draft, version: version)
                original = draft
                onSaved(eid)
            } else {
                let newEid = try await client.createRecipe(draft)
                onSaved(newEid)
            }
            model.noteChange()
            await model.refreshSidebar()
            dismiss()
        } catch let e as APIError where e.isConflict {
            conflict = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func delete() async {
        guard let client = model.client, let eid else { return }
        do {
            try await client.deleteRecipe(eid)
            model.noteChange()
            await model.refreshSidebar()
            onDeleted()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func upload(_ items: [PhotosPickerItem], to eid: String) async {
        guard let client = model.client else { return }
        for item in items {
            uploading += 1
            defer { uploading -= 1 }
            do {
                guard let raw = try await item.loadTransferable(type: Data.self) else { continue }
                guard let jpeg = await Task.detached(operation: { ImageEncoding.jpeg(from: raw) }).value else {
                    error = "That image couldn't be read."
                    continue
                }
                images = try await client.uploadImage(eid, jpeg: jpeg)
                model.noteChange()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func deleteImage(_ eid: String, position: Int) async {
        guard let client = model.client else { return }
        do {
            images = try await client.deleteImage(eid, position: position)
            model.noteChange()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// A multi-line field with a caption, sized for recipe text.
private struct LabeledEditor: View {
    let title: String
    @Binding var text: String
    var minHeight: CGFloat = 100
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(monospaced ? .body.monospaced() : .body)
                .frame(minHeight: minHeight)
                .scrollContentBackground(.hidden)
                #if os(macOS)
                .padding(4)
                .background(.background, in: .rect(cornerRadius: 6))
                #endif
        }
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}
