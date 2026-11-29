import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 탐색과 검색 결과 그리드의 칸 하나입니다. 위에 각진 3:4 표지, 아래에 검은 글 영역의 제목, 소개와 장르를 둡니다.
///
/// 그리드는 칸 순번으로 자리를 지키므로 새로 섞으면 같은 칸에 다른 스토리가 들어옵니다. 그때 칸 안에서 이전 타일 위에
/// 새 타일을 겹쳐 바꿉니다. 새 타일은 표지 그림을 받은 뒤 나타나고 이전 타일은 새 타일이 다 나타난 뒤에 걷어 빈 칸이
/// 보이지 않습니다. 처음 그리는 칸(첫 표시, 다음 페이지, 상세 복귀)은 바로 보입니다.
struct StoryTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let story: StorySummary
    let position: Int
    let onTap: () -> Void

    @State private var settled: StorySummary?

    var body: some View {
        let base = settled ?? story
        let incoming = (reduceMotion || base.id == story.id) ? nil : story
        Button(action: onTap) {
            ZStack {
                StoryTileLayer(story: reduceMotion ? story : base, entering: false, delayMillis: 0) {}
                    .id(reduceMotion ? story.id : base.id)
                if let incoming {
                    StoryTileLayer(story: incoming, entering: true, delayMillis: Self.waveDelayMillis(position)) {
                        settled = incoming
                    }
                    .id(incoming.id)
                }
            }
        }
        .buttonStyle(.manyakPressedOverlay(Rectangle()))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(story))
        .accessibilityAddTraits(.isButton)
        .onAppear { if settled == nil { settled = story } }
        .onChange(of: reduceMotion) { _, reduced in if reduced { settled = story } }
    }

    static func accessibilityLabel(_ story: StorySummary) -> String {
        story.isOriginal ? "\(story.title), \(ManyakOriginalTag.label)" : story.title
    }

    /// 왼쪽 위 칸부터 대각선 한 칸마다 늦춰 오른쪽 아래로 퍼집니다. 상한이 있어 긴 목록에서도 금방 끝납니다.
    static func waveDelayMillis(_ position: Int) -> Int {
        let row = position / 2
        let column = position % 2
        return min((row + column) * 45, 450)
    }
}

/// 칸 안에 겹치는 타일 한 장입니다.
private struct StoryTileLayer: View {
    @Environment(\.manyakTheme) private var theme

    let story: StorySummary
    let entering: Bool
    let delayMillis: Int
    let onShown: () -> Void

    @State private var progress: Double = 0
    @State private var hasStarted = false

    var body: some View {
        let shown = entering ? progress : 1
        VStack(spacing: 0) {
            StoryTileCover(story: story, onPictureReady: start)
            StoryTileCaption(story: story)
                .padding(.top, -theme.spacing.section)
        }
        .background(theme.colors.imageCaption)
        .opacity(shown)
        .scaleEffect(0.96 + 0.04 * shown)
        .onAppear {
            if story.thumbnailURL == nil { start() }
        }
    }

    private func start() {
        guard entering, !hasStarted else { return }
        hasStarted = true
        // 천천히 멈추는 감속 곡선입니다. 새 표지가 제자리에 내려앉는 느낌을 줍니다.
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.42).delay(Double(delayMillis) / 1000)) {
            progress = 1
        } completion: {
            onShown()
        }
    }
}

/// 각진 3:4 표지와 아래 절반의 덮개, 왼쪽 위 ORIGINAL 태그입니다.
private struct StoryTileCover: View {
    @Environment(\.manyakTheme) private var theme

    let story: StorySummary
    let onPictureReady: () -> Void

    var body: some View {
        Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let url = story.thumbnailURL.flatMap(URL.init(string:)) {
                    ManyakRemoteImage(
                        url: url,
                        onLoad: { _ in onPictureReady() },
                        onFailure: onPictureReady
                    )
                } else {
                    ManyakStoryCoverPlaceholder()
                }
            }
            .overlay(alignment: .bottom) {
                GeometryReader { proxy in
                    Self.scrim(theme.colors.imageCaption)
                        .frame(height: proxy.size.height / 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .overlay(alignment: .topLeading) {
                if story.isOriginal {
                    ManyakOriginalTag()
                        .frame(width: theme.sizes.exploreOriginalTagWidth)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    /// 직선 그라데이션은 끝에 띠가 보여 위로 갈수록 천천히 옅어지는 감속 곡선의 불투명도를 여러 지점에 나눕니다.
    /// Android, 웹과 같은 지점입니다. (아래에서 잰 위치, 불투명도)
    private static let stops: [(Double, Double)] = [
        (0, 1), (0.19, 0.738), (0.34, 0.541), (0.47, 0.382), (0.565, 0.278), (0.65, 0.194), (0.73, 0.126),
        (0.802, 0.075), (0.861, 0.042), (0.91, 0.021), (0.952, 0.008), (0.982, 0.002), (1, 0),
    ]

    static func scrim(_ base: Color) -> LinearGradient {
        LinearGradient(
            stops: stops.reversed().map { fromBottom, alpha in
                Gradient.Stop(color: base.opacity(alpha), location: 1 - fromBottom)
            },
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// 표지 아래 검은 글 영역입니다. 소개와 장르가 비어도 자리를 지켜 모든 칸의 높이가 같습니다.
struct StoryTileCaption: View {
    @Environment(\.manyakTheme) private var theme

    let story: StorySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(story.title)
                .manyakTextStyle(theme.typography.bodyMediumStrong)
                .foregroundStyle(theme.colors.textOnImage)
                .lineLimit(1)
            Text(story.oneLineIntro)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textOnImageSubtle)
                .lineLimit(2, reservesSpace: true)
                .padding(.top, theme.spacing.hairline)
            ManyakGenreBadgeRow(story.genres, scale: .tiny, tone: .onImage)
                .padding(.top, theme.spacing.dense)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding([.horizontal, .bottom], theme.spacing.component)
        .accessibilityHidden(true)
    }
}

/// 조회 중 자리를 잡는 칸입니다. 표지와 글 영역을 한 면으로 채우고 면 아래쪽 글 자리에 막대를 둡니다.
/// 맥박은 쓰는 쪽이 면과 막대에 함께 겁니다.
struct StoryTileSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.aspectRatio(3 / 4, contentMode: .fit)
            StoryTileCaption(story: Self.placeholder)
                .hidden()
                .overlay(alignment: .topLeading) { bars }
                .padding(.top, -theme.spacing.section)
        }
        .background(theme.colors.border)
        .accessibilityHidden(true)
    }

    private var bars: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                bar.frame(width: width * 0.75, height: theme.sizes.skeletonTitleBar)
                bar.frame(width: width, height: theme.sizes.skeletonLineBar)
                bar.frame(width: width * 0.66, height: theme.sizes.skeletonLineBar)
                bar.frame(width: theme.sizes.skeletonGenreBarWidth, height: theme.sizes.storyBadgeTiny)
            }
        }
        .padding(.horizontal, theme.spacing.component)
        .padding(.vertical, theme.spacing.hairline)
    }

    private var bar: some View {
        Capsule().fill(theme.colors.borderStrong)
    }

    private static let placeholder = StorySummary(
        id: "",
        title: " ",
        oneLineIntro: " ",
        genres: [],
        thumbnailURL: nil,
        isOriginal: false,
        turnCount: 0,
        likeCount: 0,
        authorNickname: nil
    )
}
