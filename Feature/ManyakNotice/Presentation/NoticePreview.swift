#if DEBUG
    import Foundation
    import ManyakCommon
    import SwiftUI

    /// 공지 목록과 상세 확인용 화면입니다. 서버 없이 정한 공지를 하위 화면 막대와 함께 띄웁니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 목록과 상세는 `-previewLoadDelay`만큼 늦게 받습니다. 큰 값을 주면 골격에 머뭅니다. `-noticePreviewDetail YES`면
    /// 목록 대신 첫 공지의 상세를 엽니다. 읽음 기록은 기기 기록과 따로 둡니다.
    public struct NoticePreview: View {
        @State private var path = [0]
        private let record = NoticeReadRecord(defaults: UserDefaults(suiteName: "debug-preview-notice") ?? .standard)

        public init() {}

        public var body: some View {
            NavigationStack(path: $path) {
                Color.clear
                    .navigationDestination(for: Int.self) { _ in
                        if UserDefaults.standard.bool(forKey: "noticePreviewDetail") {
                            NoticeDetailScreen(
                                store: NoticeDetailStore(noticeId: "n1", reading: PreviewNotices(), record: record),
                                onBackToList: {}
                            )
                        } else {
                            NoticeListScreen(
                                store: NoticeListStore(reading: PreviewNotices()),
                                record: record,
                                onOpenNotice: { _ in }
                            )
                        }
                    }
            }
        }
    }

    private struct PreviewNotices: NoticeReading {
        private static let notices: [NoticeSummary] = [
            NoticeSummary(id: "n1", title: "서비스 점검 안내", tag: .maintenance, publishedAt: Date()),
            NoticeSummary(id: "n2", title: "새 기능 소개", tag: .update, publishedAt: Date().addingTimeInterval(-86_400)),
            NoticeSummary(id: "n3", title: "연말 이벤트 안내", tag: .event, publishedAt: Date().addingTimeInterval(-172_800)),
            NoticeSummary(
                id: "n4",
                title: "개인정보 처리방침 변경 안내",
                tag: .service,
                publishedAt: Date().addingTimeInterval(-40 * 86_400)
            ),
        ]

        func page(after cursor: String?) async throws(CancellationError) -> DomainResult<NoticePage> {
            try await debugPreviewLoadDelay()
            return .success(NoticePage(items: Self.notices, nextCursor: nil))
        }

        func detail(id: String) async throws(CancellationError) -> DomainResult<NoticeDetail> {
            try await debugPreviewLoadDelay()
            return .success(
                NoticeDetail(
                    id: id,
                    title: "서비스 점검 안내",
                    tag: .maintenance,
                    body: "더 나은 서비스를 위해 점검을 진행해요.\n\n점검 시간\n오전 2시부터 4시까지\n\n"
                        + "점검 중에는 채팅과 스토리 만들기를 쓸 수 없어요. 이용에 불편을 드려 죄송해요.",
                    publishedAt: Date().addingTimeInterval(-2 * 86_400),
                    updatedAt: Date()
                )
            )
        }
    }
#endif
