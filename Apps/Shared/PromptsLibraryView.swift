import JotCore
import SwiftUI

public struct PromptsLibraryView: View {
    @Bindable var model: JotAppModel
    var onSelectPrompt: (PromptItem) -> Void

    @State private var searchText: String = ""
    @State private var selectedLanguage: PromptLanguage? = nil
    @State private var selectedSource: PromptSource? = nil
    @State private var selectedCategory: String? = nil

    public init(model: JotAppModel, onSelectPrompt: @escaping (PromptItem) -> Void = { _ in }) {
        self.model = model
        self.onSelectPrompt = onSelectPrompt
    }

    private var availableCategories: [String] {
        Array(Set(model.browseablePrompts.map { $0.category.lowercased() })).sorted()
    }

    private var hasMultipleLanguages: Bool {
        Set(model.browseablePrompts.map(\.language)).count > 1
    }

    private var availableSources: [PromptSource] {
        let present = Set(model.browseablePrompts.map(\.source))
        return [.external, .custom, .curated].filter { present.contains($0) }
    }

    private var hasActiveFilter: Bool {
        selectedLanguage != nil
            || selectedSource != nil
            || selectedCategory != nil
            || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredPrompts: [PromptItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.browseablePrompts.filter { item in
            if let selectedLanguage, item.language != selectedLanguage {
                return false
            }
            if let selectedSource, item.source != selectedSource {
                return false
            }
            if let selectedCategory, item.category.lowercased() != selectedCategory {
                return false
            }
            if !query.isEmpty {
                let matchesText = item.text.localizedCaseInsensitiveContains(query)
                let matchesCategory = item.category.localizedCaseInsensitiveContains(query)
                if !matchesText && !matchesCategory {
                    return false
                }
            }
            return true
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                searchBar
                filterBar

                HStack {
                    Text("\(filteredPrompts.count) \(filteredPrompts.count == 1 ? "prompt" : "prompts")")
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(JotTheme.textSecondary)

                    Spacer()

                    if hasActiveFilter {
                        Button("Reset") {
                            resetFilters()
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(JotTheme.accent)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)

                if filteredPrompts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(JotTheme.textTertiary)
                        Text("No Matching Prompts")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(JotTheme.textPrimary)
                        Text("Try clearing your search or choosing different filters.")
                            .font(.system(size: 13.5))
                            .foregroundStyle(JotTheme.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Reset Filters") {
                            resetFilters()
                        }
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(JotTheme.accent, in: Capsule())
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .jotCard(padding: 24, cornerRadius: 18)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredPrompts) { item in
                            promptCard(item)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 36)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(JotTheme.canvas.ignoresSafeArea())
        .navigationTitle("Prompts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    pickRandomPrompt()
                } label: {
                    Label("Surprise Me", systemImage: "shuffle")
                }
                .disabled(model.browseablePrompts.isEmpty)
                .help("Pick a random prompt and start responding")
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(JotTheme.textTertiary)

            TextField("Search prompts…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(JotTheme.textPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(JotTheme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            JotTheme.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(
                    "All",
                    isSelected: selectedLanguage == nil && selectedSource == nil && selectedCategory == nil
                ) {
                    selectedLanguage = nil
                    selectedSource = nil
                    selectedCategory = nil
                }

                if hasMultipleLanguages {
                    filterDivider
                    ForEach(PromptLanguage.allCases, id: \.self) { lang in
                        filterPill(
                            lang == .en ? "English" : "Spanish",
                            isSelected: selectedLanguage == lang
                        ) {
                            selectedLanguage = (selectedLanguage == lang) ? nil : lang
                        }
                    }
                }

                if availableSources.count > 1 {
                    filterDivider
                    ForEach(availableSources, id: \.self) { source in
                        filterPill(
                            sourceLabel(source),
                            isSelected: selectedSource == source
                        ) {
                            selectedSource = (selectedSource == source) ? nil : source
                        }
                    }
                }

                if !availableCategories.isEmpty {
                    filterDivider
                    ForEach(availableCategories, id: \.self) { category in
                        filterPill(
                            category.capitalized,
                            isSelected: selectedCategory == category
                        ) {
                            selectedCategory = (selectedCategory == category) ? nil : category
                        }
                    }
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 2)
        }
    }

    private var filterDivider: some View {
        Capsule()
            .fill(JotTheme.borderStrong)
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
    }

    private func filterPill(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isSelected ? .white : JotTheme.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    isSelected ? JotTheme.accent : JotTheme.surface,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? Color.clear : Color.black.opacity(0.05), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(isSelected ? 0 : 0.04), radius: 4, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func promptCard(_ item: PromptItem) -> some View {
        let isActive = model.selectedLibraryPrompt?.id == item.id
        return Button {
            model.selectLibraryPrompt(item)
            onSelectPrompt(item)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    JotMetaChip(item.language.displayLabel, tint: JotTheme.indigo)
                    Text(item.category.capitalized)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(JotTheme.textSecondary)

                    if item.source != .curated {
                        JotMetaChip(sourceLabel(item.source), tint: item.source == .custom ? JotTheme.accent : JotTheme.textSecondary)
                    }

                    Spacer()

                    if isActive {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(JotTheme.successDot)
                                .frame(width: 6, height: 6)
                            Text("Active")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(JotTheme.success)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(JotTheme.successSoft, in: Capsule())
                    }
                }

                Text(item.text)
                    .font(.system(size: 15))
                    .foregroundStyle(JotTheme.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Spacer()
                    HStack(spacing: 3) {
                        Text("Respond")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(JotTheme.accent)
                }
            }
            .jotCard(padding: 15, cornerRadius: 16)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isActive ? JotTheme.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func sourceLabel(_ source: PromptSource) -> String {
        switch source {
        case .external:
            return "Synced"
        case .custom:
            return "Custom"
        case .curated:
            return "Built-In"
        }
    }

    private func resetFilters() {
        searchText = ""
        selectedLanguage = nil
        selectedSource = nil
        selectedCategory = nil
    }

    private func pickRandomPrompt() {
        let pool = filteredPrompts.isEmpty ? model.browseablePrompts : filteredPrompts
        guard let picked = pool.randomElement() else { return }
        model.selectLibraryPrompt(picked)
        onSelectPrompt(picked)
    }
}
