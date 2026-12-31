"""Opt-in Rex integration test. Run on the server Mac with Rexidian installed."""

import json
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


def rex(*args):
    return subprocess.check_output(["rex", *args], text=True, timeout=15)


def request(*args):
    return json.loads(rex(*args, "--json"))


# rex do routes API calls to the selected session. Simulate the other Mac's
# config environment, leaving the server calls and the viewer real.
REMOTE = """
local open
local env = {
  rex = setmetatable({
    action = function(a) open = a.run end,
    bind = function(key, name) assert(key == "alt+cmd+m" and name == "rexidian_open") end,
  }, { __index = rex }),
  os = { getenv = function() return "/no-client-install" end },
}
setfenv(assert(loadfile("rex/rexidian.lua")), setmetatable(env, { __index = _G }))()
return open({ session_id = rex.session_id, block_id = rex.block_id,
              origin = "key", server = "host" }, {})
"""


class OpenNote(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        folder = Path(tmp.name).resolve()
        self.harbor = folder / "Harbor Notes"
        self.harbor.mkdir()
        # Only the two headings contain "o", so search can report which one
        # is at or below the top of the viewport after a jump.
        entries = "".join(f"Entry {n}\n\n" for n in range(1, 201))
        (self.harbor / "Trip.md").write_text(f"# Harbor 17\n\n{entries}## Dock 93\n")
        city = folder / "City"
        city.mkdir()
        (city / "Trip.md").write_text("# City 42\n")

        created = request("new", "Rexidian test", "-c", self.harbor)
        self.session = created["session_id"]
        self.addCleanup(rex, "kill", self.session)
        self.shell = created["initial_windows"][0]["block_ids"][0]
        rex("window", "new", "-s", self.session, "--focus=false", "-c", city)
        # Rex returns the session ID before the login shell has necessarily
        # started. The scenario begins with a known foreground directory.
        deadline = time.monotonic() + 10
        while self.shell_folder() != str(self.harbor):
            if time.monotonic() > deadline:
                self.fail("The original shell did not start in the test folder")
            time.sleep(0.1)

    def shell_folder(self):
        process = json.loads(rex("block", "call", "-s", self.session, "-b", self.shell, "process"))
        return (process.get("foreground") or {}).get("cwd")

    def tab(self):
        state = request("session", "inspect", self.session)
        return next(w for w in state["windows"] if w["window_id"] == state["active_window_id"])

    def wait_for_text(self, *expected, absent=None):
        deadline = time.monotonic() + 10
        while True:
            screen = rex("capture", *self.viewer, "--trim")
            if all(text in screen for text in expected) and (not absent or absent not in screen):
                return screen
            if time.monotonic() > deadline:
                # The picker could be listing a personal folder on failure.
                missing = [text for text in expected if text not in screen]
                if missing:
                    self.fail(f"Viewer did not show {missing}")
                self.fail(f"Viewer still shows {absent!r}")
            time.sleep(0.1)

    def check_picker(self, *action):
        before = self.tab()
        self.assertEqual(before["focused_block_id"], self.shell)
        self.assertEqual(before["layers"][0]["layout"]["block_id"], self.shell)
        result = request("do", "-s", self.session, "-b", self.shell, *action)
        after = self.tab()
        self.assertEqual(before["window_id"], after["window_id"])
        self.assertEqual(after["focused_block_id"], result["block_id"])
        layout = after["layers"][0]["layout"]["split"]
        self.assertEqual(layout["direction"], "horizontal")
        self.assertEqual(layout["before"]["block_id"], self.shell)
        self.assertEqual(layout["after"]["block_id"], result["block_id"])

        self.viewer = ["-s", self.session, "-b", result["block_id"]]
        self.wait_for_text("Open:", "Trip.md")
        rex("send-key", *self.viewer, "shift+t", "r", "i", "p", "enter")
        self.wait_for_text("Trip.md", "?")
        # Kitty images aren't part of text captures. Check the rendered
        # document's outline and scroll position through its text overlays.
        rex("send-key", *self.viewer, "o")
        outline = self.wait_for_text("Outline", "Harbor 17", "Dock 93")
        self.assertNotIn("City 42", outline)
        rex("send-key", *self.viewer, "o")
        self.wait_for_text("Trip.md", "?")
        for key, position in [("shift+g", "2 of 2"), ("g", "1 of 2")]:
            self.assertEqual(self.tab()["focused_block_id"], result["block_id"])
            rex("send-key", *self.viewer, key)
            rex("send-key", *self.viewer, "/", "o")
            self.wait_for_text("/o", position)
            rex("send-key", *self.viewer, "escape")
            self.wait_for_text("Trip.md", "?", absent="/o")
        rex("send-key", *self.viewer, "q")
        deadline = time.monotonic() + 5
        while self.tab()["focused_block_id"] != self.shell:
            if time.monotonic() > deadline:
                self.fail("The viewer did not return focus to the shell")
            time.sleep(0.1)
        self.assertEqual(self.tab()["layers"][0]["layout"]["block_id"], self.shell)
        self.assertEqual(self.shell_folder(), str(self.harbor))

    def test_local(self):
        self.check_picker("rex/rexidian.lua", "--action", "rexidian_open")

    def test_remote(self):
        self.check_picker("-e", REMOTE)


if __name__ == "__main__":
    unittest.main()
