import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Vision
import UIKit

struct ImportView: View {
    @EnvironmentObject private var store: ScheduleStore

    /// 默认导入哪个月：每月 1 号上传当月；如果已经是月底（25 号以后），
    /// 多半是在提前排下个月，就默认下个月。
    @State private var targetMonth: Date = {
        let calendar = Calendar.current
        let now = Date()
        if calendar.component(.day, from: now) >= 25,
           let next = calendar.date(byAdding: .month, value: 1, to: now) {
            return next
        }
        return now
    }()

    @State private var pastedText = ""
    @State private var parsed: [String: ShiftType] = [:]
    @State private var message: String?
    @State private var showFileImporter = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isRecognizing = false

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            Form {
                Section("导入到哪个月") {
                    HStack {
                        Button {
                            moveMonth(-1)
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        Spacer()
                        Text(DateText.monthTitle(targetMonth))
                            .font(.headline)
                        Spacer()
                        Button {
                            moveMonth(1)
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                    }
                    Text("每月 1 号我会提醒你上传当月排班表。导入只覆盖表里出现的日期，其它日期保留。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("方式一：粘贴排班文字") {
                    TextEditor(text: $pastedText)
                        .frame(minHeight: 140)
                    Text("支持这样写（每行一天）：\n1 早班\n2 夜班\n3 休息\n4 办公班\n也可以直接从 Excel 复制两列粘进来，或者只按顺序列班次。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("解析粘贴的内容") {
                        parseCurrentText()
                    }
                    .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("方式二：导入文件") {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("选择 CSV / TXT 排班文件", systemImage: "doc.badge.plus")
                    }
                    Text("Excel 里把排班表另存为 CSV 就能导入，格式同上：一列日期、一列班次。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("方式三：拍排班表照片") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("从相册选排班表截图/照片", systemImage: "photo.on.rectangle")
                    }
                    if isRecognizing {
                        HStack {
                            ProgressView()
                            Text("正在识别照片里的文字…")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("识别出的文字会填到上面，你检查改好后再点「解析」。表格太复杂时，粘贴文字最准。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !parsed.isEmpty {
                    Section("解析结果预览") {
                        ForEach(parsed.keys.sorted(), id: \.self) { key in
                            HStack {
                                Text(key)
                                Spacer()
                                Text(parsed[key]?.title ?? "")
                                    .foregroundStyle(parsed[key]?.color ?? .primary)
                                    .bold()
                            }
                        }
                        Button {
                            store.applyImported(parsed)
                            message = "已导入 \(parsed.count) 天排班，提醒已经排好 ✅"
                            parsed = [:]
                        } label: {
                            Label("确认导入这 \(parsed.count) 天", systemImage: "checkmark.circle.fill")
                        }
                    }
                }

                if let message {
                    Section {
                        Text(message)
                    }
                }
            }
            .navigationTitle("导入排班")
            .fileImporter(isPresented: $showFileImporter,
                          allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
                handleFile(result)
            }
            .onChange(of: photoItem) { item in
                guard let item else { return }
                Task { await recognize(item) }
            }
        }
    }

    private func moveMonth(_ value: Int) {
        if let next = calendar.date(byAdding: .month, value: value, to: targetMonth) {
            targetMonth = next
            parsed = [:]
        }
    }

    private func parseCurrentText() {
        parsed = ScheduleParser.parse(text: pastedText, month: targetMonth)
        message = parsed.isEmpty
            ? "没解析出排班。检查一下格式，比如每行写「1 早班」。"
            : nil
    }

    private func handleFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "打开文件失败：\(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .utf16)
            else {
                message = "这个文件读不出来，请另存为 UTF-8 的 CSV 再试。"
                return
            }
            pastedText = text
            parseCurrentText()
        }
    }

    private func recognize(_ item: PhotosPickerItem) async {
        isRecognizing = true
        defer { isRecognizing = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let cgImage = image.cgImage
        else {
            message = "这张照片读不出来，换一张试试。"
            return
        }
        let text = await Self.recognizeText(in: cgImage)
        if text.isEmpty {
            message = "照片里没识别到文字，尽量拍正、拍清楚，或者改用粘贴文字。"
        } else {
            pastedText = text
            message = "识别完成，文字已填到上面。检查一下日期和班次对不对，再点「解析粘贴的内容」。"
        }
    }

    private static func recognizeText(in cgImage: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    let lines = (request.results ?? [])
                        .compactMap { $0.topCandidates(1).first?.string }
                    continuation.resume(returning: lines.joined(separator: "\n"))
                } catch {
                    continuation.resume(returning: "")
                }
            }
        }
    }
}
