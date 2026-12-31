-- Rexidian: open a Markdown file in a split beside the focused pane.
--
-- On each Mac, load this file in ~/.config/rex/init.lua, then run `rex config reload`:
--   dofile("/path/to/rexidian/rex/rexidian.lua")
-- Only the session host needs the Rexidian executable and notes.
--
-- alt+cmd+m opens a split that starts with Rexidian's picker on the focused
-- pane's working folder. The picker lists folders and notes as you type: a
-- path (`/tmp/`, `~/notes/`, `../`) lists that folder, and other text
-- searches the notes below the starting folder.
--
-- Headless use (no picker); the path may start with ~ or be relative to the
-- focused pane's working folder, and `.md` may be left off:
--   rex do rexidian_open file=/abs/path/note.md
--
-- The viewer path below assumes `make install` with the default PREFIX
-- (~/.local); change VIEWER if you installed somewhere else. Rex reserves
-- dotted action names for clients and block types, so the name uses an
-- underscore.

local TERMINAL = "com.superlogical.terminal"
local HOME     = os.getenv("HOME")
local VIEWER   = HOME .. "/.local/bin/rexidian"

-- Working directory of the program in the focused block.
local function focused_cwd(ctx)
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  if p and p.foreground and p.foreground.cwd then
    return p.foreground.cwd
  end
  return HOME
end

-- Collapses ".", "..", and repeated slashes in an absolute path.
local function normalize(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." then
      if #parts > 0 then table.remove(parts) end
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return "/" .. table.concat(parts, "/")
end

-- Turns a path into an absolute one: ~ is the home folder, and a relative
-- path starts at `base`. Accepts a path pasted from Finder or a shell, in
-- quotes or with backslash-escaped spaces. Returns nil for blank text.
local function expand(text, base)
  local path = text:match("^%s*(.-)%s*$")
  path = path:match('^"(.*)"$') or path:match("^'(.*)'$") or path:gsub("\\(.)", "%1")
  if path == "" then return nil end
  if path == "~" then
    path = HOME
  elseif path:sub(1, 2) == "~/" then
    path = HOME .. path:sub(2)
  end
  if path:sub(1, 1) ~= "/" then path = base .. "/" .. path end
  return normalize(path)
end

-- True for a readable regular file.
local function is_file(path)
  local r = rex.exec({ "test", "-f", path, "-a", "-r", path }, { timeout = 5 })
  return r ~= nil and r.code == 0
end

-- The note at `path`, or, as in Obsidian, `path .. ".md"` when the path has
-- no extension. Nil when neither is a readable file.
local function resolve(path)
  if is_file(path) then return path end
  if not path:match("%.[^/]*$") and is_file(path .. ".md") then return path .. ".md" end
  return nil
end

local function parent_dir(path)
  local dir = path:match("^(.*)/[^/]*$")
  if dir == nil or dir == "" then return "/" end
  return dir
end

rex.action{
  name        = "rexidian_open",
  title       = "Open Markdown in Rexidian",
  description = "Pick a note, with paths completed as you type, and read it beside the focused pane, styled like Obsidian.",
  category    = "Viewers",
  keywords    = "markdown md obsidian viewer preview rexidian",
  args        = { file = "string?" },
  run         = function(ctx, args)
    -- Rex for Mac runs the binding on the client. rex.call goes to the
    -- session host, where HOME, rex.exec and the viewer path belong.
    if ctx.server then
      local reply, err = rex.call("client.action", {
        action     = "rexidian_open",
        session_id = ctx.session_id,
        block_id   = ctx.block_id,
        origin     = ctx.origin,
        args       = args.file and { file = args.file } or nil,
      })
      if err then error(err, 0) end
      return reply.result
    end

    local cwd = focused_cwd(ctx)
    -- Without a file, Rexidian starts with its picker on the working folder.
    local target, label, dir = cwd, "rexidian", cwd
    if args.file then
      local path = expand(args.file, cwd)
      local file = path and resolve(path)
      if file == nil then error("Can't read " .. tostring(path or args.file), 0) end
      target, label, dir = file, "md: " .. file:match("([^/]+)$"), parent_dir(file)
    end

    local split, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = "horizontal",   -- side by side
      side      = "after",        -- new block on the right
      ratio     = 0.5,
      focus     = true,
      layout    = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        label   = label,
        options = {
          command = { VIEWER, target },
          cwd     = dir,
        },
      },
    }
    if err ~= nil then error(err, 0) end
    return { block_id = split.block_ids[1], file = args.file and target or nil }
  end,
}

rex.bind("alt+cmd+m", "rexidian_open")
