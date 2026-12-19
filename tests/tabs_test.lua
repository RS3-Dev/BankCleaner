package.path = "./?.lua;" .. package.path
local Json = require("resources/cleanup/json")
local Tabs = require("resources/cleanup/tabs")
local Updates = require("resources/cleanup/updates")

local function read(path)
    local f = assert(io.open(path, "rb"))
    local raw = f:read("a")
    f:close()
    return raw
end

-- Accept future config names without requiring a new export on every data PR.
local function names()
    return setmetatable({}, { __index = function(_, name) return name end })
end
id = { Obj = names(), Quest = names() }
local raw = read("tabs/manifest.json")
local manifest = assert(Json.Decode(raw))
local refs = Tabs.Index(manifest)
local blobs = {}
for _, ref in ipairs(refs) do
    blobs[ref.sha] = assert(Json.Decode(read(ref.path)))
end
assert(#Tabs.Build(manifest, blobs).definitions == #refs)

local db, requests, installed = {}, {}, {}
PersistentDB = {
    GetStructuredData = function(_, k) return db[k] end,
    SetStructuredData = function(_, k, v) db[k] = v end,
    Delete = function(_, k) db[k] = nil end,
}
Plugin = { urls = { tabs = "raw", blobs = "api" }, HasPermission = function() return true end }
PluginPermissions = { httpAccess = 1 }
HTTPRequest = { new = function(base, path)
    local request = { base = base, path = path, successful = true, responseCode = 200 }
    function request:Get(callback)
        self.callback = callback
        table.insert(requests, self)
    end
    return request
end }
local function start()
    return Updates.Start(function(data) table.insert(installed, data) end)
end
local function reply(body)
    local request = assert(table.remove(requests, 1))
    request.data = body
    request.callback()
    return request
end
local a, b = string.rep("a", 40), string.rep("b", 40)
local index = '{"schema":1,"folders":[{"label":"New","icon":"ORE","tabs":[{"id":"test","sha":"' .. a .. '"}]}]}'
local function blob(sha)
    return '{"sha":"' .. sha .. '","encoding":"base64","size":57,"content":"eyJpZCI6InRlc3QiLCJsYWJlbCI6IlRlc3QiLCJpY29uIjoiT1JFIiwiaXRlbXMiOlsiT1JFIl19"}'
end
local run = start()
assert(reply(index).base == "raw")
assert(reply(blob(a)).path == "/repos/RS3-Dev/BankCleaner/git/blobs/" .. a)
assert(#installed == 1, run.error)
assert(installed[1].definitions[1].objects.ORE)
start()
reply(index)
assert(#installed == 2 and #requests == 0)
local changed = index:gsub(a, b)
start()
reply(changed)
reply(blob(a))
assert(#installed == 3)
start()
reply(changed)
reply(blob(b))
assert(#installed == 5)
local late = start()
late:Cancel()
reply(index)
assert(#installed == 6 and #requests == 0)
-- Adding a second tab must reuse the first tab and publish both together.
local c = string.rep("c", 40)
local expanded = changed:gsub('%]', ',{"id":"other","sha":"' .. c .. '"}]', 1)
start()
reply(expanded)
assert(#requests == 1 and requests[1].path:sub(-40) == c)
requests[1].responseCode = 403
reply("")
assert(#installed == 7 and #installed[7].definitions == 1)
start()
reply(expanded)
reply('{"sha":"' .. c .. '","encoding":"base64","size":59,"content":"eyJpZCI6Im90aGVyIiwibGFiZWwiOiJPdGhlciIsImljb24iOiJPUkUiLCJpdGVtcyI6WyJPUkUiXX0="}')
assert(#installed == 9 and #installed[9].definitions == 2 and #requests == 0)
start()
reply(expanded:gsub("New", "Renamed"))
assert(installed[11].groups[1] == "Renamed" and #requests == 0)
print("tabs_test: ok")
