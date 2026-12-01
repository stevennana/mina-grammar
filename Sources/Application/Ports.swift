import Foundation
import Domain

public protocol SuggestionProvider {
    func suggest(_ request: SuggestionRequest) async throws -> String
}

public extension SuggestionProvider {
    func suggest(_ text: String, mode: WritingMode) async throws -> String {
        try await suggest(SuggestionRequest(text: text, mode: mode))
    }
}

@MainActor public final class SuggestionSession {
    private var request: Task<Void, Never>?
    private var generation = UUID()

    public init() {}
    public func cancel() {
        generation = UUID()
        request?.cancel()
        request = nil
    }

    public func start(_ text: String, mode: WritingMode, style: StyleProfile = .original, provider: SuggestionProvider,
                      completion: @escaping (Result<String, Error>) -> Void) {
        cancel()
        let id = generation
        request = Task {
            guard id == generation else { return }
            EditorTestEvent.request.emit()
            let result: Result<String, Error>
            do { result = .success(try await provider.suggest(SuggestionRequest(text: text, mode: mode, style: style))) }
            catch { result = .failure(error) }
            guard id == generation else { return }
            completion(result)
        }
    }
}
