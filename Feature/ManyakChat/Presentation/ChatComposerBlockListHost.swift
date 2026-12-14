import SwiftUI

/// 하단 막대 밖에 겹쳐 그릴 칸 목록과 그 자리, 그리고 입력 영역 전체의 자리입니다.
struct ChatBlockListSlot {
    let bounds: Anchor<CGRect>
    let list: AnyView
    var composer: Anchor<CGRect>?
}

struct ChatBlockListSlotKey: PreferenceKey {
    static var defaultValue: ChatBlockListSlot? { nil }

    static func reduce(value: inout ChatBlockListSlot?, nextValue: () -> ChatBlockListSlot?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// 입력 영역의 칸 목록을 상자 안 자리 위에 겹쳐 그립니다. 입력 영역을 담은 하단 막대를 붙인 뷰에 붙입니다.
    ///
    /// 입력 영역이 나타날 때 자리는 입력 영역의 움직임은 담지만 페이드는 담지 않으므로 목록에는 페이드만 줍니다. 사라질 때는
    /// 입력 영역이 막대에서 빠지는 순간 자리도 사라지므로, 입력 영역과 같은 크기의 틀에 넣은 목록을 마지막 자리에서 입력 영역과
    /// 같은 전환(`removal`)과 애니메이션으로 내려보냅니다.
    func chatComposerBlockListHost(
        isComposerShown: Bool,
        removal: AnyTransition,
        animation: Animation
    ) -> some View {
        overlayPreferenceValue(ChatBlockListSlotKey.self, alignment: .topLeading) { slot in
            GeometryReader { proxy in
                if let slot, let composer = slot.composer {
                    let box = proxy[composer]
                    let rect = proxy[slot.bounds]
                    slot.list
                        .frame(width: rect.width)
                        .offset(x: rect.minX - box.minX, y: rect.minY - box.minY)
                        .frame(width: box.width, height: box.height, alignment: .topLeading)
                        .offset(x: box.minX, y: box.minY)
                        .transition(.asymmetric(insertion: .opacity, removal: removal))
                }
            }
            .animation(animation, value: isComposerShown)
        }
    }
}
