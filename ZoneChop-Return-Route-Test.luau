-- ZoneChop standalone return-route experiment. Default mode only plans.
local options = ...
options = type(options) == "table" and options or {}
local environment = type(getgenv) == "function" and getgenv() or _G
local run = {}
if options.stop then
    environment.ZoneChopReturnRouteTest = nil
    print("[Return Test] Stop requested.")
    return
end
environment.ZoneChopReturnRouteTest = run

local Players = game:GetService("Players")
local Pathfinding = game:GetService("PathfindingService")
local storage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
if not player then return end
local eggGame = storage:FindFirstChild("EggGame")
local treeModule = eggGame and eggGame:FindFirstChild("Trees")
local follow = options.follow == true

-- Match the main script's agent size and waypoint spacing. Bound retries and stop
-- after two seconds with less than one stud of improvement on the current step.
local AGENT = {AgentRadius=2, AgentHeight=5, AgentCanJump=true, WaypointSpacing=10}
local WAYPOINT_REACH, PROGRESS, STALL_SECONDS, REPLAN_LIMIT = 2.2, 1, 2, 2
local WAIT_FOR_FRUIT, RETURN_LIMIT = 90, 100

local function running()
    return environment.ZoneChopReturnRouteTest == run
end

local function gate()
    local lobby = workspace:FindFirstChild("Lobby")
    local curtain = lobby and lobby:FindFirstChild("ForestCurtain")
    if not curtain then return nil end
    local center = curtain:GetPivot().Position
    local zones = lobby:FindFirstChild("TreeZones")
    local first = zones and zones:FindFirstChild("Zone1")
    local ground = first and first:FindFirstChild("Ground")
    local decor = first and first:FindFirstChild("Decor")
    local reference
    if ground and ground:IsA("BasePart") then
        reference = ground.Position + Vector3.new(0,ground.Size.Y/2+3,0)
    elseif decor and decor:IsA("Model") then
        local pivot = decor:GetPivot().Position
        if pivot.Magnitude > 1 then reference = Vector3.new(pivot.X,3,pivot.Z) end
    end
    local heading = reference and (reference-center) or center
    local flat = Vector3.new(heading.X,0,heading.Z)
    if flat.Magnitude < 1 then return nil end
    return Vector3.new(center.X,reference and reference.Y or 3,center.Z),flat.Unit,reference ~= nil
end

local function horizontal(a,b)
    return Vector3.new(a.X-b.X,0,a.Z-b.Z).Magnitude
end

local function secured(fruit, uid)
    local tools = {}
    local function scan(container)
        if not container then return end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and item:GetAttribute("Fruit") == fruit and item:GetAttribute("Secured") == true then
                local itemUid = item:GetAttribute("FruitUid")
                if not uid or itemUid and tostring(itemUid) == tostring(uid) then tools[itemUid or item] = true end
            end
        end
    end
    scan(player:FindFirstChildOfClass("Backpack"))
    scan(player.Character)
    return tools
end

local function pathTo(startPoint, goal)
    local path = Pathfinding:CreatePath(AGENT)
    local ok, steps, reason = pcall(function()
        path:ComputeAsync(startPoint,goal)
        if path.Status ~= Enum.PathStatus.Success then return nil,tostring(path.Status) end
        return path:GetWaypoints()
    end)
    path:Destroy()
    if not ok then return nil,tostring(steps) end
    if not steps or #steps == 0 then return nil,reason or "no waypoints" end
    if horizontal(steps[#steps].Position,goal) > 4 then return nil,"route ends short of destination" end
    return steps
end

local function candidate(name, origin, destinations)
    local distance, previous, waypoints = 0,origin,{}
    for _, goal in ipairs(destinations) do
        local steps, reason = pathTo(previous,goal)
        if not steps then return nil,reason end
        for _, step in ipairs(steps) do
            local position = step.Position
            if (position-previous).Magnitude > 0.05 then
                distance += (position-previous).Magnitude
                table.insert(waypoints,step)
            end
            previous=position
        end
    end
    return {name=name,distance=distance,waypoints=waypoints}
end

local function plan(origin, center, axis, depth, speed, preferEntrance)
    local goal = center-axis*depth
    local plans = {{name="direct navigation",points={goal}}}
    if (origin-center):Dot(axis)>12 then
        table.insert(plans,{name="via curtain entrance",points={center+axis*12,goal}})
    end
    if preferEntrance and #plans>1 then plans[1],plans[2]=plans[2],plans[1] end
    local best
    for _, spec in ipairs(plans) do
        if not running() then return nil end
        local route, reason = candidate(spec.name,origin,spec.points)
        if route then
            print(string.format("[Return Test] %s | %.1f studs | ~%.1fs at current WalkSpeed",route.name,route.distance,route.distance/speed))
            if not best or (not preferEntrance and route.distance < best.distance) then best=route end
            if preferEntrance then break end
        else
            print("[Return Test] " .. spec.name .. " unavailable | " .. reason)
        end
    end
    if not best then return nil end
    return best,goal
end

local function runTest()
    print("[Return Test] STARTED | " .. (follow and "follow mode" or "read-only plan") .. " | waiting for carried fruit")
    local waitUntil = os.clock()+WAIT_FOR_FRUIT
    while running() and player:GetAttribute("CarriedFruit") == nil and os.clock()<waitUntil do task.wait(0.15) end
    if not running() then return "Stopped" end
    local fruit = player:GetAttribute("CarriedFruit")
    if fruit == nil then return "No carried fruit appeared" end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not human or human.Health <= 0 then return "Character is unavailable" end
    if follow and type(environment.ChopTreeMossEggAuto) == "table"
        and environment.ChopTreeMossEggAuto.Settings and environment.ChopTreeMossEggAuto.Settings.Enabled then
        return "Pause ZoneChop automation before using follow mode"
    end
    local center, axis, grounded = gate()
    if not center then return "ForestCurtain return reference is unavailable" end
    if not grounded then print("[Return Test] Zone 1 ground unavailable. Using the main script's curtain heading fallback.") end
    local sideways = Vector3.new(-axis.Z,0,axis.X)
    local pending = type(environment.ChopTreeMossEggAuto) == "table" and environment.ChopTreeMossEggAuto.PendingDelivery
    local uid = type(pending) == "table" and pending.Fruit == fruit and pending.Uid or nil
    local known = secured(fruit,uid)
    local deadline = os.clock()+RETURN_LIMIT
    local function safeSide(position)
        local delta = position-center
        return delta:Dot(axis) <= -16 and math.abs(delta:Dot(sideways)) <= 20
    end
    local function sameCharacter()
        return player.Character == character and root.Parent == character and human.Health>0
    end
    local function curtainClosed()
        return treeModule and treeModule:GetAttribute("CurtainClosed") == true
    end
    local function stillCarrying()
        return running() and sameCharacter() and os.clock()<deadline
            and player:GetAttribute("CarriedFruit")==fruit and not curtainClosed()
    end
    local function waitForDelivery()
        local limit = os.clock()+3
        repeat
            if not running() or not sameCharacter() then return "Return interrupted before confirmation" end
            if player:GetAttribute("CarriedFruit") == nil and safeSide(root.Position) then
                for key in pairs(secured(fruit,uid)) do
                    if not known[key] then return "DELIVERED | fruit cleared and secured inventory confirmed on the safe side" end
                end
            end
            task.wait(0.1)
        until os.clock()>=limit
        if player:GetAttribute("CarriedFruit") ~= nil then return "Still carrying" end
        return safeSide(root.Position) and "Arrived on the safe side | secured inventory not confirmed"
            or "Fruit stopped being carried before reaching the safe side"
    end
    local function walk(route)
        for index, step in ipairs(route.waypoints) do
            if not stillCarrying() then return false,"carry ended, curtain closed, or test stopped" end
            if horizontal(root.Position,step.Position) <= WAYPOINT_REACH then continue end
            if step.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
            human:MoveTo(step.Position)
            local best, progressAt, refreshAt = horizontal(root.Position,step.Position),os.clock(),os.clock()+4
            while stillCarrying() do
                local distance, now = horizontal(root.Position,step.Position),os.clock()
                if distance <= WAYPOINT_REACH then break end
                if distance < best-PROGRESS then best,progressAt=distance,now end
                if now-progressAt >= STALL_SECONDS then
                    human:MoveTo(root.Position)
                    return false,"stalled at waypoint "..index
                end
                if now>=refreshAt then human:MoveTo(step.Position); refreshAt=now+4 end
                task.wait(0.05)
            end
        end
        return stillCarrying(), "route interrupted"
    end

    if curtainClosed() then return "Curtain is closed. Test again while the forest entrance is open." end
    local depth = 18
    for attempt=0,REPLAN_LIMIT do
        if not stillCarrying() then break end
        local origin = root.Position
        local route, goal = plan(origin,center,axis,depth,math.max(1,human.WalkSpeed),attempt>0)
        if not running() then return "Stopped" end
        if not route then
            print("[Return Test] No route on attempt "..(attempt+1))
            if not follow then return "No walkable route found" end
        elseif not follow then
            if not stillCarrying() then return "Carry or curtain state changed during planning" end
            if horizontal(origin,root.Position)>4 then return "Starting position changed. Stand still and rerun." end
            local lines = {string.format("BEST | %s | %.1f studs | ~%.1fs | safe point %s",route.name,route.distance,route.distance/math.max(1,human.WalkSpeed),tostring(goal))}
            for i, step in ipairs(route.waypoints) do
                table.insert(lines,string.format("%d | %s | %s",i,tostring(step.Position),tostring(step.Action)))
            end
            return table.concat(lines,"\n")
        else
            print(string.format("[Return Test] Following %s | %.1f studs | attempt %d/%d",route.name,route.distance,attempt+1,REPLAN_LIMIT+1))
            local reached, reason = walk(route)
            if player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
            if reached and safeSide(root.Position) then
                print("[Return Test] Safe side reached. Checking delivery.")
                local result = waitForDelivery()
                if result ~= "Still carrying" then return result end
                if depth == 18 then
                    depth = 34
                    print("[Return Test] Still carrying. Checking the deeper lobby waypoint.")
                end
            elseif not reached then
                print("[Return Test] Replan | "..reason)
            else
                print("[Return Test] Route ended outside the return corridor. Replanning.")
            end
        end
    end
    if follow and sameCharacter() and (running() or environment.ZoneChopReturnRouteTest == nil) then
        human:MoveTo(root.Position)
    end
    if player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
    if not running() then return "Stopped" end
    return "Return stopped before delivery. Fruit may still be carried."
end

local ok, result = pcall(runTest)
if environment.ZoneChopReturnRouteTest == run then environment.ZoneChopReturnRouteTest = nil end
print("[Return Test] FINISHED | " .. (ok and result or ("Error: " .. tostring(result))))
