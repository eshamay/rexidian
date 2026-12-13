import Testing
@testable import RexidianTerminal

@Suite struct InputDecoderTests {
    private func decode(_ s: String) -> [InputEvent] {
        var d = InputDecoder()
        return d.feed(Array(s.utf8))
    }

    @Test func batchedArrowsFromSpikeS3() {
        #expect(decode("\u{1B}[B\u{1B}[B\u{1B}[B") == [.key(.down), .key(.down), .key(.down)])
    }

    @Test func kittyReplyMixedWithKeys() {
        // Exact bytes seen in the S3 v2 log.
        let events = decode("\u{1B}[B\u{1B}_Gi=1,p=1;ENOENT: image not found\u{1B}\\\u{1B}[Bq")
        #expect(events == [.key(.down), .kittyReply("i=1,p=1;ENOENT: image not found"), .key(.down),
                           .key(.character("q"))])
    }

    @Test func replySplitAcrossReads() {
        var d = InputDecoder()
        #expect(d.feed(Array("\u{1B}_Gi=4;O".utf8)) == [])
        #expect(d.feed(Array("K\u{1B}\\j".utf8)) == [.kittyReply("i=4;OK"), .key(.character("j"))])
    }

    @Test func osc11ReplyWithST() {
        #expect(decode("\u{1B}]11;rgb:1717/1b1b/1818\u{1B}\\") == [.backgroundColor("rgb:1717/1b1b/1818")])
    }

    @Test func osc11ReplyWithBEL() {
        #expect(decode("\u{1B}]11;rgb:ffff/ffff/ffff\u{07}") == [.backgroundColor("rgb:ffff/ffff/ffff")])
    }

    @Test func sgrWheel() {
        #expect(decode("\u{1B}[<65;10;5M\u{1B}[<64;10;5M") == [.wheel(lines: 1, column: 10, row: 5),
                                                             .wheel(lines: -1, column: 10, row: 5)])
    }

    @Test func horizontalWheelIsIgnored() {
        // 66 = left, 67 = right. Read as up/down, they made slow trackpad scrolling bounce.
        #expect(decode("\u{1B}[<65;10;5M\u{1B}[<66;10;5M\u{1B}[<67;10;5M\u{1B}[<65;10;5M")
            == [.wheel(lines: 1, column: 10, row: 5), .wheel(lines: 1, column: 10, row: 5)])
    }

    @Test func wheelWithModifiers() {
        // 65 + 4 (Shift) = 69: still down.
        #expect(decode("\u{1B}[<69;1;1M") == [.wheel(lines: 1, column: 1, row: 1)])
    }

    @Test func sgrClick() {
        #expect(decode("\u{1B}[<0;3;4M\u{1B}[<0;3;4m") == [.mouse(button: 0, column: 3, row: 4, pressed: true),
                                                          .mouse(button: 0, column: 3, row: 4, pressed: false)])
    }

    @Test func sgrDragReportsMotionWithButton() {
        // Mode 1002: press, motion with the left button held (0 + 32), release.
        #expect(decode("\u{1B}[<0;10;20M\u{1B}[<32;15;22M\u{1B}[<32;300;40M\u{1B}[<0;300;40m")
            == [.mouse(button: 0, column: 10, row: 20, pressed: true),
                .drag(button: 0, column: 15, row: 22),
                .drag(button: 0, column: 300, row: 40),
                .mouse(button: 0, column: 300, row: 40, pressed: false)])
    }

    @Test func dragKeepsModifierBits() {
        // 32 + 4 (Shift) + 0 (left) = 36; 32 + 2 (right) = 34.
        #expect(decode("\u{1B}[<36;1;1M\u{1B}[<34;2;2M") == [.drag(button: 4, column: 1, row: 1),
                                                           .drag(button: 2, column: 2, row: 2)])
    }

    @Test func motionWithNoButtonIsIgnored() {
        // 35 = 32 + 3: mode 1003 hover. The viewer doesn't ask for it, but drop it if it comes.
        #expect(decode("\u{1B}[<35;5;5Mj") == [.key(.character("j"))])
    }

    @Test func mouseModesIncludeDragReporting() {
        #expect(Control.mouseOn.contains("\u{1B}[?1002h"))
        #expect(Control.mouseOff.contains("\u{1B}[?1002l"))
    }

    @Test func pageAndHomeKeys() {
        #expect(decode("\u{1B}[5~\u{1B}[6~\u{1B}[H\u{1B}[F\u{1B}OA") == [.key(.pageUp), .key(.pageDown),
                                                                      .key(.home), .key(.end), .key(.up)])
    }

    @Test func controlKeys() {
        #expect(decode("\u{03}\r\t\u{7F}") == [.key(.control("c")), .key(.enter), .key(.tab), .key(.backspace)])
    }

    @Test func loneEscapeWaitsForFlush() {
        var d = InputDecoder()
        #expect(d.feed([0x1B]) == [])
        #expect(d.hasPendingEscape)
        #expect(d.flush() == [.key(.escape)])
    }

    @Test func utf8Character() {
        #expect(decode("é→") == [.key(.character("é")), .key(.character("→"))])
    }

    @Test func bracketedPaste() {
        #expect(decode("\u{1B}[200~hello\nworld\u{1B}[201~x") == [.paste("hello\nworld"), .key(.character("x"))])
    }

    @Test func statusReport() {
        #expect(TerminalReport.status(.working, message: "a.md")
            == "\u{1B}]7501;state=working:app=rexidian:msg=YS5tZA==\u{1B}\\")
    }
}
