import CoreTransferable
import ImageIO
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct MonthlyReportShareView: View {
    let report: MonthlyReport
    let scheme: ColorScheme

    @Environment(\.dismiss) private var dismiss
    @State private var output: ReportPicture?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shareTap = 0
    @State private var saving = false
    @State private var saved = false
    @State private var message: String?

    private var monthTitle: String { attendanceDate(report.month, template: "yyyyMMMM") }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let output {
                    Image(uiImage: output.image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("\(monthTitle)加班月报图片，包含指标、月历、月度一瞥和每周加班")
                        .accessibilityIdentifier("monthly-report-image")
                        .padding(16)
                } else if message == nil {
                    ProgressView("生成月报图片")
                        .frame(maxWidth: .infinity, minHeight: 180)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { SheetBackdrop() }
            .navigationTitle("月报图片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.disabled(saving)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let output {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { actions(output) }
                        VStack(spacing: 8) { actions(output) }
                    }
                    .padding(12)
                    .background(.regularMaterial)
                }
            }
            .alert("月报图片", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("好", role: .cancel) {
                    if output == nil { dismiss() }
                }
            } message: {
                Text(message ?? "")
            }
            .task {
                guard output == nil else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                render()
            }
        }
        .attendanceFeedback(.success, trigger: saved)
        .attendanceFeedback(trigger: message) { _, error in error == nil ? nil : .error }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(saving)
    }

    @ViewBuilder
    private func actions(_ output: ReportPicture) -> some View {
        Button {
            Task { await saveToPhotos(output.payload) }
        } label: {
            Label(saved ? "已保存到照片" : saving ? "正在保存" : "保存到照片",
                  systemImage: saved ? "checkmark" : "photo.badge.arrow.down")
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glass)
        .symbolEffect(.bounce, value: !reduceMotion && saved)
        .accessibilityIdentifier("save-report-to-photos")
        .disabled(saving || saved)

        ShareLink(item: output.payload,
                  preview: SharePreview("\(monthTitle) 加班月报", image: Image(uiImage: output.image))) {
            Label("分享", systemImage: "square.and.arrow.up")
                .symbolEffect(.bounce, value: shareTap)
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glassProminent)
        .simultaneousGesture(TapGesture().onEnded { if !reduceMotion { shareTap &+= 1 } })
        .accessibilityIdentifier("share-report-to-apps")
    }

    @MainActor
    private func render() {
        let page = VStack(alignment: .leading, spacing: 15) {
            AttendanceHeading(title: "加班", accent: "月报", detail: monthTitle, kicker: "MONTHLY REPORT")
            MonthlyReportContent(report: report, select: nil)
        }
        .padding(18)
        .frame(width: 420, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .background { Aurora(phase: 0.8) }
        .environment(\.colorScheme, scheme)
        .environment(\.dynamicTypeSize, .large)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.cgImage else {
            message = "无法生成图片，请稍后重试。"
            return
        }
        output = ReportPicture(image: UIImage(cgImage: image, scale: renderer.scale, orientation: .up),
                               payload: ReportPNG(image: image))
    }

    @MainActor
    private func saveToPhotos(_ payload: ReportPNG) async {
        guard !saving && !saved else { return }
        saving = true
        defer { saving = false }
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else {
            message = "照片写入权限未开启。可以在系统设置中允许添加照片，或使用「分享」。"
            return
        }
        do {
            let data = try await payload.encoded()
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            saved = true
        } catch {
            message = "保存失败，请再试一次。\(error.localizedDescription)"
        }
    }
}

private struct ReportPicture {
    let image: UIImage
    let payload: ReportPNG
}

private actor ReportPNG: Transferable {
    private let image: CGImage
    private var cachedData: Data?

    init(image: CGImage) {
        self.image = image
    }

    func encoded() throws -> Data {
        if let cachedData { return cachedData }

        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer as CFMutableData,
                                                                 UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        let data = buffer as Data
        cachedData = data
        return data
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.encoded() }
    }
}
