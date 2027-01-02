import Foundation

// Foundation only: the iOS player and Linux fixture proof use this same engine.
private enum RigError: Error { case invalidData }

private struct Curve {
    let keys: [[Double]]
    let slopes: [Double]

    init(_ keys: [[Double]], cubic: Bool) {
        self.keys = keys
        var slopes = [Double](repeating: 0, count: keys.count)
        if cubic && keys.count > 2 {
            for i in 1..<(keys.count - 1) {
                let before = keys[i - 1], current = keys[i], after = keys[i + 1]
                let a = (current[1] - before[1]) / (current[0] - before[0])
                let b = (after[1] - current[1]) / (after[0] - current[0])
                if a * b > 0 { slopes[i] = 2 * a * b / (a + b) }
            }
        }
        self.slopes = cubic ? slopes : []
    }

    func at(_ time: Double) -> Double {
        if time <= keys[0][0] { return keys[0][1] }
        if time >= keys[keys.count - 1][0] { return keys[keys.count - 1][1] }
        var i = 0
        while time >= keys[i + 1][0] { i += 1 }
        let a = keys[i], b = keys[i + 1]
        let h = b[0] - a[0], u = (time - a[0]) / h
        if slopes.isEmpty { return a[1] + (b[1] - a[1]) * u }
        let u2 = u * u, u3 = u2 * u
        return (2 * u3 - 3 * u2 + 1) * a[1] + (u3 - 2 * u2 + u) * h * slopes[i]
            + (-2 * u3 + 3 * u2) * b[1] + (u3 - u2) * h * slopes[i + 1]
    }
}

private struct Track: Decodable {
    struct Oscillator: Decodable {
        let amp: [[Double]]
        let hz: Double
        let phase: Double?
    }

    let keys: Curve?
    let amplitude: Curve?
    let frequency: Double
    let phase: Double
    enum CodingKeys: String, CodingKey { case keys, osc }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        keys = try values.decodeIfPresent([[Double]].self, forKey: .keys).map { Curve($0, cubic: true) }
        let osc = try values.decodeIfPresent(Oscillator.self, forKey: .osc)
        amplitude = osc.map { Curve($0.amp, cubic: true) }
        frequency = 2 * .pi * (osc?.hz ?? 0)
        phase = osc?.phase ?? 0
    }

    func at(_ time: Double, rest: Double) -> Double {
        let base = keys?.at(time) ?? rest
        guard let amplitude else { return base }
        return base + amplitude.at(time) * sin(frequency * time + phase)
    }
}

private struct ClipData: Decodable {
    let duration: Double
    let once: Bool?
    let tracks: [String: Track]
}

private final class Clip {
    let duration: Double
    let once: Bool
    let tracks: [Track?]
    var stopped = 0.0

    init(_ data: ClipData, names: [String]) {
        duration = data.duration
        once = data.once ?? false
        tracks = names.map { data.tracks[$0] }
    }
}

// A driver is a sum of products. Each factor names a parameter and may
// carry a piecewise linear curve. Resolve names once, when loading the rig.
private struct Factor: Decodable {
    let index: Int
    let curve: Curve?

    init(from decoder: Decoder) throws {
        var values = try decoder.unkeyedContainer()
        let name = try values.decode(String.self)
        guard let params = decoder.userInfo[.parameters] as? [String: Int],
              let index = params[name] else { throw RigError.invalidData }
        self.index = index
        curve = values.isAtEnd ? nil : Curve(try values.decode([[Double]].self), cubic: false)
    }
}

private extension CodingUserInfoKey {
    static let parameters = CodingUserInfoKey(rawValue: "puppet.parameters")!
}

private struct Term: Decodable {
    let coefficient: Double
    let factors: [Factor]

    init(from decoder: Decoder) throws {
        var values = try decoder.unkeyedContainer()
        coefficient = try values.decode(Double.self)
        var factors: [Factor] = []
        while !values.isAtEnd { factors.append(try values.decode(Factor.self)) }
        self.factors = factors
    }
}

private struct Driver: Decodable {
    let terms: [Term]

    init(from decoder: Decoder) throws {
        terms = try decoder.singleValueContainer().decode([Term].self)
    }

    func value(_ pose: [Double]) -> Double {
        var sum = 0.0
        for term in terms {
            var value = term.coefficient
            for factor in term.factors {
                let parameter = pose[factor.index]
                value *= factor.curve?.at(parameter) ?? parameter
                if value == 0 { break }
            }
            sum += value
        }
        return sum
    }
}

private final class Matrix {
    var a = 0.0, b = 0.0, c = 0.0, d = 0.0, e = 0.0, f = 0.0
    func x(_ x: Double, _ y: Double) -> Double { a * x + c * y + e }
    func y(_ x: Double, _ y: Double) -> Double { b * x + d * y + f }
}

private struct BoneData: Decodable {
    struct Follow: Decodable {
        let bone: String
        let point: [Double]
        let by: Driver
    }
    let name: String
    let parent: String?
    let x: Double, y: Double
    let rot: Driver?, sx: Driver?, sy: Driver?, tx: Driver?, ty: Driver?
    let follow: [Follow]?
}

private struct Bone {
    let data: BoneData
    let matrix: Matrix
    let parent: Matrix?
    let follows: [(BoneData.Follow, Matrix)]

    init(_ data: BoneData, matrices: [String: Matrix]) throws {
        self.data = data
        guard let matrix = matrices[data.name] else { throw RigError.invalidData }
        self.matrix = matrix
        parent = data.parent.flatMap { matrices[$0] }
        follows = try (data.follow ?? []).map { follow in
            guard let source = matrices[follow.bone] else { throw RigError.invalidData }
            return (follow, source)
        }
    }

    func transform(_ pose: [Double]) {
        let angle = (data.rot?.value(pose) ?? 0) * .pi / 180
        let sx = data.sx?.value(pose) ?? 1, sy = data.sy?.value(pose) ?? 1
        var tx = data.tx?.value(pose) ?? 0, ty = data.ty?.value(pose) ?? 0
        for (follow, source) in follows {
            let weight = follow.by.value(pose)
            if weight == 0 { continue }
            let x = follow.point[0], y = follow.point[1]
            tx += weight * (source.x(x, y) - x)
            ty += weight * (source.y(x, y) - y)
        }
        let cosine = cos(angle), sine = sin(angle)
        let a = cosine * sx, b = sine * sx, c = -sine * sy, d = cosine * sy
        let e = data.x + tx - a * data.x - c * data.y
        let f = data.y + ty - b * data.x - d * data.y
        if let p = parent {
            matrix.a = p.a * a + p.c * b
            matrix.b = p.b * a + p.d * b
            matrix.c = p.a * c + p.c * d
            matrix.d = p.b * c + p.d * d
            matrix.e = p.x(e, f)
            matrix.f = p.y(e, f)
        } else {
            matrix.a = a
            matrix.b = b
            matrix.c = c
            matrix.d = d
            matrix.e = e
            matrix.f = f
        }
    }
}

private extension Data {
    func shorts() -> [UInt16] {
        withUnsafeBytes { bytes in
            (0..<(count / 2)).map { i in
                UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self))
            }
        }
    }

    func coordinates() -> [Double] {
        shorts().map { Double(Int16(bitPattern: $0)) }
    }
}

private struct PartData: Decodable {
    struct MorphData: Decodable {
        let by: Driver
        let xy: Data?, uv: Data?
    }
    let name: String
    let like: String?
    let mirror: Double?
    let vertices: Int?
    let tri: Data?, xy: Data?, uv: Data?, weights: Data?
    let bones: [String]?
    let tint: [Double]?
    let opacity: Driver?
    let morphs: [MorphData]?
}

private final class Morph {
    let driver: Driver
    let xy: [Double]?, uv: [Double]?
    var weight = 0.0

    init(driver: Driver, xy: [Double]?, uv: [Double]?) {
        self.driver = driver
        self.xy = xy
        self.uv = uv
    }

    func mirrored() -> Morph {
        let flipped = xy?.enumerated().map { i, item in i.isMultiple(of: 2) ? -item : item }
        return Morph(driver: driver, xy: flipped, uv: uv)
    }
}

private func channel(_ value: Double) -> UInt32 {
    UInt32(max(0, min(255, (value * 255).rounded())))
}

private struct Part {
    let start: Int
    let size: Int
    let triangles: [UInt16]
    let opacity: Driver?
    let bones: [Matrix]
    let weights: [UInt8]
    let tint: UInt32
    let xy: [Double], uv: [Double]
    let morphs: [Morph]

    init(_ data: PartData, start: Int, source: Part?, matrices: [String: Matrix]) throws {
        self.start = start
        opacity = data.opacity
        if let names = data.bones {
            bones = try names.map { name in
                guard let matrix = matrices[name] else { throw RigError.invalidData }
                return matrix
            }
        } else {
            bones = source?.bones ?? []
        }
        if let source {
            size = source.size
            triangles = source.triangles
            weights = source.weights
            tint = source.tint
            uv = source.uv
            let mirror = (data.mirror ?? 0) * 64
            xy = source.xy.enumerated().map { i, item in i.isMultiple(of: 2) ? mirror - item : item }
            morphs = source.morphs.map { $0.mirrored() }
        } else {
            guard let size = data.vertices, let tri = data.tri, let xy = data.xy, let uv = data.uv else {
                throw RigError.invalidData
            }
            self.size = size
            triangles = tri.shorts()
            weights = Array(data.weights ?? Data())
            let rgb = data.tint ?? [1, 1, 1]
            tint = (channel(rgb[0]) << 16) | (channel(rgb[1]) << 8) | channel(rgb[2])
            self.xy = xy.coordinates()
            self.uv = uv.shorts().map(Double.init)
            morphs = (data.morphs ?? []).map {
                Morph(driver: $0.by, xy: $0.xy?.coordinates(), uv: $0.uv?.coordinates())
            }
        }
        guard !bones.isEmpty, xy.count == size * 2, uv.count == size * 2,
              bones.count == 1 || weights.count == size * bones.count else { throw RigError.invalidData }
    }
}

private struct Rig: Decodable {
    struct Parameter: Decodable { let rest: Double }
    struct Stage: Decodable { let x: Double, y: Double, w: Double, h: Double }
    let stage: Stage
    let params: [String: Parameter]
    let bones: [BoneData]
    let parts: [PartData]
    let clips: [String: ClipData]
}

final class Engine {
    let stageX: Double, stageY: Double, stageWidth: Double, stageHeight: Double
    private let parameters: [String: Int]
    private let resume: Bool
    private let rest: [Double]
    private var pose: [Double]
    private var held: [Double]
    private let clips: [String: Clip]
    private let transforms: [Bone]
    private let head: Matrix?
    private let parts: [Part]

    private(set) var vertices: [Float]
    private(set) var textures: [Float]
    private(set) var colors: [UInt32]
    private(set) var indices: [UInt16]
    private(set) var count = 0

    // Decode the immutable tracks and packed artwork once. Bones, clip clocks
    // and mesh buffers below still belong to the individual player.
    struct Source {
        fileprivate let rig: Rig
        fileprivate let names: [String]
        fileprivate let ids: [String: Int]

        init(data: Data) throws {
            struct Parameters: Decodable { let params: [String: Rig.Parameter] }
            let decoder = JSONDecoder()
            let params = try decoder.decode(Parameters.self, from: data).params
            names = params.keys.sorted()
            ids = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
            decoder.userInfo[.parameters] = ids
            rig = try decoder.decode(Rig.self, from: data)
        }
    }

    convenience init(data: Data, hidden: Set<String>) throws {
        try self.init(source: Source(data: data), hidden: hidden)
    }

    init(source: Source, hidden: Set<String>) throws {
        let rig = source.rig
        let params = rig.params
        let names = source.names
        stageX = rig.stage.x
        stageY = rig.stage.y
        stageWidth = rig.stage.w
        stageHeight = rig.stage.h
        parameters = source.ids
        resume = params["along"] != nil
        rest = names.map { params[$0]!.rest }
        pose = rest
        held = rest
        clips = rig.clips.mapValues { Clip($0, names: names) }
        let matrices = Dictionary(uniqueKeysWithValues: rig.bones.map { ($0.name, Matrix()) })
        head = matrices["head"]
        transforms = try rig.bones.map { try Bone($0, matrices: matrices) }

        // Allocate in file order, including hidden parts. A mirror can still
        // use its hidden source, and the visible triangle offsets stay stable.
        var made: [String: Part] = [:]
        var visible: [Part] = []
        var size = 0, capacity = 0
        for data in rig.parts {
            let source = data.like.flatMap { made[$0] }
            let part = try Part(data, start: size, source: source, matrices: matrices)
            made[data.name] = part
            if !hidden.contains(data.name) { visible.append(part) }
            size += part.size
            capacity += part.triangles.count
        }
        parts = visible
        vertices = [Float](repeating: 0, count: size * 2)
        textures = [Float](repeating: 0, count: size * 2)
        colors = [UInt32](repeating: .max, count: size)
        indices = [UInt16](repeating: 0, count: capacity)
    }

    private var active: Clip?
    private var time = 0.0, blend = 0.0
    private var awakeTarget: Bool?
    private var woke = 0.0, care = 0.0, startCare = 0.0, careElapsed = 0.0
    private var wasStill = false

    func parameter(_ name: String) -> Double { pose[parameters[name]!] }
    func headX() -> Double { head?.x(676, 190) ?? 676 }
    func headY() -> Double { head?.y(676, 190) ?? 190 }

    private func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    private func sample(_ clip: Clip, seconds: Double, mix: Double = 1) {
        let d = clip.duration
        let t = clip.once ? min(d, max(0, seconds)) :
            (seconds.truncatingRemainder(dividingBy: d) + d).truncatingRemainder(dividingBy: d)
        for i in pose.indices {
            let value = clip.tracks[i]?.at(t, rest: rest[i]) ?? (resume && active != nil ? held[i] : rest[i])
            pose[i] = held[i] + (value - held[i]) * mix
        }
    }

    private func play(_ clip: Clip, delta: Double) -> Bool {
        let previous = active
        if previous !== clip {
            if resume { previous?.stopped = time }
            held = pose
            blend = previous == nil ? 1 : 0
            time = resume && previous != nil ? clip.stopped : 0
            active = clip
        }
        let before = Int(time / clip.duration)
        time += delta
        blend = min(1, blend + delta / 0.35)
        sample(clip, seconds: time, mix: smooth(blend))
        return Int(time / clip.duration) > before
    }

    private func mix(_ name: String, _ target: Double) {
        let i = parameters[name]!
        pose[i] += (target - pose[i]) * care
    }

    private func flap(_ since: Double, _ start: Double) -> Double {
        let t = (since - start) / 0.7
        return t > 0 && t < 1 ? 48 * sin(t * .pi) : 0
    }

    private func hill(delta: Double, still: Bool, awake: Bool, error: Bool) {
        if awake != awakeTarget || still != wasStill {
            if awakeTarget == nil && awake { care = 1 }
            if awake { woke = time }
            awakeTarget = awake
            startCare = care
            careElapsed = 0
        }
        let target = awake ? 1.0 : 0.0
        if still {
            care = target
        } else {
            time += delta
            careElapsed += delta
            let duration = awake ? 0.42 : 0.6
            care = startCare + (target - startCare) * smooth(min(1, careElapsed / duration))
        }
        sample(clips["rest"]!, seconds: still ? 3 : time * 0.8)
        let idle = still ? 0 : time, since = still ? 0 : time - woke
        let blink = since.truncatingRemainder(dividingBy: 3.7)
        mix("gait", 0.53)
        mix("head", -7 + 0.8 * sin(2 * .pi * idle * 0.2))
        mix("turn", 0.35)
        mix("gazeY", -2.6)
        mix("smile", error ? 0.2 : 1)
        mix("blink", blink > 3.3 ? sin((blink - 3.3) / 0.4 * .pi) : 0)
        mix("wing", flap(since, 0.2) + flap(since, 1.9))
        mix("breath", 0.5 + 0.5 * sin(2 * .pi * idle * 0.24))
    }

    @discardableResult
    func tick(_ name: String, delta: Double, still: Bool, awake: Bool?, error: Bool) -> Bool {
        guard let clip = clips[name] else { return false }
        var loop = false
        if let awake, clips["rest"] != nil {
            active = nil
            hill(delta: delta, still: still, awake: awake, error: error)
        } else if still {
            active = nil
            if name == "cheer" { sample(clip, seconds: 1.1) } else { pose = rest }
        } else {
            loop = play(clip, delta: delta)
        }
        if awake == nil {
            awakeTarget = nil
            care = 0
        }
        wasStill = still
        update()
        return loop
    }

    private func update() {
        for bone in transforms { bone.transform(pose) }
        let previousCount = count
        count = 0
        for part in parts {
            let opacity = min(1, max(0, part.opacity?.value(pose) ?? 1))
            if opacity < 0.003 { continue }
            let color = (channel(opacity) << 24) | part.tint
            for morph in part.morphs { morph.weight = morph.driver.value(pose) }
            for i in 0..<part.size {
                let offset = i * 2
                var x = part.xy[offset], y = part.xy[offset + 1]
                var u = part.uv[offset], v = part.uv[offset + 1]
                for morph in part.morphs where abs(morph.weight) > 1e-4 {
                    let weight = morph.weight
                    if let xy = morph.xy {
                        x += weight * xy[offset]
                        y += weight * xy[offset + 1]
                    }
                    if let uv = morph.uv {
                        u += weight * uv[offset]
                        v += weight * uv[offset + 1]
                    }
                }
                x /= 32
                y /= 32
                var transformedX = 0.0, transformedY = 0.0, total = 0.0
                for b in part.bones.indices {
                    let weight = part.bones.count == 1 ? 1 : Double(part.weights[i * part.bones.count + b])
                    if weight == 0 { continue }
                    let matrix = part.bones[b]
                    transformedX += weight * matrix.x(x, y)
                    transformedY += weight * matrix.y(x, y)
                    total += weight
                }
                let index = part.start + i
                vertices[index * 2] = Float(transformedX / total)
                vertices[index * 2 + 1] = Float(transformedY / total)
                textures[index * 2] = Float(u / 32)
                textures[index * 2 + 1] = Float(v / 32)
                colors[index] = color
            }
            for triangle in part.triangles {
                indices[count] = UInt16(part.start) + triangle
                count += 1
            }
        }
        if count < previousCount {
            for i in count..<previousCount { indices[i] = 0 }
        }
    }
}
