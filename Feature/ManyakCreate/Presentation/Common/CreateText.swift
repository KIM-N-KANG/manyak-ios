import Foundation

/// 제작 기능 문구입니다. Android `feature/create`와 같은 키와 문장이며 배열은 `키_순번`입니다.
enum CreateText {
    static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }

    static func format(_ key: String.LocalizationValue, _ arguments: any CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    /// 런타임에 만든 키의 문구입니다. 문자열 보간으로 만든 `LocalizationValue`는 형식 키가 되므로 키를 그대로 찾습니다.
    static func text(key: String) -> String {
        Bundle.module.localizedString(forKey: key, value: nil, table: nil)
    }

    /// Android 문자열 배열의 항목들입니다.
    static func array(_ name: String, count: Int) -> [String] {
        (0..<count).map { text(key: "\(name)_\($0)") }
    }
}
