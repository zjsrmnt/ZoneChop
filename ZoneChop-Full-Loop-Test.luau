-- Standalone full-cycle test. Pass {furthest=true} for the longest visible target.
local options = ...
options = type(options) == "table" and options or {}
local environment = type(getgenv) == "function" and getgenv() or _G
local run = {}
if options.stop then
    local current = environment.ZoneChopReturnRouteTest
    if current and current.closePanel then current.closePanel() end
    environment.ZoneChopReturnRouteTest = nil
    print("[Return Test] Stop requested.")
    return
end
if environment.ZoneChopReturnRouteTest then warn("Stop the active route test first."); return end

local Players = game:GetService("Players")
local Pathfinding = game:GetService("PathfindingService")
local storage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
if not player then return end
local eggGame = storage:FindFirstChild("EggGame")
local treeModule = eggGame and eggGame:FindFirstChild("Trees")
local follow = true

-- A single worker waits at the existing activity checks. Paused time does
-- not count toward a stall, pickup, delivery or cycle timer.
local pausedAt, pausedTime, resumeId = os.clock(), 0, 0
local heldPrompt
local function activeTime()
    return (pausedAt or os.clock())-pausedTime
end

local gui = Instance.new("ScreenGui")
gui.Name = "ZoneChopFullLoop"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(254,108)
panel.Position = UDim2.new(0.5,-127,0,8)
panel.BackgroundColor3 = Color3.fromRGB(23,29,42)
panel.Parent = gui
Instance.new("UICorner",panel).CornerRadius = UDim.new(0,12)
local function control(class,x,y,width,height,caption,size)
    local item = Instance.new(class)
    item.BackgroundTransparency = 1
    item.Size = UDim2.fromOffset(width,height)
    item.Position = UDim2.fromOffset(x,y)
    item.Text = caption
    item.TextSize = size
    item.Font = Enum.Font.GothamBold
    item.TextColor3 = Color3.fromRGB(240,245,255)
    item.Parent = panel
    return item
end
local title = control("TextLabel",12,9,126,20,options.furthest and "Furthest tree" or "Nearest tree",15)
local status = control("TextLabel",12,30,126,23,"Ready",12)
title.TextXAlignment = Enum.TextXAlignment.Left
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextColor3 = Color3.fromRGB(177,198,222)
status.TextWrapped = true
local toggle = control("TextButton",141,10,76,42,"Run",16)
toggle.BackgroundTransparency = 0
toggle.TextColor3 = Color3.fromRGB(16,29,38)
Instance.new("UICorner",toggle).CornerRadius = UDim.new(0,9)
local close = control("TextButton",218,8,36,46,"×",23)
local zoneOnly = false
local refreshChecklist
local zoneButton = control("TextButton",12,62,230,36,"Chop Zone 28   •   OFF",14)
zoneButton.BackgroundTransparency = 0
zoneButton.BackgroundColor3 = Color3.fromRGB(49,62,82)
Instance.new("UICorner",zoneButton).CornerRadius = UDim.new(0,8)
local phaseName = "Ready"
local function render()
    toggle.Text = pausedAt and "Run" or "Pause"
    toggle.BackgroundColor3 = pausedAt and Color3.fromRGB(105,227,185) or Color3.fromRGB(255,198,110)
    status.Text = pausedAt and (phaseName=="Ready" and "Ready" or "Paused") or phaseName
end
local function stopMotion()
    local character = player.Character
    local human = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if human and root then
        human.Jump = false
        human:MoveTo(root.Position)
    end
    if heldPrompt then
        local prompt = heldPrompt
        heldPrompt = nil
        pcall(function() prompt:InputHoldEnd() end)
    end
end
function run.closePanel()
    if environment.ZoneChopReturnRouteTest~=run then return end
    environment.ZoneChopReturnRouteTest=nil
    if not pausedAt then stopMotion() end
    gui:Destroy()
end
close.Activated:Connect(run.closePanel)
zoneButton.Activated:Connect(function()
    zoneOnly = not zoneOnly
    zoneButton.Text = zoneOnly and "Chop Zone 28   •   ON" or "Chop Zone 28   •   OFF"
    zoneButton.BackgroundColor3 = zoneOnly and Color3.fromRGB(19,112,94) or Color3.fromRGB(49,62,82)
    title.Text = zoneOnly and "Zone 28 only" or options.furthest and "Furthest tree" or "Nearest tree"
    print("[Mode] "..title.Text)
    if refreshChecklist then refreshChecklist() end
end)
toggle.Activated:Connect(function()
    if pausedAt then
        local main = environment.ChopTreeMossEggAuto
        if main and main.Settings and main.Settings.Enabled then
            status.Text = "Pause main first"
            return
        end
        pausedTime += os.clock()-pausedAt
        pausedAt = nil
        resumeId += 1
    else
        pausedAt = os.clock()
        stopMotion()
    end
    render()
end)
render()
gui.Parent = player:WaitForChild("PlayerGui")
environment.ZoneChopReturnRouteTest = run

-- Match the main script's agent size and waypoint spacing. Bound retries and stop
-- after two seconds with less than one stud of improvement on the current step.
local AGENT = {AgentRadius=2, AgentHeight=5, AgentCanJump=true, WaypointSpacing=10}
local WIDE_AGENT = {AgentRadius=4, AgentHeight=5, AgentCanJump=true, WaypointSpacing=10}
local WAYPOINT_REACH, PROGRESS, STALL_SECONDS = 2.2, 1, 0.65
-- The tree-only sweep adds padding to the standard agent radius.
local TREE_CLEARANCE, AVOID_CLEARANCE, AVOID_SECONDS = 3, 4.5, 14
local WIDE_RETRY_LIMIT = 2

local CHECKPOINT_TRIGGER, CHECKPOINT_MAX = 180, 155
-- Longer legs still use Roblox waypoints. Reject large detours and jumps
-- on lookahead legs, then let the original short checkpoint planner handle them.
local LOOKAHEAD_MAX_DISTANCE = 520
local LOOKAHEAD_SPANS = {10,9,8,7,6,5,3,2,1}
-- The prefetched first waypoint is valid only near the previous leg's endpoint.
local HANDOFF_RADIUS, HANDOFF_HEIGHT = 4, 8

local function running()
    while pausedAt and environment.ZoneChopReturnRouteTest==run do task.wait(0.05) end
    local main = environment.ChopTreeMossEggAuto
    return environment.ZoneChopReturnRouteTest == run and not (main and main.Settings and main.Settings.Enabled)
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

local function treeFolders()
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    local folders = {}
    for _, zone in ipairs(zones and zones:GetChildren() or {}) do
        local trees = zone:FindFirstChild("Trees")
        if trees then table.insert(folders,trees) end
    end
    return folders
end

local function queryFilter(params, included, group)
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = included
    params.RespectCanCollide = true
    params.CollisionGroup = group
    return params
end

local function treeHit(params, from, to, radius)
    if not params or (to-from).Magnitude < 0.05 then return nil end
    return workspace:Spherecast(from+Vector3.new(0,1,0),radius,to-from,params)
end

local function routeBlock(origin, steps, clearance)
    if not clearance.trees and not clearance.avoid and #clearance.spots==0 then return nil,false end
    local tight = false
    local from = origin
    for _, step in ipairs(steps) do
        local to = step.Position
        if treeHit(clearance.avoid,from,to,AVOID_CLEARANCE) then return "recently blocked trunk" end
        local delta = Vector3.new(to.X-from.X,0,to.Z-from.Z)
        for _, part in ipairs(clearance.parts) do
            local offset = Vector3.new(from.X-part.Position.X,0,from.Z-part.Position.Z)
            -- Spherecasts skip initial overlap. Reject following a blocked
            -- trunk inward even when the cast starts inside its padding.
            if math.abs(from.Y+1-part.Position.Y)<=part.Size.Y/2+AVOID_CLEARANCE
                and offset.Magnitude<=math.max(part.Size.X,part.Size.Z)/2+AVOID_CLEARANCE
                and offset:Dot(delta)<0 then return "recently blocked trunk" end
        end
        for _, spot in ipairs(clearance.spots) do
            local offset = Vector3.new(from.X-spot.X,0,from.Z-spot.Z)
            -- Allow escape away from an approach the character already occupies.
            if delta.Magnitude>0.05 and offset:Dot(delta)<0 then
                local fraction = math.clamp(-offset:Dot(delta)/delta:Dot(delta),0,1)
                if (offset+delta*fraction).Magnitude<3 then return "recently stalled approach" end
            end
        end
        if not tight and treeHit(clearance.trees,from,to,TREE_CLEARANCE) then
            tight = true
            if not clearance.avoid and #clearance.spots==0 then return nil,true end
        end
        from = to
    end
    return nil,tight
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
    local path = Pathfinding:CreatePath(agent)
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

local function candidate(name, origin, destinations, active, clearance)
    local distance, previous, waypoints = 0,origin,{}
    local tightRoute = false
    for _, goal in ipairs(destinations) do
        if not active() then return nil,"planning stopped" end
        local steps, reason = pathTo(previous,goal,AGENT)
        if not active() then return nil,"planning stopped" end
        if not steps then return nil,reason end
        local blocked, tight = routeBlock(previous,steps,clearance)
        if blocked or (tight and clearance.wideRetries<WIDE_RETRY_LIMIT) then
            clearance.wideRetries += 1
            local wide = pathTo(previous,goal,WIDE_AGENT)
            if not active() then return nil,"planning stopped" end
            if wide then
                local wideBlocked, wideTight = routeBlock(previous,wide,clearance)
                if not wideBlocked and (blocked or not wideTight) then
                    steps, blocked, tight = wide, nil, wideTight
                end
            end
        end
        if blocked then return nil,blocked end
        tightRoute = tightRoute or tight
        for _, step in ipairs(steps) do
            local position = step.Position
            if (position-previous).Magnitude > 0.05 then
                distance += (position-previous).Magnitude
                table.insert(waypoints,step)
            end
            previous=position
        end
    end
    return {name=name,distance=distance,waypoints=waypoints,tight=tightRoute}
end

local function plan(origin, center, axis, depth, speed, preferEntrance, active, clearance)
    local goal = center-axis*depth
    local plans = {{name="direct navigation",points={goal}}}
    if (origin-center):Dot(axis)>12 then
        table.insert(plans,{name="via curtain entrance",points={center+axis*12,goal}})
    end
    if preferEntrance and #plans>1 then plans[1],plans[2]=plans[2],plans[1] end
    local best
    for _, spec in ipairs(plans) do
        local route, reason = candidate(spec.name,origin,spec.points,active,clearance)
        if not active() then return nil end
        if route then
            print(string.format("[Return Test] %s | %.1f studs | ~%.1fs at current WalkSpeed",route.name,route.distance,route.distance/speed))
            if not best or (best.tight and not route.tight)
                or (best.tight==route.tight and not preferEntrance and route.distance<best.distance) then best=route end
            if preferEntrance and not route.tight then break end
        else
            print("[Return Test] " .. spec.name .. " unavailable | " .. reason)
        end
    end
    if not best then return nil end
    return best,goal
end

local function planLookahead(origin, loadedZones, currentZone, maxSpan, active, clearance)
    local skipped = {}
    local outboundZone = clearance.outboundZone
    local direction = outboundZone and 1 or -1
    local chosen, goal, chosenSpan
    for _, span in ipairs(LOOKAHEAD_SPANS) do
        if span>maxSpan or span>math.abs(currentZone-(outboundZone or 1)) then continue end
        if not active() then return nil end
        local index = currentZone+direction*span
        local target = loadedZones[index]
        local reason
        if not target then
            reason = "ground not loaded"
        elseif target.gain < (span==1 and 22 or 28) or target.distance > LOOKAHEAD_MAX_DISTANCE then
            reason = "outside lookahead range"
        else
            local route, failure = candidate(target.name,origin,{target.point},active,clearance)
            if not active() then return nil end
            if not route then
                reason = failure
            elseif route.distance > target.distance*(span>=5 and 1.18 or 1.35) then
                reason = "detour too long"
            else
                for _, step in ipairs(route.waypoints) do
                    if step.Action == Enum.PathWaypointAction.Jump then
                        reason = "path requires a jump"
                        break
                    end
                end
                if not reason then
                    if not chosen or not route.tight or span>=2 then
                        chosen, goal, chosenSpan = route, target.point, span
                    end
                    if not route.tight then break end
                    continue
                end
            end
        end
        table.insert(skipped,string.format("Zone%d (%s)",index,reason))
    end
    if chosen then
        local span = chosenSpan
        local tier = span>=5 and "5-10" or span>=2 and "2-3" or "1"
        local reduced = (maxSpan>=5 and span<5) or (maxSpan>=2 and span==1)
        print(string.format("[Return Test] LOOKAHEAD | tier %s | %d zone(s) | Zone%d to Zone%d%s",tier,span,currentZone,currentZone+direction*span,
            #skipped>0 and ((reduced and " | fallback; skipped " or " | skipped ")..table.concat(skipped,", ")) or ""))
        chosen.lookaheadSpan, chosen.lookaheadTier = span, tier
        return chosen,goal
    end
    if #skipped>0 then
        print("[Return Test] LOOKAHEAD | original checkpoints | skipped "..table.concat(skipped,", "))
    end
end

local function planCheckpoint(origin, center, axis, rotate, maxSpan, active, clearance)
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    local depth = (origin-center):Dot(axis)
    if depth < 42 then return nil end
    local lateralAxis = Vector3.new(-axis.Z,0,axis.X)
    local lateral = (origin-center):Dot(lateralAxis)
    local grounded = {}
    local loadedZones, currentZone, nearest = {}, nil, math.huge
    for _, zone in ipairs(zones and zones:GetChildren() or {}) do
        local ground = zone:FindFirstChild("Ground")
        if not ground or not ground:IsA("BasePart") then continue end
        local point = ground.Position + Vector3.new(0,ground.Size.Y/2+3,0)
        local gain = depth - (point-center):Dot(axis)
        local distance = horizontal(origin,point)
        local index = tonumber(zone.Name:match("^Zone(%d+)$"))
        if index and maxSpan>0 then
            loadedZones[index] = {point=point,name=zone.Name.." ground",gain=gain,distance=distance}
            if distance < nearest then
                currentZone, nearest = index, distance
            end
        end
        if gain >= 28 and gain <= CHECKPOINT_MAX and distance <= CHECKPOINT_MAX then
            table.insert(grounded,{point=point,name=zone.Name.." ground",gain=gain})
        end
    end
    if maxSpan>0 and currentZone and nearest <= CHECKPOINT_MAX then
        local route, goal = planLookahead(origin,loadedZones,currentZone,maxSpan,active,clearance)
        if route then return route,goal end
    end
    if not active() then return nil end
    if rotate then
        print("[Return Test] LOOKAHEAD | fallback to original checkpoint reroute")
    end
    table.sort(grounded,function(a,b) return a.gain>b.gain end)
    -- If this portion of the forest has not streamed, try short inward goals
    -- at the current lane and toward the center. Roblox must validate each leg.
    local candidates = {}
    for i=1,math.min(2,#grounded) do table.insert(candidates,grounded[i]) end
    for _, stride in ipairs({135,82,42}) do
        local nextDepth = math.max(14,depth-stride)
        if depth-nextDepth < 24 then continue end
        local lane = #candidates % 2 == 0 and lateral or lateral*0.5
        local point = center+axis*nextDepth+lateralAxis*lane
        if horizontal(origin,point)<=CHECKPOINT_MAX then
            table.insert(candidates,{point=point,name="inward checkpoint",gain=depth-nextDepth})
        end
    end
    -- When a leg stalls, skip the first old choice and try other loaded lanes.
    if rotate and #candidates>1 then
        local first = table.remove(candidates,1)
        table.insert(candidates,first)
    end
    local best, goal, bestScore
    for _, nextStop in ipairs(candidates) do
        local route = candidate(nextStop.name,origin,{nextStop.point},active,clearance)
        if not active() then return nil end
        if route and route.distance<=CHECKPOINT_MAX*1.6 then
            local score = route.distance + horizontal(nextStop.point,center)
            if not best or (best.tight and not route.tight) or (best.tight==route.tight and not rotate and score<bestScore) then
                best,goal,bestScore=route,nextStop.point,score
            end
            if rotate and not route.tight then break end
        end
    end
    return best,goal
end

local function navigate(destination, zone, needed, uid)
    local fruit = player:GetAttribute("CarriedFruit")
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not human or human.Health <= 0 then return "Character is unavailable" end
    if follow and type(environment.ChopTreeMossEggAuto) == "table"
        and environment.ChopTreeMossEggAuto.Settings and environment.ChopTreeMossEggAuto.Settings.Enabled then
        return "Pause ZoneChop automation before using follow mode"
    end
    local center, axis, grounded
    if destination then
        local delta = root.Position-destination
        local flat = Vector3.new(delta.X,0,delta.Z)
        if flat.Magnitude<=WAYPOINT_REACH then return "Reached" end
        axis = flat.Unit
        center = destination+axis*18
    else
        center, axis, grounded = gate()
        if not center then return "ForestCurtain return reference is unavailable" end
        if not grounded then print("[Return Test] Zone 1 ground unavailable. Using the main script's curtain heading fallback.") end
    end
    local sideways = Vector3.new(-axis.Z,0,axis.X)
    local known = not destination and secured(fruit,uid)
    local avoidedParts, avoidedSpots = {}, {}
    local function routeClearance()
        local folders, parts, spots = treeFolders(), {}, {}
        local now = activeTime()
        for part, untilTime in pairs(avoidedParts) do
            if now>=untilTime or not part.Parent then avoidedParts[part] = nil
            else table.insert(parts,part) end
        end
        for index=#avoidedSpots,1,-1 do
            local spot = avoidedSpots[index]
            if now>=spot.untilTime then table.remove(avoidedSpots,index)
            else table.insert(spots,spot.position) end
        end
        local group = root.CollisionGroup
        return {
            folders=folders,
            parts=parts,
            trees=#folders>0 and queryFilter(RaycastParams.new(),folders,group) or nil,
            avoid=#parts>0 and queryFilter(RaycastParams.new(),parts,group) or nil,
            spots=spots,
            wideRetries=0,
            outboundZone=zone,
        }
    end
    local function safeSide(position)
        if destination then return horizontal(position,destination)<=WAYPOINT_REACH end
        local delta = position-center
        return math.abs(delta.Y)<=8 and delta:Dot(axis)>=-45 and delta:Dot(axis) <= -16 and math.abs(delta:Dot(sideways)) <= 20
    end
    local function sameCharacter()
        return player.Character == character and root.Parent == character and human.Health>0
    end
    local function curtainClosed()
        return treeModule and treeModule:GetAttribute("CurtainClosed") == true
    end
    local function stillCarrying()
        return running() and sameCharacter() and (not needed or needed())
            and player:GetAttribute("CarriedFruit")==fruit and not curtainClosed()
    end
    local function waitForDelivery()
        local limit = activeTime()+3
        repeat
            if not running() or not sameCharacter() then return "Return interrupted before confirmation" end
            if player:GetAttribute("CarriedFruit") == nil and safeSide(root.Position) then
                for key in pairs(secured(fruit,uid)) do
                    if not known[key] then return "DELIVERED | fruit cleared and secured inventory confirmed on the safe side" end
                end
            end
            task.wait(0.1)
        until activeTime()>=limit
        if player:GetAttribute("CarriedFruit") ~= nil then return "Still carrying" end
        return safeSide(root.Position) and "Arrived on the safe side | secured inventory not confirmed"
            or "Fruit stopped being carried before reaching the safe side"
    end
    local function walk(route, onStart)
        for index, step in ipairs(route.waypoints) do
            if not stillCarrying() then return false,"carry ended, curtain closed, or test stopped" end
            if horizontal(root.Position,step.Position) <= WAYPOINT_REACH then continue end
            if step.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
            human:MoveTo(step.Position)
            local movementId = resumeId
            if onStart then
                onStart()
                onStart = nil
            end
            local best, progressAt, refreshAt = horizontal(root.Position,step.Position),activeTime(),activeTime()+4
            while stillCarrying() do
                local distance, now = horizontal(root.Position,step.Position),activeTime()
                if distance <= WAYPOINT_REACH then break end
                if movementId~=resumeId then
                    movementId, progressAt, refreshAt = resumeId, now, now+4
                    human:MoveTo(step.Position)
                end
                if player.GameplayPaused then
                    progressAt = now
                    task.wait(0.05)
                    continue
                end
                if distance < best-PROGRESS then best,progressAt=distance,now end
                if now-progressAt >= STALL_SECONDS then
                    return false,"stalled at waypoint "..index,step.Position
                end
                if now>=refreshAt then human:MoveTo(step.Position); refreshAt=now+4 end
                task.wait(0.05)
            end
        end
        return stillCarrying(), "route interrupted"
    end

    local function rememberBlock(blockedPoint)
        local origin = root.Position
        local approach = Vector3.new(blockedPoint.X-origin.X,0,blockedPoint.Z-origin.Z)
        if approach.Magnitude<0.05 then return end
        local forward = approach.Unit
        local side = Vector3.new(-forward.Z,0,forward.X)
        local clearance = routeClearance()
        local hit = treeHit(clearance.trees,origin,origin+forward*8,TREE_CLEARANCE)
        local trunk = hit and hit.Instance
        if not trunk and #clearance.folders>0 then
            local overlap = queryFilter(OverlapParams.new(),clearance.folders,root.CollisionGroup)
            local nearest = math.huge
            for _, part in ipairs(workspace:GetPartBoundsInRadius(origin,TREE_CLEARANCE,overlap)) do
                local distance = (part.Position-origin).Magnitude
                if distance<nearest then trunk, nearest = part, distance end
            end
        end
        if trunk then
            avoidedParts[trunk] = activeTime()+AVOID_SECONDS
            print("[Return Test] TRUNK | possible collision at "..trunk.Name.." | temporarily avoiding it")
        else
            table.insert(avoidedSpots,{position=origin+forward*math.min(5,horizontal(origin,blockedPoint)),untilTime=activeTime()+AVOID_SECONDS})
            print("[Return Test] RECOVERY | obstacle not identified | avoiding the stalled approach")
        end
    end

    local function chooseRoute(origin, depth, maxSpan, recovering, active)
        local clearance = routeClearance()
        local distance = horizontal(origin,center-axis*depth)
        if distance <= CHECKPOINT_TRIGGER then
            if destination then
                local direct = candidate("outbound",origin,{destination},active,clearance)
                if direct then return direct,destination,false end
            else
            local route, goal = plan(origin,center,axis,depth,math.max(1,human.WalkSpeed),recovering,active,clearance)
            if route then return route,goal,false end
            end
        end
        if not active() then return nil end
        local route, goal = planCheckpoint(origin,center,axis,recovering,maxSpan,active,clearance)
        return route,goal,route~=nil
    end

    local function prefetchNext(route, depth)
        local job = {origin=route.waypoints[#route.waypoints].Position}
        task.spawn(function()
            local function active()
                return not job.discarded and stillCarrying()
            end
            if not active() then return end
            local ok, nextRoute, goal, checkpoint = pcall(chooseRoute,job.origin,depth,10,false,active)
            if not active() then return end
            if ok and nextRoute then
                job.route, job.goal, job.checkpoint = nextRoute, goal, checkpoint
                print("[Return Test] PREFETCH | Ready: "..nextRoute.name)
            else
                job.reason = ok and "no route from the projected endpoint" or tostring(nextRoute)
            end
        end)
        return job
    end

    if curtainClosed() then return "Curtain is closed. Test again while the forest entrance is open." end
    
    local depth = 18
    local stalls = 0
    local maxSpan = 10
    local pendingRoute
    local leg = 0
    local function pushUntilRoute(slide)
        print("[Return Test] [Fallback: Brute-Force]")
        local target = center-axis*depth
        local side = Vector3.new(-axis.Z,0,axis.X)
        local sign = stalls%2==0 and 1 or -1
        local last = root.Position
        local nextCheck = activeTime()+0.45
        local nextScan = 0
        local job
        while stillCarrying() do
            local position, now = root.Position, activeTime()
            if player.GameplayPaused then
                nextCheck = now+0.45
            elseif safeSide(position) and (depth==18 or horizontal(position,target)<=WAYPOINT_REACH) then
                if job then job.cancelled = true end
                return {name="safe side",waypoints={},distance=0},target,false
            else
                if now>=nextCheck then
                    slide = horizontal(position,last)<1
                    if slide then sign = -sign end
                    last, nextCheck = position, now+0.45
                end
                if job and job.done then
                    local route = job.route
                    if route and #route.waypoints>0 then
                        -- Join only at a nearby waypoint, never reverse to a stale origin.
                        local close = horizontal(position,job.origin)<=HANDOFF_RADIUS
                            and math.abs(position.Y-job.origin.Y)<=HANDOFF_HEIGHT
                        if not close then
                            for i=1,#route.waypoints-1 do
                                local point = route.waypoints[i].Position
                                if horizontal(position,point)<=HANDOFF_RADIUS and math.abs(position.Y-point.Y)<=HANDOFF_HEIGHT then
                                    route.waypoints = {table.unpack(route.waypoints,i+1)}
                                    close = true
                                    break
                                end
                            end
                        end
                        if close and horizontal(position,job.goal)>WAYPOINT_REACH
                            and not routeBlock(position,route.waypoints,routeClearance()) then
                            print("[Return Test] [Route Found: Auto-Resuming Route] "..route.name)
                            return route,job.goal,job.checkpoint
                        end
                    end
                    if not route then maxSpan = maxSpan>3 and 3 or 1 end
                    job = nil
                end
                if slide then
                    local delta = target-position
                    local direction = Vector3.new(delta.X,0,delta.Z)
                    if direction.Magnitude>0.1 then
                        human.Jump = true
                        human:MoveTo(position+direction.Unit*8+side*(sign*9))
                    else
                        human:MoveTo(target)
                    end
                else
                    human:MoveTo(target)
                end
                if not job and now>=nextScan and stillCarrying() then
                    local scan = {origin=root.Position}
                    job = scan
                    nextScan = now+0.25
                    task.spawn(function()
                        local function active() return not scan.cancelled and stillCarrying() end
                        local ok,route,goal,checkpoint = pcall(chooseRoute,scan.origin,depth,maxSpan,true,active)
                        if ok then
                            scan.route,scan.goal,scan.checkpoint = route,goal,checkpoint
                        elseif active() then
                            print("[Return Test] Scan error | "..tostring(route))
                        end
                        scan.done = true
                    end)
                end
            end
            task.wait(0.05)
        end
        if job then job.cancelled = true end
    end
    while stillCarrying() do
        leg += 1
        while follow and stillCarrying() and player.GameplayPaused do task.wait(0.1) end
        if not stillCarrying() then break end
        local origin = root.Position
        local route, goal, checkpoint
        local needPush = stalls>0 and (not safeSide(origin) or depth==34)
        if pendingRoute then
            local job = pendingRoute
            pendingRoute = nil
            job.discarded = true
            local reason = job.reason or "route not ready"
            if job.route then
                reason = "position changed"
                if horizontal(origin,job.origin)<=HANDOFF_RADIUS and math.abs(origin.Y-job.origin.Y)<=HANDOFF_HEIGHT then
                    local tight
                    reason, tight = routeBlock(origin,job.route.waypoints,routeClearance())
                    if not reason then
                        job.route.tight = job.route.tight or tight
                        route, goal, checkpoint = job.route, job.goal, job.checkpoint
                        print("[Return Test] PREFETCH | Handoff: "..route.name)
                    end
                end
            end
            if not route then
                needPush = true
                print("[Return Test] PREFETCH | Replanning from current position: "..reason)
            end
        end
        if not route and not needPush then
            route, goal, checkpoint = chooseRoute(origin,depth,maxSpan,stalls>0,stillCarrying)
        end
        if not running() then return "Stopped" end
        if not route then
            if not follow then return "No walkable route found" end
            if not needPush then maxSpan = maxSpan>3 and 3 or 1 end
            route, goal, checkpoint = pushUntilRoute(stalls>0)
            if not route then break end
            origin = root.Position
        end
        if not follow then
            if not stillCarrying() then return "Carry or curtain state changed during planning" end
            if horizontal(origin,root.Position)>4 then return "Starting position changed. Stand still and rerun." end
            local lines = {string.format("BEST | %s | %.1f studs | ~%.1fs | %s %s",route.name,route.distance,route.distance/math.max(1,human.WalkSpeed),checkpoint and "first checkpoint" or "safe point",tostring(goal))}
            for i, step in ipairs(route.waypoints) do
                table.insert(lines,string.format("%d | %s | %s",i,tostring(step.Position),tostring(step.Action)))
            end
            return table.concat(lines,"\n")
        else
            local activeTier = route.lookaheadTier and (" | active tier "..route.lookaheadTier) or ""
            if route.tight then
                print("[Return Test] CLEARANCE | tight passage; using a standard walkable route")
            end
            print(string.format("[Return Test] %s %d | %s | %.1f studs%s",checkpoint and "Checkpoint leg" or destination and "Outbound leg" or "Safe-zone leg",leg,route.name,route.distance,activeTier))
            local onStart
            if checkpoint then
                onStart = function() pendingRoute = prefetchNext(route,depth) end
            end
            local reached, reason, blockedPoint = walk(route,onStart)
            if not destination and player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
            if reached and checkpoint and (origin-root.Position):Dot(axis) >= 18 and not safeSide(root.Position) then
                stalls = 0
                maxSpan = 10
                continue
            end
            if pendingRoute then
                pendingRoute.discarded = true
                pendingRoute = nil
            end
            if reached and safeSide(root.Position) then
                if destination then return "Reached" end
                print("[Return Test] Safe side reached. Checking delivery.")
                local result = waitForDelivery()
                if result ~= "Still carrying" then return result end
                stalls += 1
                if depth==34 then return "Fruit still carried inside safe zone" end
                if depth == 18 then
                    depth = 34
                    print("[Return Test] Still carrying. Checking the deeper lobby waypoint.")
                end
            elseif not reached then
                if not stillCarrying() then break end
                stalls += 1
                local span = route.lookaheadSpan or maxSpan
                maxSpan = span>=5 and 3 or 1
                print("[Return Test] Replan | "..reason)
                print("[Return Test] LOOKAHEAD | blocked; fallback to tier "..(maxSpan==3 and "2-3" or "1"))
                if blockedPoint then rememberBlock(blockedPoint) end
            else
                stalls += 1
                maxSpan = 1
                print("[Return Test] Route ended without enough inward progress. Replanning.")
            end
        end
    end
    if follow and sameCharacter() and (running() or environment.ZoneChopReturnRouteTest == nil) then
        human:MoveTo(root.Position)
    end
    if not destination and player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
    if not running() then return "Stopped" end
    if not sameCharacter() then return "Character changed before delivery" end
    if curtainClosed() then return "Curtain closed before delivery" end
    return destination and "Target changed" or "Carried fruit changed before delivery"
end


local function cycles()
    local ZONE_COUNT = 29
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    while not zones and environment.ZoneChopReturnRouteTest==run do
        status.Text="Loading TreeZones"
        lobby=workspace:FindFirstChild("Lobby")
        zones=lobby and lobby:FindFirstChild("TreeZones")
        task.wait(0.3)
    end
    
    local mainState = environment.ChopTreeMossEggAuto
    local settings = type(mainState) == "table" and mainState.Settings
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
    
    
    local egg = storage:FindFirstChild("EggGame")
    local function loadModule(name)
        local module = egg and egg:FindFirstChild(name)
        if not module then return nil end
        local ok, result = pcall(require,module)
        return ok and result or nil
    end
    local catalogue, config = loadModule("Trees"), loadModule("Config")
    -- Keep the test selection separate from saved zone settings.
    local testFilter = table.clone(filters[28] or {all=true})
    local names, seen, rows = {}, {}, {}
    local function addName(name)
        if type(name)~="string" then return end
        local key=clean(name)
        if key=="" or key=="all" or key=="none" or seen[key] or name:find(",") then return end
        seen[key]=true
        table.insert(names,name)
    end
    for _,name in ipairs({"Normal","Giant","Glitched","Divine","Nebula","Astral","Candy Cane","Jolly","Electric","Bloom","Frozen"}) do addName(name) end
    for _,source in ipairs({config or {},catalogue or {}}) do
        for field,list in pairs(source) do
            if type(field)=="string" and field:lower():match("mutations$") and type(list)=="table" then
                for key,item in pairs(list) do
                    if type(item)=="table" and (item.Name or item.Mutation) then addName(item.Name or item.Mutation)
                    elseif type(key)=="string" and key:match("^%u") and not key:find("_") then addName(key)
                    elseif type(key)=="number" then addName(item) end
                end
            end
        end
    end
    for key in pairs(testFilter) do addName(key) end
    local header=control("TextButton",12,102,230,32,"",14)
    local all=control("TextButton",12,134,114,30,"Select all",13)
    local none=control("TextButton",128,134,114,30,"Clear all",13)
    local list=Instance.new("ScrollingFrame")
    list.Position=UDim2.fromOffset(12,166)
    list.Size=UDim2.fromOffset(230,128)
    list.CanvasSize=UDim2.fromOffset(0,#names*32)
    list.ScrollBarThickness=4
    list.BackgroundTransparency=1
    list.BorderSizePixel=0
    list.Parent=panel
    local expanded=false
    refreshChecklist=function()
        local open=zoneOnly and expanded
        header.Visible=zoneOnly
        list.Visible=open
        all.Visible=open
        none.Visible=open
        panel.Size=UDim2.fromOffset(254,open and 304 or zoneOnly and 140 or 108)
        local count=0
        for key,row in pairs(rows) do
            local checked=testFilter.all or testFilter[key]
            if checked then count+=1 end
            row.button.Text=(checked and "  [x]  " or "  [ ]  ")..row.name
            row.button.TextColor3=checked and Color3.fromRGB(105,227,185) or Color3.fromRGB(191,203,221)
        end
        header.Text=string.format("Mutations  %d/%d    %s",count,#names,open and "−" or "+")
    end
    for i,name in ipairs(names) do
        local key=clean(name)
        local button=control("TextButton",0,(i-1)*32,222,32,"",14)
        button.TextXAlignment=Enum.TextXAlignment.Left
        button.Parent=list
        rows[key]={button=button,name=name}
        button.Activated:Connect(function()
            if testFilter.all then testFilter=table.clone(seen) end
            testFilter.none=nil
            testFilter[key]=not testFilter[key] or nil
            if not next(testFilter) then testFilter.none=true end
            refreshChecklist()
        end)
    end
    header.Activated:Connect(function() expanded=not expanded; refreshChecklist() end)
    all.Activated:Connect(function() testFilter={all=true}; refreshChecklist() end)
    none.Activated:Connect(function() testFilter={none=true}; refreshChecklist() end)
    refreshChecklist()
    local fruitByZone = {}
    for index, info in ipairs(catalogue and catalogue.Zones or {}) do
        if type(info.Fruit) == "string" then
            fruitByZone[index] = info.Fruit

        end
    end
    
    local function matches(object, index)
        local enabled = zoneOnly and index==28 and testFilter or filters[index]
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
    assert(catalogue,"Tree catalogue unavailable")
    local selected = {}
    for _, index in ipairs(settings.FruitZones or {}) do selected[tonumber(index) or index]=true end
    local lastReason
    local function blocked(reason)
        if lastReason~=reason then print("[Movement] "..reason) end
        lastReason=reason
        status.Text=reason
    end
    local collection = game:GetService("CollectionService")
    local chop = egg.Remotes.TreeChop
    local retries = setmetatable({}, {__mode="k"})
    local count, started = 0, activeTime()
    local function phase(text)
        phaseName = text=="Returning to Safe Zone" and "Returning" or text
        render()
        print(string.format("[Cycle %d] [Phase: %s] %.1fs",count+1,text,activeTime()-started))
    end
    local function allowed(index)
        if zoneOnly and index~=28 or not zoneOnly and not selected[index] then return false,"Zone disabled" end
        if not catalogue.Zones[index] then return false,"Zone data missing" end
        local force = tonumber(player:GetAttribute("Force"))
        local required = tonumber(catalogue.recommendedForce(index))
        if not force or not required or required<0 then return false,"Force data missing" end
        return force>=required and force<math.huge,"Force "..force.." / "..required
    end
    local function selectTree(root)
        local best, distance
        if not zoneOnly and not hasChecklist then return nil,"Load saved checklist" end
        if not zoneOnly and not next(selected) then return nil,"No zones selected" end
        local reason, travelIndex
        for index=1,ZONE_COUNT do
            if zoneOnly and index~=28 or not zoneOnly and not selected[index] then continue end
            local eligible, why = allowed(index)
            if not eligible then reason=reason or why; continue end
            if (zoneOnly and testFilter or filters[index]).none then reason="Select mutations"; continue end
            local zone = zones:FindFirstChild("Zone"..index)
            local folder = zone and zone:FindFirstChild("Trees")
            local trees = folder and folder:GetChildren() or {}
            if #trees==0 then
                reason="Zone "..index.." trees unloaded"
                if not travelIndex or options.furthest then travelIndex=index end
            end
            for _, tree in ipairs(trees) do
                local trunk = tree:FindFirstChild("TrunkBase")
                if not trunk or not trunk:IsA("BasePart") or not tree:IsA("Model") then reason="Missing TrunkBase"; continue end
                if (tree:GetAttribute("Health") or 0)<=0 then reason="Waiting for respawn"; continue end
                local match, rejection=matches(tree,index)
                if not match then reason=rejection; continue end
                if (retries[tree] or 0)>activeTime() then reason=reason or "Retry cooldown"; continue end
                local d = horizontal(root.Position,trunk.Position)
                if not (d<math.huge and math.abs(trunk.Position.Y)<math.huge) then reason="Invalid tree position"; continue end
                if not best or (options.furthest and d>distance) or (not options.furthest and d<distance) then
                    best = {tree=tree,index=index,trunk=trunk,id=tree:GetAttribute("TreeId"),folder=folder}
                    distance = d
                end
            end
        end
        return best,reason,travelIndex
    end
    local function approachZone(index,root)
        local function point(i)
            local zone=zones:FindFirstChild("Zone"..i)
            local ground=zone and zone:FindFirstChild("Ground")
            if ground and ground:IsA("BasePart") then
                return ground.Position+Vector3.new(0,ground.Size.Y/2+3,0)
            end
        end
        local goal=point(index)
        if not goal then
            local first, start
            for i=2,ZONE_COUNT do
                local pos=point(i)
                if pos and start then
                    goal=start+(pos-start)*((index-first)/(i-first))
                    break
                elseif pos then first,start=i,pos end
            end
        end
        if not goal then
            local center,axis=gate()
            if center then goal=center+axis*16 end
        end
        if not goal then blocked("No zone or gate position"); return end
        if horizontal(root.Position,goal)<5 then return end
        local mode=zoneOnly
        phase("Loading Zone "..index)
        navigate(goal,index,function()
            local zone=zones:FindFirstChild("Zone"..index)
            local trees=zone and zone:FindFirstChild("Trees")
            return mode==zoneOnly and allowed(index) and (not trees or #trees:GetChildren()==0)
        end)
    end
    local function equip(character,human)
        for _, bag in ipairs({character,player:FindFirstChildOfClass("Backpack")}) do
            for _, tool in ipairs(bag:GetChildren()) do
                if tool:IsA("Tool") and collection:HasTag(tool,"EggGameAxe") then
                    if bag~=character then human:EquipTool(tool) end
                    return tool
                end
            end
        end
    end
    local function fetch(target,character,root,human)
        local tree,index,base = target.tree,target.index,target.trunk
        local origin, fruit = base.Position,tree:GetAttribute("Fruit")
        local function active()
            return running() and player.Character==character and human.Health>0 and not player:GetAttribute("CarriedFruit")
                and not treeModule:GetAttribute("CurtainClosed") and allowed(index)
        end
        local function needed()
            return active() and tree.Parent==target.folder and base.Parent==tree and tree:GetAttribute("TreeId")==target.id
                and (tree:GetAttribute("Health") or 0)>0 and matches(tree,index)
        end
        print(string.format("[Target] Zone %d | %s | %s | (%.1f, %.1f, %.1f)",index,label(tree),tree.Name or "Tree",origin.X,origin.Y,origin.Z))
        local axe = equip(character,human)
        if not axe then return nil,"Axe unavailable" end
        phase("Going to Tree")
        local delta = Vector3.new(root.Position.X-origin.X,0,root.Position.Z-origin.Z)
        if delta.Magnitude<0.1 then delta=Vector3.new(1,0,0) end
        local spot = origin+delta.Unit*math.clamp(catalogue.Reach-3,1,7)
        spot = Vector3.new(spot.X,origin.Y-base.Size.Y/2+3,spot.Z)
        local result=navigate(spot,index,needed)
        if result~="Reached" then return nil,result end
        if not needed() then return nil,"Tree no longer eligible" end
        if (root.Position-origin).Magnitude>catalogue.Reach then
            navigate(spot-delta.Unit*3,index,needed)
        end
        local before = {}
        local folder = workspace:FindFirstChild("GroundFruits")
        for _, drop in ipairs(folder and folder:GetChildren() or {}) do before[drop]=drop:GetAttribute("FruitUid") or false end
        phase("Chopping")
        local health, lastHit = tree:GetAttribute("Health"),activeTime()
        local swung = false
        while needed() do
            if (root.Position-origin).Magnitude>catalogue.Reach+3 then return nil,"Out of reach" end
            local now = tree:GetAttribute("Health")
            if now<health then health,lastHit=now,activeTime() end
            if activeTime()-lastHit>math.max(5,catalogue.HitCooldown*4) then return nil,"No damage" end
            if axe.Parent~=character then human:EquipTool(axe) end
            if axe.Parent~=character then return nil,"Axe unavailable" end
            chop:FireServer(tree)
            swung=true
            task.wait(catalogue.HitCooldown+0.05)
        end
        if not swung or not active() then return nil,"Cut interrupted" end
        phase("Collecting Fruit")
        local untilAt = activeTime()+8
        while active() and activeTime()<untilAt do
            folder = workspace:FindFirstChild("GroundFruits")
            for _, drop in ipairs(folder and folder:GetChildren() or {}) do
                local uid = drop:GetAttribute("FruitUid")
                if not drop:IsA("Model") or before[drop]==(uid or false) then continue end
                local prompt = drop:FindFirstChildWhichIsA("ProximityPrompt",true)
                local function available()
                    local source = drop:GetAttribute("SourceTreeId") or drop:GetAttribute("TreeId")
                    local owner = drop:GetAttribute("OnlyFor")
                    local zone = drop:GetAttribute("ZoneIndex") or drop:GetAttribute("Zone")
                    return active() and drop.Parent==folder and prompt and prompt.Parent and prompt.Enabled
                        and drop:GetAttribute("FruitUid")==uid and drop:GetAttribute("Fruit")==fruit
                        and (not owner or owner==player.UserId) and (not zone or tonumber(zone)==index)
                        and (source and tostring(source)==tostring(target.id) or not source and horizontal(drop:GetPivot().Position,origin)<=15)
                        and matches(drop,index)
                end
                if not available() then continue end
                local holder = prompt.Parent
                local point = holder:IsA("Attachment") and holder.WorldPosition or holder:IsA("BasePart") and holder.Position or drop:GetPivot().Position
                if (root.Position-point).Magnitude>prompt.MaxActivationDistance then
                    navigate(Vector3.new(point.X,root.Position.Y,point.Z),index,available)
                end
                if available() and (root.Position-point).Magnitude<=prompt.MaxActivationDistance then
                    if type(fireproximityprompt)=="function" then fireproximityprompt(prompt)
                    else
                        heldPrompt = prompt
                        prompt:InputHoldBegin()
                        task.wait(prompt.HoldDuration+0.05)
                        if heldPrompt==prompt then
                            heldPrompt=nil
                            prompt:InputHoldEnd()
                        end
                    end
                    local limit=activeTime()+1.5
                    while active() and activeTime()<limit do task.wait(0.05) end
                    if player:GetAttribute("CarriedFruit")==fruit then return uid end
                end
            end
            task.wait(0.1)
        end
        return nil,"Matching pickup not confirmed"
    end
    print("[Full Loop] "..title.Text)
    while running() do
        phase("Chop/Scan")
        local uid
        while running() and not player:GetAttribute("CarriedFruit") do
            local character = player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            local human = character and character:FindFirstChildOfClass("Humanoid")
            local target, why, travelIndex
            if not root or not human or human.Health<=0 then why="Waiting for character"
            elseif treeModule:GetAttribute("CurtainClosed") then why="Curtain closed"
            else target,why,travelIndex=selectTree(root) end
            if target then
                lastReason=nil
                local reason
                uid,reason=fetch(target,character,root,human)
                if reason then
                    blocked(reason)
                    retries[target.tree]=activeTime()+5
                end
            else
                blocked(why or "No valid tree")
                if travelIndex then approachZone(travelIndex,root) end
            end
            if not player:GetAttribute("CarriedFruit") then task.wait(0.35) end
        end
        if not running() then break end
        phase("Returning to Safe Zone")
        local result = navigate(nil,nil,nil,uid)
        if not result:match("^DELIVERED") then warn("[Full Loop] "..result); return end
        local center,axis = gate()
        local position = player.Character.HumanoidRootPart.Position
        local distance = math.min((position-(center-axis*18)).Magnitude,(position-(center-axis*34)).Magnitude)
        count+=1
        print(string.format("[Arrived: Inside Safe Zone] Cycle %d | %.1fs | %.1f studs to nearest safe point",count,activeTime()-started,distance))
        started=activeTime()
        task.wait()
    end
end

local ok,reason=pcall(cycles)
if environment.ZoneChopReturnRouteTest==run then run.closePanel() end
if not ok then warn("[Full Loop] "..tostring(reason)) end
