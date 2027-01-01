import SwiftUI
import WidgetKit

// "Upcoming" home-screen widget for CardVault.
// Reads the entries the app writes through `home_widget` into the shared App Group.
// Entries hold a name, a date and (optionally) an amount — never card numbers.

private let appGroup = "group.com.cardvaultt.app"

struct UpcomingItem: Decodable, Hashable {
  let title: String
  let type: String
  let date: String
  let amount: Int?

  var day: Date? {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.dateFormat = "yyyy-MM-dd"
    return f.date(from: date)
  }
}

struct UpcomingEntry: TimelineEntry {
  let date: Date
  let enabled: Bool
  let items: [UpcomingItem]
}

struct UpcomingProvider: TimelineProvider {
  func placeholder(in context: Context) -> UpcomingEntry {
    UpcomingEntry(date: Date(), enabled: true, items: [
      UpcomingItem(title: "Card payment due", type: "due", date: Self.iso(Date().addingTimeInterval(86400 * 3)), amount: nil),
      UpcomingItem(title: "Subscription renews", type: "sub", date: Self.iso(Date().addingTimeInterval(86400 * 6)), amount: nil),
    ])
  }

  func getSnapshot(in context: Context, completion: @escaping (UpcomingEntry) -> Void) {
    completion(context.isPreview ? placeholder(in: context) : load())
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingEntry>) -> Void) {
    // Refresh shortly after midnight so "in N days" stays right while the app is closed.
    let cal = Calendar.current
    let next = cal.date(byAdding: .minute, value: 5, to: cal.startOfDay(for: Date().addingTimeInterval(86400)))!
    completion(Timeline(entries: [load()], policy: .after(next)))
  }

  private func load() -> UpcomingEntry {
    let d = UserDefaults(suiteName: appGroup)
    let enabled = d?.bool(forKey: "cv_enabled") ?? false
    var items: [UpcomingItem] = []
    if let s = d?.string(forKey: "cv_items"), let data = s.data(using: .utf8) {
      items = (try? JSONDecoder().decode([UpcomingItem].self, from: data)) ?? []
    }
    let today = Calendar.current.startOfDay(for: Date())
    items = items.filter { ($0.day ?? .distantPast) >= today }
    return UpcomingEntry(date: Date(), enabled: enabled, items: items)
  }

  static func iso(_ d: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: d)
  }
}

struct UpcomingView: View {
  @Environment(\.widgetFamily) var family
  let entry: UpcomingEntry
  private let gold = Color(red: 0.91, green: 0.81, blue: 0.58)
  private let amber = Color(red: 0.95, green: 0.70, blue: 0.42)

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Upcoming").font(.system(size: 13, weight: .bold)).foregroundColor(gold)
        Spacer()
        Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.gray)
      }
      if !entry.enabled {
        Spacer()
        Text("Turn on the widget in CardVault › More › Home widget").font(.system(size: 11)).foregroundColor(.gray)
        Spacer()
      } else if entry.items.isEmpty {
        Spacer()
        Text("Nothing due in the next few weeks").font(.system(size: 12)).foregroundColor(.gray)
        Spacer()
      } else {
        ForEach(entry.items.prefix(family == .systemSmall ? 2 : 3), id: \.self) { item in
          VStack(alignment: .leading, spacing: 1) {
            Text(item.title).font(.system(size: 13)).foregroundColor(.white).lineLimit(1)
            Text(label(item)).font(.system(size: 11)).foregroundColor(days(item) <= 2 ? amber : .gray).lineLimit(1)
          }
        }
        Spacer(minLength: 0)
      }
    }
    .padding(2)
    .widgetBackground(LinearGradient(colors: [Color(red: 0.11, green: 0.10, blue: 0.14), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
  }

  private func days(_ i: UpcomingItem) -> Int {
    guard let d = i.day else { return 99 }
    return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: d).day ?? 99
  }

  private func label(_ i: UpcomingItem) -> String {
    let n = days(i)
    var s = n == 0 ? "Today" : (n == 1 ? "Tomorrow" : "In \(n) days")
    if let a = i.amount {
      let f = NumberFormatter()
      f.numberStyle = .currency
      f.locale = Locale(identifier: "en_IN")
      f.maximumFractionDigits = 0
      s += " · " + (f.string(from: NSNumber(value: a)) ?? "₹\(a)")
    }
    return s
  }
}

private extension View {
  @ViewBuilder func widgetBackground<B: View>(_ b: B) -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(for: .widget) { b }
    } else {
      background(b)
    }
  }
}

@main
struct CardVaultUpcomingWidget: Widget {
  // Must match HomeWidgetSync.iOSKind in lib/core/services/home_widget_sync.dart.
  let kind = "CardVaultUpcoming"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: UpcomingProvider()) { entry in
      UpcomingView(entry: entry)
    }
    .configurationDisplayName("CardVault · Upcoming")
    .description("Next due dates, EMIs and renewals. Never shows card numbers.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
