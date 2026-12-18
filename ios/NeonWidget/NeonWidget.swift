//
//  NeonWidget.swift
//  NeonWidget
//
//  "Today" home-screen widget in the glass style of the Today screen:
//  - small: the next habit (soonest deadline), time left and its proof.
//  - medium: today's ring plus up to three open habits; check-in habits get a
//    Complete button. NFC habits get Scan tag (opens the app to scan) and a
//    manual Check in, so a habit never depends on the tag alone.
//  Reads the plan the app writes into the shared App Group via home_widget
//  (WidgetService.sync). Complete POSTs to zinc through CompleteHabitIntent.
//  Tinted and clear Home Screens (accented rendering) keep the accent parts
//  accentable and drop the card colour.
//

import AppIntents
import SwiftUI
import WidgetKit

// Per-landscape App Group, injected from the NEON_APP_GROUP build setting via Info.plist.
private let appGroupId =
    (Bundle.main.object(forInfoDictionaryKey: "NeonAppGroup") as? String) ?? "group.invalid"
private let dataKey = "today_schedule"

// Same emerald as the Today screen and the Live Activity, on a dark glass card.
private let glassBG = Color(red: 0x16 / 255.0, green: 0x18 / 255.0, blue: 0x17 / 255.0)
private let wAccent = Color(red: 0x34 / 255.0, green: 0xD3 / 255.0, blue: 0x99 / 255.0)
private let wMuted = Color.white.opacity(0.6)
private let wTrack = Color.white.opacity(0.12)

// MARK: - Data

private struct StoredItem: Decodable {
    let id: String?
    let name: String
    let done: Bool
    let deadline: String?
    let proof: String?
    let time: String? // planned time "07:00", when the habit has one
}
private struct StoredSchedule: Decodable { let done: Int; let total: Int; let items: [StoredItem] }

struct WidgetHabit: Hashable {
    let id: String?
    let name: String
    let deadline: Date?
    let nfc: Bool
    var time: String? = nil
}

private func parseDate(_ s: String?) -> Date? {
    guard let s else { return nil }
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: s)
}

private func loadSchedule() -> (done: Int, total: Int, open: [WidgetHabit])? {
    guard let defaults = UserDefaults(suiteName: appGroupId),
          let raw = defaults.string(forKey: dataKey),
          let data = raw.data(using: .utf8),
          let s = try? JSONDecoder().decode(StoredSchedule.self, from: data) else { return nil }
    let open = s.items.filter { !$0.done }.map {
        WidgetHabit(id: $0.id, name: $0.name, deadline: parseDate($0.deadline), nfc: $0.proof == "nfc", time: $0.time)
    }
    return (s.done, s.total, open)
}

// The app's own URL scheme is its bundle id, which the App Group names.
private let appScheme = appGroupId.hasPrefix("group.") ? String(appGroupId.dropFirst(6)) : "invalid"

/// Opens the app and starts the scan for [versionId] (NfcDeepLinkService).
private func scanURL(_ versionId: String?) -> URL {
    URL(string: "\(appScheme)://scan?v=\(versionId ?? "")") ?? URL(string: "\(appScheme)://scan")!
}

/// "07:00" → "7:00 AM" in the phone's clock style.
private func planned(_ hhmm: String?) -> String? {
    guard let hhmm else { return nil }
    let p = hhmm.split(separator: ":").compactMap { Int($0) }
    guard p.count >= 2, let d = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) else { return nil }
    return DateFormatter.localizedString(from: d, dateStyle: .none, timeStyle: .short)
}

/// "8:00 AM · NFC tag", or "NFC tag" with no planned time (mockup v3).
private func nfcLine(_ h: WidgetHabit) -> String {
    [planned(h.time), "NFC tag"].compactMap { $0 }.joined(separator: " · ")
}

private func hm(_ d: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: d)
}

// MARK: - Timeline

struct NeonEntry: TimelineEntry {
    let date: Date
    let total: Int
    let done: Int
    /// Habits still open at `date`, soonest deadline first.
    let open: [WidgetHabit]
    let hasData: Bool
    var pendingId: String? = nil // a Complete POST is in flight for this version

    var next: WidgetHabit? { open.first }
}

struct Provider: TimelineProvider {
    static let sample = NeonEntry(
        date: .now, total: 6, done: 2,
        open: [
            WidgetHabit(id: "a", name: "Run 5 km", deadline: .now.addingTimeInterval(7_500), nfc: false),
            WidgetHabit(id: "b", name: "Write in journal", deadline: .now.addingTimeInterval(11_000), nfc: true),
            WidgetHabit(id: "c", name: "Stretch 10 min", deadline: .now.addingTimeInterval(14_000), nfc: false),
        ],
        hasData: true)

    func placeholder(in context: Context) -> NeonEntry { Self.sample }
    func getSnapshot(in context: Context, completion: @escaping (NeonEntry) -> Void) {
        completion(context.isPreview && loadSchedule() == nil ? Self.sample : makeEntry(at: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<NeonEntry>) -> Void) {
        let now = Date()
        // A new entry whenever an open habit's check closes, so it drops off.
        var dates = [now]
        for h in loadSchedule()?.open ?? [] { if let d = h.deadline, d > now { dates.append(d) } }
        dates.sort()
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now)!)
        completion(Timeline(entries: dates.map { makeEntry(at: $0) }, policy: .after(midnight)))
    }

    private func makeEntry(at date: Date) -> NeonEntry {
        guard let s = loadSchedule() else {
            return NeonEntry(date: date, total: 0, done: 0, open: [], hasData: false)
        }
        let open = s.open.filter { ($0.deadline ?? .distantFuture) > date }
        // "Saving…" only while the tap is recent, so a killed intent can't stick.
        let d = UserDefaults(suiteName: appGroupId)
        let recent = Date().timeIntervalSince1970 - (d?.double(forKey: "pending_at") ?? 0) < 10
        return NeonEntry(date: date, total: s.total, done: s.done, open: open, hasData: true,
                         pendingId: recent ? d?.string(forKey: "pending_id") : nil)
    }
}

// MARK: - Views

private struct WidgetRing: View {
    let done: Int
    let total: Int
    let size: CGFloat
    let line: CGFloat
    var body: some View {
        let frac = total > 0 ? CGFloat(done) / CGFloat(total) : 0
        ZStack {
            Circle().stroke(wTrack, lineWidth: line)
            Circle()
                .trim(from: 0, to: frac)
                .stroke(wAccent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
        .frame(width: size, height: size)
    }
}

private struct ProofLabel: View {
    let habit: WidgetHabit
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: habit.nfc ? "wave.3.right" : "checkmark")
            Text(habit.nfc ? "NFC tag" : "Check-in")
        }
    }
}

/// Scan tag and Check in for an NFC habit, as in mockup v3.
private struct NfcPair: View {
    let habit: WidgetHabit
    let pending: Bool
    /// Small widgets can't hold a Link: the whole widget opens the scan.
    var link = true
    var body: some View {
        HStack(spacing: 4) {
            if link {
                Link(destination: scanURL(habit.id)) { scanLabel }
                    .accessibilityLabel("Scan the tag for \(habit.name)")
            } else {
                scanLabel
            }
            Group {
                if pending {
                    Text("Saving…").font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(RoundedRectangle(cornerRadius: 10).fill(wTrack))
                } else if #available(iOS 17.0, *), let id = habit.id {
                    Button(intent: CompleteHabitIntent(versionId: id)) {
                        Text("Check in").font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(RoundedRectangle(cornerRadius: 10).fill(wTrack))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Check in \(habit.name) by hand")
                }
            }
        }
    }
}

private extension NfcPair {
    var scanLabel: some View {
        Text("Scan tag").font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 10).fill(wAccent).widgetAccentable())
            .foregroundStyle(Color(red: 0x05 / 255.0, green: 0x2E / 255.0, blue: 0x1B / 255.0))
    }
}

/// The open-habit row of the medium widget: a Complete circle for check-ins,
/// the tag icon for NFC (it can only be proven by scanning in the app).
private struct HabitRow: View {
    let habit: WidgetHabit
    let pending: Bool
    var body: some View {
        if habit.nfc {
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(habit.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Group {
                        Text(nfcLine(habit))
                    }
                    .font(.caption2).foregroundStyle(wMuted).lineLimit(1)
                }
                NfcPair(habit: habit, pending: pending)
            }
        } else {
            plain
        }
    }

    private var plain: some View {
        HStack(spacing: 9) {
            lead.frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.name).font(.caption.weight(.semibold)).lineLimit(1)
                Group {
                    if pending { Text("Saving…") }
                    else if let d = habit.deadline { Text("\(habit.nfc ? "NFC tag" : "Check-in") · by \(hm(d))") }
                    else { Text(habit.nfc ? "NFC tag" : "Check-in") }
                }
                .font(.caption2).foregroundStyle(wMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var lead: some View {
        if pending {
            Image(systemName: "circle.dotted").font(.system(size: 20)).foregroundStyle(wMuted)
        } else if #available(iOS 17.0, *), let id = habit.id {
            Button(intent: CompleteHabitIntent(versionId: id)) {
                Circle().strokeBorder(wAccent, lineWidth: 1.6).widgetAccentable()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Complete \(habit.name)")
        } else {
            Circle().strokeBorder(wAccent, lineWidth: 1.6).widgetAccentable()
        }
    }
}

struct NeonWidgetEntryView: View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        Group {
            if !entry.hasData { empty }
            else if family == .systemMedium { medium }
            else { small }
        }
        .foregroundStyle(.white)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(entry.next == nil ? "Today" : "Next up")
                    .font(.caption.weight(.bold)).foregroundStyle(wAccent).widgetAccentable()
                Spacer()
                WidgetRing(done: entry.done, total: entry.total, size: 18, line: 3.5)
            }
            Spacer(minLength: 4)
            if let n = entry.next {
                Text(n.name).font(.headline.weight(.bold)).lineLimit(2).minimumScaleFactor(0.85)
                if n.nfc {
                    Text(nfcLine(n)).font(.caption2).foregroundStyle(wMuted).lineLimit(1)
                } else if let d = n.deadline {
                    (Text(d, style: .relative) + Text(" left"))
                        .font(.caption2).foregroundStyle(wMuted).lineLimit(1)
                }
                if n.nfc {
                    NfcPair(habit: n, pending: n.id != nil && n.id == entry.pendingId, link: false)
                        .padding(.top, 4)
                } else {
                    ProofLabel(habit: n).font(.caption2).foregroundStyle(wMuted).padding(.top, 4)
                }
            } else {
                Text(entry.total == 0 ? "No habits today" : "All done for today")
                    .font(.headline.weight(.bold)).lineLimit(2)
                Text("\(entry.done) of \(entry.total) done").font(.caption2).foregroundStyle(wMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(entry.next?.nfc == true ? scanURL(entry.next?.id) : nil)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                ZStack {
                    WidgetRing(done: entry.done, total: entry.total, size: 58, line: 6)
                    Text("\(entry.done)/\(entry.total)").font(.subheadline.weight(.bold)).monospacedDigit()
                }
                .padding(.bottom, 6)
                Text("Today").font(.subheadline.weight(.bold)).foregroundStyle(wAccent).widgetAccentable()
                Group {
                    if let d = entry.next?.deadline { Text("Next by \(hm(d))") }
                    else if entry.next == nil { Text("All done") }
                }
                .font(.caption2).foregroundStyle(wMuted).lineLimit(1)
            }
            .frame(width: 78, alignment: .leading)

            VStack(alignment: .leading, spacing: 7) {
                if entry.open.isEmpty {
                    Text(entry.total == 0 ? "No habits today" : "Nothing left today")
                        .font(.caption).foregroundStyle(wMuted).padding(.top, 6)
                } else {
                    // An NFC habit's buttons take a row's height.
                    let shown = Array(entry.open.prefix(entry.open.prefix(2).contains { $0.nfc } ? 2 : 3))
                    ForEach(Array(shown.enumerated()), id: \.element) { i, h in
                        if i > 0 { Divider().overlay(wTrack) }
                        HabitRow(habit: h, pending: h.id != nil && h.id == entry.pendingId)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "checklist").font(.title2).foregroundStyle(wAccent).widgetAccentable()
            Text("Open LazyTax to load today").font(.caption).foregroundStyle(wMuted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct NeonWidget: Widget {
    let kind: String = "NeonWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            if #available(iOS 17.0, *) {
                NeonWidgetEntryView(entry: entry)
                    .containerBackground(glassBG, for: .widget)
            } else {
                NeonWidgetEntryView(entry: entry)
                    .padding()
                    .background(glassBG)
            }
        }
        .configurationDisplayName("Today")
        .description("Your next habit and today's progress.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemMedium) {
    NeonWidget()
} timeline: {
    Provider.sample
    NeonEntry(date: .now, total: 6, done: 6, open: [], hasData: true)
}
