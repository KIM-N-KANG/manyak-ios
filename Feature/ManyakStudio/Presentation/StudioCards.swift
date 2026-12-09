import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 제작 카드의 가로 행입니다. 왼쪽에 폭 128pt의 3:4 표지, 오른쪽에 표지 높이를 최소로 잡은 글 영역을 둡니다.
/// 글 영역은 위 묶음과 아래 묶음을 양 끝에 둡니다. 글자 크기를 키워도 잘리지 않게 고정 높이를 주지 않습니다.
struct StudioCardRow<Cover: View, Top: View, Bottom: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ViewBuilder let cover: Cover
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom

    var body: some View {
        // 접근성 글자 크기에서는 표지 옆 글 영역이 너무 좁아지므로 표지 아래에 글을 둡니다.
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                StudioCover { cover }
                VStack(alignment: .leading, spacing: 0) {
                    top
                    bottom.padding(.top, theme.spacing.inline)
                }
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
        } else {
            HStack(alignment: .top, spacing: theme.spacing.gutter) {
                StudioCover { cover }
                VStack(alignment: .leading, spacing: 0) {
                    top
                    Spacer(minLength: theme.spacing.inline)
                    bottom
                }
                .padding(.vertical, theme.spacing.inline)
                .frame(maxWidth: .infinity, minHeight: theme.sizes.studioCoverWidth * 4 / 3, alignment: .topLeading)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
        }
    }
}

/// 테두리를 두른 3:4 표지입니다.
struct StudioCover<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: theme.sizes.studioCoverWidth, height: theme.sizes.studioCoverWidth * 4 / 3)
            .clipShape(theme.shapes.card)
            .overlay { theme.shapes.card.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
    }
}

/// 원격 표지입니다. 없거나 불러오기 전이나 불러오지 못하면 기본 심벌을 둡니다.
struct StudioRemoteCover: View {
    let url: String?
    /// 불러온 표지 아래에는 기본 심벌을 남기지 않습니다. 남기면 카드를 한 요소로 읽을 때 심벌의 "썸네일 없음"까지 읽습니다.
    @State private var loadedURL: URL?

    var body: some View {
        let url = url.flatMap(URL.init(string:))
        ZStack {
            if url == nil || loadedURL != url { ManyakStoryCoverPlaceholder() }
            if let url { ManyakRemoteImage(url: url, onLoad: { _ in loadedURL = url }) }
        }
    }
}

/// 구역 제목과 개수입니다.
struct StudioSectionHeader: View {
    @Environment(\.manyakTheme) private var theme

    let title: String
    let count: Int
    let topSpacing: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: theme.spacing.dense) {
            Text(title)
                .manyakTextStyle(theme.typography.titleMediumStrong)
                .foregroundStyle(theme.colors.text)
            Text("\(count)")
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.textSubtle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, topSpacing)
        .padding(.bottom, theme.spacing.inline)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 달력 아이콘과 시각 한 줄입니다. 글 영역 아래 끝의 오른쪽에 둡니다.
struct StudioMetaChip: View {
    @Environment(\.manyakTheme) private var theme

    let text: String
    let accessibilityText: String

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            Image(ManyakIcon.calendar)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
            Text(text)
                .manyakTextStyle(theme.typography.bodyMedium)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.colors.textSubtle)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

/// 만들던 스토리 카드입니다. 서버 카드와 기기 카드는 모양이 같습니다. 제목 줄 끝에 더보기가 있습니다.
struct StudioDraftCard: View {
    @Environment(\.manyakTheme) private var theme

    let draft: CreationDraftSummary
    let isDeleting: Bool
    let onResume: () -> Void
    let onOptions: () -> Void

    var body: some View {
        StudioCardRow {
            StudioRemoteCover(url: draft.thumbnailURL)
        } top: {
            StudioTitleLine {
                Text(draft.title ?? StudioText.draftTitle)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.textSubtle)
                    .lineLimit(2)
            }
            Text(draft.oneLineIntro ?? StudioText.draftDescription(draft.stage))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .lineLimit(2)
                .padding(.top, theme.spacing.inline)
        } bottom: {
            VStack(spacing: theme.spacing.compact) {
                if let createdAt = draft.createdAt {
                    let value = StudioText.dateTime(createdAt)
                    StudioMetaChip(text: value, accessibilityText: StudioText.savedAt(value))
                }
                ManyakButton(StudioText.resume, role: .neutral, fillsWidth: true, action: onResume)
            }
        }
        .studioMoreButton(isDeleting: isDeleting, label: StudioText.more, action: onOptions)
    }
}

/// 완성 중이거나 방금 완성된 요청 카드입니다. 완성 카드는 스토리 상세로 갑니다.
struct StudioCompletionCard: View {
    @Environment(\.manyakTheme) private var theme

    let request: CompletionRequestSummary
    let onOpenStory: (String) -> Void

    var body: some View {
        switch request.status {
        case .completing:
            row(title: StudioText.completingTitle, description: StudioText.completingDescription, completing: true)
                .accessibilityElement(children: .combine)
                .accessibilityValue(StudioText.completingState)
        case .completed(let storyId, _):
            Button {
                onOpenStory(storyId)
            } label: {
                row(title: StudioText.completedTitle, description: StudioText.completedDescription, completing: false)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.manyakPressable(Rectangle()))
        }
    }

    private func row(title: String, description: String, completing: Bool) -> some View {
        StudioCardRow {
            if completing {
                StoryCompletingStage()
                    .background(theme.colors.backgroundNeutral)
            } else {
                ManyakStoryCoverPlaceholder()
            }
        } top: {
            Text(title)
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(completing ? theme.colors.textSubtle : theme.colors.text)
                .lineLimit(2)
                .modifier(StudioShimmer(isActive: completing))
            Text(description)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .lineLimit(2)
                .padding(.top, theme.spacing.inline)
        } bottom: {
            if completing, let createdAt = request.createdAt {
                let value = StudioText.dateTime(createdAt)
                StudioMetaChip(text: value, accessibilityText: StudioText.savedAt(value))
            }
        }
    }
}

/// 검수 제출본 카드입니다. 검토 중이 아니면 수정하기로 다시 등록합니다. 상태 줄 끝에 더보기가 있습니다.
struct StudioSubmissionCard: View {
    @Environment(\.manyakTheme) private var theme

    let submission: StorySubmission
    let isDeleting: Bool
    let onEdit: () -> Void
    let onOptions: () -> Void

    var body: some View {
        StudioCardRow {
            StudioRemoteCover(url: submission.thumbnailURL)
        } top: {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                StudioTitleLine { statusBadge }
                Text(submission.title.isEmpty ? StudioText.submissionFallbackTitle : submission.title)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                    .lineLimit(2)
                Text(StudioText.submissionDescription(submission))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        } bottom: {
            VStack(spacing: theme.spacing.compact) {
                if let submittedAt = submission.submittedAt {
                    let value = StudioText.dateTime(submittedAt)
                    StudioMetaChip(text: value, accessibilityText: StudioText.submittedAt(value))
                }
                if submission.status != .pending {
                    ManyakButton(StudioText.editStory, role: .neutral, fillsWidth: true, action: onEdit)
                }
            }
        }
        .studioMoreButton(
            isDeleting: isDeleting,
            label: StudioText.submissionMore,
            deletingLabel: submission.status == .pending ? StudioText.submissionCanceling : StudioText.deleting,
            action: onOptions
        )
    }

    private var statusBadge: some View {
        let isPending = submission.status == .pending
        return Text(StudioText.submissionStatus(submission.status))
            .manyakTextStyle(theme.typography.bodySmall)
            .foregroundStyle(isPending ? theme.colors.textSubtle : theme.colors.textDanger)
            .padding(.horizontal, theme.spacing.compact)
            .padding(.vertical, theme.spacing.hairline)
            .background(
                isPending ? theme.colors.backgroundNeutral : theme.colors.backgroundDangerSubtle,
                in: theme.shapes.pill
            )
    }
}

/// 내 스토리 카드입니다. 누르면 상세로 가고 제목 줄 끝에 더보기가 있습니다.
struct StudioStoryCard: View {
    @Environment(\.manyakTheme) private var theme

    let story: StudioStory
    let now: Date
    let isDeleting: Bool
    let onTap: () -> Void
    let onOptions: () -> Void

    var body: some View {
        Button(action: onTap) {
            StudioCardRow {
                StudioRemoteCover(url: story.thumbnailURL)
                    .overlay(alignment: .topLeading) {
                        if let visibility = story.visibility {
                            StudioVisibilityBadge(visibility: visibility)
                                .padding(theme.spacing.compact)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        ManyakFlowLayout(horizontalSpacing: theme.spacing.inline, verticalSpacing: theme.spacing.inline)
                        {
                            ManyakCoverCountBadge(.likes, count: story.likeCount, scale: .compact)
                            ManyakCoverCountBadge(.turns, count: story.turnCount, scale: .compact)
                        }
                        .padding(theme.spacing.compact)
                    }
            } top: {
                StudioTitleLine {
                    Text(story.title)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(2)
                }
                if !story.oneLineIntro.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(story.oneLineIntro)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .lineLimit(2)
                        .padding(.top, theme.spacing.inline)
                }
                if !story.genres.isEmpty {
                    ManyakGenreBadgeRow(story.genres, scale: .large)
                        .padding(.top, theme.spacing.compact)
                }
            } bottom: {
                if let createdAt = story.createdAt {
                    let value = StudioText.createdLabel(createdAt, now: now)
                    StudioMetaChip(text: value, accessibilityText: StudioText.createdDate(value))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(Rectangle()))
        // 더보기는 버튼 밖에 겹쳐 따로 누릅니다.
        .studioMoreButton(isDeleting: isDeleting, label: StudioText.more, action: onOptions)
    }
}

/// 표지 왼쪽 위의 공개 범위 뱃지입니다. 공개는 밝은 바탕, 비공개는 수 뱃지와 같은 표지 위 뱃지 바탕입니다.
struct StudioVisibilityBadge: View {
    @Environment(\.manyakTheme) private var theme

    let visibility: StudioStory.Visibility

    var body: some View {
        if visibility == .public {
            label(isPublic: true)
                .background(theme.colors.backgroundOnImageLight, in: theme.shapes.pill)
                .background(.ultraThinMaterial, in: theme.shapes.pill)
                .accessibilityElement(children: .combine)
        } else {
            label(isPublic: false)
                .manyakCoverBadgeBackground(in: theme.shapes.pill)
                .accessibilityElement(children: .combine)
        }
    }

    private func label(isPublic: Bool) -> some View {
        HStack(spacing: theme.spacing.hairline) {
            Image(isPublic ? ManyakIcon.globeOutline : ManyakIcon.lockOutline)
                .resizable()
                .manyakIconFrame(theme.sizes.coverBadgeIconCompact, scaledLike: theme.typography.labelSmall)
            Text(isPublic ? StudioText.visibilityPublic : StudioText.visibilityPrivate)
                .manyakTextStyle(theme.typography.labelSmall)
                .lineLimit(1)
        }
        .foregroundStyle(isPublic ? theme.colors.textOnImageLight : theme.colors.textOnImage)
        .padding(.horizontal, theme.spacing.compact)
        .padding(.vertical, theme.spacing.hairline)
        .frame(minHeight: theme.sizes.storyBadgeCompact)
        .dynamicTypeSize(...ManyakStoryBadgeScale.coverBadgeMaximum)
    }
}

/// 완성 중 제목 위를 지나가는 밝은 띠입니다. 동작 줄이기에서는 멈춥니다.
struct StudioShimmer: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive && !reduceMotion {
            content.overlay {
                TimelineView(.animation) { timeline in
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        let band = theme.sizes.shimmerBandHalfWidth
                        let cycle = Double(theme.motion.shimmerCycleMillis) / 1000
                        let progress =
                            timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
                            / cycle
                        let x = -band + (width + band * 2) * progress
                        LinearGradient(
                            colors: [.clear, theme.colors.surface, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: band * 2)
                        .offset(x: x - band)
                    }
                }
                .mask(content)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        } else {
            content
        }
    }
}

/// 첫 조회 골격 카드입니다. 스토리 카드와 같은 부품에 자리 표시 값을 넣어 그려 큰 글자에서도 카드 높이가 같습니다.
/// 제목은 가장 흔한 한 줄, 소개는 두 줄, 장르는 하나입니다.
struct StudioSkeletonCard: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        StudioCardRow {
            ManyakSkeletonBlock(shape: theme.shapes.card)
        } top: {
            StudioTitleLine {
                Text(verbatim: "스토리 제목 자리")
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .lineLimit(2)
            }
            Text(verbatim: "스토리를 소개하는 한 줄 소개가 두 줄까지 이어지는 자리입니다")
                .manyakTextStyle(theme.typography.bodyMedium)
                .lineLimit(2)
                .padding(.top, theme.spacing.inline)
            ManyakGenreBadgeRow(["장르"], scale: .large)
                .fixedSize()
                .manyakSkeletonShape(theme.shapes.pill)
                .padding(.top, theme.spacing.compact)
        } bottom: {
            HStack(spacing: theme.spacing.inline) {
                Image(ManyakIcon.calendar)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                    .hidden()
                Text(verbatim: "2026-01-01")
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .manyakSkeletonPlaceholder()
    }
}

/// 목록을 받는 동안의 구역 머리글과 카드 골격입니다. 머리글은 불러온 뒤 가장 흔한 "내 스토리" 구역의 머리글 자리입니다.
struct StudioSkeletonSection: View {
    @Environment(\.manyakTheme) private var theme
    let showsHeader: Bool

    var body: some View {
        ManyakSkeleton {
            VStack(spacing: 0) {
                if showsHeader {
                    StudioSectionHeader(title: StudioText.sectionStories, count: 0, topSpacing: theme.spacing.compact)
                        .manyakSkeletonPlaceholder()
                }
                ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() }
            }
        }
    }
}

/// 카드 제목 줄입니다. 겹쳐 둔 더보기 자리를 글자 크기에 맞춰 비웁니다.
/// 접근성 글자 크기에서는 글이 표지 아래로 가고 더보기는 표지 옆에 있어 비우지 않습니다.
struct StudioTitleLine<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let content: Content

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            content
        } else {
            HStack(alignment: .top, spacing: theme.spacing.compact) {
                content.frame(maxWidth: .infinity, alignment: .leading)
                ManyakCardMoreIcon().hidden()
            }
        }
    }
}

extension View {
    /// 카드 오른쪽 위에 더보기를 겹칩니다. 지우는 중에는 그 자리에 진행 표시를 두고 카드 조작을 잠급니다.
    func studioMoreButton(
        isDeleting: Bool,
        label: String,
        deletingLabel: String = StudioText.deleting,
        action: @escaping () -> Void
    ) -> some View {
        modifier(StudioMoreButton(isDeleting: isDeleting, label: label, deletingLabel: deletingLabel, action: action))
    }
}

private struct StudioMoreButton: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let isDeleting: Bool
    let label: String
    let deletingLabel: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .disabled(isDeleting)
            .overlay(alignment: .topTrailing) {
                Group {
                    if isDeleting {
                        ManyakProgressView()
                            .accessibilityLabel(deletingLabel)
                            .manyakAppearsAfterDelay()
                    } else {
                        Button(action: action) {
                            ManyakCardMoreIcon()
                                .foregroundStyle(theme.colors.textSubtle)
                                // 보이는 틀은 그대로 두고 누르는 영역만 44pt로 넓힙니다.
                                .contentShape(.rect.inset(by: -(theme.sizes.minimumTouchTarget - theme.sizes.icon) / 2))
                        }
                        // 기본 모양이면 목록이 행의 빈 곳 누르기를 이 버튼으로 보냅니다. 아이콘 자리만 받게 합니다.
                        .buttonStyle(.borderless)
                        .accessibilityLabel(label)
                    }
                }
                // 표지 옆 글 영역의 제목 줄 높이에 맞춥니다. 접근성 글자 크기에서는 표지 위쪽 끝입니다.
                .padding(.top, theme.spacing.compact + (dynamicTypeSize.isAccessibilitySize ? 0 : theme.spacing.inline))
                .padding(.trailing, theme.spacing.gutter)
            }
    }
}
