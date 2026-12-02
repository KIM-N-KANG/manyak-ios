import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 페르소나 관리 목록입니다. 응답 순서로 이름과 특징 요약을 두고, 행을 누르면 펼치며 옵션 시트에서 수정과 삭제를 합니다.
///
/// 더보기는 옵션 시트, 길게 누르기는 같은 항목의 컨텍스트 메뉴이고 행을 왼쪽으로 밀면 삭제하기가 나옵니다.
/// 추가와 수정은 `onNavigate`로 경로만 넘깁니다. 목록은 들어올 때마다 다시 읽습니다.
public struct PersonaListScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: PersonaListStore
    /// 펼친 행입니다. 화면 상태라 Store에 두지 않습니다.
    @State private var expanded: Set<String> = []
    /// 옵션 시트를 연 페르소나입니다.
    @State private var optionsTarget: Persona?
    private let onNavigate: (Route) -> Void

    public init(store: PersonaListStore, onNavigate: @escaping (Route) -> Void) {
        _store = State(wrappedValue: store)
        self.onNavigate = onNavigate
    }

    public var body: some View {
        PersonaListContentView(
            state: store.state,
            expanded: expanded,
            onToggle: { id in
                if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
            },
            onOptions: { optionsTarget = $0 },
            onEdit: { store.send(.edit($0)) },
            onDelete: { store.send(.requestDelete($0)) },
            onAdd: { store.send(.add) },
            onRetry: { store.send(.retry) }
        )
        // 고른 항목은 시트가 다 닫힌 뒤 처리하므로 삭제 확인 알림창과 겹치지 않습니다.
        .manyakOptionsSheet(
            for: $optionsTarget,
            kind: MyText.personaOptionsKind,
            title: \.name,
            options: { _ in
                [
                    ManyakOption(PersonaOption.edit, label: MyText.personaEditAction, icon: .edit),
                    ManyakOption(
                        PersonaOption.delete,
                        label: MyText.personaDeleteAction,
                        icon: .delete,
                        isDestructive: true
                    ),
                ]
            },
            onChoose: { persona, option in
                switch option {
                case .edit: store.send(.edit(persona))
                case .delete: store.send(.requestDelete(persona))
                }
            }
        )
        .navigationTitle(MyText.personaManage)
        .navigationBarTitleDisplayMode(.inline)
        .manyakConfirmationAlert(
            MyText.personaDeleteTitle,
            isPresented: Binding(
                get: { store.state.deleteTarget != nil && !store.state.isDeleting },
                set: { if !$0 { store.send(.cancelDelete) } }
            ),
            message: MyText.personaDeleteDescription,
            confirmLabel: MyText.personaDeleteAction,
            isDestructive: true,
            onConfirm: { store.state.deleteTarget.map { store.send(.confirmDelete($0)) } }
        )
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .open(let route): onNavigate(route)
                case .limitReached: toast?.show(MyText.personaLimitReached, length: .short)
                case .deleted: toast?.show(MyText.personaDeleted, length: .short)
                case .deleteFailed: toast?.show(MyText.personaDeleteFailed, length: .short)
                }
            }
        }
    }
}

/// 상태만으로 그리는 목록 본문입니다.
struct PersonaListContentView: View {
    @Environment(\.manyakTheme) private var theme

    let state: PersonaListState
    let expanded: Set<String>
    let onToggle: (String) -> Void
    let onOptions: (Persona) -> Void
    let onEdit: (Persona) -> Void
    let onDelete: (Persona) -> Void
    let onAdd: () -> Void
    let onRetry: () -> Void

    var body: some View {
        Group {
            switch state.content {
            case .loading:
                ManyakProgressView()
                    .accessibilityLabel(MyText.personaListLoading)
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ManyakLoadFailedView(message: MyText.personaListLoadFailed, retryTitle: MyText.retry, onRetry: onRetry)
            case .empty:
                ManyakContentUnavailableView(MyText.personaListEmpty) {
                    PersonaAddButton(action: onAdd)
                }
            case .list(let personas):
                // 밀어서 삭제를 쓰려고 시스템 목록에 올리고 구분선, 행 여백과 바탕은 지우고 이전 행 모양을 그대로 둡니다.
                List {
                    ForEach(personas) { persona in
                        PersonaRow(
                            persona: persona,
                            isExpanded: expanded.contains(persona.id),
                            onToggle: { onToggle(persona.id) },
                            onOptions: { onOptions(persona) },
                            onEdit: { onEdit(persona) },
                            onDelete: { onDelete(persona) }
                        )
                        // 삭제 요청 중에는 다른 행의 수정과 삭제를 막습니다.
                        .disabled(state.isDeleting)
                        .plainListRow(theme)
                        // 확인창을 거치므로 끝까지 밀어 바로 지우지 않습니다. 파괴 역할을 주면 확인 전에 행이 사라져 보입니다.
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                onDelete(persona)
                            } label: {
                                Label {
                                    Text(MyText.personaDeleteAction)
                                } icon: {
                                    Image(ManyakIcon.delete)
                                }
                            }
                            .tint(theme.colors.backgroundDangerBold)
                        }
                    }
                    PersonaAddButton(action: onAdd)
                        .padding(.horizontal, theme.spacing.gutter)
                        .padding(.top, theme.spacing.section)
                        .padding(.bottom, theme.spacing.screenBottom)
                        .plainListRow(theme)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }
}

extension View {
    /// 시스템 목록의 행 여백, 구분선과 바탕을 지워 목록 밖에서 그리던 모양을 그대로 둡니다.
    fileprivate func plainListRow(_ theme: ManyakTheme) -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(theme.colors.surface)
    }
}

/// 굵은 이름과 특징 요약 최대 두 줄입니다. 누르면 이름 전체와 특징 원문 전체를 펼칩니다.
/// 오른쪽 더보기는 옵션 시트를 열고 길게 누른 컨텍스트 메뉴는 같은 항목입니다.
private struct PersonaRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let persona: Persona
    let isExpanded: Bool
    let onToggle: () -> Void
    let onOptions: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var profile: PersonaProfile {
        PersonaDescription.parse(persona.description)
    }

    var body: some View {
        HStack(alignment: .top, spacing: theme.spacing.compact) {
            Button(action: onToggle) {
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(persona.name)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(isExpanded ? nil : 1)
                    Text(isExpanded ? profile.feature : PersonaDescription.summary(of: profile.feature))
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .lineLimit(isExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, theme.spacing.component)
                .padding(.leading, theme.spacing.gutter)
                .contentShape(Rectangle())
            }
            .buttonStyle(.manyakPressable(Rectangle()))
            .accessibilityAddTraits(isExpanded ? .isSelected : [])
            Button(action: onOptions) {
                Image(ManyakIcon.more)
                    .resizable()
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLargeStrong)
                    .foregroundStyle(isEnabled ? theme.colors.textSubtle : theme.colors.textDisabled)
                    .frame(minWidth: theme.sizes.controlSmall, minHeight: theme.sizes.controlSmall)
                    // 보이는 틀은 그대로 두고 누르는 영역만 44pt로 넓힙니다.
                    .contentShape(.rect.inset(by: -(theme.sizes.minimumTouchTarget - theme.sizes.controlSmall) / 2))
            }
            // 기본 모양이면 목록이 행의 빈 곳 누르기를 이 버튼으로 보냅니다. 아이콘 자리만 받게 합니다.
            .buttonStyle(.borderless)
            .accessibilityLabel(MyText.personaOptions(persona.name))
            .padding(.top, theme.spacing.compact)
            .padding(.trailing, theme.spacing.compact)
        }
        .background(theme.colors.surface)
        // 길게 누르기는 시스템 컨텍스트 메뉴입니다. 아이콘이 앱 강조색(초록)으로 칠해지지 않게 글자색을 줍니다.
        .contextMenu {
            Button(action: onEdit) {
                Label {
                    Text(MyText.personaEditAction)
                } icon: {
                    Image(ManyakIcon.edit)
                }
            }
            Section {
                Button(role: .destructive, action: onDelete) {
                    Label {
                        Text(MyText.personaDeleteAction)
                    } icon: {
                        Image(ManyakIcon.delete)
                    }
                }
            }
        }
        .tint(theme.colors.text)
    }
}

/// 페르소나 옵션 시트의 항목입니다. 삭제는 확인창을 거칩니다.
private enum PersonaOption {
    case edit
    case delete
}

/// 마지막 행이나 빈 안내 아래 가운데의 "페르소나 추가" 보조 버튼입니다.
private struct PersonaAddButton: View {
    let action: () -> Void

    var body: some View {
        ManyakButton(MyText.personaAdd, icon: .add, role: .neutral, controlSize: .regular, action: action)
            .frame(maxWidth: .infinity)
    }
}
