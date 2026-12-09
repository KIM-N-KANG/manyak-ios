import SwiftUI

/// 스토리 뱃지의 크기 단계입니다. 장르 뱃지와 표지 위 턴 수 뱃지가 함께 씁니다.
///
/// 같은 뱃지가 탐색 타일, 목록 카드와 상세에서 크기만 달라지므로 쓰는 쪽이 글꼴과 여백을 따로 정하지 않고 단계로 고릅니다.
public enum ManyakStoryBadgeScale: Sendable {
    /// 표지 위에 얹는 뱃지의 글자와 아이콘이 커지는 상한입니다. 표지 크기가 글자 크기 설정과 무관하게 정해져 있습니다.
    public static let coverBadgeMaximum = DynamicTypeSize.accessibility1

    /// 탐색 타일의 검은 글 영역입니다.
    case tiny
    /// 목록 카드입니다.
    case compact
    /// 스토리 상세입니다.
    case large

    func textStyle(_ theme: ManyakTheme) -> ManyakTextStyle {
        switch self {
        case .tiny: theme.typography.labelTiny
        case .compact: theme.typography.labelSmall
        case .large: theme.typography.labelLarge
        }
    }

    func horizontalPadding(_ theme: ManyakTheme) -> CGFloat {
        switch self {
        case .tiny: theme.spacing.dense
        case .compact: theme.spacing.compact
        case .large: theme.spacing.component
        }
    }

    func verticalPadding(_ theme: ManyakTheme) -> CGFloat {
        switch self {
        case .tiny, .compact: theme.spacing.hairline
        case .large: theme.spacing.inline
        }
    }

    func minHeight(_ theme: ManyakTheme) -> CGFloat {
        switch self {
        case .tiny: theme.sizes.storyBadgeTiny
        case .compact: theme.sizes.storyBadgeCompact
        case .large: theme.sizes.storyBadgeLarge
        }
    }
}

/// 장르 뱃지의 색입니다. 표지 아래 검은 글 영역에서는 그림 위 색을 씁니다.
public enum ManyakStoryBadgeTone: Sendable {
    case neutral
    case onImage
}

/// 장르 뱃지 하나입니다. 목록 카드와 상세가 함께 씁니다.
public struct ManyakGenreBadge: View {
    @Environment(\.manyakTheme) private var theme

    private let text: String
    private let scale: ManyakStoryBadgeScale
    private let tone: ManyakStoryBadgeTone

    public init(_ text: String, scale: ManyakStoryBadgeScale, tone: ManyakStoryBadgeTone = .neutral) {
        self.text = text
        self.scale = scale
        self.tone = tone
    }

    public var body: some View {
        Text(text)
            .manyakTextStyle(scale.textStyle(theme))
            .foregroundStyle(tone == .onImage ? theme.colors.textOnImageSubtle : theme.colors.textSubtle)
            .lineLimit(1)
            .padding(.horizontal, scale.horizontalPadding(theme))
            .padding(.vertical, scale.verticalPadding(theme))
            .frame(minHeight: scale.minHeight(theme))
            .background(
                tone == .onImage ? theme.colors.backgroundOnImage : theme.colors.backgroundNeutral,
                in: theme.shapes.pill
            )
    }
}

/// 목록 카드의 장르 뱃지 한 줄입니다. 폭에 들어가는 만큼만 보이고 나머지는 `+N` 뱃지로 접습니다.
///
/// 몇 개까지라는 상수가 아니라 실제 폭을 재서 정하고 `+N` 자리를 남길 수 있는 지점까지만 셉니다. 뱃지는 최소 하나를
/// 보이므로 아주 좁은 폭에서는 그 하나가 말줄임으로 잘립니다. VoiceOver는 접힌 것까지 장르 전체를 한 번에 읽습니다.
/// 장르가 없어도 뱃지 한 줄 높이를 지켜 같은 목록의 카드 높이가 같습니다.
public struct ManyakGenreBadgeRow: View {
    @Environment(\.manyakTheme) private var theme

    private let genres: [String]
    private let scale: ManyakStoryBadgeScale
    private let tone: ManyakStoryBadgeTone
    @State private var badgeWidths: [Int: CGFloat] = [:]
    @State private var overflowWidth: CGFloat = 0
    @State private var availableWidth: CGFloat?

    public init(_ genres: [String], scale: ManyakStoryBadgeScale, tone: ManyakStoryBadgeTone = .neutral) {
        self.genres = genres
        self.scale = scale
        self.tone = tone
    }

    public var body: some View {
        let shown = visibleCount
        HStack(spacing: theme.spacing.inline) {
            ForEach(Array(genres.prefix(shown).enumerated()), id: \.offset) { _, genre in
                ManyakGenreBadge(genre, scale: scale, tone: tone)
                    .layoutPriority(1)
            }
            if shown < genres.count {
                ManyakGenreBadge(Self.overflowLabel(genres.count - shown), scale: scale, tone: tone)
                    .fixedSize()
                    .layoutPriority(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: scale.minHeight(theme), alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { availableWidth = $0 }
        .background(alignment: .leading) { measuring }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(genres.joined(separator: ", "))
        .accessibilityHidden(genres.isEmpty)
    }

    /// 보이지 않게 뱃지마다 제 폭을 잽니다. 가장 많이 접을 때의 `+N` 폭으로 자리를 재면 넘칠 일이 없습니다.
    private var measuring: some View {
        HStack(spacing: 0) {
            ForEach(Array(genres.enumerated()), id: \.offset) { index, genre in
                ManyakGenreBadge(genre, scale: scale, tone: tone)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { badgeWidths[index] = $0 }
            }
            if genres.count > 1 {
                ManyakGenreBadge(Self.overflowLabel(genres.count - 1), scale: scale, tone: tone)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { overflowWidth = $0 }
            }
        }
        .fixedSize()
        .hidden()
        .accessibilityHidden(true)
    }

    private var visibleCount: Int {
        guard let availableWidth, badgeWidths.count == genres.count else { return genres.count }
        return Self.visibleBadgeCount(
            widths: genres.indices.map { badgeWidths[$0] ?? 0 },
            gap: theme.spacing.inline,
            overflowWidth: overflowWidth,
            maxWidth: availableWidth
        )
    }

    static func overflowLabel(_ hidden: Int) -> String {
        String(format: String(localized: "story_genre_overflow", bundle: .module), hidden)
    }

    /// 폭 `maxWidth`에 `+N` 뱃지 자리를 남기면서 앞에서부터 몇 개를 보일 수 있는지 셉니다.
    /// 모두 들어가면 `+N`을 두지 않고, 하나도 못 들어가는 폭에서도 최소 하나는 보입니다.
    static func visibleBadgeCount(widths: [CGFloat], gap: CGFloat, overflowWidth: CGFloat, maxWidth: CGFloat) -> Int {
        let total = widths.reduce(0, +) + gap * CGFloat(max(widths.count - 1, 0))
        guard total > maxWidth else { return widths.count }
        var used: CGFloat = 0
        var count = 0
        for (index, width) in widths.enumerated() {
            let candidate = used + width + (index > 0 ? gap : 0)
            if candidate + gap + overflowWidth > maxWidth { break }
            used = candidate
            count += 1
        }
        return max(count, 1)
    }
}

/// 오리지널 스토리 표시입니다. 원본 색 그림이라 색을 칠하지 않고, 밝은 표지에서도 흰 글자가 읽히게 표지 위 뱃지 바탕을 깝니다.
/// 바탕은 오른쪽 아래만 둥글고 왼쪽 위는 표지 모서리에 맞춰 쓰는 쪽이 표지와 함께 자릅니다.
public struct ManyakOriginalTag: View {
    @Environment(\.manyakTheme) private var theme

    private let width: CGFloat

    /// `width`는 그림의 폭입니다. 태그는 그림 양옆에 둔 여백만큼 더 넓습니다.
    public init(width: CGFloat) {
        self.width = width
    }

    public var body: some View {
        Image(ManyakIcon.storyOriginalTag)
            .resizable()
            .aspectRatio(600 / 216, contentMode: .fit)
            .frame(width: width)
            // 도안의 여백만으로는 둥근 표지 모서리에 심벌이 붙어 보여 조금 더 띄웁니다. 도안의 좌우 여백이 같아
            // 오른쪽에도 같은 만큼 더해 글자 뒤 여백을 심벌 앞 여백과 맞춥니다.
            .padding(.horizontal, theme.spacing.inline)
            .manyakCoverBadgeBackground(
                in: UnevenRoundedRectangle(bottomTrailingRadius: theme.sizes.originalTagCornerRadius)
            )
            .accessibilityLabel(Self.label)
    }

    /// 칸 하나를 한 요소로 읽는 화면이 이름 뒤에 붙입니다.
    public static var label: String {
        String(localized: "home_original_tag", bundle: .module)
    }
}

/// 표지가 없는 스토리의 자리입니다. 기본 심벌을 가운데에 둡니다. 크기와 모서리는 쓰는 쪽이 정합니다.
public struct ManyakStoryCoverPlaceholder: View {
    @Environment(\.manyakTheme) private var theme

    public init() {}

    public var body: some View {
        theme.colors.backgroundNeutral
            .overlay {
                Image(ManyakIcon.manyakSymbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: theme.sizes.placeholderSymbol, height: theme.sizes.placeholderSymbol)
                    .foregroundStyle(theme.colors.textDisabled)
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "story_thumbnail_placeholder", bundle: .module))
    }
}

/// 표지 오른쪽 아래의 수 뱃지(턴 수, 좋아요 수)입니다. ORIGINAL 태그와 같은 표지 위 뱃지 바탕이라 어떤 표지에서도 읽힙니다.
public struct ManyakCoverCountBadge: View {
    public enum Kind: Sendable {
        case turns
        case likes
    }

    @Environment(\.manyakTheme) private var theme

    private let kind: Kind
    private let count: Int
    private let scale: ManyakStoryBadgeScale

    public init(_ kind: Kind, count: Int, scale: ManyakStoryBadgeScale) {
        self.kind = kind
        self.count = count
        self.scale = scale
    }

    public var body: some View {
        HStack(spacing: theme.spacing.hairline) {
            Image(kind == .turns ? ManyakIcon.dialog : ManyakIcon.heartOutline)
                .resizable()
                .manyakIconFrame(iconSize, scaledLike: scale.textStyle(theme))
            Text(ManyakCompactCount.format(count))
                .manyakTextStyle(scale.textStyle(theme))
                .lineLimit(1)
        }
        .foregroundStyle(theme.colors.textOnImage)
        .padding(.horizontal, scale.horizontalPadding(theme))
        .padding(.vertical, scale.verticalPadding(theme))
        .frame(minHeight: scale.minHeight(theme))
        .manyakCoverBadgeBackground(in: theme.shapes.pill)
        // 크기가 정해진 표지 위에 얹혀 접근성 글자 크기에서는 표지를 덮지 않게 첫 단계에서 멈춥니다.
        .dynamicTypeSize(...ManyakStoryBadgeScale.coverBadgeMaximum)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(kind, count: count))
    }

    /// 뱃지를 감싼 카드가 한 요소로 읽힐 때 이어 붙일 문장입니다.
    public static func accessibilityLabel(_ kind: Kind, count: Int) -> String {
        let key: String.LocalizationValue =
            kind == .turns ? "story_turn_count_description" : "story_like_count_description"
        return String(format: String(localized: key, bundle: .module), ManyakCompactCount.format(count))
    }

    private var iconSize: CGFloat {
        scale == .large ? theme.sizes.iconSmall : theme.sizes.coverBadgeIconCompact
    }
}

/// 표지 위 태그와 뱃지의 바탕입니다. 뒤 표지를 흐린 재질 위에 옅은 어두운 색을 덮습니다.
private struct ManyakCoverBadgeBackground<S: Shape>: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let shape: S

    func body(content: Content) -> some View {
        content
            .background(theme.colors.backgroundCoverBadge, in: shape)
            .background {
                // 라이트의 재질은 흰 막을 더해 흰 글자를 묻으므로 그림 위 색처럼 라이트와 다크 모두 어두운 재질을 씁니다.
                shape.fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
            }
    }
}

extension View {
    /// 표지 위에 얹는 태그와 뱃지의 바탕을 `shape` 모양으로 깝니다. 흰 글자를 쓰는 뱃지에만 씁니다.
    public func manyakCoverBadgeBackground(in shape: some Shape) -> some View {
        modifier(ManyakCoverBadgeBackground(shape: shape))
    }
}
