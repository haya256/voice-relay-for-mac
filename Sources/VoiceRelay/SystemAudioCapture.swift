import AVFoundation
import CoreMedia
import ScreenCaptureKit

/// ScreenCaptureKit で Mac 全体の再生音（システムオーディオ）を取得する。
final class SystemAudioCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "voice-relay.audio")
    private let onBuffer: (AVAudioPCMBuffer) -> Void
    private var isStopping = false
    private var reconnectTask: Task<Void, Never>?

    /// 状態の変化（停止・再接続）を知らせる
    var onStatus: (String) -> Void = { _ in }

    init(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) {
        self.onBuffer = onBuffer
    }

    func start() async throws {
        isStopping = false
        try await startStream()
    }

    private func startStream() async throws {
        // 画面収録の権限がないとここで失敗する
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else {
            throw CaptureError.noDisplay
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        // 映像は使わないので最小限にする
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async {
        isStopping = true
        reconnectTask?.cancel()
        await reconnectTask?.value
        try? await stream?.stopCapture()
        stream = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid,
              let buffer = Self.makePCMBuffer(from: sampleBuffer) else { return }
        onBuffer(buffer)
    }

    /// ディスプレイのスリープ・画面ロック・ディスプレイ構成の変更などで止まることがあるので、自動で再接続する
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.stream = nil
        guard !isStopping else { return }
        onStatus("キャプチャが停止しました（\(error.localizedDescription)）。再接続します…")

        // 権限を拒否された場合は再接続しても無駄なのであきらめる
        let code = (error as NSError).code
        if (error as NSError).domain == SCStreamErrorDomain, code == SCStreamError.userDeclined.rawValue {
            onStatus("画面収録の権限がないため、再接続しません")
            return
        }
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        guard reconnectTask == nil else { return }
        reconnectTask = Task { [weak self] in
            var delay: UInt64 = 1
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                guard let self, !Task.isCancelled, !self.isStopping else { break }
                do {
                    try await self.startStream()
                    self.onStatus("再接続しました")
                    break
                } catch {
                    delay = min(delay * 2, 10) // ディスプレイが戻るまで最大 10 秒間隔で試す
                }
            }
            self?.reconnectTask = nil
        }
    }

    private static func makePCMBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard var asbd = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              let format = AVAudioFormat(streamDescription: &asbd) else { return nil }
        let frames = AVAudioFrameCount(sampleBuffer.numSamples)
        guard frames > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        pcm.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frames), into: pcm.mutableAudioBufferList)
        return status == noErr ? pcm : nil
    }

    enum CaptureError: LocalizedError {
        case noDisplay
        var errorDescription: String? { "キャプチャ対象のディスプレイが見つかりません" }
    }
}
