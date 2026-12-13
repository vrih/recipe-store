import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Distraction-free cooking mode: big text, tap to strike through, progress
/// saved on the server so it follows you between devices.
struct CookView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let eid: String

    @State private var recipe: RecipeDetail?
    @State private var done: Set<String> = []
    @State private var error: String?
    @State private var width: CGFloat = 0
    @State private var confirmFinish = false

    var body: some View {
        NavigationStack {
            Group {
                if let recipe {
                    content(recipe)
                } else if let error {
                    ContentUnavailableView("Can't load recipe", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(recipe?.title ?? "Cook")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                #endif
                if let recipe {
                    ToolbarItem(placement: .primaryAction) {
                        QuickTimersMenu(recipeEid: recipe.eid, recipeTitle: recipe.title)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu("More", systemImage: "ellipsis.circle") {
                        Button("Reset Ticks", systemImage: "arrow.counterclockwise") { reset() }
                        Button("Finish Cooking", systemImage: "checkmark.circle") { confirmFinish = true }
                    }
                }
            }
            .confirmationDialog("Finish cooking?", isPresented: $confirmFinish) {
                Button("Finish Cooking") { finish() }
            } message: {
                Text("This removes it from Cooking Now and clears your ticks.")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { TimerStrip() }
        .task { await load() }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    private func content(_ recipe: RecipeDetail) -> some View {
        ScrollView {
            Group {
                if width > 760 {
                    HStack(alignment: .top, spacing: 40) {
                        ingredients(recipe).frame(width: min(380, width * 0.36))
                        steps(recipe)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 32) {
                        ingredients(recipe)
                        steps(recipe)
                    }
                }
            }
            .padding()
            .frame(maxWidth: 1200)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .font(.title3)
    }

    private func ingredients(_ recipe: RecipeDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ingredients").font(.title.bold())
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, item in
                if item.isHeader {
                    Text(item.text).font(.headline).padding(.top, 8)
                } else {
                    CheckRow(isDone: done.contains(item.progressKey)) {
                        Text(AttributedString.recipe(item.text))
                    } accessory: {
                        EmptyView()
                    } toggle: {
                        toggle(kind: "ingredient", key: item.key, progressKey: item.progressKey)
                    }
                }
            }
        }
    }

    private func steps(_ recipe: RecipeDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Method").font(.title.bold())
            ForEach(Array(numbered(recipe.steps).enumerated()), id: \.offset) { _, entry in
                if entry.step.isHeader {
                    Text(entry.step.text).font(.headline).padding(.top, 8)
                } else {
                    CheckRow(isDone: done.contains(entry.step.progressKey), number: entry.number) {
                        Text(AttributedString.recipe(entry.step.text))
                    } accessory: {
                        if !entry.step.timers.isEmpty {
                            HStack {
                                ForEach(Array(entry.step.timers.enumerated()), id: \.offset) { i, time in
                                    // A step with two durations gets a timer for each.
                                    TimerChip(time: time, stepKey: i == 0 ? entry.step.key : "\(entry.step.key)#\(i)",
                                              recipeEid: recipe.eid, recipeTitle: recipe.title)
                                }
                            }
                        }
                    } toggle: {
                        toggle(kind: "step", key: entry.step.key, progressKey: entry.step.progressKey)
                    }
                }
            }
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            let r = try await client.recipe(eid)
            recipe = r
            done = Set(r.done)
            try? await client.startCooking(eid)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func toggle(kind: String, key: String, progressKey: String) {
        guard let client = model.client else { return }
        let nowDone = !done.contains(progressKey)
        withAnimation(.snappy) {
            if nowDone { done.insert(progressKey) } else { done.remove(progressKey) }
        }
        Task {
            do {
                try await client.setProgress(eid, kind: kind, key: key, done: nowDone)
            } catch {
                // Roll back so the screen never claims something the server didn't save.
                if nowDone { done.remove(progressKey) } else { done.insert(progressKey) }
            }
        }
    }

    private func reset() {
        guard let client = model.client else { return }
        Task {
            try? await client.resetProgress(eid)
            done = []
        }
    }

    private func finish() {
        guard let client = model.client else { return }
        Task {
            try? await client.finishCooking(eid)
            dismiss()
        }
    }
}

private struct CheckRow<Label: View, Accessory: View>: View {
    let isDone: Bool
    var number: Int?
    @ViewBuilder let label: Label
    @ViewBuilder let accessory: Accessory
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggle) {
                Group {
                    if let number {
                        Text("\(number)")
                            .font(.title3.bold().monospacedDigit())
                            .frame(minWidth: 26, alignment: .trailing)
                    } else {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    }
                }
                .foregroundStyle(isDone ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 8) {
                // The text toggles too; timer chips sit below so they don't.
                Button(action: toggle) {
                    label
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                accessory
            }
        }
        .padding(.vertical, 4)
    }
}
