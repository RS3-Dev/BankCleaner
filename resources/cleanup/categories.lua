-- Sort bank objects into cleanup categories, a batch at a time

local Categories = {}
Categories.__index = Categories

Categories.DEFINITIONS = {}
Categories.GROUPS = {}
Categories.BATCH = 25

-- Read a host field that can be unavailable while configuration loads
local function read(value, field)
    if value == nil then return nil end
    local ok, result = pcall(function() return value[field] end)
    return ok and result or nil
end

-- Confirm every listed quest is finished, remembering each answer
local function questsFinished(questIDs, context)
    if type(questIDs) ~= "table" or #questIDs == 0 then
        return false
    end

    for _, questID in ipairs(questIDs) do
        local finished = context.questStatus[questID]
        if finished == nil then
            if config == nil or config.Quest == nil or config.Quest.FromID == nil then
                context.questStatus[questID] = false
                return false
            end
            local ok, quest = pcall(function() return config.Quest.FromID(questID) end)
            if not ok or quest == nil then
                context.questStatus[questID] = false
                return false
            end
            finished = read(quest, "hasFinishedQuest") == true
            context.questStatus[questID] = finished
        end
        -- Leave the item out if anything is missing or a quest is unfinished
        if finished ~= true then
            return false
        end
    end
    return true
end

-- Chest entries have their own quest requirements. Other finished quest
-- items appear in the non-reclaimable section.
local function chestSection(objectID, requirements, context)
    if requirements == true or questsFinished(requirements, context) then
        return "reclaimable"
    end
    if requirements == nil and questsFinished(context.objectQuests[objectID], context) then
        return "non_reclaimable"
    end
end

-- Replace the entire catalog only after every tab has been checked.
function Categories.Install(data)
    Categories.GROUPS, Categories.DEFINITIONS = data.groups, data.definitions
    Categories.questItems = data.quest_items
end

function Categories.new()
    local context = {
        questStatus = {},
        objectQuests = Categories.questItems,
    }
    return setmetatable({
        context = context,
        -- Category ID to section, or true, per classified object
        classes = {},
        -- Current bank snapshot and its unclassified objects
        snapshot = nil,
        pending = nil,
        -- Whether a full scan finished since the last reset
        scanned = false,
    }, Categories)
end

-- Find a category's definition by its ID
function Categories.Definition(categoryID)
    for _, definition in ipairs(Categories.DEFINITIONS) do
        if definition.id == categoryID then return definition end
    end
    return nil
end

-- Report whether a stack is in the bank rather than a placeholder
local function present(item)
    return item.quantity > 0
end

-- List the snapshot's present objects not yet classified, in bank order
local function unclassified(self)
    local pending, seen = {}, {}
    for _, item in ipairs(self.snapshot or {}) do
        local objectID = item.objectID
        if present(item) and self.classes[objectID] == nil and not seen[objectID] then
            seen[objectID] = true
            pending[#pending + 1] = objectID
        end
    end
    return #pending > 0 and { objects = pending, index = 1 } or nil
end

-- Use a new bank snapshot of { objectID, quantity } stacks
-- Known objects count at once; the rest wait for Step
function Categories:Observe(snapshot)
    self.snapshot = snapshot
    self.pending = unclassified(self)
    if self.pending == nil then self.scanned = true end
end

-- Drop the snapshot and scan, keeping classifications
function Categories:Clear()
    self.snapshot, self.pending, self.scanned = nil, nil, false
end

-- Forget every classification and quest status so the next scan reads them again
function Categories:Forget()
    self.classes = {}
    self.context.questStatus = {}
    self.pending = unclassified(self)
    self.scanned = self.snapshot ~= nil and self.pending == nil
end

-- Report whether the snapshot has objects still to classify
function Categories:IsScanning()
    return self.pending ~= nil
end

-- Report whether a snapshot has been observed
function Categories:HasSnapshot()
    return self.snapshot ~= nil
end

-- Report whether a full scan finished since the last reset
function Categories:HasScanned()
    return self.scanned
end

-- Check every category's rule for one object and remember the result
local function classify(self, objectID)
    local result = {}
    for _, definition in ipairs(Categories.DEFINITIONS) do
        local entry = definition.objects[objectID]
        if definition.rule == "quest_items" then
            if questsFinished(entry, self.context) then result[definition.id] = true end
        elseif definition.rule == "storage_chest" then
            result[definition.id] = chestSection(objectID, entry, self.context)
        else
            result[definition.id] = entry
        end
    end
    self.classes[objectID] = result
end

-- Classify at most limit pending objects; returns true once none are left
function Categories:Step(limit)
    local pending = self.pending
    if pending == nil then return true end
    local last = math.min(#pending.objects, pending.index + math.max(1, limit or Categories.BATCH) - 1)
    for index = pending.index, last do classify(self, pending.objects[index]) end
    pending.index = last + 1
    if pending.index <= #pending.objects then return false end
    self.pending, self.scanned = nil, true
    return true
end

-- List each category's present classified stacks in bank order, an object once per stack
-- Members are { objectID, section }, keyed by category ID
function Categories:Members(query)
    query = string.lower(tostring(query or "")):match("^%s*(.-)%s*$")
    local matches = {}
    local members = {}
    for _, definition in ipairs(Categories.DEFINITIONS) do members[definition.id] = {} end
    for _, item in ipairs(self.snapshot or {}) do
        local classes = present(item) and self.classes[item.objectID] or nil
        if classes ~= nil and query ~= "" then
            local matched = matches[item.objectID]
            if matched == nil then
                local ok, object = pcall(function() return config.Obj.FromID(item.objectID) end)
                local name = ok and read(object, "name") or nil
                matched = type(name) == "string" and string.find(string.lower(name), query, 1, true) ~= nil
                matches[item.objectID] = matched
            end
            if not matched then classes = nil end
        end
        for categoryID, section in pairs(classes or {}) do
            local list = members[categoryID]
            list[#list + 1] = { objectID = item.objectID, section = section ~= true and section or nil }
        end
    end
    return members
end

return Categories
