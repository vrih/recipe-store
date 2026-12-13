import SwiftUI

/// One-tap timer for a duration found in a step. Shows the live countdown once started.
struct TimerChip: View {
    @Environment(TimerStore.self) private var timers
    let time: DetectedTime
    let stepKey: String
    let recipeEid: String
    let recipeTitle: String

    var body: some View {
        let active = timers.timer(recipeEid: recipeEid, stepKey: stepKey)
        Button {
            if let active {
                active.status == .running ? timers.pause(active.id) : timers.resume(active.id)
            } else {
                timers.start(label: time.label, seconds: time.seconds, stepKey: stepKey,
                             recipeEid: recipeEid, recipeTitle: recipeTitle)
            }
        } label: {
            if let active {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Label(Durations.clock(active.remaining(at: context.date)),
                          systemImage: active.status == .running ? "pause.fill" : "play.fill")
                        .monospacedDigit()
                }
            } else {
                Label(time.label, systemImage: "timer")
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(active == nil ? .accentColor : .orange)
        .accessibilityHint(active == nil ? "Starts a \(time.label) timer" : "Pauses or resumes the timer")
    }
}

/// Running and finished timers, shown along the bottom of the screen.
struct TimerStrip: View {
    @Environment(TimerStore.self) private var timers
    /// Show which recipe each timer belongs to (useful outside cook mode).
    var showRecipe = true

    var body: some View {
        if timers.hasTimers {
            VStack(spacing: 0) {
                Divider()
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(timers.timers) { timer in
                            TimerCard(timer: timer, showRecipe: showRecipe)
                        }
                        if timers.timers.contains(where: { $0.status == .done }) {
                            Button("Clear Done") { timers.clearDone() }
                                .buttonStyle(.borderless)
                                .font(.footnote)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
                .scrollIndicators(.hidden)
                if timers.notificationsDenied {
                    Text("Notifications are off for Hearth, so timers can't alert you in the background.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
            .background(.bar)
        }
    }
}

private struct TimerCard: View {
    @Environment(TimerStore.self) private var timers
    let timer: KitchenTimer
    let showRecipe: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(timer.status == .done ? "Done" : Durations.clock(timer.remaining(at: context.date)))
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .foregroundStyle(timer.status == .done ? .green : timer.status == .paused ? .secondary : .primary)
                }
                Text(timer.label).font(.caption).lineLimit(1)
                if showRecipe {
                    Text(timer.recipeTitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(minWidth: 80, alignment: .leading)

            switch timer.status {
            case .running:
                iconButton("Pause", "pause.fill") { timers.pause(timer.id) }
                iconButton("Cancel", "xmark") { timers.remove(timer.id) }
            case .paused:
                iconButton("Resume", "play.fill") { timers.resume(timer.id) }
                iconButton("Cancel", "xmark") { timers.remove(timer.id) }
            case .done:
                iconButton("Restart", "arrow.clockwise") { timers.restart(timer.id) }
                iconButton("Dismiss", "xmark") { timers.remove(timer.id) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(timer.status == .done ? AnyShapeStyle(.green.opacity(0.15)) : AnyShapeStyle(.fill.tertiary),
                    in: .rect(cornerRadius: 12))
    }

    private func iconButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .imageScale(.large)
    }
}

/// Quick timers (shared favourites) plus "Custom Timer…", for the cook toolbar.
struct QuickTimersMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(TimerStore.self) private var timers
    let recipeEid: String
    let recipeTitle: String

    @State private var favorites: [TimerFavorite] = []
    @State private var showingCustom = false

    var body: some View {
        Menu {
            Section("Quick Timers") {
                ForEach(favorites) { fav in
                    Button("\(fav.label) — \(Durations.label(fav.seconds))", systemImage: "timer") {
                        timers.start(label: fav.label, seconds: fav.seconds, stepKey: "fav:\(fav.id)",
                                     recipeEid: recipeEid, recipeTitle: recipeTitle)
                    }
                }
            }
            Button("Custom Timer…", systemImage: "plus") { showingCustom = true }
        } label: {
            Label("Timers", systemImage: "timer")
        }
        .task { await loadFavorites() }
        .sheet(isPresented: $showingCustom, onDismiss: { Task { await loadFavorites() } }) {
            CustomTimerSheet(recipeEid: recipeEid, recipeTitle: recipeTitle, favorites: $favorites)
        }
    }

    private func loadFavorites() async {
        if let list = try? await model.client?.timerFavorites() { favorites = list }
    }
}

/// Start an arbitrary timer, save it as a quick timer, or tidy up saved ones.
struct CustomTimerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(TimerStore.self) private var timers
    @Environment(\.dismiss) private var dismiss
    let recipeEid: String
    let recipeTitle: String
    @Binding var favorites: [TimerFavorite]

    @State private var name = ""
    @State private var minutes = 10
    @State private var seconds = 0
    @State private var saveError: String?

    private var total: Int { minutes * 60 + seconds }

    var body: some View {
        NavigationStack {
            Form {
                Section("New Timer") {
                    TextField("Name (e.g. Rice)", text: $name)
                    Stepper(value: $minutes, in: 0...(24 * 60)) {
                        LabeledContent("Minutes") { Text("\(minutes)").monospacedDigit() }
                    }
                    Stepper(value: $seconds, in: 0...59, step: 5) {
                        LabeledContent("Seconds") { Text("\(seconds)").monospacedDigit() }
                    }
                    Button("Start \(Durations.label(total)) Timer", systemImage: "play.fill", action: start)
                        .disabled(total == 0)
                    Button("Save as Quick Timer", systemImage: "star", action: save)
                        .disabled(total == 0)
                    if let saveError {
                        Text(saveError).foregroundStyle(.red).font(.footnote)
                    }
                }

                if !favorites.isEmpty {
                    Section {
                        ForEach(favorites) { fav in
                            LabeledContent(fav.label, value: Durations.label(fav.seconds))
                                .contextMenu {
                                    Button("Delete", systemImage: "trash", role: .destructive) { delete(fav) }
                                }
                        }
                        .onDelete { offsets in offsets.map { favorites[$0] }.forEach(delete) }
                    } header: {
                        Text("Quick Timers")
                    } footer: {
                        Text("Quick timers are shared with every device in the house.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Timers")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }

    private var label: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? Durations.label(total) : trimmed
    }

    private func start() {
        timers.start(label: label, seconds: total, stepKey: "custom", recipeEid: recipeEid, recipeTitle: recipeTitle)
        dismiss()
    }

    private func save() {
        guard let client = model.client else { return }
        Task {
            do {
                let fav = try await client.addTimerFavorite(label: name.trimmingCharacters(in: .whitespaces), seconds: total)
                if !favorites.contains(fav) { favorites.append(fav) }
                saveError = nil
                name = ""
            } catch {
                saveError = error.localizedDescription
            }
        }
    }

    private func delete(_ fav: TimerFavorite) {
        guard let client = model.client else { return }
        let previous = favorites
        favorites.removeAll { $0.id == fav.id }
        Task {
            do { try await client.deleteTimerFavorite(fav.id) } catch { favorites = previous }
        }
    }
}
