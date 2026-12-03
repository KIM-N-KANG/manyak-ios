import SwiftUI

/// 옵션 시트 항목의 묶음입니다. 이어진 같은 묶음의 항목을 둥근 상자 하나에 담습니다.
public enum ManyakOptionGroup: Hashable, Sendable {
    /// 수정, 공유, 새 채팅 같은 일반 동작
    case standard
    /// 신고, 삭제처럼 되돌리기 어렵거나 다른 사람에게 알리는 동작
    case caution
}

/// 옵션 시트의 항목 하나입니다. 아이콘과 글자는 본문 글자색이고 파괴 항목은 둘 다 textDanger입니다.
/// 비활성 항목은 textDisabled로 그리고 누를 수 없습니다.
public struct ManyakOption<ID: Hashable>: Identifiable {
    public let id: ID
    public let label: String
    public let icon: ManyakIcon
    public let isDestructive: Bool
    public let isDisabled: Bool
    public let group: ManyakOptionGroup

    /// - Parameters:
    ///   - isDisabled: 요청이 진행 중인 항목처럼 지금 누를 수 없으면 `true`입니다.
    ///   - group: 담을 상자입니다. 주지 않으면 파괴 항목은 `caution`, 나머지는 `standard`입니다.
    public init(
        _ id: ID,
        label: String,
        icon: ManyakIcon,
        isDestructive: Bool = false,
        isDisabled: Bool = false,
        group: ManyakOptionGroup? = nil
    ) {
        self.id = id
        self.label = label
        self.icon = icon
        self.isDestructive = isDestructive
        self.isDisabled = isDisabled
        self.group = group ?? (isDestructive ? .caution : .standard)
    }
}

extension Array {
    /// 이어진 같은 묶음끼리 나눕니다. 순서는 그대로입니다.
    func manyakGroupedRuns<Key: Equatable>(by key: (Element) -> Key) -> [[Element]] {
        reduce(into: []) { runs, element in
            if let last = runs.last?.last, key(last) == key(element) {
                runs[runs.count - 1].append(element)
            } else {
                runs.append([element])
            }
        }
    }
}

/// 하나 고르기 시트의 선택지 하나입니다.
public struct ManyakChoice<Value: Hashable>: Identifiable {
    public let value: Value
    public let label: String

    public var id: Value { value }

    public init(_ value: Value, label: String) {
        self.value = value
        self.label = label
    }
}

/// 하나 고르기 시트의 선택지 아래에 두는 동작 행입니다(예: 페르소나 생성하기). 고른 값을 바꾸지 않습니다.
public struct ManyakSheetAction {
    public let label: String
    public let icon: ManyakIcon
    public let action: () -> Void

    public init(_ label: String, icon: ManyakIcon, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.action = action
    }
}

extension View {
    /// 더보기를 누르면 여는 옵션 시트입니다. 공용 시트 막대에 제목과 종류, 닫기 버튼을 두고 안에 아이콘 행을 둡니다.
    /// 행은 묶음(`ManyakOptionGroup`)마다 둥근 상자에 담습니다.
    ///
    /// 항목을 누르면 시트를 닫고, 시트가 다 닫힌 뒤 `onChoose`를 부릅니다. 그래서 고른 항목이 확인 알림창이나
    /// 다른 시트를 띄워도 겹치지 않고, 쓰는 쪽은 열림 상태 하나만 가지면 됩니다. 항목은 `options` 순서대로 그리므로
    /// 파괴 항목은 쓰는 쪽이 맨 아래에 둡니다. 외부 진입이 오면 고른 항목을 버리고 닫습니다.
    ///
    /// - Parameter kind: 제목 아래의 종류 문구입니다(예: "내가 만든 스토리"). 대상이 화면 자체이면 `nil`입니다.
    public func manyakOptionsSheet<ID: Hashable>(
        isPresented: Binding<Bool>,
        kind: String? = nil,
        title: String,
        options: [ManyakOption<ID>],
        onChoose: @escaping (ID) -> Void
    ) -> some View {
        manyakOptionsSheet(
            isPresented: isPresented,
            kind: kind,
            title: title,
            options: options,
            onChoose: onChoose,
            header: { _ in EmptyView() }
        )
    }

    /// 제목과 항목 사이에 머리 내용을 두는 옵션 시트입니다(예: 잔액과 충전 버튼).
    ///
    /// 머리 내용의 버튼은 받은 `choose`로 항목 ID를 고릅니다. 항목 행처럼 시트를 닫고 다 닫힌 뒤 `onChoose`로 옵니다.
    public func manyakOptionsSheet<ID: Hashable, Header: View>(
        isPresented: Binding<Bool>,
        kind: String? = nil,
        title: String,
        options: [ManyakOption<ID>],
        onChoose: @escaping (ID) -> Void,
        @ViewBuilder header: @escaping (_ choose: @escaping (ID) -> Void) -> Header
    ) -> some View {
        modifier(
            OptionsSheetPresenter(
                target: Binding(
                    get: { isPresented.wrappedValue ? SheetToken() : nil },
                    set: { if $0 == nil { isPresented.wrappedValue = false } }
                ),
                kind: { _ in kind },
                title: { _ in title },
                options: { _ in options },
                onChoose: { _, id in onChoose(id) },
                header: { _, choose in header(choose) }
            )
        )
    }

    /// 목록 행처럼 대상마다 여는 옵션 시트입니다. `target`이 있으면 열리고 닫히는 동안에도 그 대상의 제목을 그립니다.
    /// `onChoose`는 위 시트처럼 시트가 다 닫힌 뒤 연 대상과 고른 항목으로 부릅니다.
    public func manyakOptionsSheet<Target: Identifiable, ID: Hashable>(
        for target: Binding<Target?>,
        kind: String? = nil,
        title: @escaping (Target) -> String,
        options: @escaping (Target) -> [ManyakOption<ID>],
        onChoose: @escaping (Target, ID) -> Void
    ) -> some View {
        manyakOptionsSheet(for: target, kind: { _ in kind }, title: title, options: options, onChoose: onChoose)
    }

    /// 대상마다 종류 문구가 다른 옵션 시트입니다(예: 제작 탭의 만들던 스토리와 내가 만든 스토리).
    ///
    /// - Parameter onDismiss: 고른 항목이 없어도 시트가 다 닫힌 뒤 부릅니다. 고른 항목이 있으면 `onChoose` 다음입니다.
    ///   바인딩은 닫기가 시작될 때 비므로, 시트가 화면에 남아 있는 동안 다른 모달을 띄우지 않으려면 이 시점을 씁니다.
    public func manyakOptionsSheet<Target: Identifiable, ID: Hashable>(
        for target: Binding<Target?>,
        kind: @escaping (Target) -> String?,
        title: @escaping (Target) -> String,
        options: @escaping (Target) -> [ManyakOption<ID>],
        onDismiss: @escaping () -> Void = {},
        onChoose: @escaping (Target, ID) -> Void
    ) -> some View {
        modifier(
            OptionsSheetPresenter(
                target: target,
                kind: kind,
                title: title,
                options: options,
                onChoose: onChoose,
                onDismiss: onDismiss,
                header: { _, _ in EmptyView() }
            )
        )
    }

    /// 값 하나를 고르는 시트입니다. 원래 행은 그대로 두고 시트에 선택지를 보이며 지금 값 끝에 체크를 둡니다.
    ///
    /// 선택지를 누르면 바로 `onSelect`를 부르고 시트를 닫습니다. `action` 행은 시트가 다 닫힌 뒤 부릅니다.
    ///
    /// - Parameters:
    ///   - selection: 지금 고른 값입니다. 같은 값의 선택지 끝에 체크를 둡니다.
    ///   - action: 선택지 상자 아래 따로 둔 상자의 동작 행입니다. 고른 값을 바꾸지 않고, 다른 화면이나 시트를 열어도
    ///     겹치지 않게 시트가 다 닫힌 뒤 부릅니다.
    public func manyakChoiceSheet<Value: Hashable>(
        isPresented: Binding<Bool>,
        title: String,
        choices: [ManyakChoice<Value>],
        selection: Value,
        onSelect: @escaping (Value) -> Void,
        action: ManyakSheetAction? = nil
    ) -> some View {
        modifier(
            ChoiceSheetPresenter(
                isPresented: isPresented,
                title: title,
                choices: choices,
                selection: selection,
                onSelect: onSelect,
                action: action
            )
        )
    }
}

private struct SheetToken: Identifiable {
    let id = 0
}

private struct OptionsSheetPresenter<Target: Identifiable, ID: Hashable, Header: View>: ViewModifier {
    @State private var chosen: Chosen?

    @Binding var target: Target?
    let kind: (Target) -> String?
    let title: (Target) -> String
    let options: (Target) -> [ManyakOption<ID>]
    let onChoose: (Target, ID) -> Void
    var onDismiss: () -> Void = {}
    let header: (Target, @escaping (ID) -> Void) -> Header

    private struct Chosen {
        let target: Target
        let id: ID
    }

    func body(content: Content) -> some View {
        content.sheet(item: $target, onDismiss: finish) { target in
            ManyakSheetBody {
                header(target) { id in choose(id, for: target) }
            } rows: {
                let runs = options(target).manyakGroupedRuns(by: \.group)
                ForEach(runs.indices, id: \.self) { index in
                    ManyakGroupedBox {
                        ForEach(runs[index]) { option in
                            ManyakSheetRow(
                                option.label,
                                icon: option.icon,
                                tone: option.isDestructive ? .danger : .standard
                            ) {
                                choose(option.id, for: target)
                            }
                            .disabled(option.isDisabled)
                        }
                    }
                }
            }
            .manyakSheetContent(title: title(target), subtitle: kind(target), balancesTitle: true) { self.target = nil }
        }
        // 외부 진입으로 다른 화면이 쌓이면 고른 항목을 버리고 닫습니다. 보이지 않는 대상에 동작하지 않게 합니다.
        .manyakOnExternalEntry {
            chosen = nil
            target = nil
        }
    }

    private func choose(_ id: ID, for target: Target) {
        chosen = Chosen(target: target, id: id)
        self.target = nil
    }

    private func finish() {
        if let chosen {
            self.chosen = nil
            onChoose(chosen.target, chosen.id)
        }
        onDismiss()
    }
}

private struct ChoiceSheetPresenter<Value: Hashable>: ViewModifier {
    @State private var actionChosen = false

    @Binding var isPresented: Bool
    let title: String
    let choices: [ManyakChoice<Value>]
    let selection: Value
    let onSelect: (Value) -> Void
    let action: ManyakSheetAction?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: finish) {
            ManyakSheetBody {
                ManyakGroupedBox {
                    ForEach(choices) { choice in
                        ManyakSheetRow(
                            choice.label,
                            tone: .standard,
                            isSelected: choice.value == selection
                        ) {
                            onSelect(choice.value)
                            isPresented = false
                        }
                    }
                }
                if let action {
                    ManyakGroupedBox {
                        ManyakSheetRow(action.label, icon: action.icon, tone: .subtle) {
                            actionChosen = true
                            isPresented = false
                        }
                    }
                }
            }
            .manyakSheetContent(title: title, balancesTitle: true) { isPresented = false }
        }
        // 외부 진입으로 다른 화면이 쌓이면 동작 행 선택을 버리고 닫습니다.
        .manyakOnExternalEntry {
            actionChosen = false
            isPresented = false
        }
    }

    private func finish() {
        guard actionChosen else { return }
        actionChosen = false
        action?.action()
    }
}

/// 옵션 시트와 고르기 시트의 내용입니다. 머리 내용(있으면)과 행 상자들 순입니다. 제목, 종류와 닫기 버튼은 공용 시트 막대가
/// 그립니다.
private struct ManyakSheetBody<Header: View, Rows: View>: View {
    @Environment(\.manyakTheme) private var theme

    let header: Header
    let rows: Rows

    init(@ViewBuilder header: () -> Header, @ViewBuilder rows: () -> Rows) {
        self.header = header()
        self.rows = rows()
    }

    init(@ViewBuilder rows: () -> Rows) where Header == EmptyView {
        self.init(header: { EmptyView() }, rows: rows)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            header
            VStack(spacing: theme.spacing.gutter) {
                rows
            }
        }
    }
}

/// 상자 안 시트 행 하나입니다. 왼쪽 아이콘(있으면), 글자, 고른 행이면 끝에 체크입니다. 모두 같은 글자색입니다.
private struct ManyakSheetRow: View {
    enum Tone {
        case standard
        case danger
        case subtle
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let label: String
    private let icon: ManyakIcon?
    private let tone: Tone
    private let isSelected: Bool
    private let action: () -> Void

    init(
        _ label: String,
        icon: ManyakIcon? = nil,
        tone: Tone,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.icon = icon
        self.tone = tone
        self.isSelected = isSelected
        self.action = action
    }

    private var color: Color {
        guard isEnabled else { return theme.colors.textDisabled }
        return switch tone {
        case .standard: theme.colors.text
        case .danger: theme.colors.textDanger
        case .subtle: theme.colors.textSubtle
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.component) {
                if let icon {
                    Image(icon)
                        .resizable()
                        .renderingMode(.template)
                        .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                }
                Text(label)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(ManyakIcon.check)
                        .resizable()
                        .renderingMode(.template)
                        .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                }
            }
            .foregroundStyle(color)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
            .frame(minHeight: theme.sizes.control)
        }
        .buttonStyle(.manyakPressable(Rectangle()))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
