-- Populate a fake PersistentDB from the repository's JSON, without HTTP.
local Json = require("resources/cleanup/json")
local Tabs = require("resources/cleanup/tabs")
local Cache = {}

local function read(path)
    local f = assert(io.open(path, "rb"))
    local raw = f:read("a")
    f:close()
    return raw
end

function Cache.load(db)
    local function store(name, raw)
        if not db then return end
        for i = 1, #raw, 4000 do
            local key = "cleaner.tabs.v1." .. name .. "." .. (math.floor(i / 4000) + 1)
            db[key] = { text = raw:sub(i, i + 3999), last = i + 4000 > #raw }
        end
    end
    local raw = read("tabs/manifest.json")
    local manifest = assert(Json.Decode(raw))
    local blobs = {}
    store("a", raw)
    for _, ref in ipairs(Tabs.Index(manifest)) do
        local text = read(ref.path)
        store(ref.sha, text)
        blobs[ref.sha] = assert(Json.Decode(text))
    end
    if db then db["cleaner.tabs.v1"] = { slot = "a" } end
    return Tabs.Build(manifest, blobs)
end

return Cache
