import SwiftUI
import HealthKit

enum Kachel: String, CaseIterable, Identifiable {
    case schlaf = "Schlaf", kalorien = "Kalorien", laufen = "Laufen", timer = "Timer"
    var id: String { rawValue }
}

let kachelStandard = "Schlaf,Kalorien,Laufen,Timer"

func kacheln(_ s: String) -> [Kachel] {
    s.split(separator: ",").compactMap { Kachel(rawValue: String($0)) }
}

struct WidgetStack: View {
    @AppStorage("widgets") private var auswahl = kachelStandard
    @State private var top = 0
    @State private var drag: CGFloat = 0
    @State private var auswaehlen = false

    var body: some View {
        let liste = kacheln(auswahl)
        let aktiv = liste.isEmpty ? 0 : top % liste.count
        ZStack {
            if liste.isEmpty {
                GlassCard { Button("Widgets auswählen") { auswaehlen = true } }
            } else {
                KachelKarte(kachel: liste[aktiv])
                    .id(liste[aktiv])
                    .offset(y: drag)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .trailing) {
            VStack(spacing: 5) {
                ForEach(0..<liste.count, id: \.self) { i in
                    Circle().fill(.white.opacity(i == aktiv ? 0.9 : 0.35)).frame(width: 6, height: 6)
                }
            }
            .offset(x: 16)
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 20)
                .onChanged { drag = max($0.translation.height, 0) * 0.4 }
                .onEnded { wert in
                    withAnimation(.spring) {
                        if wert.translation.height > 60 && !liste.isEmpty { top = (aktiv + 1) % liste.count }
                        drag = 0
                    }
                }
        )
        .onLongPressGesture { auswaehlen = true }
        .sheet(isPresented: $auswaehlen) { KachelAuswahl() }
    }
}

struct KachelAuswahl: View {
    @AppStorage("widgets") private var auswahl = kachelStandard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                ForEach(Kachel.allCases) { k in
                    let an = kacheln(auswahl).contains(k)
                    Toggle(k.rawValue, isOn: Binding(get: { an }, set: { neu in
                        var liste = kacheln(auswahl).filter { $0 != k }
                        if neu { liste.append(k) }
                        auswahl = liste.map(\.rawValue).joined(separator: ",")
                    }))
                }
            }
            .navigationTitle("Widgets")
            .toolbar { Button("Fertig") { dismiss() } }
        }
    }
}

struct KachelKarte: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    let kachel: Kachel
    @State private var wert = 0.0
    @AppStorage("timerEnde") private var ende = 0.0
    @AppStorage("timerMinuten") private var minuten = 5

    var body: some View {
        GlassCard {
            VStack(alignment: .leading) {
                Text(kachel.rawValue).font(.system(size: 19, weight: .bold, design: .serif))
                Spacer()
                Group {
                    if kachel == .timer { timer } else { gesundheit }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
            .frame(height: 230)
        }
        .foregroundStyle(.white)
        .task(id: "\(store.healthEnabled) \(phase == .active)") {
            if store.healthEnabled { wert = await lesen() }
        }
    }

    private func gross(_ s: String) -> some View {
        Text(s).font(.system(size: 56, weight: .bold, design: .serif)).monospacedDigit()
    }

    private var gesundheit: some View {
        VStack(spacing: 14) {
            switch kachel {
            case .schlaf: gross("\(Int(wert) / 3600):" + String(format: "%02d", Int(wert) % 3600 / 60))
            case .laufen: gross((wert / 1000).formatted(.number.precision(.fractionLength(0...2))))
            default: gross("\(Int(wert))")
            }
            if !store.healthEnabled {
                Text("Apple Health in den Einstellungen verbinden")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
            } else {
                Text(wert == 0 ? "Noch nichts eingetragen" : kachel == .schlaf ? "Stunden geschlafen" : kachel == .laufen ? "km heute" : "kcal verbrannt")
                    .font(.system(size: 16, weight: .bold, design: .serif))
            }
        }
    }

    private var timer: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { zeit in
            let rest = max(0, Int((ende - zeit.date.timeIntervalSince1970).rounded(.up)))
            let zeigen = rest > 0 ? rest : minuten * 60
            VStack(spacing: 14) {
                gross(String(format: "%02d:%02d", zeigen / 60, zeigen % 60))
                HStack(spacing: 12) {
                    if rest == 0 {
                        Menu("Dauer") {
                            ForEach([1, 3, 5, 10, 15, 20, 30, 45, 60], id: \.self) { m in
                                Button("\(m) Min.") { minuten = m }
                            }
                        }
                    }
                    Button(rest > 0 ? "Stopp" : "Start") {
                        ende = rest > 0 ? 0 : Date.now.timeIntervalSince1970 + Double(minuten * 60)
                    }
                }
                .buttonStyle(.bordered)
            }
            .sensoryFeedback(.success, trigger: rest == 0 && ende > 0)
        }
    }

    // Schlaf in Sekunden, Strecke in Metern, Kalorien in kcal
    private func lesen() async -> Double {
        let health = HKHealthStore()
        let heute = Calendar.current.startOfDay(for: .now)
        do {
            if kachel == .schlaf {
                let zeitraum = HKQuery.predicateForSamples(withStart: heute.addingTimeInterval(-6 * 3600), end: .now)
                let abfrage = HKSampleQueryDescriptor(
                    predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: zeitraum)],
                    sortDescriptors: [SortDescriptor(\.startDate)])
                let schlafwerte = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
                var summe = 0.0
                var bis = Date.distantPast
                // Überlappungen (z. B. Uhr und iPhone) nur einmal zählen
                for s in try await abfrage.result(for: health) where schlafwerte.contains(s.value) && s.endDate > bis {
                    summe += s.endDate.timeIntervalSince(max(s.startDate, bis))
                    bis = s.endDate
                }
                return summe
            }
            guard kachel != .timer else { return 0 }
            let laufen = kachel == .laufen
            let typ = HKQuantityType(laufen ? .distanceWalkingRunning : .activeEnergyBurned)
            let zeitraum = HKQuery.predicateForSamples(withStart: heute, end: .now)
            let abfrage = HKStatisticsQueryDescriptor(
                predicate: .quantitySample(type: typ, predicate: zeitraum), options: .cumulativeSum)
            let summe = try await abfrage.result(for: health)?.sumQuantity()
            return summe?.doubleValue(for: laufen ? .meter() : .kilocalorie()) ?? 0
        } catch {
            return 0
        }
    }
}
