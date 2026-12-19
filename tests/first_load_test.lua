package.path = "./?.lua;./?/init.lua;" .. package.path
local Harness = require("tests/support/cleaner_harness")
local request
local http = { new = function()
    request = { Get = function(self, callback) self.callback = callback end }
    return request
end }
local function reply(code, data)
    request.successful, request.responseCode, request.data = true, code, data
    request.callback()
end

local h = Harness.new("first_load", { emptyCache = true, http = http })
h.bankHost:SetItems({ { 2349, 3, "Bronze bar" } })
h:LoadCore()
h:LoadCleaner()
h:OpenBank()
h:Tick(4)
local app = h:App()
assert(app.sidebar and not app.category and not app.scanning)
assert(app.sidebar.statusText.content == "Loading tabs...")
reply(403, "")
assert(app.sidebar.statusText.content:find("Reload to retry", 1, true))

h.host:Reload("bankcleaner")
h:Tick(4)
app = h:App()
assert(not app.category and app.sidebar)
local sha = string.rep("a", 40)
reply(200, '{"schema":1,"folders":[{"label":"Storage","icon":"BRONZE_BAR","tabs":[{"id":"bars","sha":"' .. sha .. '"}]}]}')
assert(not app.category)
reply(200, '{"sha":"' .. sha .. '","encoding":"base64","size":71,"content":"eyJpZCI6ImJhcnMiLCJsYWJlbCI6IkJhcnMiLCJpY29uIjoiQlJPTlpFX0JBUiIsIml0ZW1zIjpbIkJST05aRV9CQVIiXX0="}')
h:Tick(3)
assert(app.category == "bars" and app.sidebar.statusBanner.hidden, app.updates.error)
assert(#app.categories:Members().bars == 1)

h.host:Reload("bankcleaner")
h:Tick(4)
app = h:App()
assert(app.category == "bars")
reply(503, "")
assert(app.sidebar.statusBanner.hidden and #app.categories:Members().bars == 1)
print("first_load_test: ok")
