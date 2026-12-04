import SwiftUI

extension View {
    /// 마이, 알림 설정, 오픈소스 고지처럼 설정 앱 모양의 묶음 목록입니다.
    ///
    /// `List`(insetGrouped)에 묶음 바탕(surfaceGrouped)을 깔고 행은 `manyakGroupedRow()`로 묶음 행 바탕을 둡니다.
    /// 구분선, 섹션 간격은 시스템 목록이 주고 행 눌림은 `manyakPressable`이 줍니다.
    public func manyakGroupedList() -> some View {
        modifier(GroupedList())
    }

    /// 묶음 목록의 행 하나입니다. 바탕만 묶음 행 색으로 바꾸고 여백과 구분선은 시스템 목록 그대로입니다.
    /// 누를 수 있는 행은 버튼에 `.buttonStyle(.manyakPressable(Rectangle()))`를 주면 누르는 동안 행 전체가 어두워집니다.
    public func manyakGroupedRow() -> some View {
        modifier(GroupedRow())
    }

    /// 묶음 목록 안에서 묶음 없이 바탕 위에 그대로 놓는 행입니다(프로필 머리, 푸터). 안쪽 여백은 내용이 직접 둡니다.
    public func manyakGroupedBareRow() -> some View {
        modifier(GroupedBareRow())
    }
}

private struct GroupedList: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakIsSheetContent) private var isSheetContent

    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            // 시트 안에서는 묶음 바탕을 칠하지 않고 시스템 시트 바탕을 그대로 둡니다.
            .background(isSheetContent ? Color.clear : theme.colors.surfaceGrouped)
    }
}

private struct GroupedRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        // 시스템 묶음 행 여백보다 넉넉히 넓힙니다. 행 밖으로 넘친 영역은 그 행이 받지 않으므로 이웃 행과 겹치지 않습니다.
        content.manyakPressableRowBackground(
            theme.colors.surfaceGroupedRow,
            outset: EdgeInsets(
                top: theme.spacing.section,
                leading: theme.spacing.section,
                bottom: theme.spacing.section,
                trailing: theme.spacing.section
            )
        )
    }
}

private struct GroupedBareRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakIsSheetContent) private var isSheetContent

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets())
            .listRowBackground(isSheetContent ? Color.clear : theme.colors.surfaceGrouped)
            .listRowSeparator(.hidden)
    }
}

/// 묶음 목록의 묶음 하나입니다. 위에 묶음 제목을 두고 행마다 묶음 행 바탕(`manyakGroupedRow()`)을 붙입니다.
/// 마이 탭과 옵션 시트가 같은 묶음을 씁니다.
public struct ManyakGroupedSection<Rows: View>: View {
    @Environment(\.manyakTheme) private var theme

    private let title: String?
    private let rows: Rows
    private let isSingleRow: Bool

    /// - Parameter title: 묶음 제목입니다. `nil`이면 제목 없이 상자만 둡니다(예: 잔액 상자).
    public init(_ title: String?, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.rows = rows()
        isSingleRow = false
    }

    /// 행 하나의 묶음입니다. 행에 바로 붙여 행 안 드롭다운이 행 바탕 상자 아래에 판을 붙이게 합니다.
    /// `ForEach(subviews:)`로 꺼낸 행에는 그 뒤에 붙인 환경 값이 행 안쪽까지 내려가지 않습니다.
    public init(_ title: String?, row: Rows) {
        self.title = title
        self.rows = row
        isSingleRow = true
    }

    public var body: some View {
        Section {
            if isSingleRow {
                rows.manyakGroupedRow()
            } else {
                // 행마다 붙여야 누른 행만 어두워집니다.
                ForEach(subviews: rows) { row in
                    row.manyakGroupedRow()
                }
            }
        } header: {
            if let title {
                ManyakGroupedSectionHeader(title)
            }
        }
    }
}

/// 묶음 목록의 묶음 제목입니다. 묶음 상자 없이 제목만 필요한 묶음(예: 입력칸)의 `Section` 머리글에 씁니다.
public struct ManyakGroupedSectionHeader: View {
    @Environment(\.manyakTheme) private var theme

    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.textSubtle)
            .textCase(nil)
    }
}

/// 묶음 목록의 동작 행입니다. 왼쪽 아이콘과 라벨이고 둘 다 같은 글자색입니다. 여백과 높이는 시스템 목록이 줍니다.
///
/// 마이 메뉴 행과 같은 아이콘 크기, 간격, 글자 스타일이고 구분선은 라벨 시작에서 시작합니다. 파괴 동작은 textDanger,
/// 비활성 행은 textDisabled로 그리고 누를 수 없습니다.
public struct ManyakGroupedActionRow: View {
    public enum Tone: Sendable {
        case standard
        case danger
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let label: String
    private let icon: ManyakIcon
    private let tone: Tone
    private let action: () -> Void

    public init(_ label: String, icon: ManyakIcon, tone: Tone = .standard, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.tone = tone
        self.action = action
    }

    private var color: Color {
        guard isEnabled else { return theme.colors.textDisabled }
        return switch tone {
        case .standard: theme.colors.text
        case .danger: theme.colors.textDanger
        }
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.component) {
                Image(icon)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                Text(label)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // 구분선이 아이콘 아래가 아니라 라벨 시작에서 시작하게 합니다.
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .foregroundStyle(color)
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(Rectangle()))
    }
}
