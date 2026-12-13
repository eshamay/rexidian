import Foundation
import Testing
@testable import RexidianRender

@Suite struct LinkResolverTests {
    let vault = URL(fileURLWithPath: "/vault")
    var files: Set<String> = ["/vault/Projects/Plan.md", "/vault/Projects/Notes/Ideas.md", "/vault/Inbox.md",
                              "/vault/Projects/diagram.png", "/vault/Archive/Ideas.md"]

    func resolver(_ current: String = "/vault/Projects/Plan.md") -> LinkResolver {
        let files = files
        return LinkResolver(currentFile: URL(fileURLWithPath: current), vaultRoot: vault,
                            fileExists: { files.contains($0.standardizedFileURL.path) },
                            allNotes: { files.map { URL(fileURLWithPath: $0) } })
    }

    @Test func externalLinksOpenInTheBrowser() {
        #expect(resolver().resolve(href: "https://obsidian.md/help", internal: false)
            == .external(URL(string: "https://obsidian.md/help")!))
        #expect(resolver().resolve(href: "mailto:a@b.c", internal: false) == .external(URL(string: "mailto:a@b.c")!))
    }

    @Test func dangerousSchemesAreIgnored() {
        #expect(resolver().resolve(href: "javascript:alert(1)", internal: false) == .ignored)
        #expect(resolver().resolve(href: "data:text/html,hi", internal: false) == .ignored)
        #expect(resolver().resolve(href: "obsidian://open?vault=x", internal: false) == .ignored)
    }

    @Test func wikilinkFromVaultRoot() {
        #expect(resolver().resolve(href: "Inbox", internal: true)
            == .note(URL(fileURLWithPath: "/vault/Inbox.md"), fragment: nil))
    }

    @Test func wikilinkWithHeading() {
        #expect(resolver().resolve(href: "Inbox#Next steps", internal: true)
            == .note(URL(fileURLWithPath: "/vault/Inbox.md"), fragment: "Next steps"))
    }

    @Test func wikilinkByNameAnywhereIgnoringCase() {
        // Two Ideas.md exist; a path suffix picks the right one, otherwise the first.
        #expect(resolver().resolve(href: "Notes/Ideas", internal: true)
            == .note(URL(fileURLWithPath: "/vault/Projects/Notes/Ideas.md"), fragment: nil))
        if case .note = resolver().resolve(href: "ideas", internal: true) {} else { Issue.record("ideas didn't resolve") }
    }

    @Test func wikilinkToHeadingInSameNote() {
        #expect(resolver().resolve(href: "#Goals", internal: true) == .fragment("Goals"))
    }

    @Test func missingNoteIsUnresolved() {
        #expect(resolver().resolve(href: "Missing Note That Does Not Exist", internal: true)
            == .unresolved("Missing Note That Does Not Exist"))
    }

    @Test func relativeMarkdownPath() {
        #expect(resolver().resolve(href: "Notes/Ideas.md#Top", internal: false)
            == .note(URL(fileURLWithPath: "/vault/Projects/Notes/Ideas.md"), fragment: "Top"))
        #expect(resolver().resolve(href: "../Inbox.md", internal: false)
            == .note(URL(fileURLWithPath: "/vault/Inbox.md"), fragment: nil))
    }

    @Test func percentEncodedPathAndFragment() {
        var r = self
        r.files.insert("/vault/Projects/My Note.md")
        #expect(r.resolver().resolve(href: "My%20Note.md#A%20Heading", internal: false)
            == .note(URL(fileURLWithPath: "/vault/Projects/My Note.md"), fragment: "A Heading"))
    }

    @Test func otherFilesOpenOnTheDevice() {
        #expect(resolver().resolve(href: "diagram.png", internal: false)
            == .file(URL(fileURLWithPath: "/vault/Projects/diagram.png")))
    }

    @Test func fragmentOnly() {
        #expect(resolver().resolve(href: "#Heading%202", internal: false) == .fragment("Heading 2"))
    }
}
