import SwiftUI

struct CalendarView: View {
    @Environment(Store.self) private var store
    @State private var month = Date()
    @State private var selected = Date()

    // Woche beginnt immer am Montag, passend zur Kopfzeile
    private var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    PageTitle(title: "Kalender")
                        .padding(.top, 56)

                    GlassCard {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack {
                                Button {
                                    month = calendar.date(byAdding: .month, value: -1, to: month) ?? month
                                } label: {
                                    Image(systemName: "chevron.left")
                                }

                                Spacer()

                                Text(month.formatted(.dateTime.month(.wide).year()))
                                    .font(.system(size: 19, weight: .bold, design: .serif))

                                Spacer()

                                Button {
                                    month = calendar.date(byAdding: .month, value: 1, to: month) ?? month
                                } label: {
                                    Image(systemName: "chevron.right")
                                }
                            }

                            HStack(spacing: 0) {
                                ForEach(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"], id: \.self) {
                                    Text($0)
                                        .font(.system(size: 13, weight: .bold, design: .serif))
                                        .frame(maxWidth: .infinity)
                                }
                            }

                            let dates = monthGrid()

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 12) {
                                ForEach(Array(dates.enumerated()), id: \.offset) { _, date in
                                    if let date {
                                        let isToday = calendar.isDate(date, inSameDayAs: selected)
                                        Text("\(calendar.component(.day, from: date))")
                                            .font(.system(size: 14, weight: .bold, design: .serif))
                                            .frame(width: 34, height: 34)
                                            .background(
                                                scoreColor(store.score(date)),
                                                in: Circle()
                                            )
                                            .overlay(
                                                Circle()
                                                    .stroke(
                                                        isToday ? .white.opacity(0.95) : .clear,
                                                        lineWidth: 1
                                                    )
                                            )
                                            .frame(maxWidth: .infinity)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selected = date }
                                    } else {
                                        Color.clear.frame(height: 34)
                                    }
                                }
                            }
                        }
                    }

                    selectedDayCard
                        .padding(.bottom, 100)
                }
                .padding(.horizontal, 28)
            }
        }
    }

    private var selectedDayCard: some View {
        let date = selected
        return GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(date.formatted(.dateTime.day().month(.wide)))
                    .font(.system(size: 19, weight: .bold, design: .serif))

                CalendarValueRow(
                    title: "Kalorien",
                    value: "\(Int(store.historyValue(for: .kcal, date: date))) kcal"
                )
                CalendarValueRow(
                    title: "Schritte",
                    value: "\(Int(store.historyValue(for: .steps, date: date)))"
                )
                CalendarValueRow(
                    title: "Ausdauer",
                    value: "\(Int(store.historyValue(for: .minutes, date: date))) Min."
                )
            }
        }
    }

    private func CalendarValueRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
        }
        .font(.system(size: 16, weight: .bold, design: .serif))
    }

    private func scoreColor(_ score: Double?) -> Color {
        guard let score else { return .clear }
        return .orange.opacity(0.15 + (score * 0.70))
    }

    private func monthGrid() -> [Date?] {
        guard
            let interval = calendar.dateInterval(of: .month, for: month),
            let firstWeek = calendar.dateInterval(of: .weekOfYear, for: interval.start),
            let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end),
            let lastWeek = calendar.dateInterval(of: .weekOfYear, for: lastDay)
        else { return [] }

        var dates: [Date?] = []
        var current = firstWeek.start
        while current < lastWeek.end {
            dates.append(calendar.isDate(current, equalTo: interval.start, toGranularity: .month) || calendar.isDate(current, equalTo: interval.end.addingTimeInterval(-1), toGranularity: .month) || (current >= interval.start && current < interval.end) ? current : nil)
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? lastWeek.end
        }
        return dates
    }
}
