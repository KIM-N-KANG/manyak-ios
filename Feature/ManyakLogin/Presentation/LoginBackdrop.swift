import ManyakDesignSystem
import SwiftUI

/// 로그인 화면 배경입니다. 그림을 천천히 겹쳐 바꾸고 제목이 놓이는 위쪽과 버튼, 문서 링크가 놓이는 아래쪽은
/// 화면 바탕색으로 덮어 대비를 지킵니다. 동작 줄이기와 앱이 보이지 않는 동안은 멈춥니다.
struct LoginBackdrop: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var current = 0
    @State private var incoming: Int?
    @State private var incomingOpacity: Double = 0

    private static let images = (1...5).map { "bg_login_\($0)" }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                theme.colors.surface
                // 겹치는 동안에도 농도가 같도록 그림마다가 아니라 묶음에 한 번만 불투명도를 겁니다.
                // 나가는 그림은 그대로 두고 들어오는 그림만 덮어 중간에 바탕색이 비치지 않게 합니다.
                ZStack {
                    image(Self.images[current], size: proxy.size)
                    if let incoming {
                        image(Self.images[incoming], size: proxy.size)
                            .opacity(incomingOpacity)
                    }
                }
                .compositingGroup()
                .opacity(imageOpacity)
                scrim
            }
        }
        .accessibilityHidden(true)
        .task(id: isPlaying) {
            guard isPlaying else { return }
            await play()
        }
    }

    // 카카오톡 로그인처럼 앱 밖으로 나간 동안은 돌리지 않습니다.
    private var isPlaying: Bool {
        !reduceMotion && scenePhase == .active
    }

    private func image(_ name: String, size: CGSize) -> some View {
        Image(decorative: name, bundle: .module)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    private var scrim: some View {
        let surface = theme.colors.surface
        return LinearGradient(
            stops: [
                .init(color: surface.opacity(topScrimOpacity), location: 0),
                .init(color: surface.opacity(topScrimOpacity), location: 0.3),
                .init(color: surface.opacity(0), location: 0.42),
                .init(color: surface.opacity(bottomScrimOpacity), location: 0.78),
                .init(color: surface.opacity(bottomScrimOpacity), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func play() async {
        // 전환 도중 멈췄을 수 있어 항상 멈춘 상태에서 다시 시작합니다.
        incoming = nil
        incomingOpacity = 0
        let hold = Duration.milliseconds(theme.motion.loginBackdropHoldMillis)
        let crossfade = Duration.milliseconds(theme.motion.loginBackdropCrossfadeMillis)
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: hold)
                let next = (current + 1) % Self.images.count
                incoming = next
                withAnimation(.linear(duration: Double(theme.motion.loginBackdropCrossfadeMillis) / 1000)) {
                    incomingOpacity = 1
                }
                try await Task.sleep(for: crossfade)
                current = next
                incoming = nil
                incomingOpacity = 0
            } catch {
                // 겹쳐 바꾸던 중에 멈추면 들어오던 그림으로 확정해 돌아왔을 때 이전 그림으로 튀지 않게 합니다.
                if let incoming {
                    current = incoming
                }
                incoming = nil
                incomingOpacity = 0
                return
            }
        }
    }
}

/// 그림 위 본문의 대비를 지키려고 원본보다 크게 낮춘 그림 농도입니다.
private let imageOpacity: Double = 0.4
/// 그림의 가장 밝은 부분 위에서도 제목 아래 보조 문구가 4.5:1을 넘는 위쪽 덮개 농도입니다.
private let topScrimOpacity: Double = 0.5
/// 그림이 가장 밝을 때도 문서 링크가 4.5:1을 넘는 아래쪽 덮개 농도입니다.
private let bottomScrimOpacity: Double = 0.85
