import XCTest

/// Talking through a camera: what the eufy integration answers, and how the voice is cut up.
final class TalkTests: XCTestCase {
    func testAHalfDuplexCameraOffersHoldToTalk() {
        let s = TalkStatus(json: ["available": true, "mode": "half", "talk_limit": 60, "blocked": NSNull()])
        XCTAssertEqual(s, TalkStatus(mode: .half, limit: 60, blocked: nil))
    }

    func testAFullDuplexDeviceHasNoLimitAndMayNameASwitchedOffSpeaker() {
        let s = TalkStatus(json: ["available": true, "mode": "full", "talk_limit": NSNull(), "blocked": "speaker_off"])
        XCTAssertEqual(s, TalkStatus(mode: .full, limit: nil, blocked: "speaker_off"))
    }

    func testNoButtonWithoutAnAnswerTheAppUnderstands() {
        XCTAssertNil(TalkStatus(json: ["available": false]))
        XCTAssertNil(TalkStatus(json: ["available": true, "mode": "other"]))
        XCTAssertNil(TalkStatus(json: nil))
    }

    func testTheSessionSaysWhenItIsReadyAndWhyItStopped() {
        XCTAssertEqual(TalkEvent(json: ["state": "ready", "token": "abc", "frame_samples": 1024]), .ready(token: "abc", frameSamples: 1024))
        XCTAssertEqual(TalkEvent(json: ["state": "stopped", "error": "Busy"]), .stopped(error: "Busy"))
        XCTAssertEqual(TalkEvent(json: ["state": "stopped", "error": NSNull()]), .stopped(error: nil))
        XCTAssertNil(TalkEvent(json: ["state": "ready", "token": "abc", "frame_samples": 0]))
    }

    func testWhyItStoppedIsSaidInFrench() {
        XCTAssertEqual(TalkText.stopped("Talk reached its 60 s limit. Press and hold Talk again to keep talking."), "Limite de durée atteinte : appuyez de nouveau")
        XCTAssertEqual(TalkText.stopped("Someone else is talking to this camera. Try again when they finish."), "La caméra est déjà utilisée pour parler")
        XCTAssertEqual(TalkText.stopped("Talkback is in use on another camera of this station. Try again when it ends."), "La caméra est déjà utilisée pour parler")
        XCTAssertEqual(TalkText.stopped("The camera could not continue talkback."), "La conversation avec la caméra s'est arrêtée")
    }

    func testTheCounterOfATalkWithAndWithoutALimit() {
        XCTAssertEqual(TalkText.counter(7.9, limit: 60), "0:07 / 1:00")
        XCTAssertEqual(TalkText.counter(75, limit: nil), "1:15")
    }

    func testTheVoiceIsSentInFramesOfTheAskedSizeLittleEndian() {
        var f = PCMFramer(samplesPerFrame: 2)
        XCTAssertEqual(f.push([1]), [])
        XCTAssertEqual(f.push([256, -1, 2, 3]), [Data([1, 0, 0, 1]), Data([255, 255, 2, 0])])
        XCTAssertEqual(f.push([4]), [Data([3, 0, 4, 0])])
    }
}
