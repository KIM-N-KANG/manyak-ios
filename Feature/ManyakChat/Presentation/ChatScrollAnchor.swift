import SwiftUI

/// 대화 끝에 까는 빈 공간입니다. 새 턴을 보내면 사용자 입력이 대화 영역 맨 위에 붙도록 한 화면만큼 깔고,
/// 응답이 자라는 만큼 줄여 대화 전체 높이를 지킵니다. 그래서 응답이 붙어도 읽던 위치가 아래로 끌려가지 않습니다.
///
/// 생성이 끝나면 더 늘리지 않고 화면 밖으로 나간 부분만 걷어 보던 본문이 움직이지 않게 합니다.
/// 화면은 이 높이와 대화 끝 기본 여백 가운데 큰 쪽을 그립니다.
struct ChatAnchorPad: Equatable {
    private(set) var height: CGFloat = 0
    /// 맨 위에 붙인 진행 항목입니다. 생성이 끝나면 없습니다.
    private(set) var anchoredItem: String?

    /// 생성이 시작됐습니다. 앵커 항목부터 끝까지의 높이를 아직 재지 못했으면 0으로 넘겨 한 화면을 통째로 깝니다.
    mutating func anchor(_ item: String, visibleHeight: CGFloat, tailHeight: CGFloat) {
        anchoredItem = item
        fit(visibleHeight: visibleHeight, tailHeight: tailHeight)
    }

    /// 보이는 높이나 앵커 항목부터 끝까지의 높이가 바뀌었습니다. 둘을 더해 한 화면이 되게 맞춥니다.
    mutating func fit(visibleHeight: CGFloat, tailHeight: CGFloat) {
        guard anchoredItem != nil else { return }
        height = max(0, visibleHeight - tailHeight)
    }

    /// 생성이 끝났습니다. 응답이 남았으면 깔아 둔 높이는 그대로 두고 화면 밖으로 나갈 때 걷습니다.
    /// 실패나 거절로 응답 없이 끝났으면 받칠 본문이 없어 바로 걷습니다.
    mutating func release(keepsSpace: Bool) {
        anchoredItem = nil
        if !keepsSpace { height = 0 }
    }

    /// 화면에 보이는 빈 공간 높이로 줄입니다. 앵커 중에는 줄이지 않고, 늘리지도 않습니다.
    mutating func reclaim(visiblePadHeight: CGFloat) {
        guard anchoredItem == nil else { return }
        height = max(0, min(height, visiblePadHeight))
    }
}

/// 대화 스크롤의 한 순간입니다. 좌표는 내용 맨 위가 0인 내용 좌표이고 위아래 여백(헤더, 입력 영역, 키보드)은 따로 둡니다.
struct ChatScrollFrame: Equatable {
    /// 스크롤 위치입니다. 맨 위에서 위 여백만큼 음수입니다.
    var offsetY: CGFloat
    /// 헤더와 입력 영역 사이에 대화가 보이는 높이입니다. 위아래 여백을 이미 뺀 값입니다.
    var visibleHeight: CGFloat
    var contentHeight: CGFloat
    var topInset: CGFloat

    init(offsetY: CGFloat, visibleHeight: CGFloat, contentHeight: CGFloat, topInset: CGFloat) {
        self.offsetY = offsetY
        self.visibleHeight = visibleHeight
        self.contentHeight = contentHeight
        self.topInset = topInset
    }

    init(_ geometry: ScrollGeometry) {
        self.init(
            offsetY: geometry.contentOffset.y,
            visibleHeight: geometry.containerSize.height,
            contentHeight: geometry.contentSize.height,
            topInset: geometry.contentInsets.top
        )
    }

    /// 보이는 영역 아래 끝의 내용 좌표입니다.
    private var visibleBottom: CGFloat {
        offsetY + topInset + visibleHeight
    }

    /// 가장 아래로 내린 위치입니다. 내용이 보이는 높이보다 짧으면 맨 위입니다.
    private var maxOffsetY: CGFloat {
        max(-topInset, contentHeight - visibleHeight - topInset)
    }

    /// 보이는 영역 아래에 빈 공간이 아닌 내용이 남았는지입니다. 맨 아래로 이동 버튼을 보입니다. 반올림 차이는 끝으로 봅니다.
    func hasContentBelow(pad: CGFloat) -> Bool {
        contentHeight - pad - visibleBottom > 1
    }

    /// 끝 빈 공간 바로 위(마지막 항목 아래 끝)를 보이는 영역 아래 끝에 두는 위치입니다. 내용이 짧으면 맨 위입니다.
    ///
    /// `ScrollPosition.scrollTo(y:)`에 넘길 값이라 위 여백을 빼지 않은 좌표입니다.
    func scrollYAtEnd(pad: CGFloat) -> CGFloat {
        max(0, contentHeight - pad - visibleHeight)
    }

    /// 내용 끝의 빈 공간 가운데 지금 보이는 높이입니다.
    func visiblePadHeight(pad: CGFloat) -> CGFloat {
        max(0, visibleBottom - (contentHeight - pad))
    }

    /// 보이는 높이가 바뀐 뒤에도 보이는 영역 아래 끝의 줄을 그대로 두는 위치입니다.
    /// 키보드나 입력 영역이 올라와 가린 만큼 내리고, 내려가면 그만큼 올립니다.
    ///
    /// `ScrollPosition.scrollTo(y:)`에 넘길 값이라 위 여백을 빼지 않은 좌표(보이는 영역 맨 위의 내용 좌표)입니다.
    func scrollYKeepingBottom(after previous: ChatScrollFrame) -> CGFloat {
        let offset = min(max(previous.visibleBottom - topInset - visibleHeight, -topInset), maxOffsetY)
        return offset + topInset
    }
}

extension ChatRoomState {
    /// 대화 영역 맨 위에 붙일 진행 항목입니다. 생성과 이어받기 중에만 있고, 재생성은 사용자 입력을 둔 그 턴입니다.
    var anchorItemId: String? {
        // 토큰마다 불리므로 대화 목록을 다시 만들지 않고 `transcript`와 같은 규칙으로 ID만 고릅니다.
        guard let generation else { return nil }
        if case .regenerate(let id) = generation.kind, let turn = detail?.turns.first(where: { $0.id == id }) {
            return ChatTranscriptItem.regenerating(turn, generation).id
        }
        return ChatTranscriptItem.generation(generation).id
    }

    /// 대화 영역이 맨 위에 붙일 생성입니다. 같은 항목이라도 새로 시작한 생성이면 다른 값입니다.
    var transcriptAnchor: ChatTranscriptAnchor? {
        anchorItemId.map { ChatTranscriptAnchor(item: $0, serial: generationSerial) }
    }
}

/// 대화 영역이 맨 위에 붙일 진행 항목과 그 생성의 순번입니다.
struct ChatTranscriptAnchor: Equatable {
    let item: String
    let serial: Int
}
