import ExpoModulesCore
import Metal
import QuartzCore
import UIKit

public final class PuppetModule: Module {
    public func definition() -> ModuleDefinition {
        Name("Puppet")
        Constant("metal") { PuppetMetal.shared != nil }
        OnCreate { Artwork.preload() }
        View(PuppetView.self) {
            Events("onLoop")
            Prop("pose") { (view, pose: String) in view.pose = pose }
            Prop("clip") { (view, clip: String) in view.clip = clip }
            Prop("hide") { (view, hide: [String]) in view.hidden = Set(hide) }
            Prop("still") { (view, still: Bool) in view.still = still }
            Prop("awake") { (view, awake: Bool?) in view.awake = awake }
            Prop("error") { (view, error: Bool) in view.error = error }
            Prop("notifyLoop") { (view, notify: Bool) in view.notifyLoop = notify }
            Prop("paused") { (view, paused: Bool) in view.paused = paused }
            Prop("headRight") { (view, right: Double) in view.headRight = right }
            OnViewDidUpdateProps { view in view.refresh() }
        }
    }
}

private struct RigKey: Equatable {
    let pose: String
    let hidden: Set<String>
}

// Only the worker touches the artwork cache. Different views share the atlas,
// but each has its own engine, playback state and in-flight buffers.
private enum Artwork {
    static let worker = DispatchQueue(label: "trial.puppet.load", qos: .userInitiated)
    private static var cache: [String: (Engine.Source, MTLTexture)] = [:]

    static func preload() {
        for pose in ["hanging", "sitting", "crawling"] {
            worker.async { _ = artwork(pose) }
        }
    }

    private static func artwork(_ pose: String) -> (Engine.Source, MTLTexture)? {
        guard let metal = PuppetMetal.shared else { return nil }
        let name = "wisp-\(pose)"
        if cache[name] == nil {
            guard let json = Bundle.main.url(forResource: name, withExtension: "puppet.json"),
                  let data = try? Data(contentsOf: json),
                  let source = try? Engine.Source(data: data),
                  let image = Bundle.main.url(forResource: name, withExtension: "webp"),
                  let texture = metal.texture(from: image) else { return nil }
            cache[name] = (source, texture)
        }
        return cache[name]
    }

    static func load(_ key: RigKey) -> MetalPlayer? {
        guard let metal = PuppetMetal.shared, let (source, texture) = artwork(key.pose),
              let rig = try? Engine(source: source, hidden: key.hidden) else {
            return nil
        }
        return MetalPlayer(metal: metal, texture: texture, engine: rig,
                           fadeEnds: key.pose == "hanging" && !key.hidden.contains("branch0"))
    }
}

@MainActor
private final class DisplayTarget: NSObject {
    weak var view: PuppetView?

    @objc func frame(_ display: CADisplayLink) {
        view?.tickDisplay(display)
    }
}

public final class PuppetView: ExpoView {
    let onLoop = EventDispatcher()
    var pose = ""
    var clip = ""
    var hidden: Set<String> = []
    var still = false
    var awake: Bool?
    var error = false
    var notifyLoop = false
    var paused = false
    var headRight = 0.0

    private let surface = CAMetalLayer()
    private var player: MetalPlayer?
    private var key: RigKey?
    private var generation = 0
    private var display: CADisplayLink?
    private var started: CFTimeInterval?
    private var last: CFTimeInterval?
    private var dirty = true
    private var observations: [NSKeyValueObservation] = []
    private var foreground = true

    public required init(appContext: AppContext? = nil) {
        super.init(appContext: appContext)
        isOpaque = false
        clipsToBounds = false
        surface.device = PuppetMetal.shared?.device
        surface.isOpaque = false
        surface.pixelFormat = .bgra8Unorm
        surface.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.insertSublayer(surface, at: 0)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(resigned), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(activated), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    deinit {
        display?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func resigned() {
        foreground = false
        started = nil
        stop()
    }

    @objc private func activated() {
        foreground = true
        dirty = true
        schedule()
    }

    func refresh() {
        if paused || still { started = nil }
        let requested = RigKey(pose: pose, hidden: hidden)
        if requested == key {
            dirty = true
            schedule()
            return
        }
        key = requested
        player = nil
        stop()
        // Include the first load and the sign's grace period only once.
        started = paused || still || !foreground ? nil : CACurrentMediaTime()
        generation += 1
        let ticket = generation
        Artwork.worker.async { [weak self] in
            let result = Artwork.load(requested)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket else { return }
                self.player = result
                self.dirty = true
                self.schedule()
            }
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        stop()
        observations.removeAll()
        guard window != nil else {
            started = nil
            return
        }
        foreground = UIApplication.shared.applicationState == .active
        // A stopped display link cannot poll for a view that scrolls back in.
        // Observe only its enclosing scroll views, never the entire tree.
        var parent: UIView? = self
        while let view = parent {
            observations.append(view.layer.observe(\.isHidden) { [weak self] _, _ in
                self?.scheduleFromObservation()
            })
            // Reanimated can reveal a mounted view by changing only its alpha.
            observations.append(view.layer.observe(\.opacity, options: [.old, .new]) { [weak self] _, change in
                if change.oldValue == 0 || change.newValue == 0 {
                    self?.scheduleFromObservation()
                }
            })
            if let scroll = view as? UIScrollView {
                observations.append(scroll.observe(\.contentOffset) { [weak self] _, _ in
                    self?.scheduleFromObservation()
                })
            }
            parent = view.superview
        }
        dirty = true
        setNeedsLayout()
        schedule()
    }

    // KVO uses a sendable callback. Read the current view state on the main
    // queue even if the observed layer changed on another thread.
    private nonisolated func scheduleFromObservation() {
        DispatchQueue.main.async { [weak self] in self?.schedule() }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if surface.frame != bounds || surface.drawableSize != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surface.frame = bounds
            surface.contentsScale = scale
            surface.drawableSize = size
            CATransaction.commit()
            dirty = true
        }
        positionBubble()
        schedule()
    }

    private func visible() -> Bool {
        guard foreground, let window, !bounds.isEmpty else { return false }
        var rect = convert(bounds, to: window).intersection(window.bounds)
        var ancestor: UIView? = self
        while let view = ancestor {
            if view.isHidden || view.alpha <= 0 || rect.isEmpty { return false }
            if view.clipsToBounds {
                rect = rect.intersection(view.convert(view.bounds, to: window))
            }
            ancestor = view.superview
        }
        return !rect.isEmpty
    }

    private func stop() {
        display?.invalidate()
        display = nil
        last = nil
    }

    private func schedule() {
        guard let window, player != nil, visible() else {
            stop()
            return
        }
        if still || paused {
            stop()
            if dirty { render(0) }
            return
        }
        guard display == nil else { return }
        let target = DisplayTarget()
        target.view = self
        let clock = CADisplayLink(target: target, selector: #selector(DisplayTarget.frame(_:)))
        let rate = Float(window.screen.maximumFramesPerSecond)
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, rate), maximum: rate, preferred: rate)
        clock.add(to: .main, forMode: .common)
        display = clock
        if dirty {
            let now = CACurrentMediaTime()
            let delta = started.map { max(0, now - $0) } ?? 0
            started = nil
            last = now
            render(delta)
        }
    }

    fileprivate func tickDisplay(_ clock: CADisplayLink) {
        guard !paused, !still, visible() else {
            stop()
            return
        }
        let delta = last.map { max(0, clock.timestamp - $0) } ?? 0
        last = clock.timestamp
        render(delta)
    }

    private func render(_ delta: Double) {
        guard let player, !clip.isEmpty, surface.drawableSize != .zero else { return }
        let looped = player.engine.tick(clip, delta: delta, still: still, awake: awake, error: error)
        player.draw(on: surface)
        positionBubble()
        dirty = false
        if looped && notifyLoop { onLoop() }
    }

    private func positionBubble() {
        guard let engine = player?.engine, let bubble = subviews.first else { return }
        let scale = Double(bounds.width) / engine.stageWidth
        let x = (engine.headX() - engine.stageX) * scale + 12
        let y = (engine.headY() - engine.stageY) * scale - 20
        let left = min(x, headRight - Double(bubble.bounds.width))
        bubble.center = CGPoint(x: left + Double(bubble.bounds.width) / 2, y: y + Double(bubble.bounds.height) / 2)
    }
}
