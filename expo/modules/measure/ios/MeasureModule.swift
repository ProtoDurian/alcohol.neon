import ExpoModulesCore

public class MeasureModule: Module {
    private let meter = Meter()
    public func definition() -> ModuleDefinition {
        Name("Measure")
        AsyncFunction("ready") { self.meter.firstScreen() }.runOnQueue(.main)
        AsyncFunction("start") { (pause: Bool) in self.meter.start(pause) }.runOnQueue(.main)
        AsyncFunction("finish") { self.meter.finish() }.runOnQueue(.main)
        AsyncFunction("stop") { self.meter.stop() }.runOnQueue(.main)
        OnDestroy { self.meter.stop() }
    }
}
