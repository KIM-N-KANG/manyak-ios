import Foundation
import Testing

@testable import ManyakStudio

struct StoryCompletingChoreographyTests {
    @Test("한 바퀴는 Android와 같은 37,710ms다") func loopLength() {
        #expect(StoryCompleting.choreography.loopMillis == 37_710)
    }

    @Test("막은 Android와 같은 순서와 길이다") func actOrder() {
        let acts = StoryCompleting.choreography.acts.map { "\($0.kind):\($0.millis)" }
        #expect(
            acts == [
                "keywords:3230", "interlude:1100", "storyline:3840", "interlude:3650", "energy:3940",
                "typing:2520", "interlude:1500", "painting:7060", "interlude:3200", "bouncing:2980",
                "wallJump:3290", "interlude:1400",
            ]
        )
    }

    @Test("첫 장면은 바닥 가운데에 바로 선 자세다") func firstPose() {
        let moment = StoryCompleting.moment(at: 0)
        #expect(moment.act == .keywords)
        #expect(abs(moment.pose.x - CompletingStage.home.x) < 1e-9)
        #expect(abs(moment.pose.y - CompletingStage.home.y) < 1e-9)
        #expect(moment.pose.rotation == 0)
    }

    @Test("한 바퀴가 지나면 처음으로 돌아온다") func loops() {
        let loop = StoryCompleting.choreography.loopMillis
        #expect(StoryCompleting.moment(at: loop + 500).pose == StoryCompleting.moment(at: 500).pose)
    }

    @Test("막은 모두 바닥 가운데에서 끝난다") func actsEndHome() {
        var start = 0
        for act in StoryCompleting.choreography.acts {
            start += act.millis
            let end = StoryCompleting.moment(at: start - 1).pose
            #expect(abs(end.x - CompletingStage.home.x) < 0.02)
            #expect(abs(end.y - CompletingStage.home.y) < 0.02)
        }
    }

    @Test("타자는 스무 번 누른다") func keystrokes() {
        let start = StoryCompleting.cueStart(.typing)
        #expect(StoryCompleting.keystroke(at: start).stroke == 0)
        #expect(StoryCompleting.keystroke(at: start + 80 * 20 + 500).stroke == 19)
    }
}
