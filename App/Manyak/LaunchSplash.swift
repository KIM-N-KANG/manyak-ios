import ManyakDesignSystem
import SwiftUI

/// 콜드 스타트에 한 번 루트 화면 위에 덮는 스플래시입니다.
///
/// 실행 화면과 같은 brand 바탕에서 마스코트 몸 선을 한 획으로 그리고 눈을 한 번 깜빡입니다. 그동안 아래의 루트 화면은 세션과
/// 동의를 확인하고 첫 화면을 그립니다. 첫 화면이 준비되면 겹쳐 사라지고, 준비가 늦으면 다 그린 모습으로 기다립니다. 실행 화면에는
/// 마스코트가 없어 첫 프레임이 실행 화면과 같습니다. 동작 줄이기에서는 그리기와 깜빡임 없이 마스코트가 나타났다가 겹쳐 사라집니다.
struct LaunchSplash: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 아래 루트 화면이 첫 화면을 보일 수 있는지입니다.
    let isReady: Bool
    let onFinished: () -> Void

    @State private var start = Date.now
    @State private var isDrawn = false
    @State private var isLeaving = false

    var body: some View {
        let frames = SplashFrames(motion: theme.motion, reduceMotion: reduceMotion)
        TimelineView(.animation(paused: isDrawn)) { context in
            let frame = frames.frame(at: isDrawn ? frames.drawnMillis : context.date.timeIntervalSince(start) * 1000)
            Canvas { canvas, size in
                let mascot = theme.sizes.splashMascot
                let unit = mascot / MascotDrawing.viewport
                var canvas = canvas
                canvas.opacity = frame.opacity
                MascotDrawing.draw(
                    MascotPose(x: 0, y: 0),
                    in: canvas,
                    feet: CGPoint(
                        x: size.width / 2,
                        y: size.height / 2 + (MascotDrawing.bottom - MascotDrawing.center) * unit
                    ),
                    size: mascot,
                    color: theme.colors.textInverse,
                    eyeOpenness: frame.eyeOpenness,
                    stroke: frame.stroke,
                    eyeOpacity: frame.eyeOpacity
                )
            }
        }
        .ignoresSafeArea()
        .background(theme.colors.brand, ignoresSafeAreaEdges: .all)
        .opacity(isLeaving ? 0 : 1)
        .allowsHitTesting(!isLeaving)
        .accessibilityHidden(true)
        .task {
            let remaining = frames.drawnMillis - Date.now.timeIntervalSince(start) * 1000
            guard (try? await Task.sleep(for: .milliseconds(max(Int(remaining), 0)))) != nil else { return }
            isDrawn = true
        }
        .task(id: isDrawn && isReady) {
            guard isDrawn, isReady else { return }
            withAnimation(.easeOut(duration: Double(theme.motion.splashExitMillis) / 1000)) {
                isLeaving = true
            } completion: {
                onFinished()
            }
        }
    }
}

/// 스플래시 한 프레임의 마스코트입니다.
struct SplashFrame: Equatable {
    var opacity: Double
    var stroke: Double
    var eyeOpacity: Double
    var eyeOpenness: Double
}

/// 스플래시 안무입니다. 시작부터 지난 시간(밀리초)에서 프레임을 계산합니다.
struct SplashFrames {
    let motion: ManyakMotion
    let reduceMotion: Bool

    /// 마스코트를 다 그리고 깜빡임까지 마친 시간입니다. 이 뒤로는 첫 화면이 준비될 때까지 같은 모습입니다.
    var drawnMillis: Double {
        reduceMotion
            ? Double(motion.splashDrawMillis)
            : Double(motion.splashDrawMillis + motion.splashBlinkDelayMillis + motion.splashBlinkMillis)
    }

    func frame(at millis: Double) -> SplashFrame {
        let draw = Double(motion.splashDrawMillis)
        if reduceMotion {
            return SplashFrame(opacity: min(max(millis / draw, 0), 1), stroke: 1, eyeOpacity: 1, eyeOpenness: 1)
        }
        let eyesStart = draw - Double(motion.splashEyesMillis)
        let blinkStart = draw + Double(motion.splashBlinkDelayMillis)
        let blink = min(max((millis - blinkStart) / Double(motion.splashBlinkMillis), 0), 1)
        return SplashFrame(
            opacity: 1,
            stroke: Self.easeInOut(min(max(millis / draw, 0), 1)),
            eyeOpacity: min(max((millis - eyesStart) / Double(motion.splashEyesMillis), 0), 1),
            eyeOpenness: 1 - 0.9 * sin(.pi * blink)
        )
    }

    private static func easeInOut(_ progress: Double) -> Double {
        (1 - cos(.pi * progress)) / 2
    }
}
