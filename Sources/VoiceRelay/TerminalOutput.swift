import Foundation

/// 文字起こし結果をターミナルに表示する。
///
/// - 確定前の結果は、全文を複数行で表示し、更新のたびにその部分だけを描き直す
/// - 確定した結果は、「。」「？」「！」で文ごとに改行して残す
final class TerminalOutput: @unchecked Sendable {
    private let lock = NSLock()
    /// いま画面に出ている確定前の表示が何行ぶんか
    private var volatileRows = 0
    private var lastVolatile = ""

    func showVolatile(_ text: String) {
        lock.withLock {
            lastVolatile = text
            clearVolatile()
            drawVolatile(text)
            fflush(stdout)
        }
    }

    func commit(_ text: String) {
        lock.withLock {
            clearVolatile()
            lastVolatile = ""
            for sentence in Self.sentences(in: text) {
                print(sentence)
            }
            fflush(stdout)
        }
    }

    /// 確定前の表示をいったん消してお知らせを出し、確定前の表示を描き直す
    func notice(_ text: String) {
        lock.withLock {
            clearVolatile()
            print("\u{1B}[33m\(text)\u{1B}[0m")
            drawVolatile(lastVolatile)
            fflush(stdout)
        }
    }

    func status(_ text: String) {
        lock.withLock {
            clearVolatile()
            print(text)
            drawVolatile(lastVolatile)
            fflush(stdout)
        }
    }

    // MARK: - 確定前の表示

    /// 自前で折り返して描くので、何行使ったかが正確にわかる。
    /// 画面の高さを超えると上に流れた行を消せなくなるため、収まらないときは先頭を省略する
    private func drawVolatile(_ text: String) {
        let size = Self.terminalSize()
        let width = max(size.columns - 1, 10)
        var rows = Self.sentences(in: text).flatMap { Self.wrap($0, width: width) }
        let maxRows = max(size.rows - 2, 1)
        if rows.count > maxRows {
            rows = Array(rows.suffix(maxRows))
            rows[0] = "…" + rows[0].dropFirst()
        }
        guard !rows.isEmpty else { volatileRows = 0; return }
        print("\u{1B}[2m" + rows.joined(separator: "\n") + "\u{1B}[0m", terminator: "")
        volatileRows = rows.count
    }

    /// カーソルを確定前の表示の先頭に戻し、そこから下を消す
    private func clearVolatile() {
        guard volatileRows > 0 else { return }
        var seq = "\r"
        if volatileRows > 1 { seq += "\u{1B}[\(volatileRows - 1)A" }
        seq += "\u{1B}[J"
        print(seq, terminator: "")
        volatileRows = 0
    }

    // MARK: - 文字列の処理

    /// 文末の記号の後ろで区切る
    static func sentences(in text: String) -> [String] {
        let enders: Set<Character> = ["。", "？", "！", "?", "!", "．"]
        var result: [String] = []
        var current = ""
        for ch in text.replacingOccurrences(of: "\n", with: " ") {
            current.append(ch)
            if enders.contains(ch) {
                result.append(current)
                current = ""
            }
        }
        result.append(current)
        return result
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 表示幅 width ごとに折り返す
    private static func wrap(_ line: String, width: Int) -> [String] {
        var rows: [String] = []
        var current = ""
        var currentWidth = 0
        for ch in line {
            let w = displayWidth(ch)
            if currentWidth + w > width {
                rows.append(current)
                current = ""
                currentWidth = 0
            }
            current.append(ch)
            currentWidth += w
        }
        if !current.isEmpty { rows.append(current) }
        return rows
    }

    private static func terminalSize() -> (columns: Int, rows: Int) {
        var size = winsize()
        if ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0, size.ws_col > 0, size.ws_row > 0 {
            return (Int(size.ws_col), Int(size.ws_row))
        }
        return (80, 24)
    }

    /// 全角文字は 2 桁、それ以外は 1 桁として数える
    private static func displayWidth(_ ch: Character) -> Int {
        guard let v = ch.unicodeScalars.first?.value else { return 0 }
        switch v {
        case 0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE4F, 0xFF00...0xFF60, 0xFFE0...0xFFE6,
             0x1F300...0x1F64F, 0x1F900...0x1F9FF, 0x20000...0x3FFFD:
            return 2
        default:
            return 1
        }
    }
}
