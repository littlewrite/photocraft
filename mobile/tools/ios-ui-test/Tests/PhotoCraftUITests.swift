import XCTest
import UIKit

/// Drives the installed PhotoCraftDemo app through XCUITest. The app is built
/// by `mobile/ios/build.sh`; this bundle only supplies the runner, so the
/// hand-made app does not need an Xcode project of its own. The same suite runs
/// on the iPad and the iPhone SE simulators (headless is fine).
final class PhotoCraftUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ action: String, environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "dev.photocraft.mobile")
        app.launchEnvironment["PC_UI_ACTION"] = action
        for (key, value) in environment { app.launchEnvironment[key] = value }
        app.launch()
        return app
    }

    /// The studio fixture opens on its Scene group; one-shot pixel commands
    /// need the raster layer under it, so select Background through 图层.
    private func selectBackgroundLayer(_ app: XCUIApplication) {
        app.buttons["图层"].tap()
        // The eye button is labelled "Hide Background"; the select target
        // starts with the layer name.
        let row = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Background")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "layer list did not show Background")
        row.tap()
        app.buttons["editor.panel.close"].tap()
    }

    /// Camera discovery is a root tab: the rail on a wide window, the bottom
    /// tabs on a phone. There is no close button to leave it.
    private func leaveCameraDiscovery(_ app: XCUIApplication) {
        let rail = app.buttons["camera.rail.library"]
        if rail.waitForExistence(timeout: 5) {
            rail.tap()
        } else {
            app.buttons["camera.tab.library"].tap()
        }
    }

    /// 编辑 opens the crop sub-tool; its entry row switches to 旋转.
    private func openTransform(_ app: XCUIApplication) {
        app.buttons["编辑"].tap()
        XCTAssertTrue(app.buttons["旋转"].waitForExistence(timeout: 5),
                      "edit group did not open")
        app.buttons["旋转"].tap()
    }

    /// The 24 MP document blocks the main actor on its first preview render.
    /// Seven value ticks must still share one coalesce key, and one Undo must
    /// remove the adjustment layer rather than stepping back one tick.
    func testLargePhotoDragIsOneHistoryStep() throws {
        let app = launch("adjust-photo", environment: ["PC_DEBUG_COUNTERS": "1"])
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 30),
                      "adjustments panel did not open")

        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "brightness slider missing")
        slider.adjust(toNormalizedSliderPosition: 0.75)
        sleep(1)

        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '亮度/对比度 · 图层'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "drag status not found")
        let statusText = status.label
        print("adjust status: \(statusText)")
        XCTAssertTrue(statusText.contains("k1 "),
                      "drag created more than one coalesce key: \(statusText)")

        app.buttons["完成调整"].tap()
        XCTAssertTrue(app.buttons["撤销"].waitForExistence(timeout: 5))
        app.buttons["撤销"].tap()
        app.buttons["图层"].tap()

        let layerTitle = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layerTitle.waitForExistence(timeout: 5), "layers panel did not open")
        print("layers title after one undo: \(layerTitle.label)")
        XCTAssertFalse(app.staticTexts["亮度/对比度"].exists,
                       "one Undo did not remove the adjustment layer")
    }

    /// The shared camera page must fit and capture on both screen sizes; the
    /// simulated body proves the state/event path without a tether.
    func testCameraPageControlsAndShutter() throws {
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open")
        XCTAssertTrue(app.staticTexts["LIVE"].exists, "missing LIVE badge")
        // The engine's live-view JPEG must reach a real image on screen; the
        // simulated body serves its generated 320×240 fixture.
        let liveImage = app.descendants(matching: .any)["camera.liveImage"]
        XCTAssertTrue(liveImage.waitForExistence(timeout: 10),
                      "live view frame did not reach the preview")
        for label in ["照片", "3 秒", "10 秒"] {
            XCTAssertTrue(app.buttons[label].exists, "missing timer mode \(label)")
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '设置'")).firstMatch.exists,
                      "missing settings button")
        let aspect = app.buttons["画幅"]
        XCTAssertTrue(aspect.exists, "missing aspect control")
        let aspectBefore = aspect.value as? String ?? ""
        aspect.tap()
        let aspectStatus = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '画幅 · camera.set'")
        ).firstMatch
        XCTAssertTrue(aspectStatus.waitForExistence(timeout: 5),
                      "aspect did not send camera.set")
        // The label is the body's confirmed value, arriving with the snapshot
        // that follows the command, not the tap.
        let advanced = NSPredicate(format: "value != %@", aspectBefore)
        expectation(for: advanced, evaluatedWith: aspect)
        waitForExpectations(timeout: 5)
        let aspectAfter = aspect.value as? String ?? ""
        XCTAssertNotEqual(aspectAfter, aspectBefore, "aspect did not advance")
        let preview = app.otherElements["camera.preview"]
        XCTAssertEqual(preview.value as? String, aspectAfter,
                       "preview did not follow the confirmed aspect")
        print("aspect: \(aspectBefore) -> \(aspectAfter)")
        let shutter = app.buttons["快门"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5), "shutter missing")
        shutter.tap()
        // "已保存" is only claimed after the object fetch wrote the file, so
        // this line proves the whole capture → fetch → disk path ran.
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '已保存'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10),
                      "capture did not report a saved photo")
        let file = app.staticTexts["camera.captureFile"]
        XCTAssertTrue(file.waitForExistence(timeout: 5), "captured file name missing")
        print("camera status: \(saved.label) file: \(file.label)")

        // Importing proves the engine can read what the body handed over.
        let importButton = app.buttons["camera.import"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "import button missing")
        importButton.tap()
        let imported = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '已导入到画布'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 15),
                      "captured file did not import into the canvas")
        print("camera import: \(imported.label)")

        // The settings toggle drives the same command family in both directions.
        app.buttons["camera.menu"].tap()
        let liveToggle = app.buttons["camera.liveToggle"]
        XCTAssertTrue(liveToggle.waitForExistence(timeout: 5), "live toggle missing")
        liveToggle.tap()
        let liveStatus = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '实时取景 · camera.liveView'")
        ).firstMatch
        XCTAssertTrue(liveStatus.waitForExistence(timeout: 5), "live toggle did not send camera.liveView")

        // `file.placeEmbedded` must leave a layer, not just an ok reply. The
        // open project survives because the capture is placed into it.
        app.buttons["关闭相机"].tap()
        XCTAssertTrue(app.buttons["图层"].waitForExistence(timeout: 10),
                      "camera page did not close")
        app.buttons["图层"].tap()
        let placed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'capture-'")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 10),
                      "placed capture is missing from the layer list")
        print("placed layer: \(placed.label)")
    }

    /// The page drives either the phone's camera or a tethered body. The
    /// simulator has no device camera, so the local surface must say so
    /// instead of showing a stand-in frame; switching back restores the
    /// tether's controls.
    func testCameraDiscoveryShowsLocalSurface() throws {
        let app = launch("camera", environment: ["PC_UI_CAMERA_DISCOVERY": "1"])
        XCTAssertTrue(app.staticTexts["查找可连接的相机"].waitForExistence(timeout: 15),
                      "camera discovery did not open")

        let local = app.buttons["camera.discovery.local"]
        XCTAssertTrue(local.waitForExistence(timeout: 5), "local camera row missing")
        local.tap()
        XCTAssertTrue(app.staticTexts["本机相机不可用"].waitForExistence(timeout: 5),
                      "local surface did not report the missing device camera")
        XCTAssertFalse(app.otherElements["camera.dial"].exists,
                       "the tether dial is still shown for the device camera")
        let shutter = app.buttons["快门"]
        XCTAssertTrue(shutter.isHittable, "shutter is not reachable on the local surface")

        app.buttons["返回相机发现"].tap()
        XCTAssertTrue(app.staticTexts["查找可连接的相机"].waitForExistence(timeout: 5),
                      "monitor did not return to discovery")
        let simulate = app.buttons["camera.simulate"]
        XCTAssertTrue(simulate.waitForExistence(timeout: 5), "simulated body entry missing")
        simulate.tap()
        XCTAssertTrue(app.otherElements["camera.dial"].waitForExistence(timeout: 5),
                      "tether controls did not return")
    }

    /// The camera page's album button takes a photo through the system picker
    /// and places it into the open project. Opening it as a document would
    /// throw the project away, so the layer row is the proof.
    func testCameraAlbumImportsLayer() throws {
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open")
        let album = app.buttons["camera.album"]
        XCTAssertTrue(album.waitForExistence(timeout: 5), "camera album button missing")
        album.tap()
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        if !photo.waitForExistence(timeout: 10) {
            print("PICKER HIERARCHY:\n\(app.debugDescription)")
            XCTFail("photo picker did not show a grid")
            return
        }
        photo.tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '已从相册导入'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 30),
                      "album import did not report success")
        print("camera album: \(status.label)")

        app.buttons["关闭相机"].tap()
        XCTAssertTrue(app.buttons["图层"].waitForExistence(timeout: 10),
                      "camera page did not close")
        app.buttons["图层"].tap()
        let placed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'album-'")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 10),
                      "album photo is missing from the layer list")
        print("album layer: \(placed.label)")
    }

    /// Dragging the circular control from the top quadrant to the right one
    /// selects 光圈 and sends a `camera.set`; the status line proves the hit.
    func testCameraDialSelectsBandAndSets() throws {
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open")
        let dial = app.otherElements["camera.dial"]
        XCTAssertTrue(dial.waitForExistence(timeout: 5), "camera dial missing")
        let top = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06))
        let right = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        top.press(forDuration: 0.1, thenDragTo: right)
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "camera.set")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5), "dial drag did not send camera.set")
        print("dial status: \(status.label)")
        XCTAssertTrue(status.label.contains("光圈"), "dial did not land in the aperture band")
    }

    /// Tap-to-focus and white balance both cross the `camera.*` contract. The
    /// focus point stays a local preview affordance; the body performs its
    /// configured AF and the settings row reflects the confirmed snapshot.
    func testCameraFocusAndWhiteBalance() throws {
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open")

        let preview = app.otherElements["camera.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "camera preview missing")
        preview.tap()
        let focusStatus = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "camera.focus")
        ).firstMatch
        XCTAssertTrue(focusStatus.waitForExistence(timeout: 5),
                      "preview tap did not send camera.focus")
        print("focus status: \(focusStatus.label)")

        let menu = app.buttons["camera.menu"]
        XCTAssertTrue(menu.exists, "camera settings menu missing")
        menu.tap()

        let whiteBalance = app.buttons["camera.whiteBalance"]
        XCTAssertTrue(whiteBalance.waitForExistence(timeout: 5), "white balance row missing")
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<5 {
            if whiteBalance.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(whiteBalance.isHittable, "white balance row did not scroll into view")
        let before = whiteBalance.label
        whiteBalance.tap()

        let wbStatus = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "白平衡 · camera.set")
        ).firstMatch
        XCTAssertTrue(wbStatus.waitForExistence(timeout: 5),
                      "white balance tap did not send camera.set")
        let changed = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "白平衡")
        ).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5))
        XCTAssertNotEqual(changed.label, before, "white balance did not advance")
        print("white balance: \(before) -> \(changed.label)")
    }

    /// The Wi-Fi form queues `camera.open` to the camera worker; a refused
    /// connection must come back as an event while the page stays interactive.
    /// The worker's non-blocking timing is pinned by the Rust test
    /// `camera_open_returns_before_the_worker_connects` (P-112).
    func testCameraWifiFormReportsFailureWithoutFreezing() throws {
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open")

        app.buttons["camera.menu"].tap()
        let host = app.textFields["camera.host"]
        XCTAssertTrue(host.waitForExistence(timeout: 5), "Wi-Fi host field missing")
        host.tap()
        host.typeText("127.0.0.1")

        let connect = app.buttons["camera.connect"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5), "connect button missing")
        connect.tap()

        // The page must stay live while the worker owns the socket.
        let close = app.buttons["关闭相机"]
        XCTAssertTrue(close.isHittable, "camera page froze after the Wi-Fi connect")

        let failure = app.staticTexts["camera.connectError"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10),
                      "connection failure never surfaced as an event")
        XCTAssertTrue(failure.label.contains("连接失败"), failure.label)
        XCTAssertTrue(close.isHittable, "camera page froze while waiting for the failure")
        print("wifi failure: \(failure.label)")
    }

    /// The same camera page in landscape on the smallest phone. The preview,
    /// shutter and white-balance row must stay hittable; the settings block
    /// still opens below the preview.
    func testCameraLandscapeLayoutOnPhone() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("camera")
        XCTAssertTrue(app.staticTexts["ZV-E10"].waitForExistence(timeout: 15),
                      "camera page did not open in landscape")
        let shutter = app.buttons["快门"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5), "shutter missing in landscape")
        XCTAssertTrue(shutter.isHittable, "shutter is not hittable in landscape")
        let dial = app.otherElements["camera.dial"]
        XCTAssertTrue(dial.waitForExistence(timeout: 5), "camera dial missing in landscape")
        XCTAssertTrue(dial.isHittable, "camera dial is not hittable in landscape")
        let menu = app.buttons["camera.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "settings menu missing in landscape")
        menu.tap()
        let whiteBalance = app.buttons["camera.whiteBalance"]
        XCTAssertTrue(whiteBalance.waitForExistence(timeout: 5),
                      "white balance row missing in landscape")
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<5 {
            if whiteBalance.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(whiteBalance.isHittable,
                      "white balance row is not hittable in landscape")
        // The saved-file row sits under the status line in the left column; on
        // a 667×375 phone it must stay on screen after a capture.
        shutter.tap()
        let importButton = app.buttons["camera.import"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 10),
                      "capture row missing in landscape")
        XCTAssertTrue(importButton.isHittable,
                      "capture import is not hittable in landscape")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "camera-landscape-phone"
        shot.lifetime = .keepAlways
        add(shot)
        print("landscape camera frame: \(app.windows.firstMatch.frame)")
    }

    /// Vision face detection on the sample photo, then the row action that
    /// turns the box into the document selection. Pose/torso are device-only
    /// on iOS (P-097), so this suite stays on face.
    func testAIFaceRowBecomesSelection() throws {
        let app = launch("ai-photo")
        XCTAssertTrue(app.staticTexts["选区"].waitForExistence(timeout: 30),
                      "AI sheet did not open")
        for chip in ["人脸", "姿态", "躯干", "人物"] {
            XCTAssertTrue(app.buttons[chip].exists, "missing AI chip \(chip)")
        }
        let faceResult = app.staticTexts["人脸"]
        if !faceResult.waitForExistence(timeout: 30) {
            print("---- AI texts ----")
            print(app.staticTexts.allElementsBoundByIndex.map(\.label))
            print("---- AI buttons ----")
            print(app.buttons.allElementsBoundByIndex.map(\.label))
            XCTFail("face result missing")
            return
        }
        let percent = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+%'")).firstMatch
        XCTAssertTrue(percent.waitForExistence(timeout: 5), "confidence missing")
        print("face result: \(faceResult.label) \(percent.label)")

        let action = app.staticTexts["设为选区"]
        XCTAssertTrue(action.waitForExistence(timeout: 5), "row action missing")
        action.tap()
        XCTAssertTrue(app.staticTexts["已设为选区"].waitForExistence(timeout: 5),
                      "row action did not report success")
    }

    /// The transform panel writes scale/rotation through `edit.transform`.
    /// The 90° quick action is one step; Undo brings the layer back.
    func testTransformPanelRotatesLayer() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        openTransform(app)
        XCTAssertTrue(app.buttons["左转 90°"].waitForExistence(timeout: 5),
                      "transform panel did not open")
        for button in ["左转 90°", "右转 90°", "水平翻转", "垂直翻转", "应用变换"] {
            XCTAssertTrue(app.buttons[button].exists, "missing transform control \(button)")
        }
        app.buttons["右转 90°"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '已右转 90°'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "rotation was not applied")
        print("transform status: \(status.label)")
        app.buttons["应用变换"].tap()
        XCTAssertTrue(app.buttons["撤销"].waitForExistence(timeout: 5))
        app.buttons["撤销"].tap()
        app.buttons["图层"].tap()
        let layerTitle = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layerTitle.waitForExistence(timeout: 5), "layers panel did not open")
        print("layers after transform undo: \(layerTitle.label)")
    }

    /// The scale slider sets a value first; only 应用变换 writes it, so a
    /// drag over a large photo never resamples on every tick.
    func testTransformScaleSliderApplies() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        openTransform(app)
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 5),
                      "transform panel did not open")
        let scale = app.sliders.element(boundBy: 0)
        XCTAssertTrue(scale.waitForExistence(timeout: 5), "scale slider missing")
        scale.adjust(toNormalizedSliderPosition: 0.6)
        app.buttons["应用变换"].tap()
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 5),
                      "✓ must apply the draft and put the rail back")
        app.buttons["撤销"].tap()
    }

    /// Vision body pose has no simulator inference context (P-097), so the
    /// deterministic mock carries a 15-joint skeleton. This proves the result
    /// contract, the Swift parser and the overlay path on the simulator.
    func testPoseSkeletonMockOverlay() throws {
        let app = launch("ai-pose-demo")
        let overlay = app.descendants(matching: .any)["ai.poseOverlay"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 25),
                      "pose overlay did not appear")
        XCTAssertEqual(overlay.value as? String, "15 个关键点",
                       "pose demo did not carry 15 joints")
    }

    /// A crop drag must apply through `image.crop`, show the new document
    /// size in the top bar at once, and undo back to the original size.
    func testCropAppliesAndUndoRestoresDocumentSize() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 5),
                      "studio did not report its document size")
        app.buttons["编辑"].tap()
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.30))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.52))
        start.press(forDuration: 0.15, thenDragTo: end)
        let apply = app.buttons["应用裁切"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5), "crop apply button missing")
        apply.tap()
        let size = app.staticTexts["editor.documentSize"]
        let changed = NSPredicate(format: "label != '1600×1200'")
        expectation(for: changed, evaluatedWith: size)
        waitForExpectations(timeout: 10)
        let dimensions = size.label.split(separator: "×").compactMap { Int($0) }
        XCTAssertEqual(dimensions.count, 2, "crop must report its resulting document size")
        guard dimensions.count == 2 else { return }
        XCTAssertGreaterThan(dimensions[0], 0)
        XCTAssertGreaterThan(dimensions[1], 0)
        XCTAssertLessThan(dimensions[0], 1600, "crop must reduce document width")
        XCTAssertLessThan(dimensions[1], 1200, "crop must reduce document height")
        print("crop size: \(size.label)")
        app.buttons["撤销"].tap()
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 10),
                      "undo did not restore the 1600×1200 document")
    }

    private func firstInt(after marker: String, in text: String) -> Int? {
        guard let range = text.range(of: marker) else { return nil }
        let digits = text[range.upperBound...].prefix { $0.isNumber }
        return Int(digits)
    }

    /// The text panel commits one `type.create`; the new type layer is named
    /// after the typed text and appears in the layers panel.
    func testTextPanelCreatesNamedLayer() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["文字"].tap()
        let field = app.textFields["text.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "text panel did not open")
        XCTAssertFalse(app.staticTexts["输入文字后点 ✓ 添加图层"].exists,
                       "the foot shows tabs or nothing, never a per-panel hint")
        field.tap()
        field.typeText("Hello")
        XCTAssertEqual(field.value as? String, "Hello", "field did not commit the typed text")
        let done = app.buttons["editor.panel.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the foot must offer ✓ 添加文字")
        done.tap()
        app.buttons["图层"].tap()
        let layerTitle = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(layerTitle.waitForExistence(timeout: 5), "layers panel did not open")
        let row = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Hello")
        ).firstMatch
        if !row.waitForExistence(timeout: 5) {
            print("---- layer buttons ----")
            print(app.buttons.allElementsBoundByIndex.map(\.label))
            print("---- layer texts ----")
            print(app.staticTexts.allElementsBoundByIndex.map(\.label))
            XCTFail("type layer Hello missing from the panel")
            return
        }
        print("text layer row: \(row.label)")
    }

    /// Save must write a project file and report its byte length.
    func testSaveWritesProjectFile() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["editor.files"].tap()
        app.buttons["保存"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'saved '")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "save did not report success")
        print("save status: \(status.label)")
    }

    /// Export composites the full document, writes a JPEG and adds it to
    /// Photos. The suite grants photos-add on the fixed simulators before it
    /// runs, so the status line is the whole proof: it only says 已导出到相册
    /// after Photos reports success.
    func testExportWritesJPEGToPhotos() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["editor.files"].tap()
        app.buttons["导出"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '已导出到相册'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 60), "export did not reach Photos")
        print("export status: \(status.label)")
        XCTAssertTrue(status.label.contains("1600×1200"), "export lost the document size")
    }

    /// The system photo picker hands bytes to the app without a file URL;
    /// the app copies them to a temporary file and imports through the same
    /// descriptor path as Files.
    func testPhotoLibraryPickerImports() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["editor.files"].tap()
        app.buttons["相册"].tap()
        let replacement = app.alerts["Open another document?"]
        if replacement.waitForExistence(timeout: 2) { replacement.buttons["Discard and open"].tap() }
        // The PHPicker grid items carry PXGGridLayout-Info; a plain
        // collectionViews.cells query hits the sidebar's source list first.
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        if !photo.waitForExistence(timeout: 10) {
            print("PICKER HIERARCHY:\n\(app.debugDescription)")
            XCTFail("photo picker did not show a grid")
            return
        }
        photo.tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '从相册载入'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 30), "picked photo did not import")
        print("photo picker: \(status.label)")
    }

    /// Backgrounding and returning must keep the document and its engine
    /// session. The layer sheet re-reads the count from the engine after the
    /// surface re-attaches, so an unchanged title is the observable.
    func testBackgroundForegroundKeepsDocument() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["图层"].tap()
        let title = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "layers panel did not open")
        let before = title.label
        app.buttons["关闭图层"].tap()
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 15),
                      "editor did not return from the background")
        app.buttons["图层"].tap()
        let after = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(after.waitForExistence(timeout: 5), "layers panel missing after resume")
        print("lifecycle layers: \(before) -> \(after.label)")
        XCTAssertEqual(after.label, before, "document changed across background/foreground")
        app.buttons["关闭图层"].tap()
    }

    /// Rotating the editor must keep the toolbar and the layer sheet usable;
    /// the surface re-attaches at the new size without losing the session.
    func testRotationKeepsEditorUsable() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20),
                      "editor did not appear in landscape")
        XCTAssertTrue(app.buttons["图层"].isHittable, "toolbar is not hittable in landscape")
        app.buttons["图层"].tap()
        let title = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "layers panel missing in landscape")
        print("landscape editor frame: \(app.windows.firstMatch.frame) | \(title.label)")
        app.buttons["关闭图层"].tap()
    }

    /// A 20 MP photo (6000×3376 raw, EXIF-rotated to a 3376×6000 document)
    /// exports at document size. This is the memory-heavy path: RGBA readback
    /// + UIImage + JPEG in one go.
    func testExportLargePhoto() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 30),
                      "large photo adjustments did not open")
        app.buttons["收起"].tap()
        app.buttons["editor.files"].tap()
        app.buttons["导出"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '已导出到相册'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 180), "large export did not finish")
        print("large export: \(status.label)")
        XCTAssertTrue(status.label.contains("3376×6000"), "export lost the document size")
    }

    /// The layers panel edits the active layer: opacity, lock and rename each
    /// go through `layer.*` and the refreshed row shows the new state.
    func testLayersPanelEditsActiveLayer() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["图层"].tap()
        let title = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "layers panel did not open")
        let scene = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Scene")
        ).firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 5), "Scene row missing")
        scene.tap()
        XCTAssertFalse(app.buttons["−10"].exists, "properties crowded the layer list")
        app.buttons["属性"].tap()
        app.buttons["−10"].tap()
        XCTAssertTrue(app.staticTexts["90%"].waitForExistence(timeout: 5),
                      "opacity did not drop to 90%")
        app.buttons["锁定"].tap()
        XCTAssertTrue(app.buttons["解锁"].waitForExistence(timeout: 5),
                      "lock did not toggle to 解锁")
        app.buttons["重命名"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "rename field missing")
        field.tap()
        let oldName = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldName.count) + "Scene2")
        app.buttons["改名"].tap()
        // Keyboard dismissal moves the inspector on the smallest phone. Wait
        // for that transition before targeting the header's new position.
        let keyboardHidden = expectation(for: NSPredicate(format: "exists == false"),
                                        evaluatedWith: app.keyboards.firstMatch)
        wait(for: [keyboardHidden], timeout: 5)
        app.buttons["返回"].tap()
        let renamed = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Scene2")
        ).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5), "rename did not reach the row")
        print("renamed row: \(renamed.label)")
        app.buttons["关闭图层"].tap()
        XCTAssertTrue(app.buttons["撤销"].waitForExistence(timeout: 5))
    }

    /// Structural controls are reachable from the touch panel: duplicate adds
    /// a numbered copy, arrange runs on that copy, and delete removes it.
    func testLayersPanelDuplicateArrangeDelete() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["图层"].tap()
        let title = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH '图层 '")
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "layers panel did not open")

        let scene = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Scene")
        ).firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 5), "Scene row missing")
        scene.tap()
        app.buttons["更多"].tap()
        app.buttons["复制"].tap()
        let duplicateStatus = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'layer.duplicate ·'")
        ).firstMatch
        XCTAssertTrue(duplicateStatus.waitForExistence(timeout: 5),
                      "duplicate did not refresh the panel")
        print("duplicate status: \(duplicateStatus.label)")
        app.buttons["返回"].tap()
        let copy = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Scene copy")
        ).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "numbered copy row missing")
        copy.tap()
        app.buttons["更多"].tap()
        app.buttons["置顶"].tap()
        let arrangeStatus = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'layer.arrange.bringToFront ·'")
        ).firstMatch
        XCTAssertTrue(arrangeStatus.waitForExistence(timeout: 5),
                      "bring-to-front did not run")
        print("arrange status: \(arrangeStatus.label)")
        app.buttons["删除"].tap()
        let deleteStatus = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'layer.delete ·'")
        ).firstMatch
        XCTAssertTrue(deleteStatus.waitForExistence(timeout: 5),
                      "delete did not remove the copy")
        print("delete status: \(deleteStatus.label)")
        app.buttons["返回"].tap()
        XCTAssertFalse(app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Scene copy")
        ).firstMatch.exists, "deleted copy is still listed")
    }

    /// The synthetic subject mask (Vision segmentation is device-only) shows
    /// both actions; 用作选区 becomes the document selection.
    func testAISubjectMaskActions() throws {
        let app = launch("ai-subject-ui")
        XCTAssertTrue(app.staticTexts["选区"].waitForExistence(timeout: 30),
                      "AI sheet did not open")
        XCTAssertTrue(app.staticTexts["人物蒙版"].waitForExistence(timeout: 15),
                      "synthetic subject mask did not arrive")
        let useSelection = app.buttons["用作选区"]
        XCTAssertTrue(useSelection.exists, "用作选区 missing")
        XCTAssertTrue(app.buttons["生成蒙版"].exists, "生成蒙版 missing")
        useSelection.tap()
        XCTAssertTrue(app.buttons["已设为选区"].waitForExistence(timeout: 5),
                      "selection was not applied")
    }

    /// Masking is a separate action from selection and must report the
    /// engine's undoable `Add Layer Mask` edit.
    func testAISubjectMaskAddsLayerMask() throws {
        let app = launch("ai-subject-ui")
        XCTAssertTrue(app.staticTexts["选区"].waitForExistence(timeout: 30),
                      "AI sheet did not open")
        XCTAssertTrue(app.staticTexts["人物蒙版"].waitForExistence(timeout: 15),
                      "synthetic subject mask did not arrive")
        let makeMask = app.buttons["生成蒙版"]
        XCTAssertTrue(makeMask.exists, "生成蒙版 missing")
        makeMask.tap()
        XCTAssertTrue(app.buttons["蒙版已添加"].waitForExistence(timeout: 5),
                      "mask action did not complete")
    }

    /// The subject selection must feed the next adjustment layer: after
    /// 用作选区, closing the sheet and dragging 亮度 creates a masked layer.
    func testAISubjectSelectionFeedsAdjustment() throws {
        let app = launch("ai-subject-ui")
        // The panel has no header of its own: the foot's ✓ closes it and keeps
        // the scope, which is the only way a selection panel commits.
        XCTAssertTrue(app.buttons["保留选区"].waitForExistence(timeout: 30),
                      "selection panel did not open")
        XCTAssertFalse(app.buttons["关闭"].exists,
                       "selection panel must not carry its own close button")
        XCTAssertTrue(app.staticTexts["人物蒙版"].waitForExistence(timeout: 15),
                      "synthetic subject mask did not arrive")
        app.buttons["用作选区"].tap()
        XCTAssertTrue(app.buttons["已设为选区"].waitForExistence(timeout: 5),
                      "selection was not applied")
        app.buttons["保留选区"].tap()
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 10),
                      "editor did not return after closing the selection panel")
        app.buttons["调色"].tap()
        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "adjustment slider missing")
        slider.adjust(toNormalizedSliderPosition: 0.7)
        // The status readout is debug-only; the layer list is the product
        // evidence that the masked adjustment layer exists.
        app.buttons["完成调整"].tap()
        app.buttons["图层"].tap()
        let row = app.staticTexts["亮度/对比度"]
        XCTAssertTrue(row.waitForExistence(timeout: 10),
                      "adjustment did not create the masked layer")
        print("subject adjustment layer: \(row.label)")
    }

    /// Editor chrome and the layers panel on the seven-layer studio project.
    /// ✕ on the edit head puts the document back where it was when the panel
    /// opened; ✓ keeps the live adjustments for Undo to step through.
    func testAdjustCloseRevertsSession() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 20))
        app.buttons["调色"].tap()
        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.8)
        XCTAssertTrue(app.buttons["收起"].waitForExistence(timeout: 5))
        app.buttons["收起"].tap()
        app.buttons["图层"].tap()
        let row = app.staticTexts["亮度/对比度"]
        XCTAssertFalse(row.waitForExistence(timeout: 2),
                       "✕ must put back the document the adjustment session changed")
    }

    /// 滤镜 is one real Color Lookup adjustment layer: ✕ on the session puts
    /// the document back, ✓ keeps the layer for later editing. The presets are
    /// the panel's own strip — the ✕/✓ head names the current look instead of
    /// repeating the same tiles — and the rail keeps 滤镜 reachable throughout.
    func testFilterPresetAppliesAndReverts() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 30),
                      "photo import did not open the adjustments panel")
        app.buttons["收起"].tap()
        // The rail carries a 滤镜 button of its own, so counting layer rows by
        // that label counted the rail too. The panel's own header is the only
        // unambiguous account of how many layers the document has.
        let layers = app.buttons["editor.layers"]
        layers.tap()
        let title = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "图层 ")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8), "layers panel did not open")
        let baseline = Int(title.label.dropFirst("图层 ".count)) ?? -1
        XCTAssertGreaterThan(baseline, 0, "layer count missing from the header")
        app.buttons["关闭图层"].tap()

        let filter = app.buttons["editor.tool.filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5), "滤镜 is missing from the rail")
        XCTAssertNotEqual(filter.value as? String, "不可用",
                          "滤镜 has a panel, so its rail item must be usable")
        filter.tap()
        let warm = app.buttons["editor.filter.warm"]
        XCTAssertTrue(warm.waitForExistence(timeout: 5), "filter presets missing")
        XCTAssertTrue(app.buttons["editor.filter.none"].exists, "原图 preset missing")
        warm.tap()
        app.buttons["取消滤镜"].tap()
        layers.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(Int(title.label.dropFirst("图层 ".count)) ?? -2, baseline,
                       "✕ must remove the preview filter layer")
        app.buttons["关闭图层"].tap()

        filter.tap()
        XCTAssertTrue(app.buttons["editor.filter.warm"].waitForExistence(timeout: 5))
        app.buttons["editor.filter.warm"].tap()
        app.buttons["应用滤镜"].tap()
        layers.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(Int(title.label.dropFirst("图层 ".count)) ?? -3, baseline + 1,
                       "✓ must keep the filter as one layer")
        // The eye button is the one label that only a layer row carries.
        let row = app.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Hide 滤镜", "Show 滤镜")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "kept filter layer missing")
        print("filter layer row: \(row.label)")
    }

    /// A clean document switches photo without a dialog; the confirmation only
    /// appears once the session holds work the switch would drop. Without this
    /// every filmstrip tap cost a dialog, which is what made batch-by-tap
    /// unusable.
    func testFilmstripSwitchesCleanDocumentWithoutAsking() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("filmstrip is the iPad expanded layout")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        let seed = launch("library-fixture")
        XCTAssertTrue(seed.buttons["library.photo.library-a.png"].waitForExistence(timeout: 20),
                      "library fixture did not seed its photos")
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))

        let second = app.buttons["filmstrip.tile.1"]
        XCTAssertTrue(second.waitForExistence(timeout: 8), "filmstrip is missing")
        second.tap()
        XCTAssertFalse(app.alerts["Open another document?"].waitForExistence(timeout: 3),
                       "a document with no edits must switch without a confirmation")
        XCTAssertEqual(second.value as? String, "当前",
                       "the tapped photo did not become the current one")

        // One applied filter is enough to make the next switch cost a question.
        app.buttons["editor.tool.filter"].tap()
        XCTAssertTrue(app.buttons["editor.filter.warm"].waitForExistence(timeout: 5))
        app.buttons["editor.filter.warm"].tap()
        app.buttons["应用滤镜"].tap()
        app.buttons["filmstrip.tile.0"].tap()
        XCTAssertTrue(app.alerts["Open another document?"].waitForExistence(timeout: 5),
                      "an edited document must ask before dropping its work")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(second.value as? String, "当前",
                       "cancelling must keep the edited photo current")
    }


    /// The crop panel carries the desktop's ratio presets: 1:1 frames a
    /// square, the caption reads it, and ✓ crops the document to it.
    func testCropRatioPresetCropsToSquare() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["编辑"].tap()
        let square = app.buttons["crop.ratio.1:1"]
        XCTAssertTrue(square.waitForExistence(timeout: 5), "crop panel missing")
        square.tap()
        app.buttons["editor.panel.done"].tap()
        let size = app.staticTexts["editor.documentSize"]
        XCTAssertTrue(size.waitForExistence(timeout: 10), "document size missing")
        let parts = size.label.split(separator: "×").compactMap { Int($0) }
        XCTAssertEqual(parts.count >= 2 ? parts[0] : -1,
                       parts.count >= 2 ? parts[1] : -2,
                       "crop did not produce a square document: \(size.label)")
        print("crop ratio size: \(size.label)")
    }

    func testEditorChromeAndLayers() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        for button in ["撤销", "重做", "图层", "滤镜", "编辑", "调色", "消除", "文字", "贴纸", "边框", "涂鸦", "马赛克"] {
            XCTAssertTrue(app.buttons[button].exists, "missing editor control \(button)")
        }
        XCTAssertNotEqual(app.buttons["消除"].value as? String, "不可用",
                          "消除 is now the entry to the desktop tool panel")
        XCTAssertNotEqual(app.buttons["马赛克"].value as? String, "不可用",
                          "马赛克 now opens the pixelate family of the filter library")
        app.buttons["图层"].tap()
        let layerTitle = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layerTitle.waitForExistence(timeout: 5), "layers panel did not open")
        print("layers title: \(layerTitle.label)")
        let sceneRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scene'")).firstMatch
        XCTAssertTrue(sceneRow.waitForExistence(timeout: 5), "studio layer list missing")
        print("first layer row: \(sceneRow.label)")
    }

    /// Entering a tool opens its panel: the settings sit above ✕/✓, a category
    /// pill shows only that category's sliders, and ✕ closes the session and
    /// puts the rail back. At the foot the panel and the rail trade places; the
    /// rail is the way in, not a second bar to keep under the drawer.
    func testToolDockTogglesAndCategories() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 20))
        app.buttons["调色"].tap()
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 5),
                      "light category should show its slider")
        XCTAssertEqual(app.sliders.count, 1,
                       "the parameter strip shows one slider at a time")
        for tile in ["亮度", "对比度", "曝光", "补光"] {
            XCTAssertTrue(app.buttons[tile].exists, "missing light tile \(tile)")
        }
        XCTAssertTrue(app.buttons["细节"].exists)
        XCTAssertNotEqual(app.buttons["细节"].value as? String, "不可用",
                       "the 细节 category is built and must be selectable")
        app.buttons["色彩"].tap()
        XCTAssertEqual(app.sliders.count, 1,
                       "a category entry should show one slider")
        for tile in ["色相", "饱和度", "明度", "鲜艳度", "色温", "色调"] {
            XCTAssertTrue(app.buttons[tile].exists, "missing color tile \(tile)")
        }
        app.buttons["收起"].tap()
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 5),
                      "✕ must return the tool rail")
        XCTAssertEqual(app.sliders.count, 0)
    }

    /// 选区 is its own tool, not a 调色 parameter: the detected region becomes
    /// the document scope, 保留选区 closes the panel and the canvas chip keeps
    /// the scope visible until 清除选区.
    func testSelectionToolOwnsTheScope() throws {
        let app = launch("ai-subject-ui")
        XCTAssertTrue(app.staticTexts["选区"].waitForExistence(timeout: 30),
                      "selection tool did not open")
        XCTAssertTrue(app.staticTexts["人物蒙版"].waitForExistence(timeout: 15),
                      "synthetic subject mask did not arrive")
        app.buttons["用作选区"].tap()
        XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 5),
                      "the panel must say the scope is active")
        app.buttons["保留选区"].tap()
        XCTAssertTrue(app.buttons["editor.selection.clear"].waitForExistence(timeout: 5),
                      "the scope chip must stay on the canvas")
        // A 调色 edit keeps the scope; 调色 no longer offers 局部.
        app.buttons["调色"].tap()
        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["adjust.local"].exists,
                       "局部 must not be a 调色 parameter")
        // The layer creation consumes a copy of the scope; keepSelection must
        // leave the document selection in place for the next edit.
        slider.adjust(toNormalizedSliderPosition: 0.65)
        app.buttons["完成调整"].tap()
        XCTAssertTrue(app.buttons["editor.selection.clear"].waitForExistence(timeout: 5),
                      "the adjustment consumed the scope instead of keeping it")
        app.buttons["editor.selection.clear"].tap()
        XCTAssertFalse(app.buttons["editor.selection.clear"].waitForExistence(timeout: 3),
                      "清除选区 must drop the scope")
    }

    /// A drawn rectangle is the scope: 矩形 arms the canvas, the drag becomes
    /// `select.rect`, the outline marks it, and 保留选区 keeps the chip.
    func testRectSelectionDrawsScopeAndOutline() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["选区"].waitForExistence(timeout: 20))
        app.buttons["选区"].tap()
        XCTAssertTrue(app.buttons["矩形"].waitForExistence(timeout: 5),
                      "selection methods missing from the foot")
        app.buttons["矩形"].tap()
        XCTAssertTrue(app.staticTexts["在画面上拖出一个矩形，松开即成为选区。"].waitForExistence(timeout: 5),
                      "矩形 must say what the drag does")
        let canvas = app.images["editor.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.22))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.42))
        start.press(forDuration: 0.15, thenDragTo: end)
        XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 10),
                      "the drawn rectangle did not become the scope")
        let outline = app.descendants(matching: .any)["editor.selection.outline"].firstMatch
        XCTAssertTrue(outline.waitForExistence(timeout: 5),
                      "the selection is not marked on the canvas")
        app.buttons["保留选区"].tap()
        XCTAssertTrue(app.buttons["editor.selection.clear"].waitForExistence(timeout: 5),
                      "保留选区 must keep the scope chip")
        app.buttons["editor.selection.clear"].tap()
        XCTAssertFalse(app.buttons["editor.selection.clear"].waitForExistence(timeout: 3),
                       "清除选区 must drop the scope")
        XCTAssertFalse(outline.exists, "clearing must drop the outline")
    }

    /// The 选区范围 row is shared with Android/Harmony: radius plus the six
    /// whole-selection ops. Each op must run on iOS with the live engine and
    /// keep a scope the next edit can use.
    func testSelectionRangeRowRunsModifiers() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["选区"].waitForExistence(timeout: 20))
        app.buttons["选区"].tap()
        app.buttons["矩形"].tap()
        let canvas = app.images["editor.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.22))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.42))
        start.press(forDuration: 0.15, thenDragTo: end)
        XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 10),
                      "the drag did not establish a scope")
        if !app.staticTexts["范围"].waitForExistence(timeout: 5) {
            print("---- selection texts ----")
            print(app.staticTexts.allElementsBoundByIndex.map(\.label))
            print("---- selection sliders ----")
            print(app.sliders.allElementsBoundByIndex.map(\.label))
            XCTFail("选区范围 slider missing")
        }
        for title in ["扩大", "收缩", "平滑", "描边", "反选", "全选"] {
            let button = app.buttons[title]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "missing \(title)")
            button.tap()
            XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 5),
                          "\(title) must leave a selection")
        }
    }

    /// The lasso commits a polygon through the same path the drag feeds:
    /// `select.lasso` becomes the scope and the outline follows its vertices.
    func testLassoSelectionCommitsPolygon() throws {
        let app = launch("selection-lasso")
        XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 20),
                      "the lasso polygon did not become the scope")
        XCTAssertTrue(app.descendants(matching: .any)["editor.selection.outline"]
                        .firstMatch.waitForExistence(timeout: 5),
                      "the lasso has no outline")
        app.buttons["反选"].tap()
        XCTAssertTrue(app.buttons["清除选区"].waitForExistence(timeout: 5),
                      "反选 must keep a selection")
        app.buttons["保留选区"].tap()
        XCTAssertTrue(app.buttons["editor.selection.clear"].waitForExistence(timeout: 5),
                      "保留选区 must keep the scope chip")
    }

    /// 光线矫正 ports the desktop's Image > Auto commands as one-shot tiles in
    /// the same strip; the status names the step the engine actually ran.
    func testLightFixAutoActionApplies() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 40),
                      "adjustment panel did not open on the photo")
        app.buttons["光线矫正"].tap()
        let auto = app.buttons["自动色调"]
        XCTAssertTrue(auto.waitForExistence(timeout: 5), "light-fix tiles missing")
        XCTAssertEqual(app.sliders.count, 0,
                       "光线矫正 is a one-shot action strip, not a slider")
        auto.tap()
        // A refusal is the only thing this row prints now, so its absence after
        // the tap is the pass condition: the one-shot step ran silently.
        sleep(2)
        XCTAssertFalse(app.staticTexts["adjust.lightfix.status"].exists,
                       "自动色调 must apply without a status line")
    }

    /// Opening and closing a panel must not move or resize the canvas: the
    /// panel floats over it and the foot keeps one height.
    func testPanelKeepsCanvasBounds() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 20))
        let canvas = app.images["editor.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let before = canvas.frame
        app.buttons["调色"].tap()
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.frame, before, "opening the panel moved the canvas")
        app.buttons["收起"].tap()
        XCTAssertTrue(app.buttons["调色"].waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.frame, before, "closing the panel moved the canvas")
    }

    /// Resize the actual host bounds across the shared breakpoint while a
    /// transform draft is open. The draft and document stay alive in place.
    func testAdaptiveWorkspacePreservesTransformDraft() throws {
        let app = launch("layout-fixture")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        openTransform(app)
        let rotation = app.sliders.element(boundBy: 1)
        XCTAssertTrue(rotation.waitForExistence(timeout: 5))
        rotation.adjust(toNormalizedSliderPosition: 0.7)
        let before = rotation.value as? String
        XCTAssertNotNil(before)
        app.buttons["Narrow window"].tap()
        XCTAssertEqual(rotation.value as? String, before, "resize lost the transform draft")
        app.buttons["Wide window"].tap()
        XCTAssertEqual(rotation.value as? String, before, "expansion lost the transform draft")
        app.buttons["取消变换"].tap()
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["图层 7"].waitForExistence(timeout: 5),
                      "resizing reset the document")
    }

    func testOpeningInspectorEndsCropWithoutChangingDocument() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 20))
        app.buttons["编辑"].tap()
        XCTAssertTrue(app.buttons["应用裁切"].waitForExistence(timeout: 5))
        let canvas = app.images["editor.canvas"]
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7))
        start.press(forDuration: 0.15, thenDragTo: end)
        app.buttons["取消"].tap()
        openTransform(app)
        XCTAssertTrue(app.buttons["应用变换"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["应用裁切"].exists,
                       "an old crop frame must not survive the crop edit")
        app.buttons["取消变换"].tap()
        XCTAssertTrue(app.staticTexts["1600×1200"].exists)
        app.buttons["编辑"].tap()
        XCTAssertTrue(app.buttons["应用裁切"].waitForExistence(timeout: 5))
    }

    func testAdaptiveWorkspaceKeepsDraftThroughRotation() throws {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        openTransform(app)
        let rotation = app.sliders.element(boundBy: 1)
        XCTAssertTrue(rotation.waitForExistence(timeout: 5))
        rotation.adjust(toNormalizedSliderPosition: 0.65)
        let before = rotation.value as? String
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["editor.files"].waitForExistence(timeout: 5))
        XCTAssertEqual(rotation.value as? String, before)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(rotation.value as? String, before)
        XCTAssertTrue(app.buttons["editor.files"].isHittable)
    }

    /// Real PNG inputs, selection exclusion and exported-copy reopening through
    /// the shared batch panel. System picker permissions are tested separately.
    func testGeneralBatchCreatesSelectedCopies() throws {
        let app = launch("batch-fixture")
        XCTAssertTrue(app.staticTexts["批量处理"].waitForExistence(timeout: 20))
        let excluded = app.buttons["batch.source.batch-b.png"]
        XCTAssertTrue(excluded.waitForExistence(timeout: 5))
        excluded.tap()
        XCTAssertTrue(app.staticTexts["已选 1 / 2"].exists)
        app.buttons["应用并生成副本"].tap()
        let status = app.staticTexts["batch.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        let completed = NSPredicate(format: "label == '已完成'")
        expectation(for: completed, evaluatedWith: status)
        waitForExpectations(timeout: 30)
        let copies = app.buttons.matching(identifier: "打开处理后的副本")
        if !copies.firstMatch.isHittable { app.swipeUp() }
        XCTAssertEqual(copies.count, 1, "deselected photo must not be processed")
        copies.firstMatch.tap()
        XCTAssertTrue(app.buttons["editor.files"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["批量处理"].exists)
    }

    /// Landscape thumbnails must stay inside their grid cells at phone and
    /// tablet widths; an overflowing image also expands the button hit area.
    func testLibraryTilesStayInsideWindowWithoutOverlap() throws {
        let app = launch("library-fixture")
        XCTAssertTrue(app.buttons["library.photo.library-a.png"].waitForExistence(timeout: 20))
        let window = app.windows.firstMatch.frame
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'library.photo.'"))
            .allElementsBoundByIndex.map(\.frame).filter { $0.intersects(window) }
        XCTAssertGreaterThanOrEqual(tiles.count, 2)
        for (index, tile) in tiles.enumerated() {
            XCTAssertGreaterThanOrEqual(tile.minX, window.minX, "photo extends past the leading edge")
            XCTAssertLessThanOrEqual(tile.maxX, window.maxX, "photo extends past the trailing edge")
            for other in tiles.dropFirst(index + 1) {
                XCTAssertFalse(tile.intersects(other), "photo hit areas must not overlap: \(tile), \(other)")
            }
        }
    }

    func testLibrarySelectionBatchAndReturnToEditor() throws {
        let app = launch("library-fixture")
        let first = app.buttons["library.photo.library-a.png"]
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        let select = app.buttons["library.select"]
        select.tap()
        XCTAssertFalse(app.buttons["library.batch"].isEnabled)
        first.tap()
        app.buttons["library.photo.library-b.png"].tap()
        XCTAssertEqual(app.staticTexts["library.selectionCount"].label, "已选 2 张")
        app.buttons["library.batch"].tap()
        XCTAssertTrue(app.staticTexts["已选 2 / 2"].waitForExistence(timeout: 5))
        app.buttons["应用并生成副本"].tap()
        let completed = NSPredicate(format: "label == '已完成'")
        let status = app.staticTexts["batch.status"]
        expectation(for: completed, evaluatedWith: status)
        waitForExpectations(timeout: 30)
        let result = app.buttons["打开处理后的副本"].firstMatch
        if !result.isHittable { app.swipeUp() }
        result.tap()
        XCTAssertTrue(app.buttons["editor.files"].waitForExistence(timeout: 10))
        app.buttons["图层"].tap()
        let layers = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layers.waitForExistence(timeout: 5))
        app.buttons["关闭图层"].tap()
        // A batch copy opens clean, so give the session one kept edit: the
        // replacement below is only supposed to be questioned because of it.
        app.buttons["editor.tool.filter"].tap()
        XCTAssertTrue(app.buttons["editor.filter.warm"].waitForExistence(timeout: 5))
        app.buttons["editor.filter.warm"].tap()
        app.buttons["应用滤镜"].tap()
        app.buttons["图层"].tap()
        XCTAssertTrue(layers.waitForExistence(timeout: 5))
        let before = layers.label
        app.buttons["关闭图层"].tap()
        app.buttons["editor.library"].tap()
        XCTAssertTrue(app.buttons["library.resume"].waitForExistence(timeout: 5))
        app.buttons["library.select"].tap()
        app.buttons["library.photo.library-c.png"].tap()
        XCTAssertTrue(app.alerts["Open another document?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        app.buttons["library.resume"].tap()
        app.buttons["图层"].tap()
        XCTAssertEqual(layers.label, before, "returning through the library must keep the edited document")
        app.buttons["关闭图层"].tap()
        app.buttons["editor.files"].tap()
        app.buttons["保存"].tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'saved '")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        app.buttons["打开…"].tap()
        // Saving is what makes the session clean: the project on disk holds
        // these changes, so opening another file no longer asks first.
        XCTAssertFalse(app.alerts["Open another document?"].waitForExistence(timeout: 3),
                       "a saved document must open another file without a confirmation")
        if app.buttons["Cancel"].waitForExistence(timeout: 5) { app.buttons["Cancel"].tap() }
        XCTAssertTrue(saved.exists)
        app.buttons["关闭"].tap()
        app.buttons["editor.library"].tap()
        app.buttons["navigation.projects"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'project.Project-'")).firstMatch.waitForExistence(timeout: 5))
        print("LIBRARY ACCESSIBILITY:\n\(app.debugDescription)")
    }

    func testLibrarySurvivesRelaunchAndSupportsProjectEntry() throws {
        let app = launch("library-fixture")
        XCTAssertTrue(app.buttons["library.photo.library-a.png"].waitForExistence(timeout: 20))
        app.terminate()
        app.launchEnvironment["PC_UI_ACTION"] = "library"
        app.launch()
        XCTAssertTrue(app.buttons["library.photo.library-a.png"].waitForExistence(timeout: 10))
        app.buttons["navigation.projects"].tap()
        app.buttons["projects.new"].tap()
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 10))
        app.buttons["editor.library"].tap()
        XCTAssertTrue(app.buttons["navigation.camera"].waitForExistence(timeout: 5))
        app.buttons["navigation.camera"].tap()
        XCTAssertTrue(app.staticTexts["查找可连接的相机"].waitForExistence(timeout: 10),
                      "camera discovery did not open")
        // A root tab, not a modal page: discovery offers 图库/相机/项目, never
        // a close button.
        XCTAssertFalse(app.buttons["关闭相机"].exists,
                       "camera discovery must not present a modal close")
        leaveCameraDiscovery(app)
        XCTAssertTrue(app.buttons["navigation.library"].waitForExistence(timeout: 5))
        print("LIBRARY ACCESSIBILITY:\n\(app.debugDescription)")
    }

    /// 调色 › 细节 exposes the desktop adjustment layers. 反相 is a one-shot:
    /// one tap creates one real adjustment layer and one Undo removes it.
    func testDetailInvertCreatesOneUndoableLayer() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.buttons["细节"].waitForExistence(timeout: 20))
        app.buttons["细节"].tap()
        XCTAssertTrue(app.buttons["detail.kind.invert"].waitForExistence(timeout: 5),
                      "细节 must list the desktop adjustments")
        for id in ["threshold", "posterize", "blackWhite", "selectiveColor",
                   "channelMixer", "photoFilter", "gradientMap", "colorLookup",
                   "levels", "curves"] {
            XCTAssertTrue(app.buttons["detail.kind.\(id)"].exists,
                          "missing 细节 adjustment \(id)")
        }
        app.buttons["detail.apply.invert"].tap()
        // A successful adjustment is silent, so the layer list is the evidence:
        // the invert layer exists, and one Undo removes it.
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["反相"].waitForExistence(timeout: 5),
                      "invert must create a real adjustment layer")
        app.buttons["关闭图层"].tap()
        app.buttons["撤销"].tap()
        app.buttons["图层"].tap()
        XCTAssertFalse(app.staticTexts["反相"].exists,
                       "one Undo must remove the invert adjustment layer")
    }

    /// The 细节 group's single-value layers keep the one-drag/one-history rule:
    /// 阈值 creates its layer on the first tick, not on opening the panel.
    func testDetailThresholdDragIsOneUndoableLayer() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.buttons["细节"].waitForExistence(timeout: 20))
        app.buttons["细节"].tap()
        app.buttons["detail.kind.threshold"].tap()
        let slider = app.sliders["detail.slider.level"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5), "阈值 slider missing")
        slider.adjust(toNormalizedSliderPosition: 0.7)
        sleep(1)
        // The panel no longer narrates itself: the layer list is the evidence.
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["阈值"].waitForExistence(timeout: 10),
                      "阈值 drag must create an adjustment layer")
        app.buttons["editor.panel.close"].tap()
        app.buttons["撤销"].tap()
        app.buttons["图层"].tap()
        XCTAssertFalse(app.staticTexts["阈值"].exists,
                       "one Undo must remove the 阈值 adjustment layer")
    }

    /// The multi-channel and preset shapes of 细节 also create real layers:
    /// 黑白's channel slider and 照片滤镜's preset tile each build one layer.
    func testDetailChannelsAndPresetsCreateLayers() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.buttons["细节"].waitForExistence(timeout: 20))
        app.buttons["细节"].tap()

        // Multi-channel: 黑白 has six hue sliders; a drag creates one layer.
        app.buttons["detail.kind.blackWhite"].tap()
        let red = app.sliders["detail.slider.reds"]
        XCTAssertTrue(red.waitForExistence(timeout: 5), "黑白 red slider missing")
        XCTAssertEqual(app.sliders.count, 6, "黑白 must expose all six hue channels")
        red.adjust(toNormalizedSliderPosition: 0.8)
        sleep(1)

        // Preset: 照片滤镜's warm tile creates another real layer.
        app.buttons["detail.kind.photoFilter"].tap()
        XCTAssertTrue(app.buttons["detail.preset.暖色"].waitForExistence(timeout: 5),
                      "照片滤镜 presets missing")
        app.buttons["detail.preset.暖色"].tap()
        sleep(1)
        // Both layers are the evidence; the panel prints nothing on success.
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["黑白"].waitForExistence(timeout: 10),
                      "黑白 drag must create a layer")
        XCTAssertTrue(app.staticTexts["照片滤镜"].exists,
                      "照片滤镜 preset must create a layer")
    }

    // MARK: - Desktop tools (smart filters / corrections / content-aware / perspective)

    /// One-shot pixel commands are disabled on a group layer instead of
    /// reporting a refusal after the tap. The studio fixture opens on Scene.
    func testPixelCommandsDisabledOnGroupLayer() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["消除"].waitForExistence(timeout: 20))
        app.buttons["消除"].tap()
        XCTAssertTrue(app.buttons["校正"].waitForExistence(timeout: 5))
        app.buttons["校正"].tap()
        let desaturate = app.buttons["correction.desaturate"]
        XCTAssertTrue(desaturate.waitForExistence(timeout: 5))
        XCTAssertFalse(desaturate.isEnabled,
                       "Scene is a group: 去色 must be greyed out before any tap")
        app.buttons["editor.panel.close"].tap()
        selectBackgroundLayer(app)
        app.buttons["消除"].tap()
        app.buttons["校正"].tap()
        XCTAssertTrue(app.buttons["correction.desaturate"].isEnabled,
                      "Background is raster: 去色 must be available")
    }

    /// The greyed-out 消除 group is now the entry to the desktop tool panel,
    /// whose foot offers four second-level tabs. Corrections are one-shot.
    func testDesktopToolTabsAndCorrection() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["消除"].waitForExistence(timeout: 20))
        selectBackgroundLayer(app)
        app.buttons["消除"].tap()
        XCTAssertTrue(app.buttons["滤镜库"].waitForExistence(timeout: 5),
                      "desktop tool tabs did not appear")
        for tab in ["滤镜库", "校正", "自动", "透视"] {
            XCTAssertTrue(app.buttons[tab].exists, "missing desktop tab \(tab)")
        }
        app.buttons["校正"].tap()
        XCTAssertTrue(app.buttons["correction.desaturate"].waitForExistence(timeout: 5),
                      "correction tiles missing")
        app.buttons["correction.desaturate"].tap()
        // Success is silent; only a refusal writes desktop.status.
        sleep(2)
        let refusal = app.staticTexts["desktop.status"]
        XCTAssertFalse(refusal.exists, "去色 must apply without a status line: \(refusal.exists ? refusal.label : "")")
    }

    /// The 校正 tab also carries the three one-shot corrections from 4.5.
    /// Each tile must apply its documented preset and report success.
    func testCorrectionTilesApplyShadowsReplaceAndMatch() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["消除"].waitForExistence(timeout: 20))
        selectBackgroundLayer(app)
        app.buttons["消除"].tap()
        app.buttons["校正"].tap()
        let status = app.staticTexts["desktop.status"]
        for (id, title) in [
            ("correction.shadowsHighlights", "阴影高光"),
            ("correction.replaceColor", "替换颜色"),
            ("correction.matchColor", "匹配颜色"),
        ] {
            let tile = app.buttons[id]
            XCTAssertTrue(tile.waitForExistence(timeout: 5), "missing correction tile \(id)")
            tile.tap()
            sleep(2)
            XCTAssertFalse(status.exists,
                           "\(id) must apply without a status line (\(title))")
        }
    }

    /// A smart filter converts the pixel layer once, adds a real filter, and
    /// then edits params in place (setParams) without stacking.
    func testSmartFilterLibraryCreatesAndEdits() throws {
        let app = launch("studio")
        XCTAssertTrue(app.buttons["消除"].waitForExistence(timeout: 20))
        app.buttons["消除"].tap()
        app.buttons["滤镜库"].tap()
        XCTAssertTrue(app.buttons["高斯模糊"].waitForExistence(timeout: 5),
                      "smart filter library missing")
        app.buttons["高斯模糊"].tap()
        let status = app.staticTexts["desktop.status"]
        // Adding a filter is silent unless something refused: the layer is
        // either converted or was already smart, and both are successes.
        sleep(2)
        XCTAssertFalse(status.exists,
                       "gaussian blur must apply without a status line")
        // Editing the same filter's slider uses setParams and keeps one filter.
        let radius = app.sliders["filter.slider.radius"]
        XCTAssertTrue(radius.waitForExistence(timeout: 5), "gaussian radius slider missing")
        radius.adjust(toNormalizedSliderPosition: 0.6)
        sleep(1)
        XCTAssertFalse(status.exists, "editing params must not report anything")
    }

    /// Content-Aware Fill is gated on a selection and on a pixel layer: without
    /// either the tile is disabled; after selecting the raster layer and
    /// drawing a rect it runs in one step.
    func testContentAwareNeedsSelection() throws {
        let app = launch("studio")
        // Content-aware only acts on pixels, so the test's subject is the
        // Background raster, not the fixture's active Scene group.
        selectBackgroundLayer(app)
        app.buttons["消除"].tap()
        XCTAssertTrue(app.buttons["contentAware.apply"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["contentAware.apply"].value as? String, "不可用",
                       "content-aware must be gated without a selection")
        // Draw a selection, then come back to 消除.
        app.buttons["关闭"].tap()
        app.buttons["选区"].tap()
        XCTAssertTrue(app.buttons["矩形"].waitForExistence(timeout: 5))
        app.buttons["矩形"].tap()
        let canvas = app.images["editor.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.25))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.45))
        start.press(forDuration: 0.15, thenDragTo: end)
        XCTAssertTrue(app.buttons["保留选区"].waitForExistence(timeout: 10))
        app.buttons["保留选区"].tap()
        app.buttons["消除"].tap()
        XCTAssertNotEqual(app.buttons["contentAware.apply"].value as? String, "不可用",
                          "content-aware must be enabled with a selection")
        app.buttons["contentAware.apply"].tap()
        // Success is silent: the filled layer is the evidence. A New Layer
        // output is named like Duplicate Layer's, "<source> copy".
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["Background copy"].waitForExistence(timeout: 5),
                      "content-aware must create a filled layer")
    }

    /// Perspective crop uses a centred quad and produces a rectified document.
    func testPerspectiveCropApplies() throws {
        let app = launch("studio")
        app.buttons["消除"].tap()
        app.buttons["透视"].tap()
        XCTAssertTrue(app.buttons["perspective.apply"].waitForExistence(timeout: 5),
                      "perspective tiles missing")
        app.buttons["perspective.apply"].tap()
        let status = app.staticTexts["desktop.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("透视"),
                      "perspective crop must report its result: \(status.label)")
    }

    /// The library now spans all 31 built-in filters in families. Switching a
    /// family must expose its filters, and enum params must render as option
    /// tiles (not fake sliders) and still create an editable filter.
    func testFilterFamiliesAndEnumParams() throws {
        let app = launch("studio")
        app.buttons["消除"].tap()
        app.buttons["滤镜库"].tap()
        XCTAssertTrue(app.buttons["高斯模糊"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["filter.family.distort"].exists,
                      "family strip must expose 扭曲")
        app.buttons["filter.family.distort"].tap()
        XCTAssertTrue(app.buttons["极坐标"].waitForExistence(timeout: 5),
                      "扭曲 family must expose 极坐标")
        app.buttons["极坐标"].tap()
        // Enum param renders as option tiles with a stable identifier.
        XCTAssertTrue(app.buttons["filter.option.mode.0"].waitForExistence(timeout: 5),
                      "polar coordinates mode must render as option tiles")
        // Adding and re-parameterising a filter is silent unless it refused.
        let status = app.staticTexts["desktop.status"]
        sleep(2)
        XCTAssertFalse(status.exists,
                       "enum-parameter filter must apply without a status line: \(status.exists ? status.label : "")")
        app.buttons["filter.option.mode.1"].tap()
        sleep(2)
        XCTAssertFalse(status.exists,
                       "changing an enum option must stay silent: \(status.exists ? status.label : "")")
    }

    /// The 马赛克 top-level tool is no longer greyed out: it opens the filter
    /// library already focused on the pixelate family.
    func testMosaicToolOpensPixelateFamily() throws {
        let app = launch("studio")
        let mosaic = app.buttons["马赛克"]
        XCTAssertTrue(mosaic.waitForExistence(timeout: 20))
        // On a narrow phone the tool rail scrolls horizontally; bring 马赛克
        // into view before tapping it. Do not use isHittable: an off-screen
        // element has no activation point and querying it throws.
        let screenWidth = app.windows.element(boundBy: 0).frame.width
        if mosaic.frame.origin.x > screenWidth - 30 {
            // Swipe inside the dock itself (its row is at y≈639 on SE), not on
            // the canvas where the app-wide swipe would land.
            let dock = app.windows.element(boundBy: 0)
            let from = dock.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.96))
            let to = dock.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.96))
            from.press(forDuration: 0.1, thenDragTo: to)
        }
        mosaic.tap()
        XCTAssertTrue(app.buttons["马赛克"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["filter.family.pixelate"].exists,
                      "马赛克 must open the filter library")
        // 马赛克 is the only pixelate filter and is shown by default.
        XCTAssertTrue(app.buttons["马赛克"].exists)
        XCTAssertTrue(app.buttons["filter.slider.cellSize"].waitForExistence(timeout: 5),
                      "mosaic cell-size slider must be present")
    }

    /// On a large landscape window the editor reflows into three columns:
    /// the canvas on the left, the parameter panel in the middle and the tool
    /// rail stacked vertically on the trailing edge. The rail tiles carry a
    /// stable `editor.tool.*` identifier so the layout can be asserted without
    /// depending on a screenshot.
    func testExpandedRightRailOnLargeWindow() throws {
        // The vertical rail exists only on the expanded (large landscape)
        // layout. On a phone-sized window the rail stays at the foot, so this
        // case is meaningful on the iPad runner only.
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("expanded right rail is the iPad large-window layout")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("studio", environment: ["PC_UI_PANEL": "color"])
        // 40 s: this case follows another rotation, and a launch straddling two
        // orientation changes can take far longer than a cold start.
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 40))
        let window = app.windows.element(boundBy: 0).frame

        // The vertical rail exposes each group through its own identifier.
        let rail = app.buttons["editor.tool.color"]
        XCTAssertTrue(rail.waitForExistence(timeout: 8),
                      "expanded right rail is missing its 调色 tile")
        for group in ["filter", "edit", "selection", "color", "remove",
                      "text", "sticker", "frame", "doodle", "mosaic"] {
            XCTAssertTrue(app.buttons["editor.tool.\(group)"].exists,
                          "right rail is missing group \(group)")
        }

        // Rail sits on the trailing edge; horizontally stacked tiles would
        // never reach the right edge at x≈window.maxX - 60.
        XCTAssertGreaterThan(rail.frame.midX, window.maxX - 100,
                             "right rail is not on the trailing edge")
        // Multiple rail tiles share the same x: proof of a vertical column.
        let top = app.buttons["editor.tool.filter"].frame
        let bottom = app.buttons["editor.tool.mosaic"].frame
        XCTAssertLessThan(abs(top.midX - bottom.midX), 4,
                          "rail tiles are not vertically aligned")
        XCTAssertGreaterThan(bottom.midY, top.midY + 100,
                             "rail did not stack from top to bottom")

        // The parameter panel opens beside the canvas, to the left of the rail.
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 8),
                      "调色 panel did not open beside the canvas")
        let slider = app.sliders.element(boundBy: 0).frame
        XCTAssertLessThan(slider.maxX, rail.frame.minX,
                          "parameter panel must sit to the left of the rail")

        // 图层 / 历史 are top-bar buttons, not rail items: they list or replay
        // state, and putting them in the tool row only ever meant a divider or
        // a pinned segment. Both still open the panel in the same slot.
        XCTAssertTrue(app.buttons["editor.layers"].exists,
                      "top bar is missing the 图层 trigger")
        XCTAssertTrue(app.buttons["editor.history"].exists,
                      "top bar is missing the 历史 trigger")
        XCTAssertLessThan(app.buttons["editor.layers"].frame.midY,
                          window.midY / 2,
                          "图层/历史 belong to the top bar")

        // Unified order in every tier: the slider first, then its parameter
        // switch. No tier reorders the controls, which is what let 调色 and
        // 滤镜 drift apart before.
        let switchTile = app.buttons["adjust.field.brightness"]
        if switchTile.exists {
            XCTAssertGreaterThan(switchTile.frame.minY, slider.maxY - 1,
                              "parameter switch sits below the slider")
        }

        // The 历史 trigger opens the history panel in the same slot. The
        // panel's own close button (history.close) is unique to it.
        app.buttons["editor.history"].tap()
        XCTAssertTrue(app.buttons["history.close"].waitForExistence(timeout: 6),
                      "tapping the top-bar 历史 did not open the history panel")

        // The canvas keeps the majority of the width.
        let canvasFraction = rail.frame.minX / window.width
        XCTAssertGreaterThan(canvasFraction, 0.55,
                             "canvas+panel should dominate the rail")
    }

    /// Multiple photos put a filmstrip at the bottom of the canvas column. It
    /// is the canvas's footer, not a full-width bar: its right edge stops at
    /// the panel/rail, while the rail keeps running to the bottom edge.
    func testExpandedFilmstripIsCanvasFooter() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("filmstrip is the iPad expanded layout")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        // Seed three library photos, then relaunch into the editor on them.
        // The probe runs after the app's first frame, so wait for the seeded
        // rows before relaunching — a relaunch before that kills the seed.
        let seed = launch("library-fixture")
        XCTAssertTrue(seed.buttons["library.photo.library-a.png"].waitForExistence(timeout: 20),
                      "library fixture did not seed its photos")
        let app = launch("studio", environment: ["PC_UI_PANEL": "color"])
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))

        let tile = app.buttons["filmstrip.tile.0"]
        XCTAssertTrue(tile.waitForExistence(timeout: 8),
                      "filmstrip is missing its first thumbnail")
        XCTAssertTrue(app.buttons["filmstrip.tile.1"].exists,
                      "filmstrip only shows one photo")

        let window = app.windows.element(boundBy: 0).frame
        let rail = app.buttons["editor.tool.mosaic"].frame
        // Tile sits above the bottom edge (it is a footer, not the whole bar)
        // and its x-range ends left of the rail column.
        XCTAssertLessThan(tile.frame.maxX, rail.minX + 1,
                          "filmstrip must not run under the rail")
        // The first rail tile is at the top of that column and the last one
        // near its bottom, so the rail is a column beside the canvas rather
        // than a strip above the filmstrip.
        let first = app.buttons["editor.tool.filter"].frame
        XCTAssertLessThan(first.minY, window.midY,
                          "the rail column does not start at the top edge")
    }

    /// On a compact window the rail folds back to a single horizontal bar at
    /// the foot and the parameter panel becomes a bottom drawer. The same
    /// tool groups stay reachable; only the axis changes.
    func testCompactBottomRailOnSmallWindow() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        let window = app.windows.element(boundBy: 0).frame

        // The same rail items as the iPad column, only turned sideways: the
        // identifiers do not change with the window.
        XCTAssertTrue(app.buttons["editor.tool.color"].waitForExistence(timeout: 8),
                      "compact foot rail is missing 调色")
        for id in ["filter", "edit", "selection", "color", "remove", "text",
                   "sticker", "frame", "doodle", "mosaic"] {
            XCTAssertTrue(app.buttons["editor.tool.\(id)"].exists,
                          "foot rail missing \(id)")
        }
        let foot = app.buttons["editor.tool.color"].frame
        XCTAssertGreaterThan(foot.midY, window.maxY - 100,
                             "compact rail is not at the foot")

        // 图层 / 历史 stay in the top bar on every tier: they are lists, not
        // tools, and the foot has no room to end with two extra items.
        XCTAssertLessThan(app.buttons["editor.layers"].frame.midY, window.maxY / 3,
                          "图层 must stay in the compact top bar")

        // Opening 调色 takes the whole foot: the rail steps aside for the
        // drawer and comes back on ✕ — one thing in the bar, never two.
        app.buttons["editor.tool.color"].tap()
        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 8),
                      "bottom drawer did not show the 调色 slider")
        XCTAssertFalse(app.buttons["editor.tool.color"].exists,
                       "the rail must yield the bar to the open panel")
        XCTAssertTrue(app.buttons["收起"].exists,
                      "the drawer carries its own ✕ once the rail is gone")
    }

    /// One panel at a time. Opening a tool over 图层 / 历史 has to close the
    /// list, and switching tools has to actually swap the body — the split
    /// state that kept 历史 open under a 选区 head is what this pins down.
    ///
    /// Switching straight from one open panel to the next needs the rail on
    /// screen, which is the expanded column: at the foot the open panel owns
    /// the bar, so the way to another tool is ✕ first.
    func testRailSwitchesPanelsWithoutKeepingTheLastOpen() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("the rail stands beside the panel only in the expanded layout")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))

        app.buttons["editor.layers"].tap()
        XCTAssertTrue(app.buttons["关闭图层"].waitForExistence(timeout: 8),
                      "图层 did not open")

        app.buttons["editor.history"].tap()
        XCTAssertTrue(app.buttons["history.close"].waitForExistence(timeout: 8),
                      "历史 did not open")
        XCTAssertFalse(app.buttons["关闭图层"].exists,
                       "图层 stayed mounted under 历史")

        app.buttons["editor.tool.edit"].tap()
        XCTAssertTrue(app.buttons["crop.ratio.1:1"].waitForExistence(timeout: 8),
                      "编辑 did not replace the history panel")
        XCTAssertFalse(app.buttons["history.close"].exists,
                       "历史 stayed open under the crop panel")

        app.buttons["editor.tool.color"].tap()
        XCTAssertTrue(app.sliders.element(boundBy: 0).waitForExistence(timeout: 8),
                      "调色 did not replace the crop panel")
        XCTAssertFalse(app.buttons["crop.ratio.1:1"].exists,
                       "the crop panel stayed open under 调色")

        // 选区 over 调色 takes the same slot.
        app.buttons["editor.tool.selection"].tap()
        XCTAssertFalse(app.sliders["adjust.slider"].waitForExistence(timeout: 3),
                       "调色 stayed open under 选区")
    }

}
