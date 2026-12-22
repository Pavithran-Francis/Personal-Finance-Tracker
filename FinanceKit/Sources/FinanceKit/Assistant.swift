import FoundationModels

/// Asks Apple's on-device model to explain figures the app has already worked out.
public enum Assistant {
    static let instructions = """
        You help one person understand their own money. Amounts are in Sri Lankan rupees (Rs).
        Answer in two or three short, plain sentences. Start with the direct answer.
        If there is a verdict that fits the question, your answer must agree with it and give its reason.
        For advice on cutting back, name budgets that are overspent or heading over first, then the
        largest spending that isn't rent or bills. Don't list every figure.
        Use only the figures you are given and copy them exactly. Never calculate new numbers.
        If the figures don't answer the question, say so. Be kind, honest and practical.
        """

    public static func answer(_ question: String, facts: String) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        return try await session.respond(to: "Figures:\n\(facts)\n\nQuestion: \(question)",
                                         options: GenerationOptions(temperature: 0.2)).content
    }

    /// Rupee amounts in an answer that are not among the facts, so the app can warn about them.
    public static func unknownAmounts(in answer: String, facts: String) -> [String] {
        func amounts(_ text: String) -> [String] {
            text.matches(of: /Rs\.?\s*(\d[\d,]*(?:\.\d+)?)/).map { String($0.1) }
        }
        func whole(_ amount: String) -> Substring {
            amount.replacing(",", with: "").prefix { $0 != "." }
        }
        let known = Set(amounts(facts).map(whole))
        return amounts(answer).filter { !known.contains(whole($0)) }
    }
}
