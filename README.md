# voice-relay-for-mac

Mac で再生中の音（システムオーディオ）を、ScreenCaptureKit で取り込み、SpeechAnalyzer でリアルタイムに文字起こしするコマンドラインツール。

## 動作環境

- macOS 26 以降（SpeechAnalyzer が必要）
- Xcode 26 以降 / Swift 6.2 以降

## ビルドと実行

```sh
swift build -c release
.build/release/voice-relay          # 日本語（ja-JP）
.build/release/voice-relay en-US    # 英語
```

- 確定前の結果は薄い文字で表示し、更新のたびに描き直す。確定したら「。？！」で文ごとに改行して残す
- Ctrl-C で終了

## 権限

初回実行時は、ターミナル（またはツールを実行するアプリ）に **画面収録とシステムオーディオ録音** の権限が必要です。
「システム設定 > プライバシーとセキュリティ > 画面収録とシステムオーディオ録音」で許可し、ターミナルを再起動してください。

音声認識モデルが端末に入っていない場合は、初回に自動でダウンロードします。

## 仕組み

- `SystemAudioCapture.swift` — `SCStream` で音声のみを受け取り（自分自身の音は除外）、`AVAudioPCMBuffer` に変換
- `Transcriber.swift` — `SpeechAnalyzer.bestAvailableAudioFormat` のフォーマットへ `AVAudioConverter` で変換し、`SpeechTranscriber` に流す
- `TerminalOutput.swift` — 端末への表示（確定前は全文を複数行で描き直し、確定したら文ごとに改行）
- `main.swift` — 起動、実行中のディスプレイのスリープ防止、Ctrl-C の処理
