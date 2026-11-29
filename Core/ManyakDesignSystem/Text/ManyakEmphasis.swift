import SwiftUI

/// 본문 강조 표기의 한 조각입니다. `**굵게**`는 굵기로, `*서술*`은 서술 색으로만 구분합니다.
public struct ManyakEmphasisRun: Equatable, Sendable {
    public enum Style: Equatable, Sendable {
        case plain
        case bold
        case narration
    }

    public let text: String
    public let style: Style

    public init(_ text: String, _ style: Style = .plain) {
        self.text = text
        self.style = style
    }
}

/// 이야기 본문의 강조 표기를 조각으로 나눕니다. Android `parseTextSegments`와 같은 규칙입니다.
///
/// 이중 별표를 먼저 찾고, 이중 별표에 붙지 않은 단일 별표 쌍을 서술 강조로 봅니다. 짝이 없거나 줄바꿈을 건너는
/// 표기는 글자 그대로 둡니다. 서버 본문의 별표를 조용히 지우지 않습니다.
public enum ManyakEmphasis {
    // Swift Regex는 뒤를 보는 조건을 지원하지 않아 NSRegularExpression을 씁니다.
    private static let pattern = try? NSRegularExpression(
        pattern: #"\*\*([^*\n]+?)\*\*|(?<!\*)\*(?!\*)([^*\n]+?)\*(?!\*)"#
    )

    public static func runs(_ text: String) -> [ManyakEmphasisRun] {
        guard let pattern else { return text.isEmpty ? [] : [ManyakEmphasisRun(text)] }
        var runs: [ManyakEmphasisRun] = []
        var cursor = text.startIndex
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text) else { continue }
            if whole.lowerBound > cursor {
                runs.append(ManyakEmphasisRun(String(text[cursor..<whole.lowerBound])))
            }
            if let bold = Range(match.range(at: 1), in: text) {
                runs.append(ManyakEmphasisRun(String(text[bold]), .bold))
            } else if let narration = Range(match.range(at: 2), in: text) {
                runs.append(ManyakEmphasisRun(String(text[narration]), .narration))
            }
            cursor = whole.upperBound
        }
        if cursor < text.endIndex {
            runs.append(ManyakEmphasisRun(String(text[cursor...])))
        }
        return runs
    }
}

/// 강조 표기를 해석해 그리는 본문 글자입니다. 행간과 자간은 `manyakTextStyle(_:)`과 같게 맞춥니다.
public struct ManyakEmphasizedText: View {
    @Environment(\.manyakTheme) private var theme

    private let text: String
    private let style: ManyakTextStyle

    public init(_ text: String, style: ManyakTextStyle) {
        self.text = text
        self.style = style
    }

    public var body: some View {
        Text(attributed)
            .manyakTextStyle(style)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for run in ManyakEmphasis.runs(text) {
            var piece = AttributedString(run.text)
            switch run.style {
            case .plain:
                break
            case .bold:
                piece.font = style.boldFont
            case .narration:
                piece.foregroundColor = theme.colors.textNarration
            }
            result += piece
        }
        return result
    }
}

extension ManyakTextStyle {
    /// 같은 글꼴 가족의 굵은 글꼴입니다. 굵은 면이 따로 없는 글꼴은 그대로 둡니다.
    fileprivate var boldFont: Font {
        let bold: ManyakFontFace =
            switch face {
            case .maruBuriRegular, .maruBuriBold: .maruBuriBold
            case .pretendardRegular, .pretendardMedium, .pretendardBold: .pretendardBold
            }
        return .custom(bold.rawValue, size: size, relativeTo: relativeTo)
    }
}
