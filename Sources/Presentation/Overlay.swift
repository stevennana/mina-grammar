import AppKit
import SwiftUI
import Domain

private final class OverlayContent<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor public final class Overlay {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    public init() {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
    }
    public var containsMouse: Bool { panel.isVisible && panel.frame.contains(NSEvent.mouseLocation) }
    public func hide() { panel.orderOut(nil); panel.contentView = nil }

    public func badge(mode: WritingMode, at rect: CGRect, click: @escaping () -> Void) {
        show(Button(mode.rawValue, action: click).controlSize(.small).padding(3), at: rect)
    }

    public func card(source: String, mode: WritingMode, at rect: CGRect, output: String?, message: String?,
                     copy: @escaping () -> Void, apply: (() -> Void)?, close: @escaping () -> Void,
                     request: @escaping (WritingMode) -> Void) {
        show(VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("작업", selection: Binding(get: { mode }, set: { request($0) })) {
                    ForEach(WritingMode.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Spacer()
                Button("닫기", action: close).keyboardShortcut(.cancelAction)
            }
            if let output {
                if output == source { Text("수정할 부분이 없습니다.") }
                else {
                    ScrollView { Text(highlight(output, source: source, mode: mode)).frame(maxWidth: .infinity, alignment: .leading) }
                        .frame(maxHeight: 140)
                    HStack {
                        Button("복사", action: copy)
                        if let apply { Button("적용", action: apply) }
                    }
                }
            } else if let message {
                Text(message)
                Button("다시 시도") { request(mode) }
            } else { ProgressView("제안을 가져오는 중…").controlSize(.small) }
        }.padding(14).frame(width: 340), at: rect)
    }

    private func highlight(_ output: String, source: String, mode: WritingMode) -> AttributedString {
        var value = AttributedString(output)
        guard mode != .translate else { return value }
        let original = source.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let spans = output.split(whereSeparator: { $0.isWhitespace })
        let changes = spans.map(String.init).difference(from: original)
        for change in changes.insertions {
            guard case let .insert(offset, _, _) = change else { continue }
            let word = spans[offset]
            if let start = AttributedString.Index(word.startIndex, within: value),
               let end = AttributedString.Index(word.endIndex, within: value) {
                value[start..<end].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return value
    }

    private func show<V: View>(_ view: V, at rect: CGRect) {
        let host = OverlayContent(rootView: view.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9)))
        let size = host.fittingSize
        panel.contentView = host
        panel.setContentSize(size)
        move(to: rect)
        panel.orderFrontRegardless()
    }

    public func move(to rect: CGRect) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) else { hide(); return }
        let size = panel.frame.size
        let frame = screen.visibleFrame
        let x = max(frame.minX, min(rect.maxX, frame.maxX - size.width))
        let y = rect.minY - size.height - 2
        panel.setFrameOrigin(CGPoint(x: x, y: y < frame.minY ? min(rect.maxY + 2, frame.maxY - size.height) : y))
    }
}
