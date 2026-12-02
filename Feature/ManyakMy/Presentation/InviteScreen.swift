import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 친구 초대 화면입니다. 보상 안내, 내 코드와 이번 달 보상 횟수, 복사와 공유, 받은 코드 등록과 이용 안내 순서입니다.
public struct InviteScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: InviteStore

    public init(store: InviteStore) {
        _store = State(wrappedValue: store)
    }

    public var body: some View {
        InviteContent(
            state: store.state,
            onRetry: { store.send(.retry) },
            shareContent: store.shareContent,
            onCopy: { store.send(.copyTapped) },
            onShare: { store.send(.shareTapped) },
            onCodeChange: { store.send(.codeChanged($0)) },
            onSubmit: { store.send(.submitCode) }
        )
        .navigationTitle(MyText.invite)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .copy(let code):
                    UIPasteboard.general.string = code
                    // 시스템이 붙여 넣기 알림을 보이지 않으므로 복사 결과를 알립니다.
                    toast?.show(MyText.inviteCodeCopied, length: .short)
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
