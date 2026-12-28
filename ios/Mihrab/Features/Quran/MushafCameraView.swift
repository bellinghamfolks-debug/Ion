import AVFoundation
import PhotosUI
import SwiftUI
import Vision
import PrayerKit

/// Point the phone at a printed mushaf and hear which ayahs are on the page. The camera only
/// finds the place; the ayahs shown and recited come from the app's own verified text.
struct MushafCameraView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var scanner = MushafScanner()
    @State private var photo: PhotosPickerItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(MihrabPalette.night)
                    if scanner.state == .running { CameraPreview(session: scanner.session).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) }
                    else { GlyphView(.quran, size: 90).foregroundStyle(MihrabPalette.gold.opacity(0.6)) }
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(scanner.match == nil ? AnyShapeStyle(MihrabPalette.gold.opacity(0.5)) : AnyShapeStyle(MihrabPalette.goldLeaf), lineWidth: scanner.match == nil ? 1 : 5)
                }
                .frame(height: 380)
                .accessibilityElement()
                .accessibilityLabel(Text("scan.preview"))
                .accessibilityValue(Text(verbatim: statusText))

                Text(verbatim: statusText).font(Theme.display(22)).multilineTextAlignment(.center).accessibilityHidden(true)

                if let m = scanner.match, let first = scanner.first(m) {
                    VStack(spacing: 12) {
                        Text(verbatim: model.content.quran?.ayah(surah: first.surah, number: first.number, style: model.quranTextStyle)?.text ?? "")
                            .font(FontRegistry.quran(scale: 0.8)).lineLimit(4).multilineTextAlignment(.trailing)
                            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .trailing)
                        AdaptiveStack(spacing: 12) {
                            Button { play(m) } label: { Label("scan.listen", systemImage: "play.fill") }.buttonStyle(GoldButtonStyle()).disabled(model.reciter == nil)
                            Button { router.push(.surah(first.surah, ayah: first.number)) } label: { Label("home.openInReader", systemImage: "book") }.buttonStyle(PillButtonStyle())
                            Button { scanner.again() } label: { Label("scan.again", systemImage: "arrow.clockwise") }.buttonStyle(PillButtonStyle())
                        }
                    }
                }
                if scanner.state == .denied {
                    Button("notifications.openSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .buttonStyle(PillButtonStyle())
                }
                if MushafScanner.isSupported {
                    AdaptiveStack(spacing: 12) {
                        if scanner.state == .running, scanner.hasTorch { Toggle("scan.torch", isOn: Binding(get: { scanner.torch }, set: { scanner.setTorch($0) })).fixedSize() }
                        PhotosPicker(selection: $photo, matching: .images) { Label("scan.fromPhoto", systemImage: "photo") }.buttonStyle(PillButtonStyle())
                    }
                }
                Text("scan.footer").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            }
            .padding()
        }
        .mihrabScreen(.quran)
        .navigationTitle("scan.title")
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("scan")
        .safeAreaInset(edge: .bottom) { if model.audio.current != nil { AudioMiniPlayer().padding(.horizontal).padding(.bottom, 6) } }
        .task { await scanner.start(store: model.content.quran) }
        .onDisappear { scanner.stop() }
        .onChange(of: scanner.match) { _, m in
            guard m != nil else { return }
            MisbahaFeedback.shared.goalComplete()
            SpeechService.shared.say(statusText)
        }
        .onChange(of: scanner.hint) { _, h in if h != nil, UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(statusText) } }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { if let data = try? await item.loadTransferable(type: Data.self) { await scanner.read(photo: data) }; photo = nil }
        }
    }

    private var statusText: String {
        if let m = scanner.match, let a = scanner.first(m), let b = scanner.last(m), let store = model.content.quran {
            let name = store.surahs.first { $0.id == a.surah }?.localizedName ?? ""
            if a.surah == b.surah { return a.number == b.number ? L10n.t("scan.foundOne", name, a.number) : L10n.t("scan.found", name, a.number, b.number) }
            let other = store.surahs.first { $0.id == b.surah }?.localizedName ?? ""
            return L10n.t("scan.foundTwo", name, a.number, other, b.number)
        }
        switch scanner.state {
        case .unsupported: return L10n.t("scan.unsupported")
        case .denied: return L10n.t("scan.denied")
        case .noCamera: return L10n.t("scan.noCamera")
        case .idle: return L10n.t("common.loading")
        case .running: return L10n.t(scanner.hint?.rawValue ?? "scan.pointAtPage")
        }
    }

    private func play(_ m: AyahFinder.Match) {
        guard let reciter = model.reciter else { return }
        model.audio.play(segments: scanner.segments(m), reciter: reciter)
    }
}

@MainActor
@Observable
final class MushafScanner {
    enum State { case idle, running, denied, noCamera, unsupported }
    enum Hint: String { case noText = "scan.hint.noText", steady = "scan.hint.steady", photoNotFound = "scan.hint.photo" }
    typealias Place = (id: Int, surah: Int, number: Int)

    private(set) var state: State = .idle
    private(set) var match: AyahFinder.Match?
    private(set) var hint: Hint?
    private(set) var torch = false
    private(set) var hasTorch = false

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let reader = FrameReader()
    @ObservationIgnored private var finder: AyahFinder?
    @ObservationIgnored private var places: [Place] = []
    @ObservationIgnored private var candidate: AyahFinder.Match?
    @ObservationIgnored private var misses = 0
    private let queue = DispatchQueue(label: "mihrab.scan") // l10n-ignore (queue label)

    static let isSupported: Bool = {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        return ((try? r.supportedRecognitionLanguages()) ?? []).contains { $0.hasPrefix("ar") }
    }()

    func first(_ m: AyahFinder.Match) -> Place? { places[safe: m.range.lowerBound] }
    func last(_ m: AyahFinder.Match) -> Place? { places[safe: m.range.upperBound] }

    func segments(_ m: AyahFinder.Match) -> [(surah: Int, from: Int, to: Int)] {
        var out: [(surah: Int, from: Int, to: Int)] = []
        for i in m.range {
            guard let p = places[safe: i] else { continue }
            if let l = out.last, l.surah == p.surah { out[out.count - 1].to = p.number } else { out.append((p.surah, p.number, p.number)) }
        }
        return out
    }

    func start(store: QuranStore?) async {
        guard Self.isSupported, let store else { state = .unsupported; return }
        if finder == nil {
            let rows = await Task.detached { store.allSimpleTexts() }.value
            places = rows.map { ($0.id, $0.surah, $0.number) }
            let texts = rows.map(\.text)
            finder = await Task.detached { AyahFinder(texts: texts) }.value
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { state = .noCamera; return }
        if session.inputs.isEmpty {
            session.beginConfiguration()
            session.sessionPreset = .high
            if session.canAddInput(input) { session.addInput(input) }
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(reader, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
        }
        hasTorch = device.hasTorch
        reader.deliver = { [weak self] text in self?.received(text) }
        let s = session
        queue.async { s.startRunning() }
        state = .running
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func stop() {
        reader.isPaused = true
        reader.deliver = nil
        let s = session
        queue.async { s.stopRunning() }
        UIApplication.shared.isIdleTimerDisabled = false
        torch = false
        if state == .running { state = .idle }
    }

    func again() { match = nil; candidate = nil; misses = 0; hint = nil; reader.isPaused = false }

    func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), device.hasTorch,
              (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
        torch = on
    }

    func read(photo data: Data) async {
        guard let image = UIImage(data: data)?.cgImage else { return }
        match = nil
        let text = await Task.detached { FrameReader.text(VNImageRequestHandler(cgImage: image)) }.value
        if let m = finder?.find(text) { match = m; reader.isPaused = true; AnalyticsService.shared.count("scan_found") }
        else { hint = .photoNotFound }
    }

    private func received(_ text: String) {
        guard match == nil, let finder else { return }
        guard let m = finder.find(text) else {
            candidate = nil
            misses += 1
            // Every few seconds of nothing useful, say what would help.
            if misses % 6 == 3 { hint = nil; hint = text.count < 20 ? .noText : .steady }
            return
        }
        // Two frames in a row must agree before anything is announced.
        if let c = candidate, c.range.overlaps(m.range) {
            match = c.confidence > m.confidence ? c : m
            reader.isPaused = true
            AnalyticsService.shared.count("scan_found")
        } else { candidate = m }
    }

    /// Reads a frame about every 0.7 seconds on the camera's own queue.
    private final class FrameReader: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var paused = false
        private var handler: (@MainActor (String) -> Void)?
        private var last = Date.distantPast
        var isPaused: Bool { get { lock.withLock { paused } } set { lock.withLock { paused = newValue } } }
        var deliver: (@MainActor (String) -> Void)? { get { lock.withLock { handler } } set { lock.withLock { handler = newValue } } }

        func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
            guard !isPaused, Date().timeIntervalSince(last) > 0.7, let deliver, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            last = Date()
            let text = Self.text(VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .right))
            Task { @MainActor in deliver(text) }
        }

        static func text(_ handler: VNImageRequestHandler) -> String {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ar-SA"]
            request.usesLanguageCorrection = true
            try? handler.perform([request])
            // Top to bottom, as the lines are read.
            return (request.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview?.session = session
        v.preview?.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ view: PreviewView, context: Context) {}
}
