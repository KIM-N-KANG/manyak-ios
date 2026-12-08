import ManyakAnalytics

extension AnalyticsEvent {
    static let createViewed = AnalyticsEvent("client_storyCreate_viewed")
    static let storyGenerationRequested = AnalyticsEvent("client_storyCreate_storyGeneration_requested")

    static func storyCompletionRequested(creationId: Int64) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_storyCompletion_requested", ["creation_id": .string(String(creationId))])
    }

    /// 완성 요청을 기기에 남기지 못해 실패를 알렸습니다. `stage`는 `story`입니다.
    static func completeErrorShown(stage: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_completeError_shown", ["stage": .string(stage)])
    }

    /// 서버가 완성 스토리 ID를 확정했습니다. 원 응답과 복구 조회 가운데 처음 기록한 쪽만 보냅니다.
    static func storyCreateCompleted(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_completed", ["story_id": .string(storyId)])
    }

    /// 완성 전 선검사가 이프 부족 시트를 열었습니다. 이름은 웹과 같은 대화상자 이름을 씁니다.
    static let createShortageShown = AnalyticsEvent(
        "client_creditShortageDialog_shown",
        ["trigger": .string("story_create")]
    )
    static let createShortageChargeClicked = AnalyticsEvent(
        "client_creditShortageDialog_chargeButton_clicked",
        ["trigger": .string("story_create")]
    )
    static let createShortageAttendanceClicked = AnalyticsEvent(
        "client_creditShortageDialog_attendanceButton_clicked",
        ["trigger": .string("story_create")]
    )

    static func createStepViewed(name: String, number: Int) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_step_viewed", ["step_name": .string(name), "step_number": .int(number)])
    }

    /// 임시 저장 버튼과 백그라운드 저장이 실제로 쓴 때만 보냅니다. `step`은 `keyword`, `storyline-select`, `additional-info`입니다.
    static func createDraftSaved(step: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_draftSaved", ["step": .string(step)])
    }

    /// 이탈을 확정했습니다. 확인의 나가기, 잃을 것이 없어 확인 없이 닫은 경우입니다.
    static func createExitClicked(stepName: String, stepNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyCreate_exitButton_clicked",
            ["step_name": .string(stepName), "step_number": .int(stepNumber)]
        )
    }

    static func tagCategorySelected(from: StoryTagCategory, to: StoryTagCategory) -> AnalyticsEvent {
        let all = StoryTagCategory.allCases
        let forward = (all.firstIndex(of: to) ?? 0) > (all.firstIndex(of: from) ?? 0)
        return AnalyticsEvent(
            "client_storyCreate_tagCategory_selected",
            [
                "from_category": .string(from.rawValue), "to_category": .string(to.rawValue),
                "direction": .string(forward ? "forward" : "backward"),
            ]
        )
    }

    static func addTagSubmitted(category: StoryTagCategory) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_addTag_submitted", ["category": .string(category.rawValue)])
    }

    /// 방식 선택입니다. `method`는 `simple` 또는 `general`입니다.
    static func methodOptionSelected(_ method: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_methodOption_selected", ["method": .string(method)])
    }

    // 스토리라인 단계입니다. `creation_id`는 생성 결과의 simpleCreationId이고 결과가 없으면 보내지 않습니다.

    static func storylineTabSelected(creationId: Int64, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyCreate_storylineTab_selected",
            ["creation_id": .string(String(creationId)), "position": .int(position)]
        )
    }

    static func storylineRatingClicked(storylineId: Int64, rating: StorylineRating, isActive: Bool) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyCreate_storylineRating_clicked",
            [
                "storyline_id": .string(String(storylineId)), "rating": .string(rating.rawValue),
                "active": .bool(isActive),
            ]
        )
    }

    static func regenerateClicked(creationId: Int64) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_regenerateButton_clicked", ["creation_id": .string(String(creationId))])
    }

    static func selectedTagsClicked(creationId: Int64) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_selectedTagsButton_clicked", ["creation_id": .string(String(creationId))])
    }

    // 추가 정보 단계입니다.

    static let additionalInfoAddClicked = AnalyticsEvent("client_storyCreate_additionalInfoAddButton_clicked")
    static let additionalInfoRemoveClicked = AnalyticsEvent("client_storyCreate_additionalInfoRemoveButton_clicked")
    static let backToStorylineClicked = AnalyticsEvent("client_storyCreate_backToStorylineButton_clicked")

    /// `selected`는 누른 뒤의 상태입니다.
    static func recommendedInfoClicked(selected: Bool) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_recommendedInfo_clicked", ["selected": .bool(selected)])
    }

    static func storylineOptionSelected(creationId: Int64, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyCreate_storylineOption_selected",
            ["creation_id": .string(String(creationId)), "position": .int(position)]
        )
    }
}

// MARK: 일반 제작

extension AnalyticsEvent {
    static let generalCreateViewed = AnalyticsEvent("client_generalCreate_viewed")

    /// 등록 요청이 접수(202)됐습니다. `image_count`는 표지와 주변 인물 이미지 수의 합입니다.
    static func generalCreateCompleted(submissionId: String, form: GeneralStoryForm) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_generalCreate_completed",
            [
                "submission_id": .string(submissionId),
                "start_setting_count": .int(form.startSettings.count),
                "ending_count": .int(form.startSettings.reduce(0) { $0 + $1.endings.count }),
                "main_event_count": .int(form.mainEvents.count),
                "image_count": .int(form.imageCount),
            ]
        )
    }

    /// 접수 뒤 화면에서 검수 결과를 알렸습니다. 승인은 채팅을 만들기 전에 보냅니다.
    /// `result`는 `approved`, `rejected`, `failed`, 화면의 기다림 상한을 넘긴 `timeout`입니다.
    static func generalCreateReviewResultShown(submissionId: String, result: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_generalCreate_reviewResult_shown",
            ["submission_id": .string(submissionId), "result": .string(result)]
        )
    }

    static func storyEditViewed(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyEdit_viewed", ["story_id": .string(storyId)])
    }

    /// 수정이 바로 반영(200)됐거나 검수에 접수(202)됐습니다.
    static func storyEditCompleted(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyEdit_completed", ["story_id": .string(storyId)])
    }

    /// 등록 실패를 알렸습니다. 응답이 없으면 `status`는 0입니다.
    static func generalCreateRegisterErrorShown(status: Int) -> AnalyticsEvent {
        AnalyticsEvent("client_generalCreate_registerError_shown", ["status": .int(status)])
    }
}
