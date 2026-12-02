import SwiftUI
import Domain

@MainActor public final class SelectionPreviewState: ObservableObject {
    @Published public var draft: SelectionDraft?
    @Published public var document: SelectionDocument?
    public func update(_ draft: SelectionDraft) {
        self.draft = draft
        result = nil
        document = nil
        message = ""
    }
    @Published public var result: [String]?
    @Published public var busy = false
    @Published public var insertAvailable = false
    @Published public var message = ""
    public init() {}
}

public struct SelectionPreview: View {
    @ObservedObject var state: SelectionPreviewState
    let paste: () -> Void
    let pasteText: () -> String?
    let request: (WritingMode) -> Void
    let copy: () -> Void
    let insert: () -> Void
    let close: () -> Void
    public init(state: SelectionPreviewState, paste: @escaping () -> Void, pasteText: @escaping () -> String?, request: @escaping (WritingMode) -> Void,
                copy: @escaping () -> Void, insert: @escaping () -> Void, close: @escaping () -> Void) {
        self.state = state; self.paste = paste; self.pasteText = pasteText; self.request = request
        self.copy = copy; self.insert = insert; self.close = close
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let draft = state.draft {
                Text("Draft").font(.headline)
                SelectionDraftEditor(state: state, pasteText: pasteText)
                    .frame(minHeight: 90, maxHeight: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(nsColor: .separatorColor)).allowsHitTesting(false))
                if let doc = state.document, let result = state.result {
                    textArea("Suggestion", document: doc, result: result)
                } else {
                    Text("Edit the text before sending. Recognized code and objects stay on this Mac.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if state.result == nil {
                    HStack {
                        ForEach(WritingMode.allCases, id: \.self) { mode in Button(mode.rawValue) { request(mode) } }
                        if state.busy { ProgressView().controlSize(.small) }
                    }.disabled(state.busy || !draft.parts.indices.contains { draft.writable($0) && !draft.parts[$0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                } else {
                    HStack {
                        Button("Copy", action: copy)
                        if state.insertAvailable { Button("Insert", action: insert) }
                    }.disabled(state.busy)
                }
            } else {
                Text("Select text in the source app and copy it, then paste it here to review.")
                Button("Paste selection", action: paste)
                Spacer()
            }
            if !state.message.isEmpty { Text(state.message).foregroundStyle(.secondary) }
            HStack { Spacer(); Button("Close", action: close).keyboardShortcut(.cancelAction) }
        }.padding().frame(minWidth: 440, minHeight: 350)
    }

    private func textArea(_ label: String, document: SelectionDocument, result: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.headline)
            SelectionTextArea(label: label, document: document, result: result)
                .frame(minHeight: 68, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(nsColor: .separatorColor)).allowsHitTesting(false))
        }
    }
}
