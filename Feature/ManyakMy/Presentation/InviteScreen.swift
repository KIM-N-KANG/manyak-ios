import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 친구 초대 화면입니다. 보상 안내, 내 코드와 이번 달 보상 횟수, 복사와 공유, 받은 코드 등록과 이용 안내 순서입니다.
public struct InviteScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: InviteStore
    @State private var shareItem: InviteShareContent?

    public init(store: InviteStore) {
        _store = State(wrappedValue: store)
    }

    public var body: some View {
        InviteContent(
            state: store.state,
            onRetry: { store.send(.retry) },
            onCopy: { store.send(.copyTapped) },
            onShare: { store.send(.shareTapped) },
            onCodeChange: { store.send(.codeChanged($0)) },
            onSubmit: { store.send(.submitCode) }
        )
        .navigationTitle(MyText.invite)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareItem) { content in
            InviteShareSheet(content: content)
                .presentationDetents([.medium, .large])
        }
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .copy(let code):
                    UIPasteboard.general.string = code
                    // 시스템이 붙여 넣기 알림을 보이지 않으므로 복사 결과를 알립니다.
                    toast?.show(MyText.inviteCodeCopied, length: .short)
                case .share(let content):
                    shareItem = content
                case .redeemed(let amount):
                    // 제출자가 이번 달 상한이면 서버가 0을 주므로 Android처럼 정책 보상액으로 알립니다.
                    toast?.show(
                        MyText.inviteRedeemed(CreditText.amount(store.state.inviteReward ?? amount)),
                        length: .short
                    )
                }
            }
        }
    }
}

extension InviteShareContent: Identifiable {
    public var id: String {
        message
    }
}

/// 시스템 공유 시트입니다. 제목은 메일 같은 앱의 제목 칸에 들어갑니다.
private struct InviteShareSheet: UIViewControllerRepresentable {
    let content: InviteShareContent

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [InviteShareItem(content: content)], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// 공유 문구와 메일 같은 앱의 제목 칸 값을 공개 API로 넘깁니다.
private final class InviteShareItem: NSObject, UIActivityItemSource {
    let content: InviteShareContent

    init(content: InviteShareContent) {
        self.content = content
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
        content.message
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        content.message
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        content.subject
    }
}
