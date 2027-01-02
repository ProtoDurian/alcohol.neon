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
            Prop("pose") { (view, pose: String) in view.rigPose = pose }
            Prop("clip") { (view, clip: String) in view.clipName = clip }
            Prop("hide") { (view, hide: [String]) in view.hiddenParts = Set(hide) }
            Prop("still") { (view, still: Bool) in view.holdStill = still }
            Prop("awake") { (view, awake: Bool?) in view.wispAwake = awake }
            Prop("error") { (view, error: Bool) in view.showError = error }
            Prop("notifyLoop") { (view, notify: Bool) in view.notifyLoop = notify }
            Prop("paused") { (view, paused: Bool) in view.playbackPaused = paused }
            Prop("headRight") { (view, right: Double) in view.headRight = right }
            OnViewDidUpdateProps { view in view.updatePuppet() }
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
    var rigPose = ""
    var clipName = ""
    var hiddenParts: Set<String> = []
    var holdStill = false
    var wispAwake: Bool?
    var showError = false
    var notifyLoop = false
    var playbackPaused = false
    var headRight = 0.0

    private let metalLayer = CAMetalLayer()
    private var metalPlayer: MetalPlayer?
    private var rigKey: RigKey?
    private var loadGeneration = 0
    private var playbackClock: CADisplayLink?
    private var loadStartTime: CFTimeInterval?
    private var lastFrameTime: CFTimeInterval?
    private var needsRedraw = true
    private var visibilityObservers: [NSKeyValueObservation] = []
    private var appIsActive = true

    public required init(appContext: AppContext? = nil) {
        super.init(appContext: appContext)
        isOpaque = false
        clipsToBounds = false
        metalLayer.device = PuppetMetal.shared?.device
        metalLayer.isOpaque = false
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.insertSublayer(metalLayer, at: 0)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(pausePuppetForBackground), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(resumePuppetInForeground), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    deinit {
        playbackClock?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func pausePuppetForBackground() {
        appIsActive = false
        loadStartTime = nil
        stopPlayback()
    }

    @objc private func resumePuppetInForeground() {
        appIsActive = true
        needsRedraw = true
        schedulePlayback()
    }

    func updatePuppet() {
        if playbackPaused || holdStill { loadStartTime = nil }
        let requested = RigKey(pose: rigPose, hidden: hiddenParts)
        if requested == rigKey {
            needsRedraw = true
            schedulePlayback()
            return
        }
        rigKey = requested
        metalPlayer = nil
        stopPlayback()
        // Include the first load and the sign's grace period only once.
        loadStartTime = playbackPaused || holdStill || !appIsActive ? nil : CACurrentMediaTime()
        loadGeneration += 1
        let ticket = loadGeneration
        Artwork.worker.async { [weak self] in
            let result = Artwork.load(requested)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.loadGeneration == ticket else { return }
                self.metalPlayer = result
                self.needsRedraw = true
                self.schedulePlayback()
            }
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        stopPlayback()
        visibilityObservers.removeAll()
        guard window != nil else {
            loadStartTime = nil
            return
        }
        appIsActive = UIApplication.shared.applicationState == .active
        // A stopped display link cannot poll for a view that scrolls back in.
        // Observe only its enclosing scroll views, never the entire tree.
        var parent: UIView? = self
        while let view = parent {
            visibilityObservers.append(view.layer.observe(\.isHidden) { [weak self] _, _ in
                self?.scheduleFromObservation()
            })
            // Reanimated can reveal a mounted view by changing only its alpha.
            visibilityObservers.append(view.layer.observe(\.opacity, options: [.old, .new]) { [weak self] _, change in
                if change.oldValue == 0 || change.newValue == 0 {
                    self?.scheduleFromObservation()
                }
            })
            if let scroll = view as? UIScrollView {
                visibilityObservers.append(scroll.observe(\.contentOffset) { [weak self] _, _ in
                    self?.scheduleFromObservation()
                })
            }
            parent = view.superview
        }
        needsRedraw = true
        setNeedsLayout()
        schedulePlayback()
    }

    // KVO uses a sendable callback. Read the current view state on the main
    // queue even if the observed layer changed on another thread.
    private nonisolated func scheduleFromObservation() {
        DispatchQueue.main.async { [weak self] in self?.schedulePlayback() }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if metalLayer.frame != bounds || metalLayer.drawableSize != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            metalLayer.frame = bounds
            metalLayer.contentsScale = scale
            metalLayer.drawableSize = size
            CATransaction.commit()
            needsRedraw = true
        }
        positionBubble()
        schedulePlayback()
    }

    private func isPuppetVisible() -> Bool {
        guard appIsActive, let window, !bounds.isEmpty else { return false }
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

    private func stopPlayback() {
        playbackClock?.invalidate()
        playbackClock = nil
        lastFrameTime = nil
    }

    private func schedulePlayback() {
        guard let window, metalPlayer != nil, isPuppetVisible() else {
            stopPlayback()
            return
        }
        if holdStill || playbackPaused {
            stopPlayback()
            if needsRedraw { drawPuppet(0) }
            return
        }
        guard playbackClock == nil else { return }
        let target = DisplayTarget()
        target.view = self
        let clock = CADisplayLink(target: target, selector: #selector(DisplayTarget.frame(_:)))
        let rate = Float(window.screen.maximumFramesPerSecond)
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, rate), maximum: rate, preferred: rate)
        clock.add(to: .main, forMode: .common)
        playbackClock = clock
        if needsRedraw {
            let now = CACurrentMediaTime()
            let delta = loadStartTime.map { max(0, now - $0) } ?? 0
            loadStartTime = nil
            lastFrameTime = now
            drawPuppet(delta)
        }
    }

    fileprivate func tickDisplay(_ clock: CADisplayLink) {
        guard !playbackPaused, !holdStill, isPuppetVisible() else {
            stopPlayback()
            return
        }
        let delta = lastFrameTime.map { max(0, clock.timestamp - $0) } ?? 0
        lastFrameTime = clock.timestamp
        drawPuppet(delta)
    }

    private func drawPuppet(_ delta: Double) {
        guard let metalPlayer, !clipName.isEmpty, metalLayer.drawableSize != .zero else { return }
        let looped = metalPlayer.engine.tick(clipName, delta: delta, still: holdStill, awake: wispAwake, error: showError)
        metalPlayer.draw(on: metalLayer)
        positionBubble()
        needsRedraw = false
        if looped && notifyLoop { onLoop() }
    }

    private func positionBubble() {
        guard let engine = metalPlayer?.engine, let bubble = subviews.first else { return }
        let scale = Double(bounds.width) / engine.stageWidth
        let x = (engine.headX() - engine.stageX) * scale + 12
        let y = (engine.headY() - engine.stageY) * scale - 20
        let left = min(x, headRight - Double(bubble.bounds.width))
        bubble.center = CGPoint(x: left + Double(bubble.bounds.width) / 2, y: y + Double(bubble.bounds.height) / 2)
    }
}
