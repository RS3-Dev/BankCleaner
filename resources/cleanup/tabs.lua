-- Compile data into local rules. Remote data never supplies executable code.
local Tabs = {}

local function label(value)
    assert(type(value) == "string" and #value > 0 and #value <= 80 and not value:find("%c"))
    return value
end

local function resolve(ids, name)
    assert(type(name) == "string" and name:match("^[%w_]+$"))
    return assert(ids[name], "Unknown config name " .. name)
end

local function array(list)
    assert(type(list) == "table" and #list > 0)
    for key in pairs(list) do
        assert(type(key) == "number" and key >= 1 and key <= #list)
    end
    return ipairs(list)
end

function Tabs.Index(manifest)
    assert(manifest.schema == 1)
    local refs, seen, folders = {}, {}, {}
    for _, folder in array(manifest.folders) do
        assert(not folders[label(folder.label)])
        folders[folder.label] = resolve(id.Obj, folder.icon)
        for _, ref in array(folder.tabs) do
            assert(label(ref.id):match("^[a-z][a-z0-9_]*$") and not seen[ref.id])
            assert(#ref.sha == 40 and ref.sha:match("^[a-f0-9]+$"))
            seen[ref.id] = true
            refs[#refs + 1] = ref
        end
    end
    return refs
end

local function compile(tab, result)
    local sections, items = {}, {}
    if tab.sections then
        for _, section in array(tab.sections) do
            assert(not sections[label(section.id)])
            sections[section.id] = label(section.label)
        end
    end
    if tab.rule ~= nil then
        assert(tab.rule == "quest_items" or tab.rule == "storage_chest")
        assert(not result[tab.rule])
        local chest = tab.rule == "storage_chest"
        if chest then
            assert(sections.reclaimable and sections.non_reclaimable)
        else
            assert(not tab.sections)
        end
        for name, quests in pairs(tab.items) do
            local object = resolve(id.Obj, name)
            if chest and quests == true then
                items[object] = true
            else
                items[object] = {}
                for i, quest in array(quests) do items[object][i] = resolve(id.Quest, quest) end
            end
        end
        result[tab.rule] = items
    elseif tab.sections then
        for name, section in pairs(tab.items) do
            assert(sections[section])
            items[resolve(id.Obj, name)] = section
        end
    else
        for _, name in array(tab.items) do items[resolve(id.Obj, name)] = true end
    end
    assert(next(items))
    return items
end

-- Called only with an indexed manifest and all its decoded blobs.
function Tabs.Build(manifest, blobs)
    local result = { groups = {}, definitions = {}, icons = { folders = {}, categories = {} } }
    for _, folder in ipairs(manifest.folders) do
        table.insert(result.groups, folder.label)
        result.icons.folders[folder.label] = resolve(id.Obj, folder.icon)
        for _, ref in ipairs(folder.tabs) do
            local tab = blobs[ref.sha]
            assert(tab.id == ref.id)
            result.icons.categories[tab.id] = resolve(id.Obj, tab.icon)
            table.insert(result.definitions, {
                id = tab.id, label = label(tab.label), group = folder.label,
                sections = tab.sections, rule = tab.rule, objects = compile(tab, result),
            })
        end
    end
    assert(not result.storage_chest or result.quest_items)
    return result
end

return Tabs
