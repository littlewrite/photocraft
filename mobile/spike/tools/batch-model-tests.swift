import Foundation

@main
struct BatchModelTests {
    static func main() throws {
        let sources = ["/photos/a.jpg", "/photos/b.jpg", "/photos/c.jpg"]
        let selected: Set<String> = [sources[2], sources[0]]
        let neutral = BatchAdjustments()
        let neutralJSON = try neutral.request(sources: sources, selected: selected, output: "/output")
        let neutralValue = try JSONSerialization.jsonObject(with: Data(neutralJSON.utf8)) as! [String: Any]
        precondition(neutralValue["inputs"] as! [String] == [sources[0], sources[2]], "selection preserves source order and excludes unselected photos")
        precondition((neutralValue["steps"] as! [Any]).isEmpty, "neutral exports do not create empty layers or resample")

        let plan = BatchAdjustments(exposure: 0.7, hue: 12, saturation: -8, sizePercent: 50)
        let request = try plan.request(sources: sources, selected: selected, output: "/output")
        let value = try JSONSerialization.jsonObject(with: Data(request.utf8)) as! [String: Any]
        let steps = value["steps"] as! [[Any]]
        precondition(steps.count == 3)
        precondition(steps[0][0] as! String == "layer.newAdjustmentLayer.exposure")
        precondition((steps[0][1] as! [String: Double])["exposure"] == 0.7)
        precondition(steps[1][0] as! String == "layer.newAdjustmentLayer.hueSaturation")
        precondition((steps[1][1] as! [String: Double])["hue"] == 12)
        precondition((steps[2][1] as! [String: Double]) == ["percent": 50], "resize preserves aspect ratio independently for each source")
        precondition(!request.contains("ai.") && !request.contains("camera."))

        for invalid in [BatchAdjustments(exposure: .nan), BatchAdjustments(hue: 181),
                        BatchAdjustments(saturation: -101), BatchAdjustments(sizePercent: 0)] {
            do {
                _ = try invalid.request(sources: sources, selected: selected, output: "/output")
                preconditionFailure("invalid parameters must fail")
            } catch { }
        }
        do {
            _ = try neutral.request(sources: sources, selected: [], output: "/output")
            preconditionFailure("empty selection must fail")
        } catch { }
        let snapshotJSON = """
        {"id":1,"state":"completedWithErrors","completed":2,"total":2,"cancelRequested":false,
        "output":"/output/batch-1","error":null,"items":[
        {"source":"/photos/a.jpg","state":"succeeded","files":["/output/a.jpg"],"error":null},
        {"source":"/photos/b.jpg","state":"failed","files":[],"error":"Cannot read photo"}]}
        """
        let snapshot = try JSONDecoder().decode(BatchSnapshot.self, from: Data(snapshotJSON.utf8))
        precondition(!snapshot.running && snapshot.items[1].error == "Cannot read photo")
        print("Batch model checks passed: selection, neutral export, adjustment plan, validation, partial failure decoding.")
    }
}
