import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 페르소나 관리 목록입니다. 응답 순서로 이름과 특징 요약을 두고, 행을 누르면 펼치며 옵션에서 수정과 삭제를 합니다.
///
/// 추가와 수정은 `onNavigate`로 경로만 넘깁니다. 목록은 들어올 때마다 다시 읽습니다.
public struct PersonaListScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: PersonaListStore
    /// 펼친 행입니다. 화면 상태라 Store에 두지 않습니다.
    @State private var expanded: Set<String> = []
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
            onOptions: { store.send(.openOptions($0)) },
            onAdd: { store.send(.add) },
            onRetry: { store.send(.retry) }
        )
        .navigationTitle(MyText.personaManage)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(
            item: Binding(
                get: { store.state.optionsTarget },
                set: { if $0 == nil { store.send(.dismissOptions) } }
            )
        ) { persona in
            ManyakOptionsSheet(kind: MyText.personaOptionsKind, title: persona.name) {
                ManyakOptionRow(MyText.personaEditAction, icon: .edit) { store.send(.edit(persona)) }
                ManyakOptionRow(MyText.personaDeleteAction, icon: .delete, isDestructive: true) {
                    store.send(.requestDelete(persona))
                }
            }
            .manyakSheetContent()
        }
        .manyakConfirmationAlert(
            MyText.personaDeleteTitle,
            isPresented: Binding(
                get: { store.state.deleteTarget != nil && !store.state.isDeleting },
                set: { if !$0 { store.send(.cancelDelete) } }
            ),
            message: MyText.personaDeleteDescription,
            cancelLabel: MyText.personaDeleteCancel,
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
                VStack(spacing: theme.spacing.component) {
                    Text(MyText.personaListLoadFailed)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .multilineTextAlignment(.center)
                    ManyakButton(MyText.retry, role: .neutral, action: onRetry)
                }
                .padding(.horizontal, theme.spacing.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .empty:
                ScrollView {
                    VStack(spacing: theme.spacing.section) {
                        Text(MyText.personaListEmpty)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                        PersonaAddButton(action: onAdd)
                    }
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.vertical, theme.spacing.block)
                }
            case .list(let personas):
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(personas) { persona in
                            PersonaRow(
                                persona: persona,
                                isExpanded: expanded.contains(persona.id),
                                onToggle: { onToggle(persona.id) },
                                onOptions: { onOptions(persona) }
                            )
                        }
                        PersonaAddButton(action: onAdd)
                            .padding(.horizontal, theme.spacing.gutter)
                            .padding(.top, theme.spacing.section)
                    }
                    .padding(.bottom, theme.spacing.screenBottom)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }
}

/// 굵은 이름과 특징 요약 최대 두 줄입니다. 누르면 이름 전체와 특징 원문 전체를 펼칩니다.
/// 오른쪽 더보기와 길게 누르기는 같은 옵션 시트를 엽니다.
private struct PersonaRow: View {
    @Environment(\.manyakTheme) private var theme

    let persona: Persona
    let isExpanded: Bool
    let onToggle: () -> Void
    let onOptions: () -> Void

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
            .buttonStyle(.manyakPressedOverlay(Rectangle()))
            .accessibilityAddTraits(isExpanded ? .isSelected : [])
            // 탭의 펼침과 겹치지 않도록 버튼의 탭과 함께 인식하는 길게 누르기로 둡니다.
            .simultaneousGesture(
                LongPressGesture().onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onOptions()
                }
            )
            .accessibilityAction(named: MyText.personaOptions(persona.name), onOptions)
            ManyakIconButton(
                .more,
                accessibilityName: MyText.personaOptions(persona.name),
                size: theme.sizes.controlSmall,
                iconSize: theme.sizes.icon,
                tint: \.textSubtle,
                action: onOptions
            )
            .padding(.top, theme.spacing.compact)
            .padding(.trailing, theme.spacing.compact)
        }
    }
}

/// 마지막 행이나 빈 안내 아래 가운데의 "페르소나 추가" 보조 버튼입니다. 일반 제작의 "인물 추가"와 같은 모양입니다.
private struct PersonaAddButton: View {
    @Environment(\.manyakTheme) private var theme

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.inline) {
                Image(ManyakIcon.add)
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                Text(MyText.personaAdd)
                    .manyakTextStyle(theme.typography.labelLarge)
            }
            .foregroundStyle(theme.colors.text)
            .padding(.horizontal, theme.spacing.component)
            .frame(minHeight: theme.sizes.controlCompact)
            .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.control))
        .frame(maxWidth: .infinity)
    }
}
