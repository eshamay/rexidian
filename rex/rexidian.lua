-- Rexidian: open a Markdown file in a split beside the focused pane.
--
-- Install: add this line to ~/.config/rex/init.lua, then run `rex config reload`:
--   dofile("/path/to/rexidian/rex/rexidian.lua")
--
-- The picker lists the Markdown files below the focused pane's working
-- folder. Type a path instead to open any file (`/tmp/a.md`, `~/notes/b.md`,
-- `../c.md`), or a folder to list the files below it.
--
-- Headless use (no picker); the path may start with ~ or be relative to the
-- focused pane's working folder:
--   rex do rexidian_open file=/abs/path/note.md
--
-- The viewer path below assumes `make install` with the default PREFIX
-- (~/.local); change VIEWER if you installed somewhere else. Rex reserves
-- dotted action names for clients and block types, so the name uses an
-- underscore.

local TERMINAL  = "com.superlogical.terminal"
local HOME      = os.getenv("HOME")
local VIEWER    = HOME .. "/.local/bin/rexidian"
local MAX_ITEMS = 2000  -- rex.ui.pick's limit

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

-- Turns typed text into an absolute path: ~ is the home folder, and a
-- relative path starts at `base`. Accepts a path pasted from Finder or a
-- shell, in quotes or with backslash-escaped spaces. Returns nil for blank text.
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

-- "dir", "file" (a readable regular file), or nil.
local function path_kind(path)
  local r = rex.exec({ "test", "-d", path }, { timeout = 5 })
  if r and r.code == 0 then return "dir" end
  r = rex.exec({ "test", "-f", path, "-a", "-r", path }, { timeout = 5 })
  if r and r.code == 0 then return "file" end
  return nil
end

-- Like path_kind, but as in Obsidian a note can be named without ".md".
-- Returns the kind and the path that has it.
local function resolve(path)
  local kind = path_kind(path)
  if kind == nil and not path:match("%.[^/]*$") and path_kind(path .. ".md") == "file" then
    return "file", path .. ".md"
  end
  return kind, path
end

local function parent_dir(path)
  local dir = path:match("^(.*)/[^/]*$")
  if dir == nil or dir == "" then return "/" end
  return dir
end

-- Shows the Markdown files below `dir`. Returns a file path, a table
-- `{ text = ... }` when the user typed something else, or nil.
local function pick_markdown(dir, title, value)
  local r, err = rex.exec(
    { "find", dir, "-maxdepth", "4", "-name", "*.md",
      "-not", "-path", "*/node_modules/*", "-not", "-path", "*/.git/*",
      "-not", "-path", "*/.obsidian/*" },
    { timeout = 5 })
  if r == nil then error(err, 0) end

  local prefix = dir == "/" and "/" or dir .. "/"
  local items = {}
  for path in r.stdout:gmatch("[^\n]+") do
    local rel = path:sub(#prefix + 1)
    items[#items + 1] = {
      id       = path,
      title    = rel:match("([^/]+)$"),
      subtitle = rel,
      icon     = "document",
    }
  end
  table.sort(items, function(a, b) return a.subtitle < b.subtitle end)
  for i = #items, MAX_ITEMS + 1, -1 do items[i] = nil end

  -- With no files listed, the picker still opens so a path can be typed.
  local choice, why = rex.ui.pick{
    title       = title or "Open Markdown",
    placeholder = "Filter " .. dir .. ", or type a path",
    value       = value,
    items       = items,
    allow_other = true,
  }
  if choice == nil and why ~= "cancelled" then
    rex.log("warn", "rexidian_open: " .. tostring(why))
  end
  return choice
end

-- Asks for a file, starting in `dir`. A typed folder lists that folder.
local function choose_file(dir)
  local title, value
  while true do
    local choice = pick_markdown(dir, title, value)
    if choice == nil then return nil end
    if type(choice) ~= "table" then return choice end
    title, value = nil, nil
    local path = expand(choice.text, dir)
    if path ~= nil then
      local kind
      kind, path = resolve(path)
      if kind == "file" then
        return path
      elseif kind == "dir" then
        dir = path
      else
        -- Ask again with the text kept, so a typo is easy to fix.
        title = "Can't read " .. path
        value = choice.text
      end
    end
  end
end

rex.action{
  name        = "rexidian_open",
  title       = "Open Markdown in Rexidian",
  description = "Pick a .md file, or type any path, and read it beside the focused pane, styled like Obsidian.",
  category    = "Viewers",
  keywords    = "markdown md obsidian viewer preview rexidian",
  args        = { file = "string?" },
  run         = function(ctx, args)
    local cwd = focused_cwd(ctx)
    local file
    if args.file then
      local kind
      file = expand(args.file, cwd)
      if file ~= nil then kind, file = resolve(file) end
      if kind ~= "file" then
        error("Can't read " .. tostring(file or args.file), 0)
      end
    else
      file = choose_file(cwd)
      if file == nil then return end
    end

    local split, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = "horizontal",   -- side by side
      side      = "after",        -- new block on the right
      ratio     = 0.5,
      focus     = true,
      layout    = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        label   = "md: " .. file:match("([^/]+)$"),
        options = {
          command = { VIEWER, file },
          cwd     = parent_dir(file),
        },
      },
    }
    if err ~= nil then error(err, 0) end
    return { block_id = split.block_ids[1], file = file }
  end,
}

rex.bind("alt+cmd+m", "rexidian_open")
