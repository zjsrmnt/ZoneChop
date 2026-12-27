-- ZoneChop Field Scanner. Read-only. Run while standing in the field.
local DURATION, ZONE_COUNT, ZONES_PER_TICK = 300, 29, 4
local SOURCE_ID_MAX_AGE = 45
local player = game:GetService("Players").LocalPlayer
local lobby = workspace:FindFirstChild("Lobby")
local zones = lobby and lobby:FindFirstChild("TreeZones")
if not player or not zones then warn("[Field Scan] TreeZones unavailable. Run in the field."); return end

local environment = type(getgenv) == "function" and getgenv() or {}
local running = environment.ChopTreeMossEggAuto
local settings = type(running) == "table" and running.Settings
if type(settings) ~= "table" and type(readfile) == "function" then
    local ok, saved = pcall(function()
        return game:GetService("HttpService"):JSONDecode(readfile("ChopTreeMossEggSettings-" .. player.UserId .. ".json"))
    end)
    if ok then settings = saved end
end
local hasChecklist = type(settings) == "table" and type(settings.ZoneChop) == "table"
settings = hasChecklist and settings or {}
local limits = type(settings.ZoneGiantMin) == "table" and settings.ZoneGiantMin or {}
local filters = {}
local function clean(text) return text:match("^%s*(.-)%s*$"):lower() end
if hasChecklist then
    for index = 1, ZONE_COUNT do
        local list = settings.ZoneChop["zone" .. index]
        local enabled = {}
        for part in (type(list) == "string" and list or "All"):gmatch("[^,]+") do enabled[clean(part)] = true end
        filters[index] = enabled
    end
end

local storage = game:GetService("ReplicatedStorage")
local egg = storage:FindFirstChild("EggGame")
local function loadModule(name)
    local module = egg and egg:FindFirstChild(name)
    if not module then return nil end
    local ok, result = pcall(require,module)
    return ok and result or nil
end
local catalogue, config = loadModule("Trees"), loadModule("Config")
local zoneByFruit, fruitByZone = {}, {}
for index, info in ipairs(catalogue and catalogue.Zones or {}) do
    if type(info.Fruit) == "string" then
        fruitByZone[index] = info.Fruit
        zoneByFruit[info.Fruit] = zoneByFruit[info.Fruit] == nil and index or false
    end
end

local function matches(object, index)
    local enabled = filters[index]
    if not enabled then return false, "checklist unavailable" end
    if enabled.none then return false, "zone checklist is set to None" end
    local fruit = object:GetAttribute("Fruit")
    if fruitByZone[index] and fruit ~= fruitByZone[index] then return false, "fruit differs from the zone catalogue" end
    local giant = tonumber(object:GetAttribute("Giant")) or 0
    local minimum = tonumber(limits["zone" .. index]) or tonumber(settings.GlobalGiantMin) or 1
    if giant > 0 then
        if not (enabled.giant or enabled.all) then return false, "Giant is unchecked" end
        if giant < minimum then return false, "below Giant minimum of "..minimum.."%" end
    end
    if enabled.all then return true end
    local mutation = object:GetAttribute("Mutation")
    if type(mutation) ~= "string" or clean(mutation) == "" or clean(mutation) == "normal" then
        if giant > 0 and enabled.giant == true or enabled.normal == true then return true end
        return false, "Normal is unchecked"
    end
    if enabled[clean(mutation)] then return true end
    if config and type(config.mutationParts) == "function" then
        for _, part in ipairs(config.mutationParts(mutation)) do
            if clean(part) ~= "normal" and enabled[clean(part)] then return true end
        end
    end
    return false, "mutation is unchecked"
end

local function label(object)
    local fruit = object:GetAttribute("Fruit") or object.Name
    local mutation = object:GetAttribute("Mutation") or "Normal"
    local giant = tonumber(object:GetAttribute("Giant")) or 0
    return tostring(mutation) .. " " .. tostring(fruit) .. (giant > 0 and (" / Giant " .. giant .. "%") or "")
end

local treeData, sourceZones, knownDrops = {}, {}, {}
local coverage, nextZone, ticks = {}, 1, 0
local routeLast
local function snapshotZone(index)
    local zone = zones:FindFirstChild("Zone" .. index)
    local folder = zone and zone:FindFirstChild("Trees")
    local previous = treeData[index]
    local observed = {}
    local counts = {active=0,cut=0,unknown=0}
    local newlyObserved = 0
    coverage[index] = folder ~= nil
    for _, tree in ipairs(folder and folder:GetChildren() or {}) do
        if not tree:IsA("Model") then continue end
        local health = tonumber(tree:GetAttribute("Health"))
        local condition = health == nil and "unknown" or (health > 0 and "active" or "cut")
        counts[condition] += 1
        local id = tree:GetAttribute("TreeId")
        if id ~= nil then
            sourceZones[tostring(id)] = {zone=index,fruit=tree:GetAttribute("Fruit"),touched=os.clock()}
        end
        local old = previous and previous.trees[tree]
        if old and old.condition == "active" and condition == "cut" then
            print(string.format("[Field Scan] CUT | Zone %02d | %s | Health %s",index,label(tree),tostring(health)))
        elseif old and condition == "active" and old.condition == "cut" and old.id == id then
            print(string.format("[Field Scan] RESPAWN | Zone %02d | %s | same tracked tree",index,label(tree)))
        elseif previous and condition == "active" and (not old or old.id ~= id) then
            newlyObserved += 1
        end
        local trunk = tree:FindFirstChild("TrunkBase")
        observed[tree] = {id=id,condition=condition,point=trunk and trunk:IsA("BasePart") and trunk.Position or nil}
    end
    if newlyObserved > 0 then print(string.format("[Field Scan] LOADED OR NEW | Zone %02d | %d active trees",index,newlyObserved)) end
    treeData[index] = {folder=folder,trees=observed,counts=counts}
end

local function dropZone(drop)
    local fruit = drop:GetAttribute("Fruit")
    local raw = drop:GetAttribute("ZoneIndex") or drop:GetAttribute("Zone")
    if raw ~= nil then
        local index = tonumber(raw)
        if index and index % 1 == 0 and index >= 1 and index <= ZONE_COUNT
            and (not fruitByZone[index] or fruitByZone[index] == fruit) then return index end
        return nil
    end
    local id = drop:GetAttribute("SourceTreeId") or drop:GetAttribute("TreeId")
    local source = id ~= nil and sourceZones[tostring(id)]
    if source and source.fruit == fruit then return source.zone end
    return zoneByFruit[fruit] or nil
end

local function drops()
    local folder = workspace:FindFirstChild("GroundFruits")
    local previous, visible, candidates = knownDrops, {}, {}
    for _, drop in ipairs(folder and folder:GetChildren() or {}) do
        if not drop:IsA("Model") then continue end
        local uid = drop:GetAttribute("FruitUid") or false
        local zone = dropZone(drop)
        local prompt = drop:FindFirstChildWhichIsA("ProximityPrompt",true)
        local owner = drop:GetAttribute("OnlyFor")
        local allowed, reason = false, "zone unresolved"
        if zone then
            allowed, reason = matches(drop,zone)
            if allowed then
                if owner ~= nil and owner ~= player.UserId then
                    allowed, reason = false, "reserved for another player"
                elseif not prompt then
                    allowed, reason = false, "pickup prompt is absent"
                elseif not prompt.Enabled then
                    allowed, reason = false, "pickup prompt is disabled"
                end
            end
        end
        visible[drop] = {uid=uid,zone=zone,match=allowed,reason=reason}
        local old = previous[drop]
        if not old or old.uid ~= uid or old.zone ~= zone or old.match ~= allowed or old.reason ~= reason then
            print(string.format("[Field Scan] %s | %s | %s",allowed and "MATCH" or "DROP",label(drop),
                zone and string.format("Zone %02d | %s",zone,allowed and "eligible" or reason)
                    or "zone unresolved"))
        end
        if allowed then table.insert(candidates,{object=drop,point=drop:GetPivot().Position,caption="Drop: "..label(drop)..string.format(" [Zone %02d]",zone)}) end
    end
    knownDrops = visible
    return candidates
end

local function reportRoute(candidates)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then return end
    -- Prefer confirmed pickups. When there are none, suggest matching active trees.
    if #candidates == 0 then
        local force = tonumber(player:GetAttribute("Force"))
        for index, state in pairs(treeData) do
            local required = catalogue and type(catalogue.recommendedForce) == "function" and tonumber(catalogue.recommendedForce(index))
            if not force or not required or force < required then continue end
            for tree, info in pairs(state.trees) do
                if tree.Parent == state.folder and (tonumber(tree:GetAttribute("Health")) or 0) > 0 and info.point and matches(tree,index) then
                    table.insert(candidates,{object=tree,point=info.point,caption="Tree: "..label(tree)..string.format(" [Zone %02d]",index)})
                end
            end
        end
    end
    local order, identities, position = {}, {}, root.Position
    for _ = 1, math.min(5,#candidates) do
        local best, closest
        for i, target in ipairs(candidates) do
            if not target.object.Parent then continue end
            local distance = (position-target.point).Magnitude
            if not closest or distance < closest then best,closest=i,distance end
        end
        if not best then break end
        local target = table.remove(candidates,best)
        table.insert(order,string.format("%s (~%.0f studs)",target.caption,closest))
        table.insert(identities,target.object)
        position = target.point
    end
    local changed = not routeLast or #routeLast ~= #identities
    if not changed then
        for i, object in ipairs(identities) do if routeLast[i] ~= object then changed=true; break end end
    end
    if changed then
        routeLast = identities
        print("[Field Scan] ROUTE | " .. (#order > 0 and table.concat(order," -> ") or "no eligible targets"))
    end
end

local function reportCoverage()
    local loaded, populated, active, cut, unknown = 0, 0, 0, 0, 0
    for index, state in pairs(treeData) do
        if coverage[index] then loaded += 1 end
        if next(state.trees) then populated += 1 end
        active += state.counts.active
        cut += state.counts.cut
        unknown += state.counts.unknown
    end
    print(string.format("[Field Scan] COVERAGE %d/%d zones visible | %d with observed trees | active %d | cut %d | unknown %d",loaded,ZONE_COUNT,populated,active,cut,unknown))
end

print("[Field Scan] STARTED for " .. DURATION .. " seconds. Walk or play normally. " .. (hasChecklist and "Read saved/live ZoneChop checklist." or "No ZoneChop checklist found. Reporting observations only."))
local deadline = os.clock()+DURATION
repeat
    for _=1,ZONES_PER_TICK do
        snapshotZone(nextZone)
        nextZone = nextZone % ZONE_COUNT + 1
    end
    local candidates = drops()
    if ticks % 8 == 0 then reportRoute(candidates) end
    if ticks % 32 == 31 then
        reportCoverage()
        for id, source in pairs(sourceZones) do
            if os.clock()-source.touched > SOURCE_ID_MAX_AGE then sourceZones[id] = nil end
        end
    end
    ticks += 1
    task.wait(0.25)
until os.clock() >= deadline
reportCoverage()
print("[Field Scan] FINISHED.")

