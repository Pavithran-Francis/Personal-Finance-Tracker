import FinanceKit
import FoundationModels
import SwiftUI

/// Questions answered by Apple's model on this Mac. Nothing is sent anywhere.
struct AskView: View {
    @Environment(AppModel.self) private var model
    @State private var question = ""
    @State private var asked: String?
    @State private var answer = ""
    @State private var isThinking = false
    @State private var unknown: [String] = []

    private let suggestions = ["How am I doing this month?", "Where can I cut back?",
                               "Will I make it to the end of the month?"]

    var body: some View {
        switch SystemLanguageModel.default.availability {
        case .available: conversation
        case .unavailable(let reason):
            ContentUnavailableView("Ask needs Apple Intelligence", systemImage: "sparkles",
                                   description: Text(advice(reason)))
        }
    }

    private var conversation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Ask about your money").font(.system(.title, design: .rounded, weight: .semibold))
                HStack {
                    TextField("Question", text: $question, prompt: Text("Why am I spending more than last month?"))
                        .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit { ask(question) }
                    Button("Ask") { ask(question) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(isThinking || question.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    ForEach(suggestions, id: \.self) { text in Button(text) { ask(text) } }
                }
                .disabled(isThinking)
                if let asked {
                    Card(title: asked) {
                        if isThinking { ProgressView().controlSize(.small) }
                        Text(answer).textSelection(.enabled).lineSpacing(3)
                        if !unknown.isEmpty {
                            Label("Check this answer. It mentions amounts that aren't in your figures: Rs \(unknown.joined(separator: ", Rs "))",
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warning)
                        }
                    }
                }
                DisclosureGroup("Figures used for answers") {
                    Text(model.planner.facts(for: asked ?? "")).font(.callout).foregroundStyle(.secondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                }
                Text("Answers are written by Apple's model on this Mac and can be wrong. The figures above are worked out by the app.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(24).frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    private func ask(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }
        asked = text
        question = ""
        answer = ""
        unknown = []
        isThinking = true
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

    private func advice(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .appleIntelligenceNotEnabled: "Turn on Apple Intelligence in System Settings to use this page. Everything else works without it."
        case .modelNotReady: "The model is still downloading. Try again later. Everything else works without it."
        default: "This Mac doesn't support it. Everything else works without it."
        }
    }
}
