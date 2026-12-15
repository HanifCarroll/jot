import JotCore
import SwiftUI

struct WatchPromptsView: View {
    @Bindable var sender: WatchSyncSender
    let activePromptID: String?
    var onSelectPrompt: (PromptItem) -> Void

    @State private var selectedLanguage: PromptLanguage? = nil
    @State private var selectedCategory: String? = nil

    private var availableCategories: [String] {
        Array(Set(sender.browseablePrompts.map { $0.category.lowercased() })).sorted()
    }

    private var hasMultipleLanguages: Bool {
        Set(sender.browseablePrompts.map(\.language)).count > 1
    }

    private var filteredPrompts: [PromptItem] {
        sender.browseablePrompts.filter { item in
            if let selectedLanguage, item.language != selectedLanguage {
                return false
            }
            if let selectedCategory, item.category.lowercased() != selectedCategory {
                return false
            }
            return true
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if hasMultipleLanguages || !availableCategories.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            watchFilterPill("All", isSelected: selectedLanguage == nil && selectedCategory == nil) {
                                selectedLanguage = nil
                                selectedCategory = nil
                            }

                            if hasMultipleLanguages {
                                ForEach(PromptLanguage.allCases, id: \.self) { lang in
                                    watchFilterPill(lang.displayLabel, isSelected: selectedLanguage == lang) {
                                        selectedLanguage = (selectedLanguage == lang) ? nil : lang
                                    }
                                }
                            }

                            ForEach(availableCategories, id: \.self) { category in
                                watchFilterPill(category.capitalized, isSelected: selectedCategory == category) {
                                    selectedCategory = (selectedCategory == category) ? nil : category
                                }
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                }

                if filteredPrompts.isEmpty {
                    VStack(spacing: 6) {
                        Text("No matching prompts")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Reset Filters") {
                            selectedLanguage = nil
                            selectedCategory = nil
                        }
                        .font(.caption2)
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                } else {
                    ForEach(filteredPrompts) { item in
                        let isSelected = activePromptID == item.id
                        Button {
                            onSelectPrompt(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Text(item.language.displayLabel)
                                        .font(.system(size: 10, weight: .semibold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.22), in: Capsule())
                                        .foregroundStyle(Color.accentColor)

                                    Text(item.category.capitalized)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.green)
                                    }
                                }

                                Text(item.text)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(9)
                            .background(
                                isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.18),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .navigationTitle("Prompts")
    }

    private func watchFilterPill(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    isSelected ? Color.accentColor : Color.secondary.opacity(0.22),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}
