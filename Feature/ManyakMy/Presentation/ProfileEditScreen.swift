import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 프로필 수정 화면입니다. 위쪽 가운데 이미지 버튼, 닉네임 입력, 하단 고정 "저장하기"입니다.
///
/// 미저장 변경이 있거나 저장 중인 동안에는 가장자리 밀기를 끄고 시스템 뒤로 버튼 자리에 같은 모양의 버튼을 둡니다.
/// 그 버튼은 미저장 변경이면 이탈 확인을 띄우고 저장 중이면 아무것도 하지 않습니다. 변경이 없으면 시스템 뒤로 동작을
/// 그대로 씁니다. 저장하거나 나가면 `onClose`로 들어온 화면에 돌아갑니다.
public struct ProfileEditScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: ProfileEditStore
    @State private var screenHeight: CGFloat = 0
    private let onClose: () -> Void

    public init(store: ProfileEditStore, onClose: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onClose = onClose
    }

    public var body: some View {
        let state = store.state
        ProfileEditContent(
            state: state,
            onRetry: { store.send(.retry) },
            onNicknameChange: { store.send(.nicknameChanged($0)) },
            onOpenPresets: { store.send(.openPresetSheet) },
            onSubmit: { store.send(.submit) }
        )
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            screenHeight = $0
        }
        .navigationTitle(MyText.profileEditTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(state.blocksSystemBack)
        .toolbar {
            if state.blocksSystemBack {
                ToolbarItem(placement: .topBarLeading) {
                    // 시스템 내비게이션 바 안의 버튼이라 시스템 뒤로 버튼과 같은 SF Symbols 아이콘을 씁니다.
                    Button {
                        store.send(.back)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel(MyText.back)
                }
            }
        }
        .background(InteractivePopGuard(isBlocked: state.blocksSystemBack))
        .manyakConfirmationAlert(
            MyText.profileEditExitTitle,
            isPresented: Binding(
                get: { store.state.isExitAlertPresented },
                set: { if !$0 { store.send(.dismissExitAlert) } }
            ),
            message: MyText.profileEditExitDescription,
            confirmLabel: MyText.profileEditExitLeave,
            isDestructive: true,
            onConfirm: { store.send(.confirmExit) }
        )
        .sheet(
            isPresented: Binding(
                get: { store.state.isPresetSheetPresented },
                set: { if !$0 { store.send(.dismissPresetSheet) } }
            )
        ) {
            ProfilePresetSheet(
                load: store.state.presetLoad,
                presets: store.state.presets,
                selectedURL: store.state.imageURL,
                maxGridHeight: screenHeight * theme.sizes.presetGridMaxHeightRatio,
                onSelect: { store.send(.selectPreset($0)) },
                onRetry: { store.send(.retryPresets) }
            )
        }
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .close:
                    onClose()
                case .saved:
                    toast?.show(MyText.profileEditSaved, length: .short)
                    onClose()
                case .saveFailed:
                    toast?.show(MyText.profileEditSaveFailed, length: .short)
                }
            }
        }
    }
}

/// 상태만으로 그리는 프로필 수정 본문입니다.
struct ProfileEditContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: ProfileEditState
    let onRetry: () -> Void
    let onNicknameChange: (String) -> Void
    let onOpenPresets: () -> Void
    let onSubmit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch state.load {
            case .loading:
                ProfileEditSkeleton()
                    .frame(maxHeight: .infinity, alignment: .top)
            case .failed:
                ProfileEditLoadFailed(onRetry: onRetry)
            case .ready:
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: theme.spacing.block) {
                            ProfileEditImageButton(
                                thumbnail: state.imageThumbnail,
                                url: state.imageURL,
                                isEnabled: !state.isSubmitting,
                                action: onOpenPresets
                            )
                            MyTextField(
                                label: MyText.nickname,
                                text: state.nickname,
                                counter: MyText.counter(state.nickname.count, NicknameRule.maxLength),
                                message: nicknameMessage,
                                isEnabled: !state.isSubmitting,
                                options: MyTextInput.Options(autocapitalization: .none, autocorrection: .no),
                                limited: NicknameRule.limited,
                                onChange: onNicknameChange,
                                onSubmit: onSubmit
                            )
                            .id(Self.nicknameFieldID)
                        }
                        .padding(.horizontal, theme.spacing.gutter)
                        .padding(.top, theme.spacing.section)
                        .padding(.bottom, theme.spacing.screenBottom)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // 큰 글자에서 키보드가 떠 있으면 오류 문구가 가려지므로 오류가 생기면 입력 칸 끝까지 보이게 합니다.
                    .onChange(of: state.nicknameError) { _, error in
                        guard error != nil else { return }
                        withAnimation { proxy.scrollTo(Self.nicknameFieldID, anchor: .bottom) }
                    }
                }
                ManyakButton(
                    state.isSubmitting ? MyText.profileEditSubmitting : MyText.profileEditSubmit,
                    isInProgress: state.isSubmitting,
                    fillsWidth: true,
                    action: onSubmit
                )
                .disabled(!state.canSave && !state.isSubmitting)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.compact)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private static let nicknameFieldID = "nickname"

    private var nicknameMessage: MyTextField.Message {
        switch state.nicknameError {
        case nil: .hint(MyText.nicknameHint)
        case .tooShort: .error(MyText.nicknameTooShort)
        case .invalidCharacter: .error(MyText.nicknameInvalidCharacter)
        case .taken: .error(MyText.nicknameTaken)
        case .rejected: .error(MyText.nicknameRejected)
        }
    }
}

/// 96pt 원과 오른쪽 아래 연필 배지입니다. 원 전체가 "프로필 이미지 바꾸기" 버튼입니다.
private struct ProfileEditImageButton: View {
    @Environment(\.manyakTheme) private var theme

    let thumbnail: Data?
    let url: URL?
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ProfileImageCircle(thumbnail: thumbnail, url: url, side: theme.sizes.profileEditImage)
                .overlay(alignment: .bottomTrailing) {
                    // textInverse는 두 모양 모두 밝아 다크의 밝은 배지 위에서 보이지 않으므로 배지와 반대로 뒤집히는 바탕색을 씁니다.
                    Image(ManyakIcon.edit)
                        .resizable()
                        .renderingMode(.template)
                        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                        .foregroundStyle(theme.colors.surface)
                        .frame(width: theme.sizes.profileEditBadge, height: theme.sizes.profileEditBadge)
                        .background(theme.colors.text, in: Circle())
                        .overlay {
                            Circle().strokeBorder(theme.colors.surface, lineWidth: theme.sizes.profileEditBadgeBorder)
                        }
                }
        }
        .buttonStyle(.manyakPressedOverlay(Circle()))
        .disabled(!isEnabled)
        .accessibilityLabel(MyText.profileImageButton)
        .frame(maxWidth: .infinity)
    }
}

/// 인라인 썸네일을 먼저 깔고 원본을 받으면 덮는 원형 이미지입니다. 둘 다 없으면 빈 원입니다.
struct ProfileImageCircle: View {
    @Environment(\.manyakTheme) private var theme

    let thumbnail: Data?
    let url: URL?
    let side: CGFloat

    var body: some View {
        ZStack {
            theme.colors.backgroundNeutral
            if let thumbnail, let image = UIImage(data: thumbnail) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            if let url {
                ManyakRemoteImage(url: url)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// 프로필을 받기 전의 골격입니다. 이미지와 입력 자리만 둡니다.
private struct ProfileEditSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(spacing: theme.spacing.block) {
                ManyakSkeletonBlock(shape: Circle())
                    .frame(width: theme.sizes.profileEditImage, height: theme.sizes.profileEditImage)
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    ManyakSkeletonBlock()
                        .frame(width: theme.sizes.control, height: theme.sizes.iconSmall)
                    ManyakSkeletonBlock(shape: theme.shapes.control)
                        .frame(height: theme.sizes.input)
                }
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.section)
        }
    }
}

/// 프로필 조회 실패 자리입니다. 남은 영역 가운데에 안내와 "다시 시도하기"를 둡니다.
private struct ProfileEditLoadFailed: View {
    @Environment(\.manyakTheme) private var theme

    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: theme.spacing.component) {
            Text(MyText.profileLoadFailed)
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.text)
                .multilineTextAlignment(.center)
            ManyakButton(MyText.retry, role: .neutral, action: onRetry)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, theme.spacing.gutter)
    }
}

/// 이 화면이 보이는 동안 내비게이션 스택의 밀어 뒤로가기를 켜고 끕니다.
///
/// SwiftUI는 가장자리 밀기와 iOS 26의 화면 어디서나 미는 뒤로가기를 따로 끄는 방법을 주지 않아 스택의
/// UINavigationController에서 직접 끕니다. 같은 스택의 다른 화면에는 남기지 않도록 사라질 때 다시 켭니다.
struct InteractivePopGuard: UIViewControllerRepresentable {
    let isBlocked: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isBlocked = isBlocked
    }

    final class Controller: UIViewController {
        var isBlocked = false {
            didSet {
                if isVisible { apply(enabled: !isBlocked) }
            }
        }
        private var isVisible = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            isVisible = true
            apply(enabled: !isBlocked)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            isVisible = false
            apply(enabled: true)
        }

        private func apply(enabled: Bool) {
            guard let navigation = navigationController else { return }
            navigation.interactivePopGestureRecognizer?.isEnabled = enabled
            navigation.interactiveContentPopGestureRecognizer?.isEnabled = enabled
        }
    }
}
