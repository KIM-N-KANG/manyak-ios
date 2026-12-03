import SwiftUI

/// 목록 행을 밀면 나오는 동작 버튼입니다. `.swipeActions` 안에 둡니다.
/// 칸에는 아이콘만 보이고 이름은 VoiceOver가 읽습니다.
public struct ManyakSwipeActionButton: View {
    private let title: String
    private let icon: ManyakIcon
    private let tint: Color
    private let action: () -> Void

    public init(_ title: String, icon: ManyakIcon, tint: Color, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(icon)
            }
            .labelStyle(.iconOnly)
        }
        .tint(tint)
    }
}
