-- Rexidian: open a Markdown file in a split beside the focused pane.
--
-- Install: add this line to ~/.config/rex/init.lua, then run `rex config reload`:
--   dofile("/path/to/rexidian/rex/rexidian.lua")
--
-- Headless use (no picker):
--   rex do rexidian_open file=/abs/path/note.md
--
-- The viewer path below assumes `make install` with the default PREFIX
-- (~/.local); change VIEWER if you installed somewhere else. Rex reserves
-- dotted action names for clients and block types, so the name uses an
-- underscore.

local TERMINAL = "com.superlogical.terminal"
local VIEWER   = os.getenv("HOME") .. "/.local/bin/rexidian"

-- Working directory of the program in the focused block.
local function focused_cwd(ctx)
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  if p and p.foreground and p.foreground.cwd then
    return p.foreground.cwd
  end
  return os.getenv("HOME")
end

local function pick_markdown(dir)
  local r, err = rex.exec(
    { "find", dir, "-maxdepth", "4", "-name", "*.md",
      "-not", "-path", "*/node_modules/*", "-not", "-path", "*/.git/*",
      "-not", "-path", "*/.obsidian/*" },
    { timeout = 5 })
  if r == nil then error(err, 0) end

  local items = {}
  for path in r.stdout:gmatch("[^\n]+") do
    local rel = path:sub(#dir + 2)
    items[#items + 1] = {
      id       = path,
      title    = rel:match("([^/]+)$"),
      subtitle = rel,
      icon     = "document",
    }
  end
  table.sort(items, function(a, b) return a.subtitle < b.subtitle end)
  if #items == 0 then
    rex.log("warn", "rexidian: no Markdown files under " .. dir)
    return nil
  end

  local choice, why = rex.ui.pick{
    title       = "Open Markdown",
    placeholder = "Filter " .. dir,
    items       = items,
  }
  if choice == nil and why ~= "cancelled" then
    rex.log("warn", "rexidian_open: " .. tostring(why))
  end
  return choice
end

rex.action{
  name        = "rexidian_open",
  title       = "Open Markdown in Rexidian",
  description = "Pick a .md file and read it beside the focused pane, styled like Obsidian.",
  category    = "Viewers",
  keywords    = "markdown md obsidian viewer preview rexidian",
  args        = { file = "string?" },
  run         = function(ctx, args)
    local dir = focused_cwd(ctx)
    local file = args.file or pick_markdown(dir)
    if file == nil then return end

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
          cwd     = dir,
        },
      },
    }
    if err ~= nil then error(err, 0) end
    return { block_id = split.block_ids[1], file = file }
  end,
}

rex.bind("alt+cmd+m", "rexidian_open")
