package trial.measure

fun main() {
    val origin = System.nanoTime()
    val run = Frames(origin)
    check(run.report(null, false).contains("Overall: no frames"))
    for (s in listOf(0L, 24L, 32L, 40L)) {
        for (i in 0..9) run.record(origin + s * 1_000_000_000 + i * 16_000_000, 16_000_000, 60.0,
            ui = (i + 1) * 1_000_000L)
    }
    val start = System.nanoTime()
    Thread.sleep(200)
    val pause = System.nanoTime() - start
    check(pause >= 200_000_000)
    run.record(origin + 26_000_000_000, pause, 60.0)
    val report = run.report(null, true)
    println(report)
    check(report.contains("Overall · 41 frames"))
    check(report.lines().count { it == "UI input + animation + layout + draw (10 frames) · Median 5.50 · p95 10.00 · worst 10.00 ms" } == 4)
    check(report.contains("Late 2.4%% (1) · worst %.2f ms".format(pause / 1e6)))
    val sections = report.split(" · 10 frames", " · 11 frames")
    check(sections[2].contains("worst %.2f ms".format(pause / 1e6)))
    check(sections[2].contains("Late 9.1% (1)"))
    check(sections[1].contains("worst 16.00 ms"))
    check(sections[3].contains("worst 16.00 ms"))
    check(sections[4].contains("worst 16.00 ms"))
}
