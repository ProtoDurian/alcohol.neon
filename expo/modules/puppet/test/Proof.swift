import Foundation

private struct Frame: Decodable {
    let clip: String
    let t: Double
    let count: Int
    let points: [[Double]]
}

private func rig(_ pose: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: "expo/assets/wisp-\(pose).puppet.json"))
}

private func fixtures(_ pose: String, aspect: Double) throws -> Int {
    let file = URL(fileURLWithPath: "test/fixtures/puppet/wisp-\(pose).expected.json")
    let cases = try JSONDecoder().decode([Frame].self, from: Data(contentsOf: file))
    let engine = try Engine(data: rig(pose), hidden: [])
    precondition(abs(engine.stageWidth / engine.stageHeight - aspect) < 1e-6)
    var worst = 0.0
    for frame in cases {
        // Reset held parameters before each independent sample.
        engine.tick(frame.clip, delta: 0, still: true, awake: nil, error: false)
        engine.tick(frame.clip, delta: frame.t, still: false, awake: nil, error: false)
        precondition(engine.count == frame.count && engine.count % 3 == 0, "\(pose) \(frame.clip) at \(frame.t)")
        precondition(engine.indices.prefix(engine.count).allSatisfy { Int($0) < engine.colors.count })
        precondition(engine.indices.dropFirst(engine.count).allSatisfy { $0 == 0 })
        for point in frame.points {
            let offset = Int(point[0]) * 2
            for axis in 0...1 {
                worst = max(worst, abs(Double(engine.vertices[offset + axis]) - point[axis + 1]))
                worst = max(worst, abs(Double(engine.textures[offset + axis]) - point[axis + 3]))
            }
        }
    }
    print("\(pose) \(cases.count) frames, worst error \(worst)")
    // Allow for binary representation of a decimal half-thousandth.
    precondition(worst <= 0.0005 + 1e-12)
    return cases.count
}

private func playback() throws {
    let file = try rig("hanging")
    let engine = try Engine(data: file, hidden: [])
    engine.tick("climb", delta: 10, still: false, awake: nil, error: false)
    let along = engine.parameter("along")
    precondition(along > 0.2)
    for _ in 0..<20 {
        engine.tick("swing", delta: 0.1, still: false, awake: nil, error: false)
        precondition(abs(engine.parameter("along") - along) < 0.01)
    }
    engine.tick("climb", delta: 0.1, still: false, awake: nil, error: false)
    precondition(abs(engine.parameter("along") - along) < 0.01)
    engine.tick("climb", delta: 3, still: false, awake: nil, error: false)
    precondition(engine.parameter("along") > along + 0.05)
    precondition(!engine.tick("swing", delta: 1, still: true, awake: nil, error: false))
    let rest = try Engine(data: file, hidden: [])
    rest.tick("swing", delta: 0, still: true, awake: nil, error: false)
    precondition(engine.vertices == rest.vertices)

    let sitting = try Engine(data: rig("sitting"), hidden: [])
    precondition(!sitting.tick("cheer", delta: 3.9, still: false, awake: nil, error: false))
    precondition(sitting.tick("cheer", delta: 0.1, still: false, awake: nil, error: false))
    precondition(!sitting.tick("cheer", delta: 0.1, still: false, awake: nil, error: false))
    sitting.tick("wave", delta: 0.4, still: false, awake: nil, error: false)
    sitting.tick("cheer", delta: 0.4, still: false, awake: nil, error: false)
    let restarted = try Engine(data: rig("sitting"), hidden: [])
    restarted.tick("cheer", delta: 0.4, still: false, awake: nil, error: false)
    precondition(sitting.vertices == restarted.vertices)
    precondition(!sitting.tick("cheer", delta: 10, still: true, awake: nil, error: false))
    let sample = try Engine(data: rig("sitting"), hidden: [])
    sample.tick("cheer", delta: 1.1, still: false, awake: nil, error: false)
    precondition(sitting.count == sample.count && sitting.indices == sample.indices)
    for index in sitting.indices.prefix(sitting.count).map(Int.init) {
        precondition(sitting.colors[index] == sample.colors[index])
        for offset in index * 2...index * 2 + 1 {
            precondition(sitting.vertices[offset] == sample.vertices[offset])
            precondition(sitting.textures[offset] == sample.textures[offset])
        }
    }
}

private func hill() throws {
    let file = try rig("crawling")
    let engine = try Engine(data: file, hidden: [])
    let rest = try Engine(data: file, hidden: [])
    engine.tick("rest", delta: 1, still: true, awake: false, error: false)
    rest.tick("rest", delta: 3, still: false, awake: nil, error: false)
    precondition(engine.vertices == rest.vertices)
    engine.tick("rest", delta: 1, still: true, awake: true, error: true)
    precondition(engine.parameter("head") == -7 && engine.parameter("wing") == 0)
    precondition(engine.parameter("blink") == 0 && engine.parameter("breath") == 0.5)
    precondition(abs(engine.parameter("smile") - 0.2) < 1e-9)

    let waking = try Engine(data: file, hidden: [])
    waking.tick("rest", delta: 0, still: false, awake: false, error: false)
    waking.tick("rest", delta: 0.21, still: false, awake: true, error: false)
    let idle = try Engine(data: file, hidden: [])
    idle.tick("rest", delta: 0.21 * 0.8, still: false, awake: nil, error: false)
    precondition(abs(waking.parameter("smile") - (idle.parameter("smile") + 1) / 2) < 1e-9)
    for delta in [0.34, 1.7] {
        waking.tick("rest", delta: delta, still: false, awake: true, error: false)
        precondition(abs(waking.parameter("wing") - 48) < 1e-9)
    }
    waking.tick("rest", delta: 1.25, still: false, awake: true, error: false)
    precondition(abs(waking.parameter("blink") - 1) < 1e-9)
    waking.tick("rest", delta: 0.6, still: false, awake: false, error: false)
    let sleeping = try Engine(data: file, hidden: [])
    sleeping.tick("rest", delta: 4.1 * 0.8, still: false, awake: nil, error: false)
    precondition(waking.vertices == sleeping.vertices)
}

private func hiddenParts() throws {
    struct Parts: Decodable {
        struct Part: Decodable { let name: String; let vertices: Int }
        let parts: [Part]
    }
    let file = try rig("hanging")
    let hidden: Set<String> = ["branch0", "branch1", "branch2", "wingFar", "bug", "wingNear"]
    let source = try Engine.Source(data: file)
    let full = try Engine(source: source, hidden: [])
    let filtered = try Engine(source: source, hidden: hidden)
    full.tick("swing", delta: 0, still: false, awake: nil, error: false)
    filtered.tick("swing", delta: 0, still: false, awake: nil, error: false)
    let parts = try JSONDecoder().decode(Parts.self, from: file).parts
    var visible = Set<Int>()
    var start = 0
    for part in parts {
        let end = start + part.vertices
        if !hidden.contains(part.name) { visible.formUnion(start..<end) }
        start = end
    }
    let expected = full.indices.prefix(full.count).filter { visible.contains(Int($0)) }
    precondition(Array(filtered.indices.prefix(filtered.count)) == expected)
    for index in expected.map(Int.init) {
        precondition(filtered.colors[index] == full.colors[index])
        for offset in index * 2...index * 2 + 1 {
            precondition(filtered.vertices[offset] == full.vertices[offset])
            precondition(filtered.textures[offset] == full.textures[offset])
        }
    }
    // A second player must not move the first player's bones or clip clock.
    filtered.tick("climb", delta: 3, still: false, awake: nil, error: false)
    full.tick("swing", delta: 0.5, still: false, awake: nil, error: false)
    let fresh = try Engine(data: file, hidden: [])
    fresh.tick("swing", delta: 0.5, still: false, awake: nil, error: false)
    precondition(full.vertices == fresh.vertices && full.indices == fresh.indices)
}

private func timing(_ pose: String, _ clip: String, awake: Bool? = nil) throws {
    let engine = try Engine(data: rig(pose), hidden: [])
    for _ in 0..<1000 {
        engine.tick(clip, delta: 1 / 60, still: false, awake: awake, error: false)
    }
    let elapsed = (0..<1500).map { _ in
        let start = DispatchTime.now().uptimeNanoseconds
        engine.tick(clip, delta: 1 / 60, still: false, awake: awake, error: false)
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    }.sorted()
    print("\(pose) \(clip) " + String(format: "median %.3f ms, p95 %.3f ms", elapsed[750], elapsed[1425]))
}

@main
struct Proof {
    static func main() throws {
        var total = try fixtures("sitting", aspect: 1)
        total += try fixtures("crawling", aspect: 860 / 540)
        total += try fixtures("hanging", aspect: 776 / 484)
        precondition(total == 84)
        try playback()
        try hill()
        try hiddenParts()
        print("Playback, still poses, hill and hidden parts passed")
        try timing("sitting", "cheer")
        try timing("crawling", "crawl")
        try timing("crawling", "rest", awake: true)
        try timing("hanging", "climb")
    }
}
