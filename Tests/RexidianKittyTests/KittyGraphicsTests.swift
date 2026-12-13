import Foundation
import Testing
@testable import RexidianKitty

@Suite struct KittyGraphicsTests {
    @Test func queryMatchesSpecExample() {
        #expect(Kitty.query(id: 31).encoded == "\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\")
    }

    @Test func transmitFileSendsBase64Path() {
        let cmd = Kitty.transmitPNGFile(id: 7, path: "/tmp/page.png")
        #expect(cmd.encoded == "\u{1B}_Ga=t,f=100,t=f,i=7,q=2;L3RtcC9wYWdlLnBuZw==\u{1B}\\")
    }

    @Test func transmitSharedMemorySendsSizeAndName() {
        let cmd = Kitty.transmit(id: 3, medium: .sharedMemoryRGBA(name: "/rxd1-1", width: 4, height: 2))
        #expect(cmd.encoded == "\u{1B}_Ga=t,f=32,s=4,v=2,t=s,S=32,i=3,q=1;L3J4ZDEtMQ==\u{1B}\\")
    }

    @Test func placeCropHasNoPayload() {
        let cmd = Kitty.place(id: 7, placement: 1, x: 0, y: 480, width: 1400, height: 1600,
                              columns: 80, rows: 40)
        #expect(cmd.payload == nil)
        #expect(cmd.encoded == "\u{1B}_Ga=p,i=7,p=1,x=0,y=480,w=1400,h=1600,c=80,r=40,C=1,q=2\u{1B}\\")
    }

    @Test func placeWithZIndexAndErrorReplies() {
        let cmd = Kitty.place(id: 2, placement: 1, x: 0, y: 0, width: 10, height: 10,
                              columns: 1, rows: 1, z: 1, quiet: .errorsOnly)
        #expect(cmd.encoded == "\u{1B}_Ga=p,i=2,p=1,x=0,y=0,w=10,h=10,c=1,r=1,C=1,z=1,q=1\u{1B}\\")
    }

    @Test func deleteFreesData() {
        #expect(Kitty.delete(id: 7).encoded == "\u{1B}_Ga=d,d=I,i=7,q=2\u{1B}\\")
    }

    @Test func deletePlacementsKeepsData() {
        #expect(Kitty.deletePlacements(id: 7).encoded == "\u{1B}_Ga=d,d=i,i=7,q=2\u{1B}\\")
    }

    @Test func replyOK() throws {
        let reply = try #require(KittyReply(body: "i=1,p=1;OK"))
        #expect(reply.imageID == 1)
        #expect(reply.placementID == 1)
        #expect(reply.isOK)
        #expect(reply.errorCode == nil)
    }

    @Test func replyENOENTFromSpikeS3() throws {
        let reply = try #require(KittyReply(body: "i=1,p=1;ENOENT: image not found"))
        #expect(!reply.isOK)
        #expect(reply.errorCode == "ENOENT")
    }

    @Test func replyEBADFFromSpikeS5() throws {
        let reply = try #require(KittyReply(body: "i=1,p=1;EBADF: a file transmission must be a PNG (f=100)"))
        #expect(reply.errorCode == "EBADF")
    }

    @Test func pngEncoderWritesValidHeader() throws {
        let rgba = Data(repeating: 0xFF, count: 3 * 2 * 4)
        let png = try ImageTransport.encodePNG(rgba: rgba, width: 3, height: 2)
        #expect(Array(png.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        // IHDR width and height, big-endian.
        #expect(Array(png[16..<24]) == [0, 0, 0, 3, 0, 0, 0, 2])
        // Decodes with ImageIO.
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 3 && image.height == 2)
    }
}

import ImageIO
