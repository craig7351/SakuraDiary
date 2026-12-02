import SwiftUI
import ImageIO
import CWebP

enum MealPhotos {
    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MealPhotos", isDirectory: true)
    }

    static func url(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("webp")
    }

    static func exists(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: url(id).path)
    }

    static func remove(_ id: UUID) throws {
        if exists(id) { try FileManager.default.removeItem(at: url(id)) }
    }

    static func thumbnail(_ source: CGImageSource?, size: Int) -> CGImage? {
        guard let source else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size
        ] as CFDictionary)
    }

    static func image(_ id: UUID, size: Int) -> CGImage? {
        thumbnail(CGImageSourceCreateWithURL(url(id) as CFURL, nil), size: size)
    }

    static func save(_ data: Data, id: UUID, label: Bool) throws {
        guard let image = thumbnail(CGImageSourceCreateWithData(data as CFData, nil), size: label ? 2400 : 1600),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let pixels = context.data else { throw CocoaError(.fileReadCorruptFile) }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // RGBX padding is undefined. Set alpha to opaque before passing RGBA to the encoder.
        let rgba = pixels.assumingMemoryBound(to: UInt8.self)
        for index in stride(from: 3, to: image.width * image.height * 4, by: 4) { rgba[index] = 255 }
        var output: UnsafeMutablePointer<UInt8>?
        let length = WebPEncodeRGBA(rgba, Int32(image.width), Int32(image.height), Int32(context.bytesPerRow),
                                    label ? 92 : 80, &output)
        guard let output, length > 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { WebPFree(output) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(bytes: output, count: length).write(to: url(id), options: .atomic)
    }

    static func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey],
                                                                options: [.skipsHiddenFiles]).filter { $0.pathExtension == "webp" }
    }

    static func usage() throws -> (count: Int, bytes: Int) {
        let files = try files()
        let bytes = try files.reduce(0) { total, file in
            total + (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        }
        return (files.count, bytes)
    }
}

struct PhotoUsage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("照片儲存空間", systemImage: "photo.stack").font(.headline)
            if let usage = try? MealPhotos.usage() {
                Text("已儲存 \(usage.count) 張照片")
                Text(usage.bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: Int64(usage.bytes), countStyle: .file))
                    .font(.title2.bold())
                Text("\(String(usage.bytes)) 位元組").font(.caption).foregroundStyle(.secondary)
            } else { Text("無法讀取照片容量") }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .sakuraCard(22)
    }
}

struct PhotoMemory: View {
    let entry: Entry
    let showDiary: () -> Void
    let remove: () throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    @State private var failed = false
    @State private var scale = 1.0
    @GestureState private var pinch = 1.0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if let image = MealPhotos.image(entry.id, size: 2400) {
                    GeometryReader { box in
                        let zoom = min(5, max(1, scale * pinch))
                        ScrollView([.horizontal, .vertical]) {
                            Image(decorative: image, scale: 1).resizable().scaledToFit()
                                .frame(width: box.size.width * zoom, height: box.size.height * zoom)
                        }.simultaneousGesture(MagnificationGesture().updating($pinch) { v, state, _ in state = v }
                            .onEnded { scale = min(5, max(1, scale * $0)) })
                        .onTapGesture(count: 2) { scale = scale > 1 ? 1 : 2 }
                    }
                }
                Text(entry.name).font(.title.bold())
                Text("\(entry.meal.rawValue) · \(kcal(entry.calories)) kcal")
                if let unit = entry.portion, let quantity = entry.servings { Text("\(unit) × \(kcal(quantity))") }
                if entry.labelPhoto == true { Label("營養標示", systemImage: "list.bullet.rectangle") }
                Button("查看當天日記", systemImage: "book") { showDiary() }.buttonStyle(.bordered)
                Button("刪除照片", role: .destructive) { confirm = true }
            }.padding(16).sakuraCard(28).padding(14).background(SakuraBackdrop()).foregroundStyle(ink).tint(berry).fontDesign(.rounded).navigationTitle(dateText(entry.date, "M月d日相簿")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("關閉") { dismiss() } }
                .confirmationDialog("移除照片並保留餐點紀錄？", isPresented: $confirm, titleVisibility: .visible) {
                    Button("只刪除照片", role: .destructive) {
                        do { try remove(); dismiss() } catch { failed = true }
                    }
                }
                .alert("照片刪除失敗，請再試一次", isPresented: $failed) { Button("好") {} }
        }
    }
}

struct FoodGallery: View {
    private enum Filter: String, CaseIterable {
        case all = "全部", food = "食物", labels = "營養標示"

        func includes(_ entry: Entry) -> Bool {
            switch self {
            case .all: true
            case .food: entry.labelPhoto != true
            case .labels: entry.labelPhoto == true
            }
        }
    }

    let entries: [Entry]
    let open: (Entry) -> Void
    let back: () -> Void
    @State private var filter = Filter.all

    var body: some View {
        let days = Dictionary(grouping: entries.reversed().filter(filter.includes)) {
            Calendar.current.startOfDay(for: $0.date)
        }
        NavigationStack {
            VStack(spacing: 12) {
                Picker("照片分類", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                if days.isEmpty {
                    ContentUnavailableView(entries.isEmpty ? "還沒有餐點照片" : "沒有這類照片",
                                           systemImage: "photo.stack",
                                           description: Text(entries.isEmpty ? "記餐時開啟「保留照片」，就能在這裡回顧。" : "切換到「全部」查看其他照片。"))
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(days.keys.sorted(by: >), id: \.self) { day in
                                Section {
                                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                        ForEach(days[day] ?? []) { entry in
                                            Button { open(entry) } label: {
                                                VStack(alignment: .leading, spacing: 6) {
                                                    Rectangle().fill(blush).aspectRatio(1.25, contentMode: .fit)
                                                        .overlay {
                                                            if let image = MealPhotos.image(entry.id, size: 420) {
                                                                Image(decorative: image, scale: 1).resizable().scaledToFill()
                                                            }
                                                        }.clipShape(RoundedRectangle(cornerRadius: 14))
                                                    Text(entry.name).font(.headline).lineLimit(2)
                                                    Text(entry.labelPhoto == true ? entry.meal.rawValue + " · 營養標示" : entry.meal.rawValue)
                                                        .font(.caption).foregroundStyle(berry)
                                                }.padding(8).sakuraCard(20)
                                            }.buttonStyle(.plain).accessibilityLabel("查看照片：" + entry.name)
                                        }
                                    }
                                } header: {
                                    Text(dateText(day, "yyyy年M月d日 EEEE")).font(.headline).accessibilityAddTraits(.isHeader)
                                }
                            }
                        }.padding(.horizontal, 4).padding(.bottom, 15)
                    }
                }
            }
            .padding(.horizontal, 16).frame(maxWidth: 600).frame(maxWidth: .infinity)
            .background(SakuraBackdrop()).navigationTitle("食物相簿").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("返回日記", systemImage: "chevron.left", action: back) } }
        }.foregroundStyle(ink).tint(berry).fontDesign(.rounded)
    }
}
