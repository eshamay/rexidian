-- Run from the repository root with rex config check Tests/Rex/Shortcut.lua.
-- Each Mac loads the same shortcut with its own HOME and Rex API.
local function shortcut(home, api)
  local actions, keys = {}, {}
  local env = {
    rex = setmetatable({
      action = function(action) actions[action.name] = action end,
      bind = function(key, name) keys[key] = name end,
    }, { __index = api }),
    os = { getenv = function(key) assert(key == "HOME"); return home end },
  }
  local config = assert(loadfile("rex/rexidian.lua"))
  setfenv(config, setmetatable(env, { __index = _G }))()
  assert(keys["alt+cmd+m"] == "rexidian_open", "shortcut missing")
  return assert(actions.rexidian_open).run
end

local function scenario(remote, file)
  local splits = {}
  local folder = "/server/Harbor Notes"
  local sessionAPI = {
    block = { call = function(creator, method, args)
      assert(creator == "com.superlogical.terminal" and method == "process")
      assert(args.block_id == "harbor")
      return { foreground = { cwd = folder } }
    end },
    exec = function(argv)
      return { code = argv[3] == folder .. "/Trip.md" and 0 or 1 }
    end,
    layout = { block = function(spec) return spec end },
    session = { new_split = function(spec)
      table.insert(splits, spec)
      return { block_ids = { "viewer" } }
    end },
  }
  local server = shortcut("/server", sessionAPI)
  local ctx = { session_id = "notes", block_id = "harbor", origin = "key" }
  local run = server
  if remote then
    ctx.server = "host"
    run = shortcut("/client", {
      block = sessionAPI.block, layout = sessionAPI.layout, session = sessionAPI.session,
      exec = function() error("must not check files on the client") end,
      call = function(method, request)
        assert(method == "client.action" and request.action == "rexidian_open")
        assert(request.session_id == "notes" and request.block_id == "harbor")
        assert(request.origin == "key")
        assert(request.server == nil, "must stop forwarding on the session host")
        return { result = server(request, request.args or {}) }
      end,
    })
  end

  local result = run(ctx, { file = file })
  assert(#splits == 1 and result.block_id == "viewer", "expected one viewer")
  local split = splits[1]
  assert(split.anchor_id == "harbor" and split.focus, "wrong pane or focus")
  assert(split.direction == "horizontal" and split.side == "after", "wrong side")
  local options = split.layout.options
  assert(options.command[1] == "/server/.local/bin/rexidian", "wrong Mac's viewer")
  assert(options.cwd == folder, "wrong working folder")
  local note = file and folder .. "/Trip.md" or nil
  assert(options.command[2] == (note or folder) and result.file == note)
end

scenario(false)
scenario(true)
scenario(true, "Trip")

-- A failed request may already have created a pane. Never retry it locally.
local client = shortcut("/client", {
  call = function() return nil, "host unavailable" end,
})
local ok, err = pcall(client, { server = "host", session_id = "notes", block_id = "harbor" }, {})
assert(not ok and err == "host unavailable", "expected the host error")
