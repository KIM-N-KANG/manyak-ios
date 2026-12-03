#if DEBUG
    import Foundation

    /// 확인 화면의 가짜 응답을 실행 인자 `-previewLoadDelay <초>`만큼 늦춥니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 로딩 골격이 내용으로 바뀌는 순간을 녹화할 때 씁니다. 값이 없거나 0이면 바로 돌아옵니다.
    public func debugPreviewLoadDelay() async throws(CancellationError) {
        let seconds = UserDefaults.standard.double(forKey: "previewLoadDelay")
        guard seconds > 0 else { return }
        do {
            try await Task.sleep(for: .seconds(seconds))
        } catch {
            throw CancellationError()
        }
    }
#endif
