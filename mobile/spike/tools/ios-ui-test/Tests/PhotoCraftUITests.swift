import XCTest
import UIKit

/// Drives the installed PhotoCraftDemo app through XCUITest. The app is built
/// by `mobile/spike/ios/build.sh`; this bundle only supplies the runner, so the
/// hand-made app does not need an Xcode project of its own. The same suite runs
/// on the iPad and the iPhone SE simulators (headless is fine).
final class PhotoCraftUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ action: String, environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "dev.photocraft.iosspike")
        app.launchEnvironment["PC_SPIKE_ACTION"] = action
        for (key, value) in environment { app.launchEnvironment[key] = value }
        app.launch()
        return app
    }

    /// The 24 MP document blocks the main actor on its first preview render.
    /// Seven value ticks must still share one coalesce key, and one Undo must
    /// remove the adjustment layer rather than stepping back one tick.
    func testLargePhotoDragIsOneHistoryStep() throws {
        let app = launch("adjust-photo", environment: ["PC_DEBUG_COUNTERS": "1"])
        XCTAssertTrue(app.staticTexts["调整"].waitForExistence(timeout: 30),
                      "adjustments sheet did not open")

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

        app.buttons["完成"].tap()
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
        XCTAssertTrue(app.staticTexts["AI 识别"].waitForExistence(timeout: 30),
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
        app.buttons["变换"].tap()
        XCTAssertTrue(app.staticTexts["变换"].waitForExistence(timeout: 5),
                      "transform sheet did not open")
        for button in ["左转 90°", "右转 90°", "水平翻转", "垂直翻转", "应用变换", "重置"] {
            XCTAssertTrue(app.buttons[button].exists, "missing transform control \(button)")
        }
        app.buttons["右转 90°"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '已右转 90°'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "rotation was not applied")
        print("transform status: \(status.label)")
        app.buttons["完成"].tap()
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
        app.buttons["变换"].tap()
        XCTAssertTrue(app.staticTexts["变换"].waitForExistence(timeout: 5))
        let scale = app.sliders.element(boundBy: 0)
        XCTAssertTrue(scale.waitForExistence(timeout: 5), "scale slider missing")
        scale.adjust(toNormalizedSliderPosition: 0.6)
        app.buttons["应用变换"].tap()
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '已应用：'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "scale was not applied")
        print("transform scale status: \(status.label)")
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["撤销"].waitForExistence(timeout: 5))
        app.buttons["撤销"].tap()
    }

    /// Vision body pose has no simulator inference context (P-097), so the
    /// deterministic mock carries a 15-joint skeleton. This proves the result
    /// contract, the Swift parser and the overlay path on the simulator.
    func testPoseSkeletonMockOverlay() throws {
        let app = launch("ai-pose-demo")
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'pose demo: 15 points'")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 25), "pose demo did not report 15 points")
        print("pose status: \(status.label)")
    }

    /// A crop drag must apply through `image.crop`, show the new document
    /// size in the top bar at once, and undo back to the original size.
    func testCropAppliesAndUndoRestoresDocumentSize() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 5),
                      "studio did not report its document size")
        app.buttons["裁切"].tap()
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
        XCTAssertTrue(app.staticTexts["Text"].waitForExistence(timeout: 5),
                      "text panel did not open")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "text field missing")
        field.tap()
        field.typeText("Hello")
        XCTAssertEqual(field.value as? String, "Hello", "field did not commit the typed text")
        app.buttons["Create text layer"].tap()
        let reply = app.staticTexts["Text layer added"]
        XCTAssertTrue(reply.waitForExistence(timeout: 15), "type.create did not succeed")
        print("text reply: \(reply.label)")
        app.buttons["Close"].tap()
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
        app.buttons["收起"].tap()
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
        app.buttons["收起"].tap()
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
        app.buttons["收起"].tap()
    }

    /// A 20 MP photo (6000×3376 raw, EXIF-rotated to a 3376×6000 document)
    /// exports at document size. This is the memory-heavy path: RGBA readback
    /// + UIImage + JPEG in one go.
    func testExportLargePhoto() throws {
        let app = launch("adjust-photo")
        XCTAssertTrue(app.staticTexts["调整"].waitForExistence(timeout: 30),
                      "large photo did not open")
        app.buttons["完成"].tap()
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
        app.buttons["Properties"].tap()
        app.buttons["−10"].tap()
        XCTAssertTrue(app.staticTexts["90%"].waitForExistence(timeout: 5),
                      "opacity did not drop to 90%")
        app.buttons["锁定"].tap()
        XCTAssertTrue(app.buttons["解锁"].waitForExistence(timeout: 5),
                      "lock did not toggle to 解锁")
        app.buttons["Rename"].tap()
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
        app.buttons["Back"].tap()
        let renamed = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Scene2")
        ).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5), "rename did not reach the row")
        print("renamed row: \(renamed.label)")
        app.buttons["收起"].tap()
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
        app.buttons["More"].tap()
        app.buttons["复制"].tap()
        let duplicateStatus = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'layer.duplicate ·'")
        ).firstMatch
        XCTAssertTrue(duplicateStatus.waitForExistence(timeout: 5),
                      "duplicate did not refresh the panel")
        print("duplicate status: \(duplicateStatus.label)")
        app.buttons["Back"].tap()
        let copy = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Scene copy")
        ).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "numbered copy row missing")
        copy.tap()
        app.buttons["More"].tap()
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
        app.buttons["Back"].tap()
        XCTAssertFalse(app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Scene copy")
        ).firstMatch.exists, "deleted copy is still listed")
    }

    /// The synthetic subject mask (Vision segmentation is device-only) shows
    /// both actions; 用作选区 becomes the document selection.
    func testAISubjectMaskActions() throws {
        let app = launch("ai-subject-ui")
        XCTAssertTrue(app.staticTexts["AI 识别"].waitForExistence(timeout: 30),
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
        XCTAssertTrue(app.staticTexts["AI 识别"].waitForExistence(timeout: 30),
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
        XCTAssertTrue(app.staticTexts["AI 识别"].waitForExistence(timeout: 30),
                      "AI sheet did not open")
        XCTAssertTrue(app.staticTexts["人物蒙版"].waitForExistence(timeout: 15),
                      "synthetic subject mask did not arrive")
        app.buttons["用作选区"].tap()
        XCTAssertTrue(app.buttons["已设为选区"].waitForExistence(timeout: 5),
                      "selection was not applied")
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.buttons["调整"].waitForExistence(timeout: 10),
                      "editor did not return after closing the AI sheet")
        app.buttons["调整"].tap()
        let slider = app.sliders.element(boundBy: 0)
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "adjustment slider missing")
        slider.adjust(toNormalizedSliderPosition: 0.7)
        let status = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "亮度/对比度 · 图层")
        ).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10),
                      "adjustment did not create the masked layer")
        print("subject adjustment: \(status.label)")
    }

    /// Editor chrome and the layers panel on the seven-layer studio project.
    func testEditorChromeAndLayers() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        for button in ["撤销", "重做", "图层", "移动", "变换", "裁切", "文字", "调整", "选区"] {
            XCTAssertTrue(app.buttons[button].exists, "missing editor control \(button)")
        }
        app.buttons["图层"].tap()
        let layerTitle = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layerTitle.waitForExistence(timeout: 5), "layers panel did not open")
        print("layers title: \(layerTitle.label)")
        let sceneRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scene'")).firstMatch
        XCTAssertTrue(sceneRow.waitForExistence(timeout: 5), "studio layer list missing")
        print("first layer row: \(sceneRow.label)")
    }

    /// Resize the actual host bounds across the shared breakpoint while a
    /// transform draft is open. The draft and document stay alive in place.
    func testAdaptiveWorkspacePreservesTransformDraft() throws {
        let app = launch("layout-fixture")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["变换"].tap()
        let rotation = app.sliders.element(boundBy: 1)
        XCTAssertTrue(rotation.waitForExistence(timeout: 5))
        rotation.adjust(toNormalizedSliderPosition: 0.7)
        let before = rotation.value as? String
        XCTAssertNotNil(before)
        app.buttons["Narrow window"].tap()
        XCTAssertEqual(rotation.value as? String, before, "resize lost the transform draft")
        let narrowCanvas = app.images["editor.canvas"]
        let inspector = app.otherElements["editor.inspector"].firstMatch
        XCTAssertTrue(inspector.waitForExistence(timeout: 5))
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertLessThan(narrowCanvas.frame.maxY, inspector.frame.minY + 1,
                              "narrow window did not place the inspector below the canvas")
        }
        app.buttons["Wide window"].tap()
        XCTAssertEqual(rotation.value as? String, before, "expansion lost the transform draft")
        XCTAssertLessThanOrEqual(inspector.frame.maxX, app.windows.firstMatch.frame.maxX + 1)
        XCTAssertLessThanOrEqual(inspector.frame.maxY, app.windows.firstMatch.frame.maxY + 1)
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertLessThan(narrowCanvas.frame.maxX, inspector.frame.minX + 1,
                              "wide window did not place the inspector beside the canvas")
        }
        app.buttons["完成"].tap()
        app.buttons["图层"].tap()
        XCTAssertTrue(app.staticTexts["图层 7"].waitForExistence(timeout: 5),
                      "resizing reset the document")
    }

    func testOpeningInspectorEndsCropWithoutChangingDocument() throws {
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 20))
        app.buttons["裁切"].tap()
        XCTAssertTrue(app.buttons["应用裁切"].waitForExistence(timeout: 5))
        let canvas = app.images["editor.canvas"]
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7))
        start.press(forDuration: 0.15, thenDragTo: end)
        app.buttons["变换"].tap()
        XCTAssertTrue(app.buttons["应用变换"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["应用裁切"].exists,
                       "an old crop frame must not survive the inspector's viewport resize")
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["1600×1200"].exists)
        app.buttons["裁切"].tap()
        XCTAssertTrue(app.buttons["应用裁切"].waitForExistence(timeout: 5))
    }

    func testAdaptiveWorkspaceKeepsDraftThroughRotation() throws {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("studio")
        XCTAssertTrue(app.staticTexts["PhotoCraft"].waitForExistence(timeout: 20))
        app.buttons["变换"].tap()
        let rotation = app.sliders.element(boundBy: 1)
        XCTAssertTrue(rotation.waitForExistence(timeout: 5))
        rotation.adjust(toNormalizedSliderPosition: 0.65)
        let before = rotation.value as? String
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 5))
        XCTAssertEqual(rotation.value as? String, before)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(rotation.value as? String, before)
        XCTAssertTrue(app.buttons["完成"].isHittable)
    }

    /// Real PNG inputs, selection exclusion and exported-copy reopening through
    /// the shared batch panel. System picker permissions are tested separately.
    func testGeneralBatchCreatesSelectedCopies() throws {
        let app = launch("batch-fixture")
        XCTAssertTrue(app.staticTexts["Batch processing"].waitForExistence(timeout: 20))
        let excluded = app.buttons["batch.source.batch-b.png"]
        XCTAssertTrue(excluded.waitForExistence(timeout: 5))
        excluded.tap()
        XCTAssertTrue(app.staticTexts["Selected: 1 / 2"].exists)
        app.buttons["Apply and create copies"].tap()
        let status = app.staticTexts["batch.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        let completed = NSPredicate(format: "label == 'Completed'")
        expectation(for: completed, evaluatedWith: status)
        waitForExpectations(timeout: 30)
        let copies = app.buttons.matching(identifier: "Open processed copy")
        if !copies.firstMatch.isHittable { app.swipeUp() }
        XCTAssertEqual(copies.count, 1, "deselected photo must not be processed")
        copies.firstMatch.tap()
        XCTAssertTrue(app.buttons["editor.files"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Batch processing"].exists)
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
        XCTAssertEqual(app.staticTexts["library.selectionCount"].label, "2 selected")
        app.buttons["library.batch"].tap()
        XCTAssertTrue(app.staticTexts["Selected: 2 / 2"].waitForExistence(timeout: 5))
        app.buttons["Apply and create copies"].tap()
        let completed = NSPredicate(format: "label == 'Completed'")
        let status = app.staticTexts["batch.status"]
        expectation(for: completed, evaluatedWith: status)
        waitForExpectations(timeout: 30)
        let result = app.buttons["Open processed copy"].firstMatch
        if !result.isHittable { app.swipeUp() }
        result.tap()
        XCTAssertTrue(app.buttons["editor.files"].waitForExistence(timeout: 10))
        app.buttons["图层"].tap()
        let layers = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '图层 '")).firstMatch
        XCTAssertTrue(layers.waitForExistence(timeout: 5))
        let before = layers.label
        app.buttons["收起"].tap()
        app.buttons["editor.library"].tap()
        XCTAssertTrue(app.buttons["library.resume"].waitForExistence(timeout: 5))
        app.buttons["library.select"].tap()
        app.buttons["library.photo.library-c.png"].tap()
        XCTAssertTrue(app.alerts["Open another document?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        app.buttons["library.resume"].tap()
        app.buttons["图层"].tap()
        XCTAssertEqual(layers.label, before, "returning through the library must keep the edited document")
        app.buttons["收起"].tap()
        app.buttons["editor.files"].tap()
        app.buttons["保存"].tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'saved '")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        app.buttons["打开…"].tap()
        XCTAssertTrue(app.alerts["Open another document?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(saved.exists)
        app.buttons["Close"].tap()
        app.buttons["editor.library"].tap()
        app.buttons["navigation.projects"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'project.Project-'")).firstMatch.waitForExistence(timeout: 5))
        print("LIBRARY ACCESSIBILITY:\n\(app.debugDescription)")
    }

    func testLibrarySurvivesRelaunchAndSupportsProjectEntry() throws {
        let app = launch("library-fixture")
        XCTAssertTrue(app.buttons["library.photo.library-a.png"].waitForExistence(timeout: 20))
        app.terminate()
        app.launchEnvironment["PC_SPIKE_ACTION"] = "library"
        app.launch()
        XCTAssertTrue(app.buttons["library.photo.library-a.png"].waitForExistence(timeout: 10))
        app.buttons["navigation.projects"].tap()
        app.buttons["projects.new"].tap()
        XCTAssertTrue(app.staticTexts["1600×1200"].waitForExistence(timeout: 10))
        app.buttons["editor.library"].tap()
        XCTAssertTrue(app.buttons["navigation.camera"].waitForExistence(timeout: 5))
        app.buttons["navigation.camera"].tap()
        XCTAssertTrue(app.buttons["关闭相机"].waitForExistence(timeout: 10))
        app.buttons["关闭相机"].tap()
        XCTAssertTrue(app.buttons["navigation.library"].waitForExistence(timeout: 5))
        print("LIBRARY ACCESSIBILITY:\n\(app.debugDescription)")
    }

}
