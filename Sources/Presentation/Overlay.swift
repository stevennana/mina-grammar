import Carbon.HIToolbox
import AppKit
import SwiftUI
import Domain
import Application

private final class OverlayContent<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class SuggestionPanel: NSPanel {
    var keyboardNavigation = false
    var acceptTab: (() -> Bool)?
    override var canBecomeKey: Bool { keyboardNavigation }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == UInt16(kVK_Tab), !event.isARepeat,
           event.modifierFlags.intersection([.shift, .control, .option, .command, .function]).isEmpty,
           acceptTab?() == true { return }
        super.sendEvent(event)
    }
}

@MainActor public final class Overlay {
    private let panel = SuggestionPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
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
    public func enableKeyboardNavigation() { panel.keyboardNavigation = true }

    public func hide() {
        panel.acceptTab = nil
        panel.orderOut(nil)
        panel.keyboardNavigation = false
        panel.contentView = nil
    }

    public func badge(mode: WritingMode, at rect: CGRect, click: @escaping () -> Void) {
        show(Button(mode.rawValue, action: click).accessibilityHint("현재 문장의 AI 제안 보기").controlSize(.small).padding(3), at: rect)
    }

    public func card(source: String, mode: WritingMode, styleName: String, at rect: CGRect, output: String?, failure: SuggestionFailure?,
                     incident: DiagnosticEvent?, export: @escaping (DiagnosticScope) -> Void,
                     settingsHint: String, configure: (() -> Void)?,
                     copy: @escaping () -> Void, apply: (() -> Bool)?, editorTabAvailable: Bool, close: @escaping () -> Void,
                     request: @escaping (WritingMode) -> Void) {
        panel.acceptTab = apply
        show(VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("작업", selection: Binding(get: { mode }, set: { request($0) })) {
                    ForEach(WritingMode.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Spacer()
                Button("닫기", action: close).keyboardShortcut(.cancelAction)
                if let output, output != source, apply == nil {
                    Text("C")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .help("복사")
                        .accessibilityIdentifier("available-actions")
                }
            }
            Text("문체 · " + styleName).font(.caption).foregroundStyle(.secondary)
            if let output {
                if output == source { Text("수정할 부분이 없습니다.") }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if mode == .refine {
                                Text("원문").font(.caption).foregroundStyle(.secondary)
                                Text(markChanges(in: source, comparedTo: output, removed: true))
                                Text("제안").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                            }
                            Text(mode == .translate ? AttributedString(output) : markChanges(in: output, comparedTo: source))
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 160)
                    HStack {
                        Button("복사", action: copy)
                        if let apply {
                            Button(editorTabAvailable || panel.keyboardNavigation ? "적용 ⇥" : "적용") { _ = apply() }
                                .accessibilityLabel("적용")
                                .help(editorTabAvailable || panel.keyboardNavigation ? "Tab 키로 현재 문장에 적용" : "현재 문장에 적용")
                                .keyboardShortcut(.return, modifiers: [.command])
                        }
                    }
                }
            } else if let failure {
                Text(failure.message)
                if let incident { IncidentDetails(event: incident) { export(.operation(incident.operationID)) } }
                switch failure.recovery {
                case .settings:
                    Text(settingsHint).font(.caption)
                    if let configure { Button("연결 설정", action: configure) }
                case .retry(let date):
                    if let date, date > Date() {
                        TimelineView(.periodic(from: .now, by: 1)) { clock in
                            VStack(alignment: .leading) {
                                Text("재시도 가능 시각 " + date.formatted(date: .abbreviated, time: .standard)).font(.caption)
                                Button("다시 시도") { request(mode) }.disabled(clock.date < date)
                            }
                        }
                    } else { Button("다시 시도") { request(mode) } }
                case .close: EmptyView()
                }
            } else { ProgressView("제안을 가져오는 중…").controlSize(.small) }
        }.padding(14).frame(width: 340), at: rect)
        if NSWorkspace.shared.isVoiceOverEnabled {
            let announcement = failure?.message ?? (output == nil ? "제안을 가져오는 중" : "제안이 준비됐습니다")
            NSAccessibility.post(element: panel, notification: .announcementRequested,
                                 userInfo: [.announcement: announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    private func markChanges(in output: String, comparedTo source: String, removed: Bool = false) -> AttributedString {
        var value = AttributedString(output)
        let original = source.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let spans = output.split(whereSeparator: { $0.isWhitespace })
        let changes = spans.map(String.init).difference(from: original)
        for change in changes.insertions {
            guard case let .insert(offset, _, _) = change else { continue }
            let word = spans[offset]
            if let start = AttributedString.Index(word.startIndex, within: value),
               let end = AttributedString.Index(word.endIndex, within: value) {
                value[start..<end].inlinePresentationIntent = removed ? .strikethrough : .stronglyEmphasized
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
        if panel.keyboardNavigation {
            panel.makeKey()
            panel.selectNextKeyView(nil)
        }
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
