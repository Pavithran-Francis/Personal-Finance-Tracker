import AppIntents

/// The action a Shortcuts automation runs each time a text arrives from the bank.
struct AddBankText: AppIntent {
    static let title: LocalizedStringResource = "Add Bank Text"
    static let description = IntentDescription("Reads a text from BOC and adds the transaction.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Message", inputConnectionBehavior: .connectToPreviousIntentResult)
    var message: String

    static var parameterSummary: some ParameterSummary { Summary("Add bank text \(\.$message)") }

    func perform() async throws -> some IntentResult {
        try await AppModel.shared.receive(message)
        return .result()
    }
}
