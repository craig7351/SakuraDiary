import SwiftUI
import Charts

// A civil date keeps a weigh-in on the same calendar page when changing time zones.
struct WeightDay: Identifiable {
    let date: Date
    let id: String

    init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar(identifier: .gregorian).date(from: DateComponents(
                year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        self.init(date)
        guard id == key else { return nil }
    }

    init(_ date: Date) {
        self.date = date
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        id = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}

func weightText(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1))) + " kg"
}

struct WeightEditor: View {
    let day: WeightDay
    let weights: [String: Double]
    let save: (Double?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var input: String
    @State private var confirmingDelete = false

    init(day: WeightDay, weights: [String: Double], save: @escaping (Double?) -> Void) {
        self.day = day
        self.weights = weights
        self.save = save
        _input = State(initialValue: weights[day.id].map { kcal($0) } ?? "")
    }

    private var value: Double? {
        let text = input.replacingOccurrences(of: ",", with: ".")
        guard text.wholeMatch(of: /[0-9]{1,3}(\.[0-9])?/) != nil,
              let kg = Double(text), kg > 0 else { return nil }
        return kg
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(dateText(day.date, "yyyy年M月d日 EEEE")).font(.headline)
                HStack {
                    TextField("輸入體重", text: $input).keyboardType(.decimalPad)
                        .accessibilityIdentifier("weightInput")
                    Text("kg")
                }.font(.title2).padding().sakuraCard()
                if !input.isEmpty && value == nil {
                    Text("請輸入大於 0、最多三位整數及一位小數的體重。").font(.footnote)
                } else if let key = weights.keys.filter({ $0 < day.id }).max(), let kg = weights[key] {
                    Text("上次紀錄　" + key + "　" + weightText(kg)).font(.footnote)
                }
                if weights[day.id] != nil {
                    Button("刪除這筆體重", role: .destructive) { confirmingDelete = true }
                }
                Spacer()
            }.padding().background(SakuraBackdrop()).navigationTitle("體重紀錄")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("儲存") { if let value { save(value) } }.disabled(value == nil)
                    }
                }
                .confirmationDialog("刪除這一天的體重紀錄？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("確認刪除", role: .destructive) { save(nil) }
                }
        }.tint(berry).presentationDetents([.medium, .large])
    }
}

struct WeightTrend: View {
    let weights: [String: Double]
    let end: Date
    @Environment(\.dismiss) private var dismiss
    @State private var days = 30
    @State private var selected: Date?
    private let calendar = Calendar(identifier: .gregorian)

    private struct Point: Identifiable {
        let date: Date
        let kg: Double
        var id: Date { date }
    }

    var body: some View {
        let last = calendar.startOfDay(for: end)
        let start = calendar.date(byAdding: .day, value: 1 - days, to: last)!
        let points = (0..<days).compactMap { offset -> Point? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start),
                  let kg = weights[WeightDay(date).id] else { return nil }
            return Point(date: date, kg: kg)
        }
        let active = selected.flatMap { target in
            points.min { abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target)) }
        } ?? points.last
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("期間", selection: $days) {
                        ForEach([7, 30, 90], id: \.self) { Text("\($0) 天").tag($0) }
                    }.pickerStyle(.segmented).onChange(of: days) { selected = nil }
                    Text(dateText(start, "yyyy/M/d") + " – " + dateText(last, "yyyy/M/d")).font(.subheadline)
                    if let active {
                        Text(dateText(active.date, "M月d日") + "　" + weightText(active.kg)).font(.title2.bold())
                            .accessibilityIdentifier("selectedWeight")
                        if let key = weights.keys.filter({ $0 < WeightDay(active.date).id }).max(),
                           let previous = WeightDay(key: key), let previousKG = weights[key] {
                            let gap = calendar.dateComponents([.day], from: previous.date, to: active.date).day ?? 0
                            let delta = active.kg - previousKG
                            Text(delta == 0 ? "與 \(gap) 天前相同" : "比 \(gap) 天前" + (delta > 0 ? "多 " : "少 ") + weightText(abs(delta)))
                        }
                        if points.count > 1 {
                            Chart(points) { point in
                                LineMark(x: .value("日期", point.date), y: .value("公斤", point.kg))
                                PointMark(x: .value("日期", point.date), y: .value("公斤", point.kg))
                                    .symbolSize(point.id == active.id ? 75 : 32)
                            }.chartXScale(domain: start...last).chartYScale(domain: .automatic(includesZero: false))
                                .chartXSelection(value: $selected)
                                .chartGesture { proxy in
                                    SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
                                }
                                .accessibilityIdentifier("weightChart")
                                .foregroundStyle(berry).frame(height: 210)
                        }
                        ForEach(points.reversed()) { point in
                            Button { selected = point.date } label: {
                                HStack { Text(dateText(point.date, "M月d日")); Spacer(); Text(weightText(point.kg)) }
                            }.buttonStyle(.plain)
                        }
                    } else {
                        ContentUnavailableView("這段期間還沒有體重紀錄", systemImage: "scalemass")
                    }
                }.padding().sakuraCard().padding()
            }.background(SakuraBackdrop()).navigationTitle("體重趨勢").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("關閉") { dismiss() } }
        }.tint(berry)
    }
}
