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
local RECOVERY_AGENT = {AgentRadius=3, AgentHeight=5, AgentCanJump=true, WaypointSpacing=8}
local WAYPOINT_REACH, PROGRESS, STALL_SECONDS, REPLAN_LIMIT = 2.2, 1, 2, 2
local WAIT_FOR_FRUIT, RETURN_LIMIT = 90, 180
local CLEARANCE_WAIT, CLEARANCE_DISTANCE = 20, 6
-- Measure arrival at the two existing safe-side destinations, including height.
local SAFE_DEPTH, DEEP_SAFE_DEPTH = 18, 34
local SAFE_RADIUS, SAFE_HEIGHT = 7, 8
-- A rise above both the starting height and waypoint elevation pauses the
-- stall timer. Give the character up to six seconds to come back down.
local LIFT_RISE, LIFT_SETTLE, LIFT_WAIT = 4, 1.5, 6
-- Keep distant requests short enough for client streaming. Stop after 40 legs.
local CHECKPOINT_TRIGGER, CHECKPOINT_MAX, MAX_LEGS = 235, 205, 40
local completedLegs, recoveryCount, startedAt = 0, 0, nil
local distanceRemaining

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

local function pathTo(startPoint, goal, agent)
    local path = Pathfinding:CreatePath(agent or AGENT)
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

local function candidate(name, origin, destinations, agent)
    local distance, previous, waypoints = 0,origin,{}
    for _, goal in ipairs(destinations) do
        local steps, reason = pathTo(previous,goal,agent)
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
        local route, reason = candidate(spec.name,origin,spec.points,preferEntrance and RECOVERY_AGENT or AGENT)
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

local function planCheckpoint(origin, center, axis, speed, rotate)
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    local depth = (origin-center):Dot(axis)
    if depth < 42 then return nil end
    local lateralAxis = Vector3.new(-axis.Z,0,axis.X)
    local lateral = (origin-center):Dot(lateralAxis)
    local grounded = {}
    for _, zone in ipairs(zones and zones:GetChildren() or {}) do
        local ground = zone:FindFirstChild("Ground")
        if not ground or not ground:IsA("BasePart") then continue end
        local point = ground.Position + Vector3.new(0,ground.Size.Y/2+3,0)
        local gain = depth - (point-center):Dot(axis)
        local distance = horizontal(origin,point)
        if gain >= 28 and gain <= CHECKPOINT_MAX and distance <= CHECKPOINT_MAX then
            table.insert(grounded,{point=point,name=zone.Name.." ground",gain=gain})
        end
    end
    table.sort(grounded,function(a,b) return a.gain>b.gain end)
    -- If this portion of the forest has not streamed, try short inward goals
    -- at the current lane and toward the center. Roblox must validate each leg.
    local candidates = {}
    for i=1,math.min(2,#grounded) do table.insert(candidates,grounded[i]) end
    for _, stride in ipairs({195,145,100,64,42}) do
        local nextDepth = math.max(14,depth-stride)
        if depth-nextDepth < 24 then continue end
        local lane = #candidates % 2 == 0 and lateral or lateral*0.5
        local point = center+axis*nextDepth+lateralAxis*lane
        if horizontal(origin,point)<=CHECKPOINT_MAX then
            table.insert(candidates,{point=point,name="inward checkpoint",gain=depth-nextDepth})
        end
    end
    table.sort(candidates,function(a,b) return a.gain>b.gain end)
    -- When a leg stalls, give the other candidates a chance first.
    if rotate and #candidates>1 then
        local first = table.remove(candidates,1)
        table.insert(candidates,first)
    end
    local best, goal, bestScore
    for _, nextStop in ipairs(candidates) do
        if not running() then return nil end
        local route = candidate(nextStop.name,origin,{nextStop.point},rotate and RECOVERY_AGENT or AGENT)
        if route and route.distance<=CHECKPOINT_MAX*1.6 then
            -- Estimate travel cost per stud of inward progress, including planning overhead.
            local score = (route.distance + speed*0.25) / nextStop.gain
            if not bestScore or score<bestScore then best,goal,bestScore=route,nextStop.point,score end
            if rotate or (nextStop.gain >= 100 and score <= 1.3) then break end
        end
    end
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
    local safePoint, deepSafePoint = center-axis*SAFE_DEPTH, center-axis*DEEP_SAFE_DEPTH
    distanceRemaining = function()
        if player.Character ~= character or root.Parent ~= character then return nil end
        local position = root.Position
        return math.min((position-safePoint).Magnitude,(position-deepSafePoint).Magnitude)
    end
    local pending = type(environment.ChopTreeMossEggAuto) == "table" and environment.ChopTreeMossEggAuto.PendingDelivery
    local uid = type(pending) == "table" and pending.Fruit == fruit and pending.Uid or nil
    local known = secured(fruit,uid)
    local deadline = os.clock()+RETURN_LIMIT
    local function insideSafeZone(position)
        if (position-center):Dot(axis) > -16 then return false end
        if math.abs(position.Y-safePoint.Y) > SAFE_HEIGHT then return false end
        return math.min(horizontal(position,safePoint),horizontal(position,deepSafePoint)) <= SAFE_RADIUS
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
            if player:GetAttribute("CarriedFruit") == nil and insideSafeZone(root.Position) then
                for key in pairs(secured(fruit,uid)) do
                    if not known[key] then return "Inside safe zone | DELIVERED | secured inventory confirmed","ARRIVED" end
                end
            end
            task.wait(0.1)
        until os.clock()>=limit
        if player:GetAttribute("CarriedFruit") ~= nil then return "Still carrying" end
        return insideSafeZone(root.Position) and "Safe point reached but secured inventory was not confirmed"
            or "Fruit stopped being carried outside the safe zone"
    end
    local function walk(route)
        for index, step in ipairs(route.waypoints) do
            if not stillCarrying() then return false,"carry ended, curtain closed, or test stopped" end
            if horizontal(root.Position,step.Position) <= WAYPOINT_REACH then continue end
            local liftBaseline = math.max(root.Position.Y,step.Position.Y)
            if step.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
            human:MoveTo(step.Position)
            local best, progressAt, refreshAt = horizontal(root.Position,step.Position),os.clock(),os.clock()+4
            while stillCarrying() do
                local distance, now = horizontal(root.Position,step.Position),os.clock()
                if root.Position.Y >= liftBaseline+LIFT_RISE then
                    print(string.format("[Return Test] LIFT DETECTED | %.1f studs above the waypoint baseline | waiting to settle",root.Position.Y-liftBaseline))
                    local settleUntil = math.min(deadline,now+LIFT_WAIT)
                    while stillCarrying() and os.clock()<settleUntil
                        and root.Position.Y>liftBaseline+LIFT_SETTLE do task.wait(0.1) end
                    local settled = root.Position.Y <= liftBaseline+LIFT_SETTLE
                    return false,settled and "settled after vertical displacement" or "vertical displacement wait ended",nil,true
                end
                if distance <= WAYPOINT_REACH then break end
                if distance < best-PROGRESS then best,progressAt=distance,now end
                if now-progressAt >= STALL_SECONDS then
                    human:MoveTo(root.Position)
                    return false,"stalled at waypoint "..index,step.Position
                end
                if now>=refreshAt then human:MoveTo(step.Position); refreshAt=now+4 end
                task.wait(0.05)
            end
        end
        return stillCarrying(), "route interrupted"
    end

    -- After a stall, try a short navmesh-checked move off the stalled heading.
    -- Two side options plus a backstep keep recovery bounded.
    local function clearStall(blockedPoint)
        if not stillCarrying() then return false end
        local origin = root.Position
        local direction = blockedPoint-origin
        local flat = Vector3.new(direction.X,0,direction.Z)
        if flat.Magnitude < 0.5 then return false end
        local heading = flat.Unit
        local nudge = Vector3.new(-heading.Z,0,heading.X)
        for _, offset in ipairs({nudge*8-heading*3,nudge*(-8)-heading*3,heading*(-7)}) do
            if not stillCarrying() then return false end
            local route = candidate("clearance",origin,{origin+offset},AGENT)
            if route and route.distance <= 20 then
                print("[Return Test] Trying a short clearance move before replanning.")
                local _, reason, _, lifted = walk(route)
                if lifted then
                    print("[Return Test] Replan | "..reason)
                    return false
                end
                if horizontal(root.Position,origin)>=4 then return true end
            end
        end
        return false
    end

    if curtainClosed() then return "Curtain closed before the return began" end
    local depth = SAFE_DEPTH
    startedAt = os.clock()
    local stalls = 0
    local usedManualClearance = false
    local clearanceTimedOut = false
    for leg=1,MAX_LEGS do
        if not stillCarrying() then break end
        if stalls > REPLAN_LIMIT then
            if not follow or usedManualClearance then break end
            usedManualClearance = true
            local stuckAt = root.Position
            local waitUntil = math.min(deadline,os.clock()+CLEARANCE_WAIT)
            human:MoveTo(stuckAt)
            print("[Return Test] WAITING FOR CLEARANCE | Move about 6 studs into the open path to resume.")
            while stillCarrying() and os.clock() < waitUntil
                and horizontal(stuckAt,root.Position) < CLEARANCE_DISTANCE do task.wait(0.15) end
            if not stillCarrying() then break end
            if horizontal(stuckAt,root.Position)<CLEARANCE_DISTANCE then
                clearanceTimedOut = true
                break
            end
            stalls = 1 -- Keep wider recovery routes active for the first resumed leg.
            print("[Return Test] CLEARANCE DETECTED | Replanning from your new position.")
        end
        local origin = root.Position
        local target = center-axis*depth
        local speed = math.max(1,human.WalkSpeed)
        local route, goal, checkpoint
        if horizontal(origin,target) > CHECKPOINT_TRIGGER then
            route,goal = planCheckpoint(origin,center,axis,speed,stalls>0)
            checkpoint = route ~= nil
        else
            route,goal = plan(origin,center,axis,depth,speed,stalls>0)
        end
        if not route and horizontal(origin,target) <= CHECKPOINT_TRIGGER then
            route,goal = planCheckpoint(origin,center,axis,speed,stalls>0)
            checkpoint = route ~= nil
        end
        if not running() then return "Stopped" end
        if not route then
            stalls += 1
            print("[Return Test] No route on leg "..leg .. " | refreshing after streamed geometry settles")
            if follow and stalls<=REPLAN_LIMIT then task.wait(1) end
            if not follow then return "No walkable route found" end
        elseif not follow then
            if not stillCarrying() then return "Carry or curtain state changed during planning" end
            if horizontal(origin,root.Position)>4 then return "Starting position changed. Stand still and rerun." end
            local lines = {string.format("BEST | %s | %.1f studs | ~%.1fs | %s %s",route.name,route.distance,route.distance/speed,checkpoint and "first checkpoint" or "safe point",tostring(goal))}
            for i, step in ipairs(route.waypoints) do
                table.insert(lines,string.format("%d | %s | %s",i,tostring(step.Position),tostring(step.Action)))
            end
            return table.concat(lines,"\n"),"PREVIEW"
        else
            print(string.format("[Return Test] %s %d | %s | %.1f studs",checkpoint and "Checkpoint leg" or "Safe-zone leg",leg,route.name,route.distance))
            completedLegs += 1
            local reached, reason, blockedPoint, lifted = walk(route)
            if player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
            if lifted then
                print("[Return Test] Replan | "..reason)
            elseif reached and checkpoint and (origin-root.Position):Dot(axis) >= 18 and not insideSafeZone(root.Position) then
                stalls = 0
                task.wait() -- Yield so nearby navigation data can update.
            elseif reached and insideSafeZone(root.Position) then
                print("[Return Test] Safe side reached. Checking delivery.")
                local result, outcome = waitForDelivery()
                if result ~= "Still carrying" then return result,outcome end
                stalls += 1
                if depth == SAFE_DEPTH then
                    depth = DEEP_SAFE_DEPTH
                    print("[Return Test] Still carrying. Checking the deeper lobby waypoint.")
                end
            elseif not reached then
                stalls += 1
                recoveryCount += 1
                print("[Return Test] Replan | "..reason)
                if blockedPoint and stalls <= REPLAN_LIMIT and stillCarrying() and clearStall(blockedPoint) then
                    print("[Return Test] Cleared the stall. Trying wider paths.")
                end
            else
                stalls += 1
                print("[Return Test] Route ended without enough inward progress. Replanning.")
            end
        end
    end
    if follow and sameCharacter() and (running() or environment.ZoneChopReturnRouteTest == nil) then
        human:MoveTo(root.Position)
    end
    if not running() then return "Stopped" end
    if not sameCharacter() then return "Character was lost or changed before delivery" end
    if player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
    if curtainClosed() then return "Curtain closed before delivery" end
    if os.clock()>=deadline then return "Return timed out before delivery" end
    if player:GetAttribute("CarriedFruit")~=fruit then return "Carried fruit changed before delivery" end
    if clearanceTimedOut then return "Recovery limit reached and manual clearance timed out" end
    if stalls > REPLAN_LIMIT then return "Recovery limit reached after manual clearance" end
    return "Route leg limit reached before delivery"
end

local ok, result, outcome = pcall(runTest)
if environment.ZoneChopReturnRouteTest == run then environment.ZoneChopReturnRouteTest = nil end
local remaining = distanceRemaining and distanceRemaining()
local distance = remaining and string.format(" | %.1f studs remaining to nearest safe point",remaining) or " | Distance remaining unavailable"
local metrics = follow and startedAt and string.format(" | %.1fs elapsed | %d legs attempted | %d stalls",os.clock()-startedAt,completedLegs,recoveryCount) or ""
print("[Return Test] " .. (ok and outcome or "ABORTED") .. " | " .. (ok and result or ("Error: " .. tostring(result))) .. (outcome=="PREVIEW" and "" or distance) .. metrics)
