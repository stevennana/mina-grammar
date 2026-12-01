import Foundation
import Domain

public protocol SuggestionProvider {
    func suggest(_ text: String, mode: WritingMode) async throws -> String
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

    public func start(_ text: String, mode: WritingMode, provider: SuggestionProvider,
                      completion: @escaping (Result<String, Error>) -> Void) {
        cancel()
        let id = generation
        request = Task {
            let result: Result<String, Error>
            do { result = .success(try await provider.suggest(text, mode: mode)) }
            catch { result = .failure(error) }
            guard id == generation else { return }
            completion(result)
        }
    }
}
