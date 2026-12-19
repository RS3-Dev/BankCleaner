local Json = require("resources/cleanup/json")
local Tabs = require("resources/cleanup/tabs")
local Updates = {}
local INDEX = "cleaner.tabs.v1"
local CHUNK = 4000

-- GitHub's Git Blobs endpoint returns base64 wrapped at 60 columns.
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local codes = {}
for i = 1, #alphabet do codes[alphabet:byte(i)] = i - 1 end
codes[61] = 0

local function unpackBlob(body, sha)
    local blob = assert(Json.Decode(body))
    assert(blob.sha == sha and blob.encoding == "base64")
    local encoded = blob.content:gsub("%s", "")
    assert(#encoded % 4 == 0 and encoded:match("^[%w+/]*=?=?$"))
    local bytes = {}
    for i = 1, #encoded, 4 do
        local a, b, c, d = encoded:byte(i, i + 3)
        local n = ((codes[a] * 64 + codes[b]) * 64 + codes[c]) * 64 + codes[d]
        bytes[#bytes + 1] = string.char(math.floor(n / 65536), math.floor(n / 256) % 256, n % 256)
    end
    local raw = table.concat(bytes):sub(1, #bytes * 3 - #(encoded:match("=*$")))
    assert(#raw == blob.size)
    return raw
end

-- Write immutable chunks first. A single small pointer commits the new snapshot.
local function key(name, i)
    return INDEX .. "." .. name .. "." .. i
end

local function read(name)
    local parts = {}
    for i = 1, 256 do
        local part = PersistentDB:GetStructuredData(key(name, i))
        assert(type(part.text) == "string")
        parts[i] = part.text
        if part.last then return table.concat(parts) end
    end
    error("Oversized tab")
end

local function write(name, raw)
    for i = 1, #raw, CHUNK do
        local part = { text = raw:sub(i, i + CHUNK - 1), last = i + CHUNK > #raw }
        assert(PersistentDB:SetStructuredData(key(name, math.floor(i / CHUNK) + 1), part) ~= false)
    end
    assert(read(name) == raw)
end

local function save(previous, raw, changes, blobs)
    local slot = previous.slot == "a" and "b" or "a"
    for sha, text in pairs(changes) do write(sha, text) end
    write(slot, raw)
    assert(PersistentDB:SetStructuredData(INDEX, { slot = slot }) ~= false)
    for sha, text in pairs(previous.texts) do
        if not blobs[sha] then
            for i = 1, math.ceil(#text / CHUNK) do PersistentDB:Delete(key(sha, i)) end
        end
    end
end

local function cached()
    local slot = PersistentDB:GetStructuredData(INDEX).slot
    assert(slot == "a" or slot == "b")
    local raw = read(slot)
    local manifest = assert(Json.Decode(raw))
    local blobs, texts = {}, {}
    for _, ref in ipairs(Tabs.Index(manifest)) do
        texts[ref.sha] = read(ref.sha)
        blobs[ref.sha] = assert(Json.Decode(texts[ref.sha]))
    end
    return { slot = slot, raw = raw, texts = texts, blobs = blobs }, Tabs.Build(manifest, blobs)
end

function Updates.Start(install, onFailure)
    local run = {}
    local function fail(reason)
        run.error = reason
        if onFailure then onFailure(reason) end
    end
    function run:Cancel()
        self.cancelled = true
        if self.request then pcall(function() self.request:Cancel() end) end
    end

    local ok, previous, data = pcall(cached)
    if ok then install(data) else previous = { blobs = {}, texts = {} } end

    local function get(base, path, callback)
        local request = HTTPRequest.new(base, path)
        run.request = request
        request:Get(function()
            if run.cancelled or run.request ~= request then return end
            run.request = nil
            if not request.successful or request.responseCode ~= 200 then
                fail(path .. " HTTP " .. tostring(request.responseCode))
                return
            end
            local success, reason = pcall(callback, request.data)
            if not success then fail(reason) end
        end)
    end

    local function update(raw)
        if raw == previous.raw then return end
        local manifest = assert(Json.Decode(raw))
        local refs = Tabs.Index(manifest)
        local blobs, changes, queue = {}, {}, {}
        for _, ref in ipairs(refs) do
            blobs[ref.sha] = previous.blobs[ref.sha]
            if not blobs[ref.sha] then table.insert(queue, ref.sha) end
        end
        local function advance(i)
            local sha = queue[i]
            if not sha then
                local result = Tabs.Build(manifest, blobs)
                local saved, reason = pcall(save, previous, raw, changes, blobs)
                if not saved then run.cacheError = reason end
                install(result)
                return
            end
            get(Plugin.urls.blobs, "/repos/RS3-Dev/BankCleaner/git/blobs/" .. sha, function(body)
                changes[sha] = unpackBlob(body, sha)
                blobs[sha] = assert(Json.Decode(changes[sha]))
                advance(i + 1)
            end)
        end
        advance(1)
    end

    local started, reason = pcall(function()
        assert(Plugin.HasPermission(PluginPermissions.httpAccess), "HTTP permission required")
        get(Plugin.urls.tabs, "/RS3-Dev/BankCleaner/main/tabs/manifest.json", update)
    end)
    if not started then fail(reason) end
    return run
end

return Updates
