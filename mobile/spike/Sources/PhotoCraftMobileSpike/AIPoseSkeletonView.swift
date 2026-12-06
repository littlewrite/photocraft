import SwiftUI

/// One joint already mapped from normalized document coordinates to the
/// canvas view. The shared skeleton view only draws points and bones, so the
/// host keeps its own view-transform type.
public struct AIPoseJoint: Identifiable {
    public let id: Int
    public let label: String
    public let person: Int
    public let point: CGPoint

    public init(id: Int, label: String, person: Int, point: CGPoint) {
        self.id = id
        self.label = label
        self.person = person
        self.point = point
    }
}

/// Pose skeleton over the canvas. CrossSwift paints Capsules and Circles
/// reliably but custom Paths are not dependable on Android (P-094), so each
/// bone is a rotated Capsule between its two joints and each joint is a dot.
public struct AIPoseSkeletonView: View {
    public var joints: [AIPoseJoint]
    public var size: CGSize

    public init(joints: [AIPoseJoint], size: CGSize) {
        self.joints = joints
        self.size = size
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(bones.enumerated()), id: \.offset) { _, bone in
                let a = bone.0.point
                let b = bone.1.point
                let dx = b.x - a.x
                let dy = b.y - a.y
                let length = max(1, sqrt(dx * dx + dy * dy))
                let angle = atan2(dy, dx) * 180 / .pi
                ZStack(alignment: .topLeading) {
                    Capsule()
                        .fill(Color.green.opacity(0.9))
                        .frame(width: length, height: 3)
                        .rotationEffect(.degrees(angle))
                        .offset(x: (a.x + b.x) / 2 - length / 2,
                                y: (a.y + b.y) / 2 - 1.5)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            ForEach(joints) { joint in
                Circle()
                    .fill(Color.yellow)
                    .frame(width: 7, height: 7)
                    .offset(x: joint.point.x - 3.5, y: joint.point.y - 3.5)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var bones: [(AIPoseJoint, AIPoseJoint)] {
        var byPerson: [Int: [String: AIPoseJoint]] = [:]
        for joint in joints {
            byPerson[joint.person, default: [:]][joint.label] = joint
        }
        var result: [(AIPoseJoint, AIPoseJoint)] = []
        for person in byPerson.keys.sorted() {
            let map = byPerson[person] ?? [:]
            for (first, second) in AIPoseSkeleton.bones {
                if let a = map[first], let b = map[second] {
                    result.append((a, b))
                }
            }
        }
        return result
    }
}
