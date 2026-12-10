import AVFoundation
import Foundation
import IOKit.pwr_mgt

// 使い方: voice-relay [ロケール]   例: voice-relay ja-JP / voice-relay en-US
let localeID = CommandLine.arguments.dropFirst().first ?? "ja-JP"

let transcriber = LiveTranscriber(locale: Locale(identifier: localeID))
let output = TerminalOutput()
transcriber.onVolatile = { output.showVolatile($0) }
transcriber.onFinal = { output.commit($0) }

let capture = SystemAudioCapture { buffer in
    transcriber.append(buffer)
}
capture.onStatus = { output.notice($0) }

// 実行中はディスプレイをスリープさせない（スリープするとキャプチャが止まるため）。
// プロセスが終了すれば、この設定は自動で解除される
var displaySleepAssertion: IOPMAssertionID = 0
let assertionResult = IOPMAssertionCreateWithName(
    kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
    IOPMAssertionLevel(kIOPMAssertionLevelOn),
    "voice-relay: transcribing system audio" as CFString,
    &displaySleepAssertion)
if assertionResult != kIOReturnSuccess {
    output.notice("ディスプレイのスリープを止められませんでした。スリープするとキャプチャが一時停止します")
}

// Ctrl-C で後片付けして終了する
signal(SIGINT, SIG_IGN)
let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigint.setEventHandler {
    Task {
        output.status("\n停止しています…")
        await capture.stop()
        await transcriber.stop()
        IOPMAssertionRelease(displaySleepAssertion)
        exit(0)
    }
}
sigint.resume()

Task {
    do {
        try await transcriber.start()
        try await capture.start()
        output.status("文字起こし中（\(localeID)）。Ctrl-C で終了します。\n")
    } catch {
        FileHandle.standardError.write("エラー: \(error.localizedDescription)\n".data(using: .utf8)!)
        exit(1)
    }
}

dispatchMain()
