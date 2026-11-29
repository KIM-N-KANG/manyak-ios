/// 표지 뱃지의 수를 짧게 씁니다. 1000부터 K, M, B 단위로 소수 첫째 자리 아래를 버리고 소수가 0이면 쓰지 않습니다.
public enum ManyakCompactCount {
    public static func format(_ count: Int) -> String {
        let value = max(0, count)
        let units: [(Int, String)] = [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")]
        for (size, suffix) in units where value >= size {
            let tenths = value / (size / 10)
            let whole = tenths / 10
            let fraction = tenths % 10
            return fraction == 0 ? "\(whole)\(suffix)" : "\(whole).\(fraction)\(suffix)"
        }
        return "\(value)"
    }
}
