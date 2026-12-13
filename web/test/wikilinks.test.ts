import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";

describe("wikilinks", () => {
  it("renders [[Note]]", () => {
    expect(renderNote("[[Some Note]]")).toContain(
      '<a class="internal-link" data-href="Some Note" href="Some Note">Some Note</a>',
    );
  });

  it("uses the alias as display text", () => {
    const html = renderNote("[[Some Note|alias text]]");
    expect(html).toContain('data-href="Some Note"');
    expect(html).toContain(">alias text</a>");
  });

  it("shows Note > Heading and Note > ^block", () => {
    expect(renderNote("[[Some Note#A Heading]]")).toContain('data-href="Some Note#A Heading"');
    expect(renderNote("[[Some Note#A Heading]]")).toContain("Some Note &gt; A Heading</a>");
    expect(renderNote("[[Some Note#^abc]]")).toContain("Some Note &gt; ^abc</a>");
  });

  it("handles [[#Heading]] as always resolved", () => {
    const html = renderNote("[[#Intro]]", { resolveLink: () => false });
    expect(html).toContain('data-href="#Intro"');
    expect(html).toContain(">Intro</a>");
    expect(html).not.toContain("is-unresolved");
  });

  it("marks unresolved links via resolveLink, passing the note name only", () => {
    const seen: string[] = [];
    const html = renderNote("[[Known]] [[Missing#H]] [[folder/Other.md]]", {
      resolveLink: (t) => {
        seen.push(t);
        return t === "Known";
      },
    });
    expect(seen).toEqual(["Known", "Missing", "folder/Other"]);
    expect(html).toContain('class="internal-link" data-href="Known"');
    expect(html).toContain('class="internal-link is-unresolved" data-href="Missing#H"');
    expect(html).toContain('class="internal-link is-unresolved" data-href="folder/Other"');
  });

  it("escapes HTML in targets", () => {
    expect(renderNote('[[a"<b]]')).toContain("a&quot;&lt;b");
  });

  it("works inside table cells with an escaped pipe", () => {
    const html = renderNote("| a |\n|---|\n| [[Note\\|alias]] |");
    expect(html).toContain('data-href="Note"');
    expect(html).toContain(">alias</a>");
  });

  it("ignores wikilinks in code", () => {
    const html = renderNote("`[[x]]`\n\n```\n[[y]]\n```");
    expect(html).not.toContain("internal-link");
  });
});

describe("embeds", () => {
  it("renders a note embed placeholder as a block", () => {
    const html = renderNote("![[Some Note]]");
    expect(html).toContain('<div class="internal-embed markdown-embed" src="Some Note"');
    expect(html).toContain('<div class="markdown-embed-title">Some Note</div>');
    expect(html).not.toContain("<p><div");
    expect(html).not.toContain("<p></p>");
  });

  it("keeps the section in the embed target", () => {
    expect(renderNote("![[Some Note#Heading]]")).toContain('src="Some Note#Heading"');
  });

  it("renders image embeds with width and height", () => {
    expect(renderNote("![[img.png]]")).toContain('<img src="img.png" alt="img.png">');
    expect(renderNote("![[img.png|300]]")).toContain('<img src="img.png" alt="img.png" width="300">');
    const both = renderNote("![[my pic.png|300x200]]");
    expect(both).toContain('src="my%20pic.png"');
    expect(both).toContain('width="300" height="200"');
    expect(renderNote("![[img.png|a caption|120]]")).toContain('alt="a caption" width="120"');
  });

  it("supports ![alt|300](path) width syntax", () => {
    const html = renderNote("![logo|300](pics/logo.png)");
    expect(html).toContain('src="pics/logo.png"');
    expect(html).toContain('alt="logo"');
    expect(html).toContain('width="300"');
    const both = renderNote("![|100x50](a.png)");
    expect(both).toContain('width="100"');
    expect(both).toContain('height="50"');
  });

  it("leaves ordinary images alone", () => {
    const html = renderNote("![alt text](https://example.com/a.svg)");
    expect(html).toContain('<img src="https://example.com/a.svg" alt="alt text">');
  });

  it("renders audio and video embeds", () => {
    expect(renderNote("![[song.mp3]]")).toContain("<audio");
    expect(renderNote("![[clip.mp4]]")).toContain("<video");
  });
});
