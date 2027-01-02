import ExpoModulesCore

public class MeasureModule: Module {
    private let meter = Meter()
    public func definition() -> ModuleDefinition {
        Name("Measure")
        AsyncFunction("ready") { self.meter.firstScreen() }.runOnQueue(.main)
        AsyncFunction("start") { (pause: Bool) in self.meter.startSampling(pause) }.runOnQueue(.main)
        AsyncFunction("finish") { self.meter.finishReport() }.runOnQueue(.main)
        AsyncFunction("stop") { self.meter.stopSampling() }.runOnQueue(.main)
        OnDestroy { self.meter.stopSampling() }
    }
}
