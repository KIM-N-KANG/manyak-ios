/// 라이선스 종류 하나에 묶인 항목들입니다.
struct OpenSourceLicenseGroup: Equatable, Identifiable {
    let license: String
    let items: [OpenSourceLicense]

    var id: String {
        license
    }
}

enum OpenSourceLicenseGroups {
    /// 같은 라이선스끼리 묶습니다. 항목이 많은 라이선스부터, 같으면 이름순이고 묶음 안은 이름순이며 같은 이름은 한 번만 둡니다.
    static func make(_ licenses: [OpenSourceLicense]) -> [OpenSourceLicenseGroup] {
        var seen = Set<String>()
        let unique = licenses.filter { seen.insert($0.name.lowercased()).inserted }
        return Dictionary(grouping: unique, by: \.license)
            .map { license, items in
                OpenSourceLicenseGroup(
                    license: license,
                    items: items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                )
            }
            .sorted {
                $0.items.count != $1.items.count
                    ? $0.items.count > $1.items.count
                    : $0.license.localizedStandardCompare($1.license) == .orderedAscending
            }
    }
}
