import FinanceKit
import FoundationModels
import SwiftUI

/// Questions answered by Apple's model on this iPhone. Nothing is sent anywhere.
struct AskView: View {
    @Environment(AppModel.self) private var model
    @State private var question = ""
    @State private var asked: String?
    @State private var answer = ""
    @State private var unknown: [String] = []
    @State private var isThinking = false

    private let suggestions = ["How am I doing this month?", "Where can I cut back?",
                               "Will I make it to the end of the month?"]

    var body: some View {
        NavigationStack {
            Group {
                switch SystemLanguageModel.default.availability {
                case .available: conversation
                case .unavailable(.appleIntelligenceNotEnabled):
                    unavailable("Turn on Apple Intelligence in the Settings app to use this.")
                case .unavailable(.modelNotReady):
                    unavailable("The model is still downloading. Try again later.")
                case .unavailable:
                    unavailable("This iPhone doesn't support it.")
                }
            }
            .navigationTitle("Ask")
        }
    }

    private func unavailable(_ reason: String) -> some View {
        ContentUnavailableView("Ask needs Apple Intelligence", systemImage: "sparkles",
                               description: Text("\(reason) Everything else works without it."))
    }

    private var conversation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let asked {
                    Card(title: asked) {
                        if isThinking { ProgressView() }
                        if !answer.isEmpty { Text(answer).textSelection(.enabled) }
                        if !unknown.isEmpty {
                            Label("Check this answer. It mentions amounts that aren't in your figures: Rs \(unknown.joined(separator: ", Rs "))",
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.callout).foregroundStyle(Theme.warning)
                        }
                    }
                }
                ForEach(suggestions, id: \.self) { text in
                    Button(text) { ask(text) }.buttonStyle(.bordered).disabled(isThinking)
                }
                DisclosureGroup("Figures used for answers") {
                    Text(model.planner.facts(for: asked ?? "")).font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                }
                Text("Answers are written by Apple's model on this iPhone and can be wrong. The figures are worked out by the app.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            HStack {
                TextField("Can I afford Rs 5,000 shoes?", text: $question)
                    .textFieldStyle(.roundedBorder).submitLabel(.send).onSubmit { ask(question) }
                Button("Ask", systemImage: "arrow.up.circle.fill") { ask(question) }
                    .labelStyle(.iconOnly).font(.title)
                    .disabled(isThinking || question.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(12).background(.bar)
        }
    }

    private func ask(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }
        (asked, question, answer, unknown, isThinking) = (text, "", "", [], true)
        let facts = model.planner.facts(for: text)
        Task {
            defer { isThinking = false }
            do {
                answer = try await Assistant.answer(text, facts: facts)
                unknown = Assistant.unknownAmounts(in: answer, facts: facts)
            } catch {
                answer = "The model couldn't answer that. \(error.localizedDescription)"
            }
        }
    }
}
