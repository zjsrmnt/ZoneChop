-- ZoneChop walkable route test. Read-only. Run in the field.
local DURATION, ZONE_COUNT, ZONES_PER_TICK = 90, 29, 4
local MAX_CANDIDATES, ROUTE_INTERVAL = 5, 5
local options = ...
local testFilter
if type(options) == "table" and options.testZone ~= nil then
    local zone = tonumber(options.testZone)
    if not zone or zone % 1 ~= 0 or zone < 1 or zone > ZONE_COUNT
        or type(options.testFruit) ~= "string" or type(options.testMutation) ~= "string" then
        warn("[Route Test] Test override needs testZone, testFruit, and testMutation.")
        return
    end
    testFilter = {zone=zone,fruit=options.testFruit,mutation=options.testMutation}
end
local pathfinding = game:GetService("PathfindingService")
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
    if testFilter then
        return index == testFilter.zone and object:GetAttribute("Fruit") == testFilter.fruit
            and clean(object:GetAttribute("Mutation") or "Normal") == clean(testFilter.mutation), "outside the test-only filter"
    end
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
local nextRouteAt = 0
local latestRouteStatus = "Waiting for the first check"
local lastRouteReport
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
        if allowed then table.insert(candidates,{object=drop,uid=uid,prompt=prompt,zone=zone,caption=label(drop)..string.format(" [Zone %02d]",zone)}) end
    end
    knownDrops = visible
    return candidates
end

local function promptPosition(target)
    local holder = target.prompt.Parent
    if holder and holder:IsA("Attachment") then return holder.WorldPosition end
    if holder and holder:IsA("BasePart") then return holder.Position end
    if holder and holder:IsA("Model") then return holder:GetPivot().Position end
    return target.object:GetPivot().Position
end

local function stillEligible(target)
    if target.object.Parent ~= workspace:FindFirstChild("GroundFruits") or not target.object.Parent
        or not target.prompt:IsDescendantOf(target.object) or not target.prompt.Enabled then return false end
    if (target.object:GetAttribute("FruitUid") or false) ~= target.uid then return false end
    local owner = target.object:GetAttribute("OnlyFor")
    return (owner == nil or owner == player.UserId)
        and dropZone(target.object) == target.zone and matches(target.object,target.zone)
end

local function pathLength(startPosition, goal, range)
    local path = pathfinding:CreatePath({AgentRadius=2, AgentHeight=5, AgentCanJump=false, AgentCanClimb=false, WaypointSpacing=6})
    local ok, waypoints, reason = pcall(function()
        path:ComputeAsync(startPosition,goal)
        if path.Status ~= Enum.PathStatus.Success then return nil,tostring(path.Status) end
        return path:GetWaypoints()
    end)
    path:Destroy()
    if not ok then return nil,tostring(waypoints) end
    if not waypoints or #waypoints == 0 then return nil,reason or "no waypoints" end
    local finish = waypoints[#waypoints].Position
    if (finish-goal).Magnitude > range then return nil,"endpoint is outside prompt range" end
    local length, previous = 0,startPosition
    for _, waypoint in ipairs(waypoints) do
        length += (waypoint.Position-previous).Magnitude
        previous=waypoint.Position
    end
    return {length=length,waypoints=waypoints}
end

local function reportRoute(candidates)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then latestRouteStatus = "Character unavailable"; return end
    if #candidates == 0 then
        latestRouteStatus = (testFilter or hasChecklist) and "No eligible dropped fruit" or "ZoneChop checklist unavailable"
        print("[Route Test] " .. latestRouteStatus)
        return
    end
    local origin = root.Position
    for _, target in ipairs(candidates) do
        target.goal = promptPosition(target)
        target.direct = (target.goal-origin).Magnitude
    end
    table.sort(candidates,function(a,b) return a.direct<b.direct end)
    local winner, tried = nil,0
    for index=1,math.min(MAX_CANDIDATES,#candidates) do
        local target = candidates[index]
        if not stillEligible(target) then continue end
        tried += 1
        local range = target.prompt.MaxActivationDistance
        local route, reason = pathLength(origin,target.goal,range)
        if player.Character ~= character or (root.Position-origin).Magnitude > 4 then
            latestRouteStatus = "Starting position changed. Stand still for the next check."
            print("[Route Test] " .. latestRouteStatus)
            return
        end
        if not stillEligible(target) or (promptPosition(target)-target.goal).Magnitude > 1 then
            print("[Route Test] Skipped stale target | "..target.caption)
            continue
        end
        if route then
            print(string.format("[Route Test] %s | direct %.1f | walk %.1f studs",target.caption,target.direct,route.length))
            target.route = route
        else
            print("[Route Test] No walkable path | "..target.caption.." | "..reason)
        end
        task.wait(0.05)
    end
    if player.Character ~= character or (root.Position-origin).Magnitude > 4 then
        latestRouteStatus = "Starting position changed. Stand still for the next check."
        return
    end
    for _, target in ipairs(candidates) do
        local route = target.route
        if route and stillEligible(target) and (promptPosition(target)-target.goal).Magnitude <= 1
            and (not winner or route.length < winner.route.length) then winner=target end
    end
    if not winner then
        latestRouteStatus = string.format("No current walkable result among %d tested targets",tried)
        print("[Route Test] " .. latestRouteStatus)
        return
    end
    local points = {}
    for _, waypoint in ipairs(winner.route.waypoints) do
        local p = waypoint.Position
        table.insert(points,string.format("(%.1f, %.1f, %.1f)",p.X,p.Y,p.Z))
    end
    latestRouteStatus = string.format("BEST WALKABLE | %s | %.1f studs | tested %d/%d matches",winner.caption,winner.route.length,tried,#candidates)
    lastRouteReport = latestRouteStatus .. "\nWaypoints | " .. table.concat(points," -> ")
    print("[Route Test] " .. latestRouteStatus)
    for index=1,#points,8 do
        print(string.format("[Route Test] Waypoints %d-%d | %s",index,math.min(index+7,#points),
            table.concat(points," -> ",index,math.min(index+7,#points))))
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

if testFilter then
    print(string.format("[Route Test] Test-only filter | Zone %02d | %s %s",testFilter.zone,testFilter.mutation,testFilter.fruit))
end
print("[Field Scan] STARTED for " .. DURATION .. " seconds. " .. (testFilter and "Using the test-only filter." or hasChecklist and "Read saved/live ZoneChop checklist." or "No ZoneChop checklist found. Reporting observations only."))
local deadline = os.clock()+DURATION
repeat
    for _=1,ZONES_PER_TICK do
        snapshotZone(nextZone)
        nextZone = nextZone % ZONE_COUNT + 1
    end
    local candidates = drops()
    if os.clock() >= nextRouteAt then
        nextRouteAt = os.clock() + ROUTE_INTERVAL
        reportRoute(candidates)
    end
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
print("[Route Test] FINISHED | " .. latestRouteStatus .. "\nLast successful route during this run:\n" .. (lastRouteReport or "None found."))

