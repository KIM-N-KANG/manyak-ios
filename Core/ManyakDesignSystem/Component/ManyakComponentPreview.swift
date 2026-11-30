#if DEBUG
    import SwiftUI

    /// 공용 컴포넌트 확인용 화면입니다. 버튼, 시트, 알림창, 토스트, 화면 상태와 이미지를 한 화면에서 엽니다.
    /// 출시 빌드에는 들어가지 않습니다.
    public struct ManyakComponentPreview: View {
        private static let sceneImage =
            "https://dev-cdn.manyak.app/scenes/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/"
            + "01-프롤로그1-막차의빈자리_378b6ed5.webp"

        @Environment(\.manyakTheme) private var theme
        @Environment(\.manyakToast) private var toast
        @State private var isSheetPresented = false
        @State private var isOptionsPresented = false
        @State private var isLongSheetPresented = false
        @State private var isAlertPresented = false
        @State private var isLocked = false
        @State private var viewerURL: URL?
        @State private var text = ""

        public init() {}

        public var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.section) {
                    buttons
                    presentations
                    states
                    ManyakCharacterImage(name: nil, imageURL: Self.sceneImage) { viewerURL = $0 }
                    ManyakCharacterImage(name: "차단", imageURL: "https://evil.example/characters/generated/a.png") {
                        viewerURL = $0
                    }
                    TextField("키보드 위 토스트 확인", text: $text)
                        .padding(theme.spacing.controlVertical)
                        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
                }
                .padding(theme.spacing.gutter)
            }
            .background(theme.colors.surface)
            .sheet(isPresented: $isSheetPresented) { sheet }
            .sheet(isPresented: $isOptionsPresented) { options }
            .sheet(isPresented: $isLongSheetPresented) { longSheet }
            .manyakConfirmationAlert(
                "스토리를 삭제할까요?",
                isPresented: $isAlertPresented,
                message: "삭제하면 되돌릴 수 없어요",
                confirmLabel: "삭제",
                isDestructive: true
            ) {
                toast?.show("삭제했어요")
            }
            .manyakImageViewer(url: viewerURL) { viewerURL = nil }
        }

        private var buttons: some View {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ManyakButton("주 버튼", fillsWidth: true) { toast?.show("주 버튼을 눌렀어요") }
                ManyakButton("파괴 버튼", role: .destructive) {}
                ManyakButton("다시 시도", role: .neutral) {}
                ManyakButton("처리 중", isInProgress: true) {}
                ManyakButton("비활성") {}.disabled(true)
                HStack(spacing: theme.spacing.compact) {
                    ManyakTextButton("닫기", tone: .subtle) {}
                    ManyakTextButton("다시 시도") {}
                    ManyakIconButton(
                        .close,
                        accessibilityName: "닫기",
                        size: theme.sizes.controlSmall,
                        scaledLike: theme.typography.bodyMedium
                    ) {}
                    ManyakIconButton(.more, accessibilityName: "더보기", scaledLike: theme.typography.bodyLarge) {}
                }
            }
        }

        private var presentations: some View {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ManyakButton("시트", role: .neutral) { isSheetPresented = true }
                ManyakButton("옵션 시트", role: .neutral) { isOptionsPresented = true }
                ManyakButton("긴 시트", role: .neutral) { isLongSheetPresented = true }
                ManyakButton("확인 알림창", role: .neutral) { isAlertPresented = true }
                ManyakButton("짧은 토스트", role: .neutral) { toast?.show("저장했어요") }
                ManyakButton("긴 토스트", role: .neutral) {
                    toast?.show("네트워크 연결을 확인해주세요. 연결되면 다시 시도할 수 있어요", length: .long)
                }
            }
        }

        private var states: some View {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ManyakSkeleton {
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        ManyakSkeletonBlock().frame(width: 200, height: 16)
                        ManyakSkeletonBlock(shape: theme.shapes.card).frame(height: 80)
                    }
                }
                ManyakLoadFailedView(message: "스토리를 불러오지 못했어요") { toast?.show("다시 불러와요") }
                    .frame(height: 160)
            }
        }

        private var sheet: some View {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                Text("시트 제목")
                    .manyakTextStyle(theme.typography.titleLarge)
                Text("처리 중에는 끌어내리기와 바깥 탭으로 닫지 못해요.")
                ManyakButton("처리 시작", isInProgress: isLocked, fillsWidth: true) {
                    isLocked = true
                    toast?.show("시트 위 토스트")
                    Task {
                        try? await Task.sleep(for: .seconds(10))
                        isLocked = false
                    }
                }
                ManyakSheetCloseButton { isSheetPresented = false }
            }
            .manyakSheetContent(isLocked: isLocked)
        }

        private var options: some View {
            ManyakOptionsSheet(kind: "스토리", title: "0호선") {
                ManyakOptionRow("공유하기", icon: .share) { isOptionsPresented = false }
                ManyakOptionRow("새 채팅 시작", icon: .commentPlus, isInProgress: true) {}
                ManyakOptionRow("신고하기", icon: .alertTriangle) {}
                ManyakOptionRow("삭제하기", icon: .delete, isDestructive: true) {}
            }
            .manyakSheetContent()
        }

        private var longSheet: some View {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ForEach(1..<40) { line in
                    Text("본문 \(line)번째 줄")
                }
                ManyakButton("동의하기", fillsWidth: true) { isLongSheetPresented = false }
            }
            .manyakSheetContent(isDismissible: false)
        }
    }

    #Preview {
        ManyakComponentPreview()
            .manyakImageLoader(ManyakImageLoader())
            .manyakToastOverlay(ManyakToastCenter())
            .manyakTheme()
    }
#endif
