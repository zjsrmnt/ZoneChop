-- Chop a Tree and Grow an Egg, place 86473586185495, version 2684.
-- Shareable executor build; optional APIs have fallbacks.
if not game:IsLoaded() then game.Loaded:Wait() end
if game.PlaceId ~= 86473586185495 then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
while not Players.LocalPlayer do task.wait(0.25) end
local player = Players.LocalPlayer
local SCRIPT_FILE = "ZoneChop.luau"
local api = getfenv(0)
local sharedEnvironment = type(api.getgenv) == "function" and api.getgenv() or _G
local function executorFunction(names)
    for _, name in ipairs(names) do
        local value = api[name] or sharedEnvironment[name]
        if type(value) == "function" then return value end
    end
    return nil
end
local function getgenv() return sharedEnvironment end
local identityFunction = executorFunction({"setthreadidentity", "set_thread_identity", "setidentity", "setthreadcontext"})
local function setthreadidentity(level)
    if identityFunction then pcall(identityFunction, level) end
end
local nativeRead = executorFunction({"readfile"})
local nativeWrite = executorFunction({"writefile"})
local nativeIsFile = executorFunction({"isfile"})
local hasPersistentFiles = nativeRead ~= nil and nativeWrite ~= nil
local cacheKey = "ChopTreeSessionFiles-" .. player.UserId
local sessionFiles = sharedEnvironment[cacheKey]
if type(sessionFiles) ~= "table" then sessionFiles = {};sharedEnvironment[cacheKey] = sessionFiles end
local warnedFileFallback = false
local function readfile(path)
    if type(sessionFiles[path]) == "string" then return sessionFiles[path] end
    if nativeRead then
        local result = nativeRead(path)
        sessionFiles[path] = result
        return result
    end
    error("File unavailable in this session: " .. tostring(path))
end
local function isfile(path)
    if type(sessionFiles[path]) == "string" then return true end
    if nativeIsFile then local ok, exists = pcall(nativeIsFile, path);return ok and exists == true end
    if nativeRead then local ok = pcall(readfile, path);return ok end
    return false
end
local function writefile(path, content)
    sessionFiles[path] = content
    if hasPersistentFiles then
        local ok = pcall(nativeWrite, path, content)
        if ok then return end
        hasPersistentFiles = false
    end
    if not warnedFileFallback then
        warnedFileFallback = true
        warn("[MossEggAuto] File saving unavailable; using session settings. Run the loader again after restarting your executor.")
    end
end
local queueFunction = executorFunction({"queue_on_teleport", "queueonteleport", "queue_on_tp", "queueontp"})
local synApi = api["syn"] or sharedEnvironment["syn"]
if not queueFunction and type(synApi) == "table" and type(synApi.queue_on_teleport) == "function" then queueFunction = synApi.queue_on_teleport end
local nativePrompt = executorFunction({"fireproximityprompt"})
local function fireproximityprompt(prompt)
    if nativePrompt then nativePrompt(prompt);return end
    prompt:InputHoldBegin()
    task.wait(prompt.HoldDuration + 0.15)
    prompt:InputHoldEnd()
end
local eggGame = game:GetService("ReplicatedStorage"):WaitForChild("EggGame")
local Zones = require(eggGame:WaitForChild("Zones"))
local Config = require(eggGame:WaitForChild("Config"))
local hatchRemote = eggGame:WaitForChild("Remotes"):WaitForChild("HatchEgg")
local sellRemote = eggGame.Remotes:WaitForChild("SellPets")
local marketRemote = eggGame.Remotes:WaitForChild("Market")
local MarketConfig = require(game.ReplicatedStorage.Shared.Config.Market)
local TreeModule = eggGame:WaitForChild("Trees")
local Trees = require(TreeModule)
local rareMutations = {Glitched = true, Divine = true, Nebula = true, Astral = true}
local function hunterMutation(mutation)
    for _, name in ipairs(Config.mutationParts(mutation)) do if rareMutations[name] then return true end end
    return false
end
local function isRareFruit(target) return hunterMutation(target:GetAttribute("Mutation")) end
local fruitNames, validFruitNames = {}, {}
for _, fruit in ipairs(Config.Fruits) do
    table.insert(fruitNames, fruit.Name)
    validFruitNames[fruit.Name] = true
end
local CollectionService = game:GetService("CollectionService")
local zoneOptions, zoneByLabel, labelByZone, zoneByFruit = {}, {}, {}, {}
for index, zone in ipairs(Trees.Zones) do
    local label = string.format("%02d %s - %s", index, zone.Name, zone.Fruit)
    table.insert(zoneOptions, label)
    zoneByLabel[label] = index
    labelByZone[index] = label
    zoneByFruit[zone.Fruit] = index
end
local genv = getgenv()
local previous = genv.ChopTreeMossEggAuto
if type(previous) == "table" and type(previous.Stop) == "function" then pcall(previous.Stop) end
local runner = STATE
if type(runner) ~= "table" or type(runner.alive) ~= "function" or type(runner.onCleanup) ~= "function" then runner = nil end
local running = true
local cleanup = {}
local runId = HttpService:GenerateGUID(false)
player:SetAttribute("MossEggAutoRun", runId)
player:SetAttribute("MossEggAutoRevision", "puddles-v16")
local function stopRun()
    if not running then return end
    running = false
    for _, callback in ipairs(cleanup) do pcall(callback) end
end
local STATE = {
    alive = function()
        return running and player:GetAttribute("MossEggAutoRun") == runId and (not runner or runner.alive())
    end,
    onCleanup = function(callback) table.insert(cleanup, callback) end,
}
if runner then runner.onCleanup(stopRun) end

local settings = {Enabled = true, Collect = true, Place = true, Hatch = true, Sell = true, Market = true, AutoRejoin = true, FruitFarm = true, FruitPriority = true, FruitZones = {}, FruitMarket = true, MarketFruitNames = {}, MutationHunter = false, HunterHop = true, ProtectHunterFruit = true}
settings.Puddles = false
settings.PuddlesFilters = false
local snipeMutationOptions = {"Divine", "Nebula", "Candy Cane"}
local function wholePoints(value)
    return type(value) == "number" and value == value and value >= 0 and value <= 1000000000000 and value % 1 == 0
end
settings.SnipeEnabled = false
settings.SnipeGiant1000 = true
settings.SnipeMaxPrice = 1000
settings.SnipeCaps = {}
settings.SnipeMutations = table.clone(snipeMutationOptions)
settings.SnipeFruits = table.clone(fruitNames)
settings.ZoneChop = {}
settings.ZoneGiantMin = {}
settings.GlobalGiantMin = 1
settings.AutoTrain = false
settings.TrainGoal = 0

local settingsPath = "ChopTreeMossEggSettings-" .. player.UserId .. ".json"
if type(isfile) == "function" and isfile(settingsPath) then
    local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(settingsPath)) end)
    if ok and type(saved) == "table" then
        for key, value in pairs(saved) do
            if type(value) == "boolean" and type(settings[key]) == "boolean" then settings[key] = value end
            if key == "TrainGoal" and wholePoints(value) then settings.TrainGoal = value end

            if key == "SnipeCaps" and type(value) == "table" then
                for _, category in ipairs({"Nebula","Divine","Stack","Giant"}) do
                    if wholePoints(value[category]) then settings.SnipeCaps[category] = value[category] end
                end
            end
            if key == "SnipeMaxPrice" and wholePoints(value) then settings[key] = value end
            if (key == "SnipeMutations" or key == "SnipeFruits") and type(value) == "table" then
                settings[key] = {}
                for _, name in ipairs(value) do
                    if type(name) == "string" and (key == "SnipeFruits" and validFruitNames[name] or key == "SnipeMutations" and table.find(snipeMutationOptions, name))
                        and not table.find(settings[key], name) then table.insert(settings[key], name) end
                end
            end
            if key == "GlobalGiantMin" and wholePoints(value) and value >= 1 then settings.GlobalGiantMin = value end
            if key == "ZoneGiantMin" and type(value) == "table" then
                for i in ipairs(Trees.Zones) do
                    local k = "zone" .. i
                    if wholePoints(value[k]) and value[k] >= 1 and (saved.GlobalGiantMin ~= nil or value[k] > 1) then settings.ZoneGiantMin[k] = value[k] end
                end
            end
            if key == "ZoneChop" and type(value) == "table" then
                for i in ipairs(Trees.Zones) do
                    local k = "zone" .. i
                    if type(value[k]) == "string" then settings.ZoneChop[k] = value[k] end
                end
            end
            if key == "FruitZones" and type(value) == "table" then
                for _, index in ipairs(value) do
                    if type(index) == "number" and Trees.Zones[index] and not table.find(settings.FruitZones, index) then
                        table.insert(settings.FruitZones, index)
                    end
                end
            end
            if key == "MarketFruitNames" and type(value) == "table" then
                for _, name in ipairs(value) do
                    if validFruitNames[name] and not table.find(settings.MarketFruitNames, name) then
                        table.insert(settings.MarketFruitNames, name)
                    end
                end
            end
        end
    end
end
do
    local filters = {}
    local function clean(name)
        return string.lower(string.match(name, "^%s*(.-)%s*$"))
    end
    function STATE.setChopFilter(index, text)
        local names = {}
        for part in string.gmatch(text, "[^,]+") do
            local name = clean(part)
            if name ~= "" then names[name] = true end
        end
        filters[index] = names
        settings.ZoneChop["zone" .. index] = text
    end
    for i in ipairs(Trees.Zones) do
        STATE.setChopFilter(i, settings.ZoneChop["zone" .. i] or "All")
    end
    function STATE.canChop(tree, index)
        local names = filters[index]
        if not names or names.none or not next(names) then return false end
        local size = tonumber(tree:GetAttribute("Giant") or 0) or 0
        if size > 0 then
            return (names.all or names.giant) == true and size >= (settings.ZoneGiantMin["zone" .. index] or settings.GlobalGiantMin)
        end
        if names.all then return true end
        local mutation = tree:GetAttribute("Mutation")
        if not mutation or mutation == "" or clean(mutation) == "normal" then
            return names.normal == true
        end
        if names[clean(mutation)] then return true end
        for _, part in ipairs(Config.mutationParts(mutation)) do
            local name = clean(part)
            if name ~= "normal" and names[name] then return true end
        end
        return false
    end
end
local startupSettings = table.clone(settings)
local initializing = true
local function saveSettings()
    local ok, err = pcall(function() writefile(settingsPath, HttpService:JSONEncode(settings)) end)
    if not ok then warn("[MossEggAuto] Save settings: " .. tostring(err)) end
end
local function setSetting(key, value)
    settings[key] = value
    if not initializing then saveSettings() end
end
local state = {Settings = settings, Status = "Starting", Collected = 0, CollectedWhileGrowing = 0, Placed = 0, Hatched = 0, Sold = 0, Listed = 0}
state.Revision = "puddles-v16"
state.PuddlesPhase = false
state.PuddlesStatus = "Puddles farming off"
state.RunId = runId
state.FruitPhase = false
state.FruitTarget = nil :: {[string]: any}?
state.FruitSecured = 0
state.FruitsListed = 0
state.TreesChopped = 0
state.FruitRunRequested = false
state.FruitResetWait = nil :: number?
state.Stop = stopRun
state.HunterScanStartedAt = os.clock()
state.HunterScanPasses = 0
state.HunterZoneScans = {}
state.HunterLocatedTarget = nil :: {[string]: any}?
state.HunterObservationReset = TreeModule:GetAttribute("CurtainOpenAt") or 0
state.HunterStatus = "Hunter off"
state.HunterNextHopAt = 0
state.HunterTeleporting = false
state.HunterTeleportStartedAt = 0
state.HunterBootstrapQueued = false
state.HatchOperationActive = false
state.HunterPickupAttempt = nil :: {RunId: string, Fruit: any, Mutation: any, At: number}?
local hunterPath = "ChopTreeMutationHunter-" .. player.UserId .. ".json"
local hunterHistory = {Visited = {}, Hops = 0, Secured = 0}
pcall(function()
    local saved = HttpService:JSONDecode(readfile(hunterPath))
    if type(saved) == "table" then
        if type(saved.Hops) == "number" then hunterHistory.Hops = saved.Hops end
        if type(saved.Secured) == "number" then hunterHistory.Secured = saved.Secured end
        if type(saved.Visited) == "table" then
            for id, at in pairs(saved.Visited) do if type(id) == "string" and type(at) == "number" and os.time() - at < 3600 then hunterHistory.Visited[id] = at end end
        end
    end
end)
hunterHistory.Visited[game.JobId] = os.time()
state.HunterHistory = hunterHistory
local function saveHunterHistory()
    for id, at in pairs(hunterHistory.Visited) do if os.time() - at > 3600 then hunterHistory.Visited[id] = nil end end
    pcall(function() writefile(hunterPath, HttpService:JSONEncode(hunterHistory)) end)
end
saveHunterHistory()
genv.ChopTreeMossEggAuto = state

function STATE.zoneStrength(index)
    if not index or not Trees.Zones[index] then return false end
    local force = tonumber(player:GetAttribute("Force") or "")
    local required = tonumber(Trees.recommendedForce(index) or "")
    if not required or required ~= required or required < 0 or required == math.huge then return false end
    return force ~= nil and force >= required and force < math.huge, required
end

do
    local allowed = {}
    local function refresh()
        local changed = false
        for index in ipairs(Trees.Zones) do
            local ok = STATE.zoneStrength(index)
            if allowed[index] ~= nil and ok ~= allowed[index] then changed = true end
            allowed[index] = ok
        end
        if changed then
            state.FruitRunRequested = true
            state.HunterLocatedTarget = nil
            if state.Puddles then state.Puddles.NextScan = 0 end
        end
        if state.refreshAccess then state.refreshAccess() end
    end
    refresh()
    local connection = player:GetAttributeChangedSignal("Force"):Connect(refresh)
    STATE.onCleanup(function() connection:Disconnect() end)
end
local function active()
    return STATE.alive() and settings.Enabled
end

local function queueScriptResume()
    if state.HunterBootstrapQueued then return true end
    if not queueFunction or not hasPersistentFiles or not isfile(SCRIPT_FILE) then return false end
    -- Disk-capable executors read their latest files; others carry session data.
    local snapshot = hasPersistentFiles and "{}" or HttpService:JSONEncode(sessionFiles)
    local bootstrap = string.format([[task.spawn(function()
        if not game:IsLoaded() then game.Loaded:Wait() end
        local p=game:GetService("Players").LocalPlayer
        while not p do task.wait(0.25);p=game:GetService("Players").LocalPlayer end
        if p.UserId~=%d then return end
        local e=type(getgenv)=="function" and getgenv() or _G
        local files=game:GetService("HttpService"):JSONDecode(%q)
        if next(files) then e[%q]=files end
        task.wait(6)
        if p:GetAttribute("MossEggAutoRun")==nil then
            local ok,err=pcall(function()
                local code=readfile(%q)
                local run,compileError=loadstring(code)
                assert(run,compileError)
                run()
            end)
            if not ok then warn("[MossEggAuto] Resume failed; run the loader again: "..tostring(err)) end
        end
    end)]], player.UserId, snapshot, cacheKey, SCRIPT_FILE)
    state.HunterBootstrapQueued = pcall(queueFunction, bootstrap)
    return state.HunterBootstrapQueued
end

-- Purchase records survive reloads, disconnects and uncertain remote replies.
local snipePath = "ChopTreeMarketSnipe-" .. player.UserId .. ".json"
local snipeLedger = {Spent = 0, Bought = 0, Pending = {}, Protected = {}}
local snipeLedgerError
local snipeLoadOk = pcall(function()
    if isfile(snipePath) then
        local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(snipePath)) end)
        if not ok or type(saved) ~= "table" or type(saved.Spent) ~= "number" or saved.Spent ~= saved.Spent or saved.Spent < 0 or saved.Spent >= math.huge
            or type(saved.Bought) ~= "number" or saved.Bought ~= saved.Bought or saved.Bought < 0 or saved.Bought >= math.huge
            or type(saved.Pending) ~= "table" or type(saved.Protected) ~= "table" then
            snipeLedgerError = "Purchase history file unreadable; buying blocked"
            return
        end
        for id, amount in pairs(saved.Pending) do
            if type(id) ~= "string" or not wholePoints(amount) then snipeLedgerError = "Invalid pending purchase; buying blocked";return end
        end
        snipeLedger = saved
    end
end)
if not snipeLoadOk then snipeLedgerError = "Cannot read purchase history; buying blocked" end
local function saveSnipeLedger()
    local ok = pcall(function() writefile(snipePath, HttpService:JSONEncode(snipeLedger)) end)
    if not ok then snipeLedgerError = "Cannot save purchase record; buying blocked" end
    return ok
end
local function snipeReserved()
    local total = 0
    for _, price in pairs(snipeLedger.Pending) do total += price end
    return total
end
local function snipeGiant(giant)
    return type(giant) == "number" and giant == giant and giant < math.huge and giant >= 1000
end
function STATE.snipeCap(mutation, giant)
    local caps, default = settings.SnipeCaps, settings.SnipeMaxPrice
    local limit, nebula, divine
    if settings.SnipeGiant1000 and snipeGiant(giant) then limit = caps.Giant or default end
    if type(mutation) == "string" then
        for _, name in ipairs(Config.mutationParts(mutation)) do
            if not table.find(settings.SnipeMutations, name) then continue end
            if name == "Nebula" then nebula = true
            elseif name == "Divine" then divine = true
            else limit = math.min(limit or math.huge, default) end
        end
    end
    if nebula and divine and caps.Stack ~= nil then
        return math.min(limit or math.huge, caps.Stack)
    end
    if nebula then limit = math.min(limit or math.huge, caps.Nebula or default) end
    if divine then limit = math.min(limit or math.huge, caps.Divine or default) end
    return limit
end
local function snipeMatches(mutation, giant)
    return STATE.snipeCap(mutation, giant) ~= nil
end
local function snipeProtected(tool)
    if snipeLedger.Protected["Giant1000"] and snipeGiant(tool:GetAttribute("Giant")) then return true end
    for _, name in ipairs(Config.mutationParts(tool:GetAttribute("Mutation"))) do
        if snipeLedger.Protected[name] then return true end
    end
    return false
end
state.SnipeLedger = snipeLedger
state.SnipeBuying = false
state.SnipePurchaseMutation = ""
state.SnipePurchaseGiant = 0
state.SnipePurchaseFruit = ""
state.SnipeStatus = "Off"
state.SnipePreviewRequested = false
local snipeConsole
local lastSnipeStatus
local function snipeStatus(message)
    state.SnipeStatus = message
    local text = string.format("%s | Default %s P/item | Total spent %s P | Pending %s P | Bought %s", message,
        tostring(settings.SnipeMaxPrice), tostring(snipeLedger.Spent), tostring(snipeReserved()), tostring(snipeLedger.Bought))
    if text ~= lastSnipeStatus then
        lastSnipeStatus = text
        if snipeConsole then pcall(function() snipeConsole:Append(text) end) end
    end
end

-- One request at a time across the farm's seller and buyer; no movement needed.
local marketBusy = false
local marketNextCall = 0
local marketNextRead = 0
local function marketCall(action, ...)
    local readAction = action == "groups" or action == "offers"
    while STATE.alive() and (marketBusy or os.clock() < marketNextCall or readAction and os.clock() < marketNextRead) do task.wait(0.05) end
    if not STATE.alive() then return nil end
    marketBusy = true
    if action == "buy" then
        local args = {...}
        if not active() or not settings.SnipeEnabled or state.HunterTeleporting
            or not wholePoints(args[3]) or args[3] > (STATE.snipeCap(state.SnipePurchaseMutation, state.SnipePurchaseGiant) or -1)
            or not table.find(settings.SnipeFruits, state.SnipePurchaseFruit) then
            marketBusy = false
            return {ok = false, code = "Cancelled"}
        end
    end
    local ok, answer = pcall(marketRemote.InvokeServer, marketRemote, action, ...)
    marketNextCall = os.clock() + 0.3
    if readAction then marketNextRead = os.clock() + math.max(2, tonumber(MarketConfig.ReadEvery) or 2) end
    marketBusy = false
    if not ok then error(answer) end
    return answer
end

local window
local console
local fruitConsole
local hunterConsole
local puddlesConsole
local puddlesPriority = function() return false end
local lastHunterStatus
local function hunterStatus(message)
    state.HunterStatus = message
    if message ~= lastHunterStatus then
        lastHunterStatus = message
        if hunterConsole then pcall(function() hunterConsole:Append(message) end) end
    end
end
local lastStatus
local function status(message)
    state.Status = message
    if message ~= lastStatus then
        lastStatus = message
        if console then pcall(function() console:Append(message) end) end
    end
end

function STATE.trainMessage(text)
    if state.TrainStatus == text then return end
    state.TrainStatus = text
    if state.TrainConsole then state.TrainConsole:Set(text) end
end
function STATE.resetTraining()
    state.TrainPoint, state.TrainStart, state.TrainLast, state.TrainScan = nil, nil, nil, nil
    state.TrainPad, state.TrainRoot, state.TrainConfirmed = nil, nil, false
end

local uiOk, uiError = pcall(function()
    local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
    window = Rayfield:CreateWindow({name = "Moss Egg Auto", subtitle = "Chop a Tree and Grow an Egg", sidebarLayout = true})
    local tab = window:CreateTab({name = "Egg cycle"})
    local toggles = {}
    toggles.Enabled = tab:CreateToggle({name = "Run All Automation", description = "Main switch for the Bunny cycle, fruit collection and market listings", value = settings.Enabled, forgetState = true, callback = function(v)
        setSetting("Enabled", v)
        if not v then
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if humanoid and root then humanoid:MoveTo(root.Position) end
            status("Paused")
        end
    end})
    toggles.Collect = tab:CreateToggle({name = "Take Normal Eggs From My Incubator", description = "Takes ordinary non-giant eggs, including an advanced incubator tier; preserves unrelated eggs already in your bag", value = settings.Collect, forgetState = true, callback = function(v) setSetting("Collect", v) end})
    toggles.Place = tab:CreateToggle({name = "Fill Pen With Moss Egg Batch", value = settings.Place, forgetState = true, callback = function(v) setSetting("Place", v) end})
    toggles.Hatch = tab:CreateToggle({name = "Hatch Moss Egg Batch Together", value = settings.Hatch, forgetState = true, callback = function(v) setSetting("Hatch", v) end})
    console = tab:CreateConsole({name = "Status", text = "Starting", height = 120, follow = true, maxLines = 35})
    do
        local train = window:CreateTab({name = "Auto Train"})
        toggles.AutoTrain = train:CreateToggle({name = "Auto Train", description = "Chop first. When trees run out, reset once and train in your own base until another tree is available.", value = settings.AutoTrain, forgetState = true, callback = function(v)
            setSetting("AutoTrain", v)
            STATE.resetTraining()
            STATE.trainMessage(v and "Checking for trees" or "Training off")
        end})
        train:CreateInput({name = "Target Force (0 = continuous)", numeric = true, min = 0, max = 1000000000000,
            value = tostring(settings.TrainGoal), forgetState = true,
            validate = function(text) return wholePoints(tonumber(text)), "Enter a whole number" end,
            callback = function(text)
                local n = tonumber(text)
                if wholePoints(n) then setSetting("TrainGoal", n) end
            end})
        state.TrainConsole = train:CreateConsole({name = "Training status", text = "Detects the Training sign and nearby stump automatically.", height = 88})
    end
    local fruitTab = window:CreateTab({name = "Fruit farm"})
    toggles.FruitFarm = fruitTab:CreateToggle({name = "Chop And Collect On Tree Reset", description = "Picks up only fruit matching Chop per zone. Chopping also requires enough Force.", value = settings.FruitFarm, forgetState = true, callback = function(v) setSetting("FruitFarm", v) end})
    toggles.FruitPriority = fruitTab:CreateToggle({name = "Collect Rare Mutations As They Spawn", description = "Works with regular fruit farming off; chosen zones only, then resumes the Bunny cycle", value = settings.FruitPriority, forgetState = true, callback = function(v) setSetting("FruitPriority", v) end})
    local chosenLabels = {}
    for _, index in ipairs(settings.FruitZones) do table.insert(chosenLabels, labelByZone[index]) end
    state.FruitZoneControl = fruitTab:CreateDropdown({name = "Zones And Fruits To Farm", options = zoneOptions, multiSelect = true, value = chosenLabels, forgetState = true, callback = function(labels)
        local selected = {}
        for _, label in ipairs(labels) do if zoneByLabel[label] then table.insert(selected, zoneByLabel[label]) end end
        table.sort(selected)
        setSetting("FruitZones", selected)
        state.FruitRunRequested = true
    end})
    fruitTab:CreateButton({name = "Run Chosen Zones Now", callback = function() state.FruitRunRequested = true end})
    fruitConsole = fruitTab:CreateConsole({name = "Fruit Watch Status", text = "Checking selected zones", height = 90, follow = true, maxLines = 8})
    do
        local function accessText()
            local access = {"Current Force: " .. tostring(player:GetAttribute("Force") or "Loading")}
            for index, zone in ipairs(Trees.Zones) do
                local ok, required = STATE.zoneStrength(index)
                table.insert(access, string.format("%02d %s | %s | Required: %s", index, zone.Name,
                    ok and "Can chop" or "Skipped", required and Config.formatNumber(required) or "Unknown"))
            end
            return table.concat(access, "\n")
        end
        local panel = fruitTab:CreateConsole({name = "Chopping by strength", text = accessText(), height = 220})
        state.refreshAccess = function() panel:Set(accessText()) end
    end
    do
        local tab = window:CreateTab({name = "Chop per zone"})
        local names, options = {}, {}
        local function add(name)
            if type(name) ~= "string" then return end
            name = name:match("^%s*(.-)%s*$")
            local key = name:lower()
            if key == "" or key == "none" or key == "all" or names[key] or name:find(",") then return end
            names[key] = name
            table.insert(options, name)
        end
        for _, name in ipairs({"Normal","Giant","Glitched","Divine","Nebula","Astral","Candy Cane","Jolly"}) do add(name) end
        local function catalog(source)
            for field, list in pairs(source) do
                if type(field) == "string" and field:lower():find("mutation") and type(list) == "table" then
                    for key, item in pairs(list) do
                        if type(item) == "table" and type(item.Name or item.Mutation) == "string" then
                            add(item.Name or item.Mutation)
                        elseif type(key) == "string" and key:match("^%u") and not key:find("_") then
                            add(key)
                        elseif type(key) == "number" then add(item) end
                    end
                end
            end
        end
        catalog(Config)
        catalog(Trees)
        local lobby = workspace:FindFirstChild("Lobby")
        local zones = lobby and lobby:FindFirstChild("TreeZones")
        for i, zone in ipairs(Trees.Zones) do
            catalog(zone)
            local folder = zones and zones:FindFirstChild("Zone" .. i)
            local trees = folder and folder:FindFirstChild("Trees")
            if trees then
                for _, tree in ipairs(trees:GetChildren()) do
                    local mutation = tree:GetAttribute("Mutation")
                    if type(mutation) == "string" and mutation ~= "" then
                        for _, name in ipairs(Config.mutationParts(mutation)) do add(name) end
                    end
                end
            end
        end
        for _, saved in pairs(settings.ZoneChop) do
            for part in saved:gmatch("[^,]+") do add(part) end
        end
        table.sort(options)
        local function validSize(text)
            local n = tonumber(text)
            return wholePoints(n) and n >= 1, "Enter a whole percentage of 1 or more"
        end
        local globalBox = tab:CreateInput({
            name = "Global Giant minimum (%)",
            description = "Applies to all zones with Giant checked unless a zone has its own minimum.",
            numeric = true, min = 1, value = tostring(settings.GlobalGiantMin), forgetState = true,
            validate = validSize, callback = function(text)
                if initializing or not validSize(text) then return end
                setSetting("GlobalGiantMin", tonumber(text))
                state.FruitRunRequested = true
            end})
        local sizeBoxes, copiedMin = {}, nil
        local controls, copied, source, summary = {}, nil, nil, nil
        local function note(text)
            if summary then summary.Text = text end
        end
        local from = tab:CreateDropdown({name = "Copy from", options = table.clone(zoneOptions),
            value = {zoneOptions[1]}, forgetState = true, callback = function(label)
                if source and zoneByLabel[label] ~= source then
                    copied, source = nil, nil
                    note("Press Copy")
                end
            end})
        local targets = tab:CreateDropdown({name = "Paste into", options = table.clone(zoneOptions),
            multiSelect = true, value = {}, placeholder = "Choose zones", forgetState = true})
        local function copyZone()
            source = zoneByLabel[from.value[1]]
            if not source or not controls[source] then copied = nil; note("Choose a source"); return end
            copied = table.clone(controls[source].value)
            copiedMin = settings.ZoneGiantMin["zone" .. source]
            note(string.format("Z%02d  ·  %d checked", source, #copied))
        end
        local function pasteZones()
            if not copied or source ~= zoneByLabel[from.value[1]] then note("Copy a zone first"); return end
            local count = 0
            for _, label in ipairs(targets.value) do
                local index = zoneByLabel[label]
                if index and index ~= source then
                    controls[index]:Set(table.clone(copied), true)
                    settings.ZoneGiantMin["zone" .. index] = copiedMin
                    if sizeBoxes[index] then sizeBoxes[index].Text = copiedMin and tostring(copiedMin) or "" end
                    STATE.setChopFilter(index, #copied == #options and "All" or #copied == 0 and "None" or table.concat(copied, ","))
                    count += 1
                end
            end
            if count == 0 then note("Pick other zones"); return end
            saveSettings()
            state.FruitRunRequested = true
            note("Updated " .. count .. (count == 1 and " zone" or " zones"))
        end
        tab:CreateCustom({name = "Transfer checklist", value = false, height = 36, forgetState = true,
            render = function(frame, control)
                local function button(title, offset, fill, ink, action)
                    local b = Instance.new("TextButton")
                    b.Size = UDim2.fromOffset(62, 28)
                    b.Position = UDim2.fromOffset(offset, 4)
                    b.BackgroundColor3, b.TextColor3 = fill, ink
                    b.Text, b.TextSize, b.Font = title, 13, Enum.Font.GothamMedium
                    b.BorderSizePixel = 0
                    b.Parent = frame
                    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
                    control:Connect(b.Activated, action)
                end
                button("Copy", 0, Color3.fromRGB(51,65,73), Color3.fromRGB(239,248,246), copyZone)
                button("Paste", 68, Color3.fromRGB(141,225,185), Color3.fromRGB(15,48,39), pasteZones)
                summary = Instance.new("TextLabel")
                summary.Position = UDim2.fromOffset(140, 0)
                summary.Size = UDim2.new(1,-140,1,0)
                summary.BackgroundTransparency = 1
                summary.TextXAlignment = Enum.TextXAlignment.Left
                summary.TextTruncate = Enum.TextTruncate.AtEnd
                summary.TextColor3 = Color3.fromRGB(155,170,175)
                summary.TextSize, summary.Font = 12, Enum.Font.Gotham
                summary.Text = "Press Copy"
                summary.Parent = frame
            end})
        for index in ipairs(Trees.Zones) do
            local saved = settings.ZoneChop["zone" .. index]
            local selected, checked = {}, {}
            for part in saved:gmatch("[^,]+") do checked[part:match("^%s*(.-)%s*$"):lower()] = true end
            for _, name in ipairs(options) do
                if not checked.none and (checked.all or checked[name:lower()]) then table.insert(selected, name) end
            end
            local dropdown = tab:CreateDropdown({name = labelByZone[index], options = table.clone(options), multiSelect = true,
                value = selected, forgetState = true, callback = function(values)
                    if initializing or type(values) ~= "table" then return end
                    local picks = {}
                    for _, name in ipairs(values) do
                        if table.find(options, name) and not table.find(picks, name) then table.insert(picks, name) end
                    end
                    STATE.setChopFilter(index, #picks == #options and "All" or #picks == 0 and "None" or table.concat(picks, ","))
                    saveSettings()
                    state.FruitRunRequested = true
                end})
            controls[index] = dropdown
            local key = "zone" .. index
            local function attachSize(row)
                if row.name ~= "Giant" then return end
                local function savedText()
                    return settings.ZoneGiantMin[key] and tostring(settings.ZoneGiantMin[key]) or ""
                end
                row.interact.Size = UDim2.new(1, -110, 1, 0)
                local box = Instance.new("TextBox")
                box.Name = "GiantMinimum"
                box.AnchorPoint = Vector2.new(1, 0.5)
                box.Position = UDim2.new(1, -24, 0.5, 0)
                box.Size = UDim2.new(0, 82, 1, -4)
                box.BackgroundColor3 = Color3.fromRGB(37, 53, 58)
                box.TextColor3 = Color3.fromRGB(171, 241, 209)
                box.PlaceholderColor3 = Color3.fromRGB(191, 205, 209)
                box.PlaceholderText = "Global"
                box.Font, box.TextSize = Enum.Font.GothamMedium, 13
                box.ClearTextOnFocus = false
                box.Text, box.ZIndex, box.BorderSizePixel = savedText(), 52, 0
                box.Parent = row.frame
                Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)
                local unit = Instance.new("TextLabel")
                unit.Position, unit.Size = UDim2.new(1,-23,0,0), UDim2.new(0,21,1,0)
                unit.BackgroundTransparency, unit.Text, unit.TextSize = 1, "%", 12
                unit.TextColor3, unit.ZIndex, unit.Parent = box.PlaceholderColor3, 52, row.frame
                sizeBoxes[index] = box
                table.insert(row.connections, box.FocusLost:Connect(function()
                    if sizeBoxes[index] ~= box then return end
                    local text = box.Text:match("^%s*(.-)%s*$")
                    if text ~= "" and not validSize(text) then
                        box.Text = savedText()
                        window:Notify({title = "Invalid Giant size", content = "Enter a positive whole percentage or clear to use Global."})
                        return
                    end
                    settings.ZoneGiantMin[key] = tonumber(text)
                    box.Text = savedText()
                    saveSettings()
                    state.FruitRunRequested = true
                end))
            end
            -- Rayfield builds longer option lists on first open.
            local build = dropdown._buildOption
            dropdown._buildOption = function(name)
                local row = build(name)
                attachSize(row)
                return row
            end
            for _, row in ipairs(dropdown._optionFrames) do attachSize(row) end
        end
    end
    local hunterTab = window:CreateTab({name = "Mutation hunter"})
    toggles.MutationHunter = hunterTab:CreateToggle({name = "Hunt Glitched / Divine / Nebula / Astral", description = "Continuously scans, secures matching fruit, then hunts and hops again until you turn it off", value = settings.MutationHunter, forgetState = true, callback = function(v)
        setSetting("MutationHunter", v)
        if v then
            state.HunterScanStartedAt = os.clock()
            state.HunterScanPasses = 0
            state.HunterZoneScans = {}
            state.HunterGoalSecured = nil
            state.HunterPickupAttempt = nil
            state.HunterLocatedTarget = nil
            state.HunterNextHopAt = 0
        else hunterStatus("Hunter off; saved farming settings continue") end
    end})
    toggles.HunterHop = hunterTab:CreateToggle({name = "Hop When No Reachable Rare Is Found", description = "Checks public servers after scanning; joins do not guarantee mutations", value = settings.HunterHop, forgetState = true, callback = function(v) setSetting("HunterHop", v) end})
    toggles.ProtectHunterFruit = hunterTab:CreateToggle({name = "Keep These Mutations Out Of Auto Market", value = settings.ProtectHunterFruit, forgetState = true, callback = function(v) setSetting("ProtectHunterFruit", v) end})
    hunterTab:CreateButton({name = "Scan This Server Again", callback = function() state.HunterScanStartedAt = os.clock();state.HunterScanPasses = 0;state.HunterZoneScans = {};state.HunterLocatedTarget = nil;state.HunterPickupAttempt = nil;state.HunterNextHopAt = 0 end})
    hunterConsole = hunterTab:CreateConsole({name = "Hunter Status", text = "Continuous hunter: FOUND / NONE OBSERVED / SCAN INCOMPLETE. Only Glitched, Divine, Nebula and Astral.", height = 160, follow = true, maxLines = 20})
    local puddlesTab = window:CreateTab({name = "Puddles event"})
    toggles.Puddles = puddlesTab:CreateToggle({name = "Chop snowy trees only", description = "Pauses regular farming and fruit pickup until switched off. No rebuilds or reward claims. Checks the highest zone your Force allows first, then works down.", value = settings.Puddles, forgetState = true, callback = function(v) setSetting("Puddles", v) end})
    toggles.PuddlesFilters = puddlesTab:CreateToggle({name = "Apply zone mutation and Giant filters", description = "Off lets Puddles chop any snowy tree. Regular farming settings are unchanged.", value = settings.PuddlesFilters, forgetState = true, callback = function(v) setSetting("PuddlesFilters", v) end})
    puddlesConsole = puddlesTab:CreateConsole({name = "Snow collected", text = "Chop only mode is off", height = 100, follow = true, maxLines = 12})
    local snipeTab = window:CreateTab({name = "Market snipe"})
    toggles.SnipeEnabled = snipeTab:CreateToggle({name = "Auto Buy Matching Mutation Fruits", description = "Keeps buying matching fruits at or below your price cap while you have Points; no total spending budget", value = settings.SnipeEnabled, forgetState = true, callback = function(v) setSetting("SnipeEnabled", v) end})
    state.SnipePriceControl = snipeTab:CreateInput({name = "Default maximum P per listing", numeric = true, min = 0, max = 1000000000000, value = tostring(settings.SnipeMaxPrice), forgetState = true,
        validate = function(text) return wholePoints(tonumber(text)), "Enter whole Points" end,
        callback = function(text) local n = tonumber(text);if wholePoints(n) then setSetting("SnipeMaxPrice", n) end end})
    do
        local function priceInput(key, label, hint)
            snipeTab:CreateInput({name = label .. " max (P)", description = hint,
                placeholder = "Default", value = settings.SnipeCaps[key] and tostring(settings.SnipeCaps[key]) or "",
                forgetState = true, validate = function(text)
                    return text:match("^%s*$") ~= nil or wholePoints(tonumber(text)), "Use whole Points or clear the field"
                end, callback = function(text)
                    if initializing then return end
                    local n = tonumber(text)
                    if not wholePoints(n) and not text:match("^%s*$") then return end
                    settings.SnipeCaps[key] = n
                    saveSettings()
                end})
        end
        priceInput("Nebula", "Nebula")
        priceInput("Divine", "Divine")
        priceInput("Stack", "Nebula + Divine", "Replaces both individual caps when both are selected and present. Blank uses the lower cap.")
        priceInput("Giant", "Giant 1000%+", "For a Giant with a selected mutation, the lower matching limit applies.")
    end
    state.SnipeMutationControl = snipeTab:CreateDropdown({name = "Mutations To Buy (Includes Stacks)", options = snipeMutationOptions, multiSelect = true, value = table.clone(settings.SnipeMutations), forgetState = true,
        callback = function(names) local selected = {};for _, name in ipairs(names) do if table.find(snipeMutationOptions, name) then table.insert(selected, name) end end;setSetting("SnipeMutations", selected) end})
    toggles.SnipeGiant1000 = snipeTab:CreateToggle({name = "Also Buy Giant 1000%+ Fruit", description = "Any 1000% Giant fruit qualifies, including Normal and extra mutations; uses the Giant price limit", value = settings.SnipeGiant1000, forgetState = true, callback = function(v) setSetting("SnipeGiant1000", v) end})
    state.SnipeFruitControl = snipeTab:CreateDropdown({name = "Fruit Types To Scan (Fewer = Faster Cycle)", options = fruitNames, multiSelect = true, value = table.clone(settings.SnipeFruits), forgetState = true,
        callback = function(names) local selected = {};for _, name in ipairs(names) do if validFruitNames[name] then table.insert(selected, name) end end;setSetting("SnipeFruits", selected) end})
    snipeTab:CreateButton({name = "Preview Prices Once (No Purchases)", callback = function() state.SnipePreviewRequested = true end})
    snipeTab:CreateButton({name = "Count Uncertain Purchases As Spent (Buyer Off)", callback = function()
        if settings.SnipeEnabled or state.SnipeBuying or snipeLedgerError then snipeStatus("Turn buyer off before resolving pending purchases");return end
        snipeLedger.Spent += snipeReserved();table.clear(snipeLedger.Pending)
        saveSnipeLedger();snipeStatus("Pending amounts counted as spent; check market history/inbox")
    end})
    snipeConsole = snipeTab:CreateConsole({name = "Snipe Status And Price Limit", text = "Limits apply per listing. Blank individual limits use the default. The lowest applicable limit wins. No total spending budget.", height = 180, follow = true, maxLines = 25})
    local salesTab = window:CreateTab({name = "Pet sales"})
    toggles.Sell = salesTab:CreateToggle({name = "Sell Non-Bunnies When Bag Full", description = "Waits for the 100-pet bag limit; keeps locked and placed pets", value = settings.Sell, forgetState = true, callback = function(v) setSetting("Sell", v) end})
    toggles.Market = salesTab:CreateToggle({name = "List Bunnies At 10 Points", description = "Uses open market slots; listing does not guarantee a buyer", value = settings.Market, forgetState = true, callback = function(v) setSetting("Market", v) end})
    toggles.FruitMarket = salesTab:CreateToggle({name = "List Selected Fruits At 10 Points", description = "Lists only secured, unlocked fruits chosen below", value = settings.FruitMarket, forgetState = true, callback = function(v) setSetting("FruitMarket", v) end})
    state.FruitMarketControl = salesTab:CreateDropdown({name = "Fruits To List At 10 Points", options = fruitNames, multiSelect = true, value = table.clone(settings.MarketFruitNames), forgetState = true, callback = function(names)
        local selected = {}
        for _, name in ipairs(names) do if validFruitNames[name] then table.insert(selected, name) end end
        setSetting("MarketFruitNames", selected)
    end})
    local connectionTab = window:CreateTab({name = "Reconnect"})
    toggles.AutoRejoin = connectionTab:CreateToggle({name = "Rejoin On Disconnect", description = "Restores saved switches after reconnecting", value = settings.AutoRejoin, forgetState = true, callback = function(v) setSetting("AutoRejoin", v) end})
    connectionTab:CreateConsole({name = "Settings And Rejoin Support", text = (hasPersistentFiles and "Settings save on this device." or "Settings are saved for this executor session.") .. "\n" .. (queueFunction and hasPersistentFiles and isfile(SCRIPT_FILE) and "ZoneChop can resume after teleport." or "Run the loader again after reconnecting, or use your executor's AutoExec."), height = 80})
    for key, control in pairs(toggles) do control:Set(startupSettings[key]) end
    state.Controls = toggles
    state.Window = window
end)
initializing = false
saveSettings()
if not uiOk then warn("[MossEggAuto] Menu: " .. tostring(uiError)) end

task.spawn(function()
    setthreadidentity(8)
    task.wait(1)
    if STATE.alive() and window and window.minimised and not window.animating then window:ToggleMinimise() end
end)

task.spawn(function()
    setthreadidentity(8)
    local nextAttempt = 0
    while STATE.alive() do
        local promptGui = game.CoreGui:FindFirstChild("RobloxPromptGui")
        local overlay = promptGui and promptGui:FindFirstChild("promptOverlay")
        local prompt = overlay and overlay:FindFirstChild("ErrorPrompt", true)
        if settings.AutoRejoin and not state.HunterTeleporting and prompt and prompt:IsA("GuiObject") and prompt.Visible and os.clock() >= nextAttempt then
            nextAttempt = os.clock() + 15
            saveSettings()
            queueScriptResume()
            local ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
            if not ok then warn("[MossEggAuto] Rejoin: " .. tostring(err)) end
        end
        task.wait(2)
    end
end)

local function characterParts()
    local character = player.Character
    return character, character and character:FindFirstChildOfClass("Humanoid"),
        character and character:FindFirstChild("HumanoidRootPart")
end

local urgentFruitAvailable = function() return false end
local streamThread
local lastStreamPoint, lastStreamAt
local function requestArea(point)
    if not workspace.StreamingEnabled then return true end
    if lastStreamPoint and (lastStreamPoint - point).Magnitude < 140 and os.clock() - lastStreamAt < 2 then return true end
    lastStreamPoint, lastStreamAt = point, os.clock()
    local finished, succeeded = false, false
    streamThread = task.spawn(function()
        setthreadidentity(8)
        succeeded = pcall(function() player:RequestStreamAroundAsync(point, 1) end)
        finished = true
    end)
    local deadline = os.clock() + 1.25
    while STATE.alive() and not finished and os.clock() < deadline do task.wait(0.05) end
    if not finished then
        pcall(task.cancel, streamThread)
        state.LastStreamWarning = "Loading request timed out; continuing without blocking movement"
    end
    streamThread = nil
    return finished and succeeded
end
STATE.onCleanup(function() if streamThread then pcall(task.cancel, streamThread) end end)

local function directRouteClear(from, destination, humanoid, root)
    local delta = destination - from
    if delta.Magnitude < 0.1 or math.abs(delta.Y) > 2 then return false end
    local exclude = {}
    for _, other in ipairs(Players:GetPlayers()) do if other.Character then table.insert(exclude, other.Character) end end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = exclude
    params.RespectCanCollide = true
    params.CollisionGroup = root.CollisionGroup
    if workspace:Blockcast(CFrame.new(from), Vector3.new(2.5, 4.5, 2.5), delta, params) then return false end
    local feet = from.Y - humanoid.HipHeight - root.Size.Y / 2
    local steps = math.max(1, math.ceil(delta.Magnitude / 12))
    for i = 0, steps do
        local point = from:Lerp(destination, i / steps)
        local floor = workspace:Raycast(point + Vector3.new(0, 4, 0), Vector3.new(0, -10, 0), params)
        if not floor or floor.Material == Enum.Material.Water or math.abs(floor.Position.Y - feet) > 1.5 then return false end
    end
    return true
end

local function cornerWaypoints(waypoints)
    if #waypoints < 3 then return waypoints end
    local result = {waypoints[1]}
    for index = 2, #waypoints - 1 do
        local previous = result[#result]
        local current, following = waypoints[index], waypoints[index + 1]
        local incoming = current.Position - previous.Position
        local outgoing = following.Position - current.Position
        local a = Vector3.new(incoming.X, 0, incoming.Z)
        local b = Vector3.new(outgoing.X, 0, outgoing.Z)
        local turn = a.Magnitude < 0.01 or b.Magnitude < 0.01 or a.Unit:Dot(b.Unit) < 0.996
        if current.Action ~= Enum.PathWaypointAction.Walk or following.Action ~= Enum.PathWaypointAction.Walk
            or math.abs(incoming.Y) > 0.75 or math.abs(outgoing.Y) > 0.75 or turn then table.insert(result, current) end
    end
    table.insert(result, waypoints[#waypoints])
    return result
end

local function walkSegment(destination, stillNeeded, forcePath)
    local _, humanoid, root = characterParts()
    if not humanoid or not root or humanoid.Health <= 0 then return false end
    local function needed()
        return active() and stillNeeded() and (state.FruitPhase or state.PuddlesPhase or not urgentFruitAvailable())
    end
    local function stopWalking()
        humanoid:MoveTo(root.Position)
        return false
    end
    if not needed() then return stopWalking() end
    if (root.Position - destination).Magnitude < 4 then return true end
    state.LastWalkAttempt = {From = tostring(root.Position), To = tostring(destination), At = os.clock()}
    local direct = not forcePath and directRouteClear(root.Position, destination, humanoid, root)
    local waypoints
    if direct then
        waypoints = {{Position = destination, Action = Enum.PathWaypointAction.Walk}}
        state.LastWalkAttempt.Mode = "Continuous"
    else
        local path = PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 10})
        local ok = pcall(function() path:ComputeAsync(root.Position, destination) end)
        if not ok or path.Status ~= Enum.PathStatus.Success then
            state.LastWalkFailure = {From = tostring(root.Position), To = tostring(destination), Reason = tostring(path.Status), At = os.clock()}
            status("Could not find a walking route; retrying")
            return false
        end
        waypoints = cornerWaypoints(path:GetWaypoints())
        state.LastWalkAttempt.Mode = "Around obstacles"
    end
    for _, waypoint in ipairs(waypoints) do
        if not needed() then return stopWalking() end
        if waypoint.Action == Enum.PathWaypointAction.Jump then humanoid.Jump = true end
        humanoid:MoveTo(waypoint.Position)
        local deadline = os.clock() + 5
        local progressAt = os.clock()
        local previousPosition = root.Position
        while needed() and os.clock() < deadline do
            local delta = root.Position - waypoint.Position
            if Vector2.new(delta.X, delta.Z).Magnitude < 2.2 then break end
            if (root.Position - previousPosition).Magnitude > 1 then
                progressAt = os.clock()
                previousPosition = root.Position
            elseif os.clock() - progressAt > 0.8 then
                if direct then
                    humanoid:MoveTo(root.Position)
                    return walkSegment(destination, stillNeeded, true)
                end
                humanoid.Jump = true
                humanoid:MoveTo(waypoint.Position)
                progressAt = os.clock()
            end
            RunService.Heartbeat:Wait()
        end
        if not needed() then return stopWalking() end
        local remaining = root.Position - waypoint.Position
        if Vector2.new(remaining.X, remaining.Z).Magnitude >= 4 then return false end
    end
    return needed() and (root.Position - destination).Magnitude < 5
end

local function walkTo(destination, stillNeeded)
    while active() and stillNeeded() do
        local _, _, root = characterParts()
        if not root then return false end
        local delta = destination - root.Position
        if delta.Magnitude < 4 then return true end
        local nextPoint = delta.Magnitude > 160 and root.Position + delta.Unit * 160 or destination
        if not active() or not stillNeeded() then return false end
        if not walkSegment(nextPoint, stillNeeded) then return false end
    end
    return false
end

do
    local cooldown = setmetatable({}, {__mode="k"})
    local function running() return active() and settings.AutoTrain and not state.HunterTeleporting end
    local function trainingName(text)
        local key = text:lower():gsub("<.->", ""):gsub("[^a-z]", "")
        return key == "train" or key == "training" or key == "gym"
            or key:find("training", 1, true) ~= nil
            or key:match("^train[azp]") ~= nil or key == "trainfloor"
            or key == "trainstrength" or key == "trainforce" or key == "traintogainstrength"
            or key == "strengthzone" or key == "forcezone" or key == "workoutarea"
    end

    local function partScore(part)
        if not part.Anchored or math.min(part.Size.X, part.Size.Z) < 2 then return end
        local node, rank = part, 0
        for depth = 0, 4 do
            if not node or node == workspace then break end
            if node:IsA("Tool") or (node:IsA("Model") and node:FindFirstChildOfClass("Humanoid")) then return end
            if trainingName(node.Name) or node:GetAttribute("TrainingZone") == true then
                rank = math.max(rank, 100 - depth * 12)
            end
            node = node.Parent
        end
        if rank == 0 then return end
        local name = part.Name:lower()
        if name:find("sign") or name:find("roof") or name:find("wall") then return end
        if name:find("pad") or name:find("zone") or name:find("trigger") or name:find("hitbox") or name:find("floor") then rank += 25 end
        if part.Size.Y <= 2 then rank += 10 end
        return rank
    end

    local attempts = setmetatable({}, {__mode="k"})

    local function stumpRadius(part)
        local size = part.Size
        local width, depth = size.X, size.Z
        if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
            if math.abs(part.CFrame.RightVector.Y) < 0.8 then return end
            width = size.Y
        end
        local radius = math.max(width, depth)/2
        if radius < 1 or radius > 9 or math.min(width, depth) < radius * 1.25 then return end
        local name = part.Name:lower()
        if name:find("stump") or name:find("log") or name:find("trunk") then return radius end
        local c = part.Color
        if c and c.R > c.G * 1.15 and c.G > c.B * 1.15 and c.R > 0.3
            and (size.Y >= 1.5 or part:IsA("MeshPart") or (part:IsA("Part") and part.Shape == Enum.PartType.Cylinder)) then
            return radius
        end
    end

    local function besideStump(stump, radius, root, height)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {root.Parent}
        params.RespectCanCollide = true
        local center = stump.Position
        local from = root.Position - center
        local angle = math.atan2(from.Z, from.X)
        local offset = attempts[stump] or 0
        for i = 0, 7 do
            local a = angle + ((offset + i) % 8) * math.pi/4
            local horizontal = Vector3.new(math.cos(a),0,math.sin(a)) * (radius + 1.9)
            local hit = workspace:Raycast(center + horizontal + Vector3.new(0,6,0), Vector3.new(0,-22,0), params)
            if hit and hit.Instance ~= stump and hit.Normal.Y > 0.8 and hit.Position.Y <= center.Y + 0.5 then
                local target = hit.Position + Vector3.new(0,height,0)
                local clear = true
                for _, obstacle in ipairs(workspace:GetPartBoundsInBox(CFrame.new(target), Vector3.new(2.6,4,2.6))) do
                    if obstacle.CanCollide and obstacle ~= hit.Instance and not obstacle:IsDescendantOf(root.Parent) then
                        clear = false
                        break
                    end
                end
                if clear then return target end
            end
        end
    end

    local function locate(root, cooldown, plot)
        local best, score, bestRadius
        local function consider(part, rank, radius)
            if not rank or (cooldown[part] or 0) > os.clock() or Zones.plotAt(part.Position) ~= plot then return end
            local value = rank - math.min(50, (root.Position - part.Position).Magnitude / 20)
            if not score or value > score then best, score, bestRadius = part, value, radius end
        end
        local seen = {}
        local function inspectSign(anchor)
            if not anchor or seen[anchor] then return end
            if anchor:IsA("Attachment") then anchor = anchor.Parent end
            if not anchor or not anchor:IsA("BasePart") or not anchor.Anchored or not anchor:IsDescendantOf(workspace) or Zones.plotAt(anchor.Position) ~= plot then return end
            seen[anchor] = true
            for _, part in ipairs(workspace:GetPartBoundsInRadius(anchor.Position, 24)) do
                if part == anchor or not part.Anchored then continue end
                local delta = part.Position - anchor.Position
                local distance = Vector3.new(delta.X,0,delta.Z).Magnitude
                if distance > 24 or math.abs(delta.Y) > 14 then continue end
                local radius = stumpRadius(part)
                if radius and distance > 1.5 then
                    consider(part, 210 - distance, radius)
                elseif part.Size.Y <= 3 and math.min(part.Size.X,part.Size.Z) >= 3
                    and math.max(part.Size.X,part.Size.Z) <= 60 and delta.Y <= 1 then
                    consider(part, 85 - distance)
                end
            end
        end
        local function inspectText(obj)
            if not (obj:IsA("TextLabel") or obj:IsA("TextButton")) or not trainingName(obj.Text) then return end
            local gui = obj:FindFirstAncestorWhichIsA("BillboardGui") or obj:FindFirstAncestorWhichIsA("SurfaceGui")
            if gui then inspectSign(gui.Adornee or gui.Parent) end
        end
        for i, obj in ipairs(workspace:GetDescendants()) do
            if i % 1500 == 0 then task.wait(); if not running() then return end end
            if obj:IsA("BasePart") then
                local rank = partScore(obj)
                if rank then
                    local radius = stumpRadius(obj)
                    consider(obj, rank + (radius and 40 or 0), radius)
                end
                if trainingName(obj.Name) and obj.Name:lower():find("sign") then inspectSign(obj) end
            else
                inspectText(obj)
            end
        end
        local gui = player:FindFirstChildOfClass("PlayerGui")
        if gui then for _, label in ipairs(gui:GetDescendants()) do inspectText(label) end end
        return best, bestRadius
    end

    local function destination(pad, character, humanoid, root, radius)
        local height = root.Size.Y/2 + humanoid.HipHeight
        if humanoid.RigType == Enum.HumanoidRigType.R6 then height += 2 end
        if radius then return besideStump(pad, radius, root, height) end
        if pad.CanCollide then return pad.Position + Vector3.new(0, pad.Size.Y/2 + height, 0) end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character, pad}
        params.RespectCanCollide = true
        local hit = workspace:Raycast(pad.Position + Vector3.new(0,1,0), Vector3.new(0,-pad.Size.Y-15,0), params)
        return hit and hit.Position + Vector3.new(0,height,0) or pad.Position
    end


    local function retryPad()
        local pad = state.TrainPad
        if pad then
            attempts[pad] = ((attempts[pad] or 0) + 3) % 8
            cooldown[pad] = os.clock() + 4
        end
        state.TrainPad, state.TrainPoint, state.TrainLast = nil, nil, nil
        state.TrainScan = os.clock() + 4
        STATE.trainMessage("Trying a different training position")
    end
    function STATE.ownsBase(plot)
        return plot ~= nil and plot:GetAttribute("OwnerUserId") == player.UserId and Zones.plotOf(player) == plot
    end
    function STATE.trainStep(plot)
        local force = tonumber(player:GetAttribute("Force") or "")
        if not force then STATE.trainMessage("Waiting for Force");return end
        if settings.TrainGoal > 0 and force >= settings.TrainGoal then
            setSetting("AutoTrain", false)
            if state.Controls and state.Controls.AutoTrain then state.Controls.AutoTrain:Set(false,true) end
            STATE.resetTraining()
            STATE.trainMessage("Target reached at " .. force .. " Force. Resuming farming.")
            return
        end
        local character, humanoid, root = characterParts()
        if not root or not humanoid or humanoid.Health <= 0 then STATE.trainMessage("Waiting for character");return end
        local function inside()
            return running() and STATE.ownsBase(plot) and player.Character == character and humanoid.Health > 0 and root.Parent == character and Zones.plotAt(root.Position) == plot
        end
        if not inside() then STATE.trainMessage("Waiting to enter your own base");return end
        if state.TrainPlot ~= plot or state.TrainRoot ~= root or (state.TrainPad and not state.TrainPad:IsDescendantOf(workspace)) then
            state.TrainPoint, state.TrainPad, state.TrainLast, state.TrainScan = nil,nil,nil,nil
            state.TrainRoot, state.TrainPlot = root, plot
        end
        if not state.TrainPoint then
            if os.clock() < (state.TrainScan or 0) then return end
            state.TrainScan = os.clock() + 4
            local pad, radius = locate(root, cooldown, plot)
            if not inside() then return end
            if not pad then STATE.trainMessage("Searching for the Training sign or pad");return end
            state.TrainPad = pad
            state.TrainPoint = destination(pad, character, humanoid, root, radius)
            if not state.TrainPoint or Zones.plotAt(state.TrainPoint) ~= plot then retryPad();return end
        end
        local point = state.TrainPoint
        local function needed()
            return inside() and state.TrainPoint == point and state.TrainPad:IsDescendantOf(workspace)
                and Zones.plotAt(point) == plot and Zones.plotAt(state.TrainPad.Position) == plot and STATE.trainingIdle(plot)
                and (settings.TrainGoal == 0 or (tonumber(player:GetAttribute("Force") or "") or 0) < settings.TrainGoal)
        end
        if not needed() then return end
        local delta = point-root.Position
        if delta.Magnitude > 4 then
            STATE.trainMessage("Walking to training area | Force " .. force)
            state.TrainLast = nil
            local dest = delta.Magnitude > 150 and root.Position + delta.Unit * 150 or point
            if not walkSegment(dest,needed) and needed() then retryPad() end
            return
        end
        if delta.Magnitude > 1.5 then
            state.TrainLast = nil
            humanoid:MoveTo(point)
            STATE.trainMessage("Entering training area")
            return
        end
        state.TrainStart = state.TrainStart or force
        if not state.TrainLast then
            state.TrainChange, state.TrainConfirmed = os.clock(), false
        elseif force > state.TrainLast then
            state.TrainChange, state.TrainConfirmed = os.clock(), true
        end
        state.TrainLast = force
        local label = "Force " .. force .. (settings.TrainGoal > 0 and " / " .. settings.TrainGoal or "") .. " | Gained " .. (force-state.TrainStart)
        if os.clock() - state.TrainChange >= 25 then retryPad();return end
        STATE.trainMessage((state.TrainConfirmed and "Training | " or "At pad, checking Force | ") .. label)
    end
end

local function penEggs()
    local ok, eggs = pcall(function()
        return HttpService:JSONDecode(player:GetAttribute("PenEggs") or "[]")
    end)
    return ok and type(eggs) == "table" and eggs or {}
end

local managedEggPath = "ChopTreeManagedEggs-" .. player.UserId .. ".json"
local managedEggs = {}
pcall(function()
    local saved = HttpService:JSONDecode(readfile(managedEggPath))
    -- Inventory IDs may be reused by a new server; never adopt a different item on rejoin.
    if type(saved) == "table" and saved.JobId == game.JobId and type(saved.Eggs) == "table" then
        for id, entry in pairs(saved.Eggs) do
            if type(id) == "string" and type(entry) == "table" and type(entry.Tier) == "string"
                and entry.Mutation == "Normal" and entry.Giant == 0 then managedEggs[id] = entry end
        end
    end
end)
state.ManagedEggs = managedEggs
local function saveManagedEggs()
    pcall(function() writefile(managedEggPath, HttpService:JSONEncode({JobId = game.JobId, Eggs = managedEggs})) end)
end
local function cycleEgg(id, tier, mutation, giant)
    if tier == "Orchard" then return true end
    local entry = managedEggs[id]
    return entry ~= nil and entry.Tier == tier and entry.Mutation == (mutation or "Normal") and entry.Giant == (giant or 0)
end
local function cyclePenEgg(egg)
    return type(egg.Id) == "string" and cycleEgg(egg.Id, egg.Tier, egg.Mutation, egg.Giant)
end
local function cyclePenPending()
    for _, egg in ipairs(penEggs()) do if cyclePenEgg(egg) then return true end end
    return false
end
local function cycleTool(tool)
    return tool:IsA("Tool") and tool:GetAttribute("Locked") ~= true and type(tool:GetAttribute("EggId")) == "string"
        and cycleEgg(tool:GetAttribute("EggId"), tool:GetAttribute("EggTier"), tool:GetAttribute("EggMutation"), tool:GetAttribute("EggGiant"))
end

local function mossTool()
    local character = player.Character
    for _, container in ipairs({player.Backpack, character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if cycleTool(tool) then
                return tool
            end
        end
    end
    return nil
end

local function mossCount()
    local count = 0
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if cycleTool(tool) then count += 1 end
        end
    end
    return count
end

local function eggIds()
    local ids = {}
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            local id = tool:GetAttribute("EggId")
            if tool:IsA("Tool") and id then ids[id] = true end
        end
    end
    return ids
end

local function eggBagFull()
    local count = 0
    for _ in pairs(eggIds()) do count += 1 end
    return count >= Config.InventoryMax.Eggs
end

local function petInventoryFull()
    local count = 0
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("PetId") then count += 1 end
        end
    end
    return count >= Config.InventoryMax.Pets
end

local function penPoint(plot, depth)
    local pen = Zones.pen(plot)
    local f = pen and pen.frame
    return f and f.cframe:PointToWorldSpace(Vector3.new(0, 3, -depth * (f.scale or 1)))
end

local function enterPlot(plot, stillNeeded)
    local _, _, root = characterParts()
    if not root then return false end
    if Zones.plotAt(root.Position) == plot then return true end
    if not walkTo(penPoint(plot, -18), stillNeeded) then return false end
    return walkTo(penPoint(plot, 18), stillNeeded)
end

local function enterPen(plot, stillNeeded)
    if not enterPlot(plot, stillNeeded) then return false end
    local _, _, root = characterParts()
    if not root then return false end
    if Zones.isInPen(plot, root.Position) then return true end
    local pen = Zones.pen(plot)
    if not pen then return false end
    if not walkTo(penPoint(plot, pen.d1 - 10), stillNeeded) then return false end
    if not walkTo(penPoint(plot, pen.d1 + 4), stillNeeded) then return false end
    if not walkTo(penPoint(plot, (pen.d1 + pen.d2) / 2), stillNeeded) then return false end
    return Zones.isInPen(plot, root.Position)
end

local function petTools(bunnies)
    local result = {}
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            local species = tool:GetAttribute("PetSpecies")
            if tool:IsA("Tool") and type(tool:GetAttribute("PetId")) == "string"
                and type(species) == "string" and tool:GetAttribute("Locked") ~= true
                and (species == "Bunny") == bunnies then
                table.insert(result, tool)
            end
        end
    end
    return result
end

local function petSpaceMessage()
    if #petTools(false) > 0 then
        return settings.Sell and "Pet bag full: selling unlocked non-Bunnies" or "Pet bag full: turn on Sell Non-Bunnies When Bag Full"
    end
    if #petTools(true) > 0 then return "Pet bag full of kept Bunnies: waiting for market space and buyers" end
    return "Pet bag full: remaining pets are locked or protected"
end

local salePending = false
local function sellOtherPets(plot)
    if not settings.Sell then
        salePending = false
        return false
    end
    if petInventoryFull() then salePending = true end
    if not salePending then return false end
    local pets = petTools(false)
    if #pets == 0 then
        salePending = false
        return false
    end
    local _, humanoid, root = characterParts()
    if not humanoid or not root then return false end
    state.Selling = true
    local stillNeeded = function() return settings.Sell end
    humanoid:UnequipTools()
    local spot = Config.SellShop.Spot.Position
    local reach = math.max(4, (tonumber(Config.SellShop.ServerReach) or tonumber(Config.SellShop.Reach) or 12) - 3)
    local function withinReach()
        local _, _, current = characterParts()
        return current ~= nil and (current.Position - spot).Magnitude <= reach
    end
    local walkingNeeded = function() return settings.Sell and not withinReach() end
    if not withinReach() then
        status("Walking toward pet seller (Bunnies kept)")
        if Zones.isInPen(plot, root.Position) then
            local pen = Zones.pen(plot)
            if not walkTo(penPoint(plot, pen.d1 + 4), walkingNeeded) and not withinReach() then return true end
            if not walkTo(penPoint(plot, pen.d1 - 10), walkingNeeded) and not withinReach() then return true end
        end
        if not withinReach() and Zones.plotAt(root.Position) == plot then
            if not walkTo(penPoint(plot, 18), walkingNeeded) and not withinReach() then return true end
            if not walkTo(penPoint(plot, -18), walkingNeeded) and not withinReach() then return true end
        end
        local front = Vector3.new(-spot.X, 0, -spot.Z)
        if front.Magnitude < 0.1 then front = Vector3.new(1, 0, 0) end
        local destination = spot + front.Unit * math.min(14, reach * 0.6) + Vector3.new(0, 3, 0)
        if not withinReach() then walkTo(destination, walkingNeeded) end
        if not withinReach() then
            status("Pet seller route blocked; retrying from the open side")
            return true
        end
    end
    if not active() or not settings.Sell then return true end
    local _, _, currentRoot = characterParts()
    if currentRoot then humanoid:MoveTo(currentRoot.Position) end
    -- Send only explicitly selected non-Bunny IDs; never use the remote's All option.
    pets = petTools(false)
    local ids = {}
    for _, tool in ipairs(pets) do table.insert(ids, tool:GetAttribute("PetId")) end
    if #ids == 0 then return false end
    state.LastPetSale = {Requested = #ids, Distance = currentRoot and (currentRoot.Position - spot).Magnitude, At = os.clock()}
    status("Selling " .. #ids .. " non-Bunny pets")
    sellRemote:FireServer(ids)
    task.wait(1.5)
    local remaining = {}
    for _, tool in ipairs(petTools(false)) do remaining[tool:GetAttribute("PetId")] = true end
    local sold = 0
    for _, id in ipairs(ids) do if not remaining[id] then sold += 1 end end
    state.Sold += sold
    state.LastPetSale.Confirmed = sold
    salePending = sold == 0
    status("Sold " .. sold .. " inventory pets; Bunnies kept")
    if active() and settings.Sell and sold > 0 then
        status("Returning to your plot after sale")
        enterPlot(plot, stillNeeded)
    end
    return true
end

local function snipeQuoteAllowed(fruit, group, offer)
    if not validFruitNames[fruit] or not table.find(settings.SnipeFruits, fruit) then return false end
    if type(group) ~= "table" or group.Tier ~= fruit or group.Name ~= fruit or type(group.Key) ~= "string" or not snipeMatches(group.Mutation, group.Giant) then return false end
    if type(offer) ~= "table" or type(offer.Id) ~= "string" or offer.Id == "" or offer.Mine ~= false then return false end
    if offer.Currency ~= nil and offer.Currency ~= "Points" then return false end
    if not wholePoints(offer.Price) or offer.Price < MarketConfig.MinPrice or offer.Price > (STATE.snipeCap(group.Mutation, group.Giant) or -1) then return false end
    if offer.EndsAt ~= nil and (type(offer.EndsAt) ~= "number" or offer.EndsAt <= workspace:GetServerTimeNow()) then return false end
    if snipeLedger.Pending[offer.Id] then return false end
    return true
end
state.SnipeQuoteAllowed = snipeQuoteAllowed
local snipeSeen = {}
local function snipeBuy(fruit, group, offer)
    if not active() or not settings.SnipeEnabled or state.HunterTeleporting or snipeLedgerError
        or next(snipeLedger.Pending) or not snipeQuoteAllowed(fruit, group, offer) or snipeSeen[offer.Id] then return end
    local balance = player:GetAttribute("TimePoints")
    if type(balance) ~= "number" or balance < offer.Price then snipeStatus("Not enough Points for " .. fruit);return end
    state.SnipeBuying = true
    state.SnipePurchaseMutation = group.Mutation
    state.SnipePurchaseGiant = group.Giant or 0
    state.SnipePurchaseFruit = fruit
    snipeLedger.Pending[offer.Id] = offer.Price
    if settings.SnipeGiant1000 and snipeGiant(group.Giant) then snipeLedger.Protected["Giant1000"] = true end
    for _, name in ipairs(Config.mutationParts(group.Mutation)) do
        if table.find(snipeMutationOptions, name) then snipeLedger.Protected[name] = true end
    end
    if not saveSnipeLedger() then
        snipeLedger.Pending[offer.Id] = nil
        state.SnipeBuying = false
        snipeStatus(snipeLedgerError)
        return
    end
    local ok, answer = pcall(marketCall, "buy", offer.Id, "Points", offer.Price)
    local code = ok and type(answer) == "table" and answer.code or "Uncertain"
    if code == "Bought" or code == "Inbox" then
        snipeLedger.Spent += offer.Price
        snipeLedger.Bought += 1
        snipeLedger.Pending[offer.Id] = nil
        snipeSeen[offer.Id] = true
        state.SnipeLastPurchase = {Id = offer.Id, Fruit = fruit, Mutation = group.Mutation, Giant = group.Giant or 0, Price = offer.Price, Code = code}
        saveSnipeLedger()
        snipeStatus(string.format("%s: %s%s %s for %s P%s", code, snipeGiant(group.Giant) and "Giant " .. tostring(group.Giant) .. "% " or "", group.Mutation, fruit, tostring(offer.Price), code == "Inbox" and " (claim in market inbox)" or ""))
    elseif code == "Gone" or code == "PriceUp" or code == "Later" or code == "Cancelled" or code == "Refunded" then
        snipeLedger.Pending[offer.Id] = nil
        if code ~= "Later" and code ~= "Cancelled" then snipeSeen[offer.Id] = true end
        saveSnipeLedger();snipeStatus("Skipped listing: " .. code)
    else
        setSetting("SnipeEnabled", false)
        if state.Controls and state.Controls.SnipeEnabled then pcall(function() state.Controls.SnipeEnabled:Set(false, true) end) end
        snipeStatus("Purchase " .. tostring(code) .. "; buyer paused, price reserved. Check history/inbox")
    end
    state.SnipeBuying = false
end

task.spawn(function()
    setthreadidentity(8)
    local index = 0
    local previewRemaining = 0
    local previewFruits = {}
    local nextScan = 0
    while STATE.alive() do
        if state.SnipePreviewRequested then
            state.SnipePreviewRequested = false
            previewFruits = table.clone(settings.SnipeFruits)
            previewRemaining = #previewFruits
            index = 0
        end
        local preview = previewRemaining > 0
        if (active() and settings.SnipeEnabled or preview) and not state.HunterTeleporting and os.clock() >= nextScan then
            nextScan = os.clock() + math.max(2, tonumber(MarketConfig.ReadEvery) or 2)
            local ok, err = pcall(function()
                if not preview and (snipeLedgerError or next(snipeLedger.Pending)) then
                    snipeStatus(snipeLedgerError or "Uncertain purchase reserved; check history and resolve with buyer off");return
                end
                local selected = preview and previewFruits or settings.SnipeFruits
                if #selected == 0 or (#settings.SnipeMutations == 0 and not settings.SnipeGiant1000) then snipeStatus("Choose fruit types and mutations or Giant 1000%+");return end
                index = index % #selected + 1
                local fruit = selected[index]
                if preview then previewRemaining -= 1 end
                snipeStatus((preview and "PREVIEW " or "Scanning ") .. fruit .. " (" .. index .. "/" .. #selected .. ")")
                local answer = marketCall("groups", "Fruit", "Points", fruit, true)
                if type(answer) ~= "table" or not answer.ok or type(answer.groups) ~= "table" then
                    local code = type(answer) == "table" and tostring(answer.code) or "No reply"
                    snipeStatus("Scan " .. fruit .. ": " .. code)
                    nextScan = os.clock() + (code == "Later" and 4 or 2);return
                end
                local matches = {}
                for _, group in ipairs(answer.groups) do
                    if type(group) == "table" and group.Name == fruit and group.Tier == fruit and type(group.Key) == "string" and snipeMatches(group.Mutation, group.Giant)
                        and wholePoints(group.Lowest) and type(group.Count) == "number" and type(group.Mine) == "number" and group.Count > group.Mine then
                        table.insert(matches, group)
                    end
                end
                table.sort(matches, function(a, b) return a.Lowest < b.Lowest end)
                state.SnipeLastScan = {Fruit = fruit, At = os.time(), Matches = #matches, Cheapest = matches[1] and matches[1].Lowest, Preview = preview, Partial = answer.more == true}
                if #matches == 0 then snipeStatus(fruit .. ": no selected mutation listed") end
                for _, group in ipairs(matches) do
                    if not STATE.alive() or state.HunterTeleporting then break end
                    local cap = STATE.snipeCap(group.Mutation, group.Giant)
                    if not cap then continue end
                    snipeStatus(string.format("%s%s%s %s: lowest %s P | limit %s P%s", preview and "PREVIEW " or "", snipeGiant(group.Giant) and "Giant " .. tostring(group.Giant) .. "% " or "", group.Mutation, fruit, tostring(group.Lowest), tostring(cap), group.Lowest > cap and " (above cap)" or ""))
                    if not preview and active() and settings.SnipeEnabled and group.Lowest <= cap then
                        local offers = marketCall("offers", "Fruit", "Points", fruit, group.Key, 1)
                        if type(offers) == "table" and offers.ok and type(offers.entries) == "table" then
                            table.sort(offers.entries, function(a, b) return (tonumber(a.Price) or math.huge) < (tonumber(b.Price) or math.huge) end)
                            for _, offer in ipairs(offers.entries) do
                                if not active() or not settings.SnipeEnabled or next(snipeLedger.Pending) then break end
                                if snipeQuoteAllowed(fruit, group, offer) then snipeBuy(fruit, group, offer) end
                            end
                        end
                    end
                end
                if answer.more == true then snipeStatus(fruit .. ": server returned a partial market snapshot; more may exist") end
            end)
            if not ok then snipeStatus("Scan error: " .. tostring(err));nextScan = os.clock() + 5 end
        elseif not settings.SnipeEnabled and not preview then
            snipeStatus("Off")
        elseif not settings.Enabled then
            snipeStatus("Paused by main automation switch")
        end
        task.wait(0.25)
    end
end)

local preferFruitListing = true
local function marketFruitTool()
    if not settings.FruitMarket then return nil end
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("Secured") == true and tool:GetAttribute("Locked") ~= true
                and not snipeProtected(tool) and not (settings.ProtectHunterFruit and isRareFruit(tool))
                and table.find(settings.MarketFruitNames, tool:GetAttribute("Fruit")) then return tool end
        end
    end
    return nil
end

task.spawn(function()
    setthreadidentity(8)
    while STATE.alive() do
        if active() and (settings.Market or settings.FruitMarket) and not state.FruitPhase and not state.HunterTeleporting then
            local ok, err = pcall(function()
                local bunnies = settings.Market and petTools(true) or {}
                local fruit = marketFruitTool()
                if #bunnies == 0 and not fruit then return end
                local mine = marketCall("mine")
                if type(mine) ~= "table" or not mine.ok or mine.pending then return end
                if #(mine.listings or {}) >= MarketConfig.MaxListings then
                    state.MarketStatus = "Market slots full; items kept in inventory"
                    return
                end
                if not active() then return end
                local useFruit = fruit ~= nil and (#bunnies == 0 or preferFruitListing)
                local tool = useFruit and fruit or bunnies[1]
                if not tool or not tool.Parent or tool:GetAttribute("Locked") == true then return end
                local name, handle, kind
                if useFruit then
                    name = tool:GetAttribute("Fruit")
                    if not settings.FruitMarket or tool:GetAttribute("Secured") ~= true or snipeProtected(tool)
                        or (settings.ProtectHunterFruit and isRareFruit(tool))
                        or not table.find(settings.MarketFruitNames, name) then return end
                    handle, kind = tool, "Fruit"
                else
                    if not settings.Market or tool:GetAttribute("PetSpecies") ~= "Bunny" then return end
                    name, handle, kind = "Bunny", tool:GetAttribute("PetId"), "Pet"
                end
                local answer = marketCall("sell", handle, kind, "Points", 10)
                if type(answer) == "table" then
                    state.MarketStatus = tostring(answer.code)
                    if answer.code == "Listed" then
                        if useFruit then state.FruitsListed += 1 else state.Listed += 1 end
                        preferFruitListing = not useFruit
                        status("Listed " .. name .. " for 10 Points")
                    else
                        status(name .. " listing: " .. tostring(answer.code))
                    end
                end
            end)
            if not ok then warn("[MossEggAuto] Market: " .. tostring(err)) end
        end
        task.wait(8)
    end
end)

local function securedFruitCount()
    local count = 0
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("Fruit") and tool:GetAttribute("Secured") == true then count += 1 end
        end
    end
    return count
end

local securedTools = setmetatable({}, {__mode = "k"})
local function updateSecuredFruitTools(initial)
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("Fruit") and tool:GetAttribute("Secured") == true and not securedTools[tool] then
                securedTools[tool] = true
                if not initial then
                    state.FruitSecured += 1
                    state.LastSecuredFruit = {Fruit = tool:GetAttribute("Fruit"), Mutation = tool:GetAttribute("Mutation"), At = os.clock()}
                    local attempt = state.HunterPickupAttempt
                    if settings.MutationHunter and isRareFruit(tool) and attempt and attempt.RunId == runId
                        and attempt.Fruit == tool:GetAttribute("Fruit") and attempt.Mutation == tool:GetAttribute("Mutation")
                        and os.clock() - attempt.At < 180 then state.HunterGoalSecured = state.LastSecuredFruit end
                    state.LastFruitOutcome = "Secured " .. tool:GetAttribute("Fruit")
                end
            end
        end
    end
end
local inventoryDeadline = os.clock() + 25
while STATE.alive() and player:GetAttribute("InventoryReady") ~= true and os.clock() < inventoryDeadline do task.wait(0.25) end
updateSecuredFruitTools(true)
task.spawn(function()
    while STATE.alive() do
        updateSecuredFruitTools(false)
        task.wait(0.2)
    end
end)

local function effectiveFruitZones()
    if settings.MutationHunter then
        local all = {}
        for index in ipairs(Trees.Zones) do table.insert(all, index) end
        return all
    end
    return table.clone(settings.FruitZones)
end

local function fruitAllowed(index)
    return active() and not settings.Puddles and Trees.Zones[index] ~= nil and (settings.MutationHunter or ((settings.FruitFarm or settings.FruitPriority) and table.find(settings.FruitZones, index) ~= nil))
end

local function fruitTargetAllowed(target, index)
    if settings.MutationHunter then return fruitAllowed(index) and isRareFruit(target) end
    return fruitAllowed(index) and (settings.FruitFarm or (settings.FruitPriority and isRareFruit(target)))
end

local zoneStreamPoints = {}
local function zoneStreamPoint(index)
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    local zone = zones and zones:FindFirstChild("Zone" .. index)
    if not zone then return nil end
    local ground = zone:FindFirstChild("Ground")
    if ground and ground:IsA("BasePart") then
        zoneStreamPoints[index] = Vector3.new(ground.Position.X, ground.Position.Y + ground.Size.Y / 2 + 3, ground.Position.Z)
    end
    if zoneStreamPoints[index] then return zoneStreamPoints[index] end
    local decor = zone:FindFirstChild("Decor")
    if decor and decor:IsA("Model") then
        local pivot = decor:GetPivot().Position
        if pivot.Magnitude > 1 then
            zoneStreamPoints[index] = Vector3.new(pivot.X, 3, pivot.Z)
            return zoneStreamPoints[index]
        end
    end
    -- Derive the regular zone spacing from loaded grounds; Zone 1 has a special entrance.
    local firstIndex, firstPosition
    for i = 2, #Trees.Zones do
        local other = zones:FindFirstChild("Zone" .. i)
        local base = other and other:FindFirstChild("Ground")
        if base and base:IsA("BasePart") then
            local point = Vector3.new(base.Position.X, base.Position.Y + base.Size.Y / 2 + 3, base.Position.Z)
            if firstPosition then
                zoneStreamPoints[index] = firstPosition + (point - firstPosition) * ((index - firstIndex) / (i - firstIndex))
                return zoneStreamPoints[index]
            end
            firstIndex, firstPosition = i, point
        end
    end
    return nil
end
for index in ipairs(Trees.Zones) do zoneStreamPoint(index) end
state.FruitZoneLoads = {}
local inspectHunterZone = function(_) end
task.spawn(function()
    setthreadidentity(8)
    local requestedReset = {}
    while STATE.alive() do
        if active() and not puddlesPriority() and (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter) then
            local scanZones = effectiveFruitZones()
            local resetNow = TreeModule:GetAttribute("CurtainOpenAt") or 0
            if settings.MutationHunter and state.HunterObservationReset ~= resetNow then
                state.HunterObservationReset = resetNow
                state.HunterZoneScans = {}
                state.HunterScanPasses = 0
                state.HunterScanStartedAt = os.clock()
            end
            if settings.MutationHunter and state.FruitPhase and state.FruitTarget then
                local targetZone = zoneByFruit[state.FruitTarget.Fruit]
                if targetZone then scanZones = {targetZone} end
            end
            local visited = 0
            for _, index in ipairs(scanZones) do
                if not fruitAllowed(index) then break end
                local point = zoneStreamPoint(index)
                if point then
                    state.FruitZoneLoading = Trees.Zones[index].Fruit
                    local ok = requestArea(point)
                    if not STATE.alive() then return end
                    local zones = workspace.Lobby:FindFirstChild("TreeZones")
                    local zone = zones and zones:FindFirstChild("Zone" .. index)
                    local ground = zone and zone:FindFirstChild("Ground")
                    local trees = zone and zone:FindFirstChild("Trees")
                    local loaded = ground ~= nil
                    state.FruitZoneLoads[index] = {Loaded = loaded, Trees = trees and #trees:GetChildren() or 0, At = os.clock(), Error = not ok and "Streaming request timed out" or nil}
                    if settings.MutationHunter and loaded then inspectHunterZone(index) end
                    local reset = TreeModule:GetAttribute("CurtainOpenAt") or 0
                    if loaded and fruitAllowed(index) and settings.FruitFarm and requestedReset[index] ~= reset then
                        requestedReset[index] = reset
                        state.FruitRunRequested = true
                    end
                end
                visited += 1
                local located = state.HunterLocatedTarget
                if settings.MutationHunter and located and located.Drop and located.Drop.Parent and not state.FruitPhase then break end
                task.wait(settings.MutationHunter and 0.04 or 0.15)
            end
            if settings.MutationHunter and visited == #Trees.Zones then
                state.HunterScanPasses += 1
                state.HunterScanCompletedAt = os.clock()
            end
        end
        state.FruitZoneLoading = nil
        task.wait(settings.MutationHunter and 0.4 or 2)
    end
end)

local function carryThreats()
    local threats = {}
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player and other.Character then
            local root = other.Character:FindFirstChild("HumanoidRootPart")
            local humanoid = other.Character:FindFirstChildOfClass("Humanoid")
            if root and humanoid and humanoid.Health > 0 then table.insert(threats, root.Position) end
        end
    end
    return threats
end

local function carryRouteScore(startPoint, endpoint, threats)
    local delta = Vector3.new(endpoint.X - startPoint.X, 0, endpoint.Z - startPoint.Z)
    local score = delta.Magnitude
    local radius = math.max(24, (Config.Bat.Range or 7) + (Config.Bat.HitLeeway or 6) + 10)
    for _, position in ipairs(threats) do
        local relative = Vector3.new(position.X - startPoint.X, 0, position.Z - startPoint.Z)
        local t = delta:Dot(delta) > 0 and math.clamp(relative:Dot(delta) / delta:Dot(delta), 0, 1) or 0
        local distance = (relative - delta * t).Magnitude
        if distance < radius then score += (radius - distance) * 25 end
        local endDistance = (Vector3.new(position.X, 0, position.Z) - Vector3.new(endpoint.X, 0, endpoint.Z)).Magnitude
        if endDistance < radius then score += (radius - endDistance) * 25 end
    end
    return score
end

local function bringFruitHome(plot, stillNeeded)
    local carried = player:GetAttribute("CarriedFruit")
    if carried == nil then return true end
    local curtain = workspace.Lobby:FindFirstChild("ForestCurtain")
    local _, _, root = characterParts()
    if not curtain or not root then return false end
    local center = curtain:GetPivot().Position
    center = Vector3.new(center.X, 0, center.Z)
    if center.Magnitude < 1 then return false end
    local outward = center.Unit
    local sideways = Vector3.new(-outward.Z, 0, outward.X)
    local before = state.FruitSecured
    local homeDepth = center.Magnitude - 18
    local carryingNeeded = function() return active() and player:GetAttribute("CarriedFruit") ~= nil end
    -- The last leg crosses the middle of the gate onto the lobby path.
    state.FruitReturnPoint = outward * homeDepth + Vector3.new(0,3,0)
    local extended = false
    while active() and carryingNeeded() do
        local _, _, current = characterParts()
        if not current then return false end
        local depth = math.max(homeDepth, current.Position:Dot(outward) - 90)
        local lateral = math.clamp((current.Position - center):Dot(sideways), -40, 40)
        local threats = carryThreats()
        local options = depth <= center.Magnitude + 30 and {0} or {lateral, -40, -22, 0, 22, 40}
        local bestPoint, bestScore
        for _, lane in ipairs(options) do
            local point = outward * depth + sideways * lane + Vector3.new(0, 3, 0)
            local score = carryRouteScore(current.Position, point, threats)
            if not bestScore or score < bestScore then bestPoint, bestScore = point, score end
        end
        local detouring = math.abs(bestPoint:Dot(sideways) - lateral) > 8
        status(depth == homeDepth and "Carrying fruit through the center exit" or detouring and "Avoiding players while returning fruit" or "Returning fruit to the lobby")
        if not walkTo(bestPoint, carryingNeeded) then
            if player:GetAttribute("CarriedFruit") ~= nil then return false end
            break
        end
        if depth == homeDepth then
            local deadline = os.clock() + 2
            while active() and carryingNeeded() and os.clock() < deadline do task.wait(0.05) end
            if carryingNeeded() then
                if extended then return false end
                extended = true
                homeDepth -= 16
                state.FruitReturnPoint = outward * homeDepth + Vector3.new(0,3,0)
            end
        end
    end
    if player:GetAttribute("CarriedFruit") ~= nil then return false end
    local deadline = os.clock() + 3
    repeat updateSecuredFruitTools(false);if state.FruitSecured > before then break end;task.wait(0.05) until os.clock() >= deadline
    if state.FruitSecured > before then
        state.LastFruitOutcome = "Secured " .. tostring(carried)
        status(state.LastFruitOutcome)
    else
        state.FruitLost = (state.FruitLost or 0) + 1
        state.LastFruitOutcome = "Delivery not confirmed for " .. tostring(carried)
        status(state.LastFruitOutcome)
        return false
    end
    return true
end

local function leavePlot(plot, stillNeeded)
    local _, _, root = characterParts()
    if not root then return false end
    if Zones.isInPen(plot, root.Position) then
        local pen = Zones.pen(plot)
        if not walkTo(penPoint(plot, pen.d1 + 4), stillNeeded) then return false end
        if not walkTo(penPoint(plot, pen.d1 - 10), stillNeeded) then return false end
    end
    if Zones.plotAt(root.Position) == plot then
        if not walkTo(penPoint(plot, 18), stillNeeded) then return false end
        if not walkTo(penPoint(plot, -18), stillNeeded) then return false end
    end
    return true
end

local function approachForest(plot, stillNeeded)
    if not leavePlot(plot, stillNeeded) then return false end
    local _, _, root = characterParts()
    local curtain = workspace.Lobby:FindFirstChild("ForestCurtain")
    if not root or not curtain then return false end
    local center = curtain:GetPivot().Position
    center = Vector3.new(center.X, 0, center.Z)
    if center.Magnitude < 1 then return false end
    local outward = center.Unit
    if root.Position:Dot(outward) < center.Magnitude + 8 then
        if not walkTo(center - outward * 12 + Vector3.new(0, 3, 0), stillNeeded) then return false end
        if not walkTo(center + outward * 16 + Vector3.new(0, 3, 0), stillNeeded) then return false end
    end
    return true
end

local function fruitAxe()
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and CollectionService:HasTag(tool, "EggGameAxe") then return tool end
        end
    end
    return nil
end

local dropRetries = setmetatable({}, {__mode = "k"})
local treeRetries = setmetatable({}, {__mode = "k"})
local function dropAvailable(drop, index)
    if not drop.Parent or not drop:IsA("Model") or not fruitTargetAllowed(drop, index) then return false end
    if not STATE.canChop(drop, index) then return false end
    local info = Trees.Zones[index]
    if not info or drop:GetAttribute("Fruit") ~= info.Fruit then return false end
    local owner = drop:GetAttribute("OnlyFor")
    if owner ~= nil and owner ~= player.UserId then return false end
    local retry = dropRetries[drop]
    if retry and retry.Uid == drop:GetAttribute("FruitUid") and os.clock() < retry.At then return false end
    local prompt = drop:FindFirstChildWhichIsA("ProximityPrompt", true)
    return prompt ~= nil and prompt.Enabled
end

local function fruitPriority(drop, position)
    local mutation = drop:GetAttribute("Mutation") or "Normal"
    local multiplier = Config.fruitPriceMultiplier(mutation)
    local fruit = Config.fruit(drop:GetAttribute("Fruit"))
    return {
        Drop = drop,
        Multiplier = multiplier,
        Price = tonumber(drop:GetAttribute("Price")) or (fruit and fruit.Price or 0) * multiplier,
        Distance = position and (drop:GetPivot().Position - position).Magnitude or 0,
        Uid = tostring(drop:GetAttribute("FruitUid") or drop.Name),
    }
end

local function higherFruitPriority(a, b)
    if a.Multiplier ~= b.Multiplier then return a.Multiplier > b.Multiplier end
    if a.Price ~= b.Price then return a.Price > b.Price end
    if a.Kind ~= b.Kind then return a.Kind == "Drop" end
    if a.Distance ~= b.Distance then return a.Distance < b.Distance end
    return a.Uid < b.Uid
end

local function treeAvailable(tree, index)
    return STATE.zoneStrength(index) and tree.Parent ~= nil and STATE.canChop(tree, index) and fruitTargetAllowed(tree, index) and tree:FindFirstChild("TrunkBase") ~= nil
        and (tree:GetAttribute("Health") or 0) > 0
        and TreeModule:GetAttribute("CurtainClosed") ~= true
        and os.clock() >= (treeRetries[tree] or 0)
end

local function targetAvailable(entry)
    if entry.Kind == "Drop" then return dropAvailable(entry.Drop, entry.Index) end
    return treeAvailable(entry.Drop, entry.Index)
end

local function availableFruitTargets(includeTrees, rareOnly)
    local _, _, root = characterParts()
    local ranked = {}
    local function add(target, index, kind)
        local entry = fruitPriority(target, root and root.Position)
        entry.Index, entry.Kind = index, kind
        table.insert(ranked, entry)
    end
    local folder = workspace:FindFirstChild("GroundFruits")
    if folder then
        for _, drop in ipairs(folder:GetChildren()) do
            local index = zoneByFruit[drop:GetAttribute("Fruit")]
            if dropAvailable(drop, index) and (not rareOnly or isRareFruit(drop)) then add(drop, index, "Drop") end
        end
    end
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    if zones and fruitAxe() then
        for _, index in ipairs(effectiveFruitZones()) do
            if not STATE.zoneStrength(index) then continue end
            local zone = zones:FindFirstChild("Zone" .. index)
            local trees = zone and zone:FindFirstChild("Trees")
            if trees then
                for _, tree in ipairs(trees:GetChildren()) do
                    if treeAvailable(tree, index) and (not rareOnly or isRareFruit(tree))
                        and (includeTrees or ((settings.FruitPriority or settings.MutationHunter) and isRareFruit(tree))) then add(tree, index, "Tree") end
                end
            end
        end
    end
    table.sort(ranked, higherFruitPriority)
    return ranked
end

inspectHunterZone = function(index)
    local zones = workspace.Lobby:FindFirstChild("TreeZones")
    local zone = zones and zones:FindFirstChild("Zone" .. index)
    if not zone or not zone:FindFirstChild("Ground") then return end
    local seen = {}
    local reachable
    local _, _, root = characterParts()
    local function observe(target, kind)
        if not isRareFruit(target) then return end
        local ready, reason
        if kind == "Drop" then
            ready = dropAvailable(target, index)
            local owner = target:GetAttribute("OnlyFor")
            reason = owner ~= nil and owner ~= player.UserId and "reserved for another player" or "pickup currently unavailable"
        else
            ready = fruitAxe() ~= nil and treeAvailable(target, index)
            reason = not STATE.zoneStrength(index) and "needs more strength to chop" or "tree currently unavailable"
        end
        local entry = fruitPriority(target, root and root.Position)
        entry.Index, entry.Kind = index, kind
        entry.Fruit, entry.Mutation = target:GetAttribute("Fruit"), target:GetAttribute("Mutation")
        entry.Availability = ready and "collectable" or reason
        table.insert(seen, entry)
        if ready and (not reachable or higherFruitPriority(entry, reachable)) then reachable = entry end
    end
    local drops = workspace:FindFirstChild("GroundFruits")
    if drops then
        for _, drop in ipairs(drops:GetChildren()) do
            if drop:IsA("Model") and zoneByFruit[drop:GetAttribute("Fruit")] == index then observe(drop, "Drop") end
        end
    end
    local trees = STATE.zoneStrength(index) and zone:FindFirstChild("Trees")
    if trees then
        for _, tree in ipairs(trees:GetChildren()) do
            if tree:IsA("Model") and (tree:GetAttribute("Health") or 0) > 0 then observe(tree, "Tree") end
        end
    end
    state.HunterZoneScans[index] = {At = os.clock(), Reset = TreeModule:GetAttribute("CurtainOpenAt") or 0, Seen = seen}
    local located = state.HunterLocatedTarget
    if located and located.Index == index then located = nil end
    if reachable and (not located or not targetAvailable(located) or higherFruitPriority(reachable, located)) then located = reachable end
    state.HunterLocatedTarget = located
end

local function hunterCurrentTarget()
    local target = availableFruitTargets(false, true)[1]
    local located = state.HunterLocatedTarget
    if located and not targetAvailable(located) then state.HunterLocatedTarget = nil;located = nil end
    if located and (not target or higherFruitPriority(located, target)) then return located end
    return target
end

local function hunterScanSummary()
    local covered, seenCount, best = 0, 0, nil
    local reset = TreeModule:GetAttribute("CurtainOpenAt") or 0
    for index in ipairs(Trees.Zones) do
        local observation = state.HunterZoneScans[index]
        if observation and observation.Reset == reset and observation.At >= state.HunterScanStartedAt and os.clock() - observation.At < 45 then
            covered += 1
            for _, entry in ipairs(observation.Seen) do
                seenCount += 1
                if not best or higherFruitPriority(entry, best) then best = entry end
            end
        end
    end
    return covered, seenCount, best
end

local nextRareScan = 0
local cachedRareTarget
urgentFruitAvailable = function(current)
    if puddlesPriority() then return false end
    if not active() or (not settings.FruitPriority and not settings.MutationHunter)
        or #effectiveFruitZones() == 0 or TreeModule:GetAttribute("CurtainClosed") == true
        or securedFruitCount() >= Config.InventoryMax.Fruits then return false end
    if state.FruitResetWait and workspace:GetServerTimeNow() < state.FruitResetWait then return false end
    if os.clock() >= nextRareScan then
        nextRareScan = os.clock() + 0.25
        cachedRareTarget = availableFruitTargets(false, true)[1]
    end
    if not cachedRareTarget or not targetAvailable(cachedRareTarget) then return false end
    if not current then return true end
    if cachedRareTarget.Drop == current then return false end
    local priority = fruitPriority(current)
    return cachedRareTarget.Multiplier > priority.Multiplier
        or (cachedRareTarget.Multiplier == priority.Multiplier and cachedRareTarget.Price > priority.Price)
end

local function collectFruitDrop(plot, drop, index, fromChop)
    local uid = drop:GetAttribute("FruitUid")
    local fruit, mutation = drop:GetAttribute("Fruit"), drop:GetAttribute("Mutation")
    local function carrying() return player:GetAttribute("CarriedFruit") ~= nil end
    local function pending()
        return not settings.Puddles and not carrying() and drop.Parent ~= nil
            and drop:GetAttribute("FruitUid") == uid and fruitTargetAllowed(drop,index) and STATE.canChop(drop,index)
    end
    local function deliver()
        state.LastFruitPickup = {Fruit = fruit, Mutation = mutation, At = workspace:GetServerTimeNow()}
        return bringFruitHome(plot, carrying)
    end
    if carrying() then return deliver() end
    if not pending() or securedFruitCount() >= Config.InventoryMax.Fruits then return false end
    -- A freshly felled tree is already on the forest side of the entrance.
    if not fromChop and not approachForest(plot, pending) then
        dropRetries[drop] = {Uid = uid, At = os.clock() + 4}
        return false
    end
    local _, humanoid = characterParts()
    if not humanoid then return false end
    humanoid:UnequipTools()
    status("Picking up " .. (mutation or "Normal") .. " " .. Trees.Zones[index].Fruit)
    local function pickupNeeded()
        return pending() and dropAvailable(drop,index) and (fromChop or not urgentFruitAvailable(drop))
    end
    for attempt = 1, 3 do
        if carrying() then return deliver() end
        if not pending() then return false end
        if not fromChop and urgentFruitAvailable(drop) then return false end
        local prompt = drop:FindFirstChildWhichIsA("ProximityPrompt",true)
        if prompt and prompt.Enabled and pickupNeeded() then
            local holder = prompt.Parent
            local position = drop:GetPivot().Position
            if typeof(holder) == "Instance" then
                if holder:IsA("Attachment") then position = holder.WorldPosition
                elseif holder:IsA("BasePart") then position = holder.Position end
            end
            local _, _, root = characterParts()
            local target = root and Vector3.new(position.X, root.Position.Y, position.Z) or position
            if walkTo(target, pickupNeeded) and pickupNeeded() and prompt.Parent and prompt.Enabled then
                if settings.MutationHunter then
                    state.HunterPickupAttempt = {RunId = runId, Fruit = fruit, Mutation = mutation, At = os.clock()}
                end
                fireproximityprompt(prompt)
                local untilAt = os.clock() + 1.5
                while not carrying() and active() and os.clock() < untilAt do task.wait(0.05) end
                if carrying() then return deliver() end
            end
        end
        if not carrying() and not pending() then return false end
        task.wait(0.15)
    end
    if carrying() then return deliver() end
    dropRetries[drop] = {Uid = uid, At = os.clock() + (fromChop and 0.35 or 4)}
    return false
end

function STATE.collectAfterChop(plot, index, origin, id, before)
    local deadline = os.clock() + (Trees.FallSeconds or 0) + 8
    status("Waiting for " .. Trees.Zones[index].Fruit .. " from Zone " .. index)
    while fruitAllowed(index) and TreeModule:GetAttribute("CurtainClosed") ~= true and os.clock() < deadline do
        if player:GetAttribute("CarriedFruit") ~= nil then
            return bringFruitHome(plot, function() return fruitAllowed(index) end)
        end
        if securedFruitCount() >= Config.InventoryMax.Fruits then return false end
        local folder = workspace:FindFirstChild("GroundFruits")
        local best, nearest, excluded = nil, 40, false
        if folder then
            for _, drop in ipairs(folder:GetChildren()) do
                if before[drop] == (drop:GetAttribute("FruitUid") or false) or not drop:IsA("Model") then continue end
                local source = drop:GetAttribute("TreeId") or drop:GetAttribute("SourceTreeId")
                local linked = id ~= nil and source ~= nil
                if linked and tostring(source) ~= tostring(id) then continue end
                if not dropAvailable(drop, index) then
                    if linked and drop:GetAttribute("Fruit") == Trees.Zones[index].Fruit
                        and drop:GetAttribute("Mutation") ~= nil and not STATE.canChop(drop, index) then
                        excluded = true
                    end
                    continue
                end
                if linked then best = drop; break end
                local p = drop:GetPivot().Position
                local distance = Vector3.new(p.X - origin.X, 0, p.Z - origin.Z).Magnitude
                if distance < nearest then best, nearest = drop, distance end
            end
        end
        if excluded and not best then return true end
        if best then
            state.FruitTarget = {Fruit = best:GetAttribute("Fruit"), Mutation = best:GetAttribute("Mutation"), Kind = "Drop"}
            if collectFruitDrop(plot, best, index, true) then return true end
            if player:GetAttribute("CarriedFruit") ~= nil then return false end
        end
        task.wait(0.08)
    end
    status("No confirmed fruit pickup in Zone " .. index)
    return false
end

local function chopFruitTree(plot, tree, index)
    local stillNeeded = function() return STATE.zoneStrength(index) and STATE.canChop(tree, index) and fruitTargetAllowed(tree, index) end
    local chopNeeded = function() return treeAvailable(tree, index) and not urgentFruitAvailable(tree) end
    if not treeAvailable(tree, index) then return true end
    if not bringFruitHome(plot, stillNeeded) then return false end
    local _, humanoid, root = characterParts()
    if not humanoid or not root then return false end
    local axe = fruitAxe()
    if not axe then
        status("No axe found; resuming Bunny cycle")
        return false
    end
    if not approachForest(plot, chopNeeded) then
        if not urgentFruitAvailable(tree) then treeRetries[tree] = os.clock() + 12 end
        return true
    end
    humanoid:EquipTool(axe)
    status("Chopping " .. (tree:GetAttribute("Mutation") or "Normal") .. " " .. Trees.Zones[index].Fruit)
    local base = tree:FindFirstChild("TrunkBase")
    if not base then return true end
    local delta = Vector3.new(root.Position.X - base.Position.X, 0, root.Position.Z - base.Position.Z)
    if delta.Magnitude < 0.1 then delta = Vector3.new(1, 0, 0) end
    local target = base.Position + delta.Unit * math.min(7, Trees.Reach - 3)
    target = Vector3.new(target.X, base.Position.Y - base.Size.Y / 2 + 3, target.Z)
    if walkTo(target, chopNeeded) then
        local before, swung = {}, false
        local origin, id = base.Position, tree:GetAttribute("TreeId")
        local folder = workspace:FindFirstChild("GroundFruits")
        if folder then
            for _, drop in ipairs(folder:GetChildren()) do before[drop] = drop:GetAttribute("FruitUid") or false end
        end
        local deadline = os.clock() + 45
        while chopNeeded() and tree:GetAttribute("TreeId") == id and os.clock() < deadline do
            if (root.Position - base.Position).Magnitude > Trees.Reach + 3 then break end
            if not STATE.zoneStrength(index) then return true end
            eggGame.Remotes.TreeChop:FireServer(tree)
            swung = true
            task.wait(Trees.HitCooldown + 0.05)
        end
        if swung and (not tree.Parent or (tree:GetAttribute("Health") or 0) <= 0 or (id ~= nil and tree:GetAttribute("TreeId") ~= id)) then
            state.TreesChopped += 1
            state.TrainResetUsed = false
            return STATE.collectAfterChop(plot, index, origin, id, before)
        end
    end
    if tree.Parent and not urgentFruitAvailable(tree) then treeRetries[tree] = os.clock() + 12 end
    return true
end

local puddles = {Goal = 0, LastMessage = "", NextScan = 0, NextAction = 0, Retries = setmetatable({}, {__mode = "k"})}
do
    local shared = game.ReplicatedStorage:FindFirstChild("Shared")
    local module = shared and shared:FindFirstChild("Snowman")
    local ok, value = pcall(function() return module and require(module) end)
    if ok and type(value) == "table" then puddles.Config = value end
end
function puddles.current()
    if not active() or not settings.Puddles then return {Kind = "Off"} end
    local shared = game.ReplicatedStorage
    local ends = shared:GetAttribute("SnowmanEnds") or (puddles.Config and puddles.Config.Ends)
    if shared:GetAttribute("SnowmanOpen") == false or (type(ends) == "number" and workspace:GetServerTimeNow() >= ends)
        or (player:GetAttribute("TutorialStep") and player:GetAttribute("TutorialStep") ~= 0) then return {Kind = "Waiting"} end
    return {Kind = "Farm", Snow = player:GetAttribute("Snow") or 0}
end
puddlesPriority = function() return settings.Puddles == true end
function puddles.message(text)
    state.PuddlesStatus = text
    if puddles.LastMessage ~= text then
        puddles.LastMessage = text
        if puddlesConsole then pcall(function() puddlesConsole:Append(text) end) end
    end
end

function puddles.snowKind(tree, base)
    local flag = tree:GetAttribute("Snowy")
    local tag = tostring(flag):lower()
    if tag == "glow" or tag == "glowing" then return "Glow" end
    if flag == true or tag == "snow" or tag == "snowy" or tag == "true" or tag == "1"
        or tree:GetAttribute("HasSnow") == true or tree:GetAttribute("SnowCovered") == true then return "Snow" end
    if flag == false or tag == "none" or tag == "false" or tag == "0" then return nil end
    -- Look for visible snow on the tree itself, never on the ground or adjacent scenery.
    local caps, leaves = {}, {}
    for _, part in ipairs(tree:GetDescendants()) do
        if part ~= base and part:IsA("BasePart") and part.Transparency < 0.65
            and part.LocalTransparencyModifier < 0.65 and part.Position.Y > base.Position.Y then
            local name = part.Name:lower()
            if part.Material == Enum.Material.Snow or name:find("snow", 1, true)
                or (part.Parent ~= tree and part.Parent.Name:lower():find("snow", 1, true)) then return "Snow" end
            local c, size = part.Color, part.Size
            local low, high = math.min(c.R,c.G,c.B), math.max(c.R,c.G,c.B)
            if low >= 0.8 and high - low <= 0.15 and size.Y <= math.min(size.X,size.Z)
                and not name:find("fruit", 1, true) then
                table.insert(caps, part)
            elseif c.G > c.R * 1.12 and c.G > c.B * 1.06 then
                table.insert(leaves, part)
            end
        end
    end
    for _, cap in ipairs(caps) do
        for _, leaf in ipairs(leaves) do
            local d = cap.Position - leaf.Position
            local gap = d.Y - (cap.Size.Y + leaf.Size.Y) * 0.5
            if d.Y > 0 and gap >= -cap.Size.Y and gap <= 0.65
                and math.abs(d.X) <= leaf.Size.X * 0.5 and math.abs(d.Z) <= leaf.Size.Z * 0.5
                and cap.Size.X * cap.Size.Z >= leaf.Size.X * leaf.Size.Z * 0.3 then return "Cap" end
        end
    end
end

function puddles.treeAvailable(tree, index, id)
    if not tree or not tree.Parent or not Trees.Zones[index] then return false end
    local base = tree:FindFirstChild("TrunkBase")
    if not base or not base:IsA("BasePart") or (id and tree:GetAttribute("TreeId") ~= id) then return false end
    if (tree:GetAttribute("Health") or 0) <= 0 then return false end
    local kind = puddles.snowKind(tree, base)
    if not kind then return false end
    if TreeModule:GetAttribute("CurtainClosed") == true then return false, "forest closed" end
    if not STATE.zoneStrength(index) then return false, "needs more strength" end
    if settings.PuddlesFilters and not STATE.canChop(tree, index) then return false, "zone filter" end
    if os.clock() < (puddles.Retries[tree] or 0) then return false, "retry pending" end
    return true, kind
end

function puddles.findTree(loadedOnly)
    puddles.Scan = "Waiting for character or tree zones"
    local _, humanoid, root = characterParts()
    if not root or not humanoid then return nil end
    local zones = workspace:FindFirstChild("Lobby") and workspace.Lobby:FindFirstChild("TreeZones")
    if not zones then return nil end
    local reason
    local scanned, eligible = 0, 0
    for index = #Trees.Zones, 1, -1 do
        if puddles.current().Kind ~= "Farm" or state.HunterTeleporting then return nil end
        if not STATE.zoneStrength(index) then continue end
        eligible += 1
        local zone = zones:FindFirstChild("Zone" .. index)
        local folder = zone and zone:FindFirstChild("Trees")
        if not loadedOnly and workspace.StreamingEnabled and (not folder or not zone:FindFirstChild("Ground") or #folder:GetChildren() == 0) then
            local point = zoneStreamPoint(index)
            if point then
                puddles.message("Checking Zone " .. index .. " for snow")
                requestArea(point)
                task.wait(0.1)
                if puddles.current().Kind ~= "Farm" or state.HunterTeleporting then return nil end
                zone = zones:FindFirstChild("Zone" .. index)
                folder = zone and zone:FindFirstChild("Trees")
            end
        end
        if folder and STATE.zoneStrength(index) then
            local best
            for _, tree in ipairs(folder:GetChildren()) do
                if not tree:IsA("Model") then continue end
                scanned += 1
                local ready, kind = puddles.treeAvailable(tree, index)
                if kind and not ready then reason = "Zone " .. index .. " | " .. kind end
                if ready then
                    local rates = puddles.Config and puddles.Config.Trees or {}
                    local reward = (kind == "Glow" and rates.GlowSnow or rates.Snow) or 1
                    local distance = (tree.TrunkBase.Position - root.Position).Magnitude
                    local score = (distance / math.max(humanoid.WalkSpeed, 1) + Trees.HitCooldown) / math.max(reward, 1)
                    if not best or score < best.Score then best = {Tree = tree, Index = index, Id = tree:GetAttribute("TreeId"), Score = score, Reward = reward, Kind = kind} end
                end
            end
            if best then return best end
        end
    end
    puddles.Scan = eligible == 0 and "No zones available at current Force"
        or reason or ("Scanned " .. scanned .. " trees | No live snow trees found")
    return nil
end

function puddles.chop(plot, entry)
    local tree, index, id = entry.Tree, entry.Index, entry.Id
    local needed = function() return puddles.current().Kind == "Farm" and puddles.treeAvailable(tree, index, id) and not state.HunterTeleporting end
    local _, humanoid, root = characterParts()
    local axe = fruitAxe()
    if not root or not humanoid or not axe then puddles.message("Waiting for a living character and axe");return false end
    local function retry(reason)
        puddles.Retries[tree] = os.clock() + 6
        puddles.message("Zone " .. index .. " | " .. reason)
        return true
    end
    local entrance = workspace.Lobby:FindFirstChild("ForestCurtain")
    local route = entrance and approachForest or leavePlot
    if not route(plot, needed) then return retry("Cannot reach forest") end
    local base = tree:FindFirstChild("TrunkBase")
    if not base then return true end
    local delta = Vector3.new(root.Position.X - base.Position.X, 0, root.Position.Z - base.Position.Z)
    if delta.Magnitude < 0.1 then delta = Vector3.new(1, 0, 0) end
    local spot = base.Position + delta.Unit * math.min(7, Trees.Reach - 3)
    spot = Vector3.new(spot.X, base.Position.Y - base.Size.Y / 2 + 3, spot.Z)
    humanoid:EquipTool(axe)
    puddles.message("Chopping " .. (tree:GetAttribute("Snowy") == "Glow" and "glowing " or "") .. "snow tree in Zone " .. index)
    status("Puddles: farming snow in Zone " .. index)
    if not walkTo(spot, needed) then return retry("Path blocked") end
    if not needed() then return true end
    if (root.Position - base.Position).Magnitude > Trees.Reach then
        local closer = spot - delta.Unit * 3
        if not walkTo(closer, needed) then return retry("Out of axe range") end
    end
    local health = tree:GetAttribute("Health")
    local lastHit = os.clock()
    local swung = false
    local before = player:GetAttribute("Snow") or 0
    local deadline = os.clock() + 30
    while needed() and os.clock() < deadline do
        if (root.Position - base.Position).Magnitude > Trees.Reach + 3 then return retry("Out of axe range") end
        local nowHealth = tree:GetAttribute("Health")
        if nowHealth < health then health, lastHit = nowHealth, os.clock() end
        if os.clock() - lastHit > math.max(5, Trees.HitCooldown * 4) then return retry("No damage detected") end
        if axe.Parent ~= player.Character then humanoid:EquipTool(axe) end
        if not STATE.zoneStrength(index) then return true end
        eggGame.Remotes.TreeChop:FireServer(tree)
        swung = true
        task.wait(Trees.HitCooldown + 0.05)
    end
    if swung and (not tree.Parent or (tree:GetAttribute("Health") or 0) <= 0 or (id ~= nil and tree:GetAttribute("TreeId") ~= id)) then
        state.TrainResetUsed = false
    end
    state.PuddlesLastChop = {Zone = index, TreeId = id, SnowBefore = before, SnowAfter = player:GetAttribute("Snow"), At = workspace:GetServerTimeNow()}
    if needed() then puddles.Retries[tree] = os.clock() + 10 end
    return true
end
function puddles.step(plot)
    local plan = puddles.current()
    if plan.Kind ~= "Farm" then return false end
    if state.HunterTeleporting then return true end
    state.PuddlesPhase = true
    local ok, consumed = pcall(function()

        if os.clock() < puddles.NextScan then return false end
        local target = puddles.findTree()
        if target then return puddles.chop(plot, target) end
        puddles.NextScan = os.clock() + 1
        puddles.message("Snow " .. plan.Snow .. " | " .. puddles.Scan)
        return false
    end)
    state.PuddlesPhase = false
    if not ok then puddles.NextScan = os.clock() + 3;puddles.message("Event retry: " .. tostring(consumed));return false end
    return consumed
end
state.Puddles = puddles
task.spawn(function()
    while STATE.alive() do
        local plan = puddles.current()
        state.PuddlesProgress = plan
        if not state.PuddlesPhase then
            if plan.Kind == "Off" then puddles.message("Chop only mode is off")
            elseif plan.Kind == "Waiting" then puddles.message("Waiting for event or tutorial completion")
            end
        end
        task.wait(1)
    end
end)

local function farmFruitPass(plot, dropsOnly)
    while active() and not settings.Puddles and (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter) and TreeModule:GetAttribute("CurtainClosed") ~= true do
        if settings.MutationHunter and state.HunterGoalSecured then break end
        if securedFruitCount() >= Config.InventoryMax.Fruits then
            status("Fruit bag full; resuming Bunny cycle")
            return
        end
        local entry = availableFruitTargets(not dropsOnly, settings.MutationHunter)[1]
        if not entry then break end
        local closesAt = TreeModule:GetAttribute("CurtainNextClose")
        local _, humanoid, root = characterParts()
        local curtain = workspace.Lobby:FindFirstChild("ForestCurtain")
        if type(closesAt) == "number" and root and humanoid and curtain then
            local target = entry.Drop:GetPivot().Position
            local home = curtain:GetPivot().Position
            home = Vector3.new(home.X, 3, target.Z)
            local speed = math.max(8, humanoid.WalkSpeed * 0.5)
            local chopSeconds = entry.Kind == "Tree" and math.min(30, Trees.recommendedForce(entry.Index) / math.max(1, player:GetAttribute("Force") or 0) * 30) or 0
            local neededSeconds = ((target - root.Position).Magnitude + (target - home).Magnitude) / speed + chopSeconds + 12
            if closesAt - workspace:GetServerTimeNow() < neededSeconds then
                state.FruitResetWait = closesAt
                status("Waiting for tree reset before a long fruit trip; Bunny cycle continues")
                return
            end
        end
        state.FruitTarget = {Fruit = entry.Drop:GetAttribute("Fruit"), Mutation = entry.Drop:GetAttribute("Mutation"), Kind = entry.Kind}
        if entry.Kind == "Drop" then collectFruitDrop(plot, entry.Drop, entry.Index)
        elseif not chopFruitTree(plot, entry.Drop, entry.Index) then break end
        task.wait(0.1)
    end
    state.FruitTarget = nil
    status("Fruit run finished; resuming Moss Egg and Bunny cycle")
end

-- Recheck on the way home and while moving to the training pad.
function STATE.farmTarget()
    if settings.Puddles then
        return puddles.current().Kind == "Farm" and fruitAxe() and puddles.findTree(true)
    end
    if not (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter)
        or TreeModule:GetAttribute("CurtainClosed") == true
        or securedFruitCount() >= Config.InventoryMax.Fruits
        or (state.FruitResetWait and workspace:GetServerTimeNow() < state.FruitResetWait) then return nil end
    for _, entry in ipairs(availableFruitTargets(true, settings.MutationHunter)) do
        if entry.Kind == "Tree" then return entry end
    end
    return nil
end

function STATE.trainingIdle(plot)
    if not active() or not settings.AutoTrain or not STATE.ownsBase(plot)
        or state.HunterTeleporting or player:GetAttribute("CarriedFruit") ~= nil then return false end
    if os.clock() >= (state.NextTrainCheck or 0) then
        state.TrainBlocked = not not STATE.farmTarget()
        state.NextTrainCheck = os.clock() + 0.25
    end
    return not state.TrainBlocked
end

function STATE.trainReady()
    local character, humanoid, root = characterParts()
    if not character or character == state.TrainOldCharacter or not character:IsDescendantOf(workspace)
        or not humanoid or humanoid.Health <= 0 or not root or root.Parent ~= character
        or root.Anchored or not tonumber(player:GetAttribute("Force") or "") then
        state.TrainReadyRoot = nil
        STATE.trainMessage("Waiting for a live character")
        return false
    end
    if state.TrainReadyRoot ~= root then
        state.TrainReadyRoot, state.TrainReadyAt = root, os.clock() + 1
        STATE.trainMessage("Waiting for spawn to finish")
        return false
    end
    if os.clock() < state.TrainReadyAt then return false end
    state.TrainOldCharacter = nil
    return true
end

function STATE.trainOrChop(plot)
    if not STATE.ownsBase(plot) or state.HunterTeleporting or not STATE.trainReady() then return end
    if settings.MutationHunter and state.HunterGoalSecured and not settings.Puddles then
        return
    end
    local target = STATE.farmTarget()
    if settings.Puddles then
        if target then puddles.NextScan = 0 end
        if puddles.step(plot) or target then
            state.TrainLast = nil
            STATE.trainMessage("Prioritizing snowy trees")
            return
        end
    elseif target then
        state.TrainLast = nil
        STATE.trainMessage("Collecting fruit and chopping in Zone " .. target.Index)
        state.FruitPhase = true
        farmFruitPass(plot, false)
        state.FruitPhase = false
        return
    end
    state.NextTrainCheck = 0
    if not STATE.trainingIdle(plot) or not STATE.trainReady() then return end
    local character, humanoid, root = characterParts()
    if settings.TrainGoal > 0 and tonumber(player:GetAttribute("Force")) >= settings.TrainGoal then
        STATE.trainStep(plot)
        return
    end
    if not state.TrainResetUsed then
        if player:GetAttribute("CarriedGift") ~= nil then
            STATE.trainMessage("Waiting for carried gift to be delivered")
            return
        end
        -- Latch before requesting death. Only a completed chop rearms this reset.
        state.TrainResetUsed, state.TrainOldCharacter = true, character
        state.TrainReadyRoot = nil
        STATE.resetTraining()
        STATE.trainMessage("No eligible trees. Resetting once before training")
        humanoid.Health = 0
        return
    end
    if Zones.plotAt(root.Position) ~= plot then
        state.TrainLast = nil
        STATE.trainMessage("No eligible trees. Returning to your base.")
        if not enterPlot(plot, function() return STATE.trainingIdle(plot) end) then return end
    end
    state.NextTrainCheck = 0
    if STATE.trainingIdle(plot) then STATE.trainStep(plot) end
end

local lastFruitReset
local nextFruitFallback = 0
local function fruitRunDue()
    if settings.MutationHunter then return false end
    if (not settings.FruitFarm and not settings.FruitPriority) or #settings.FruitZones == 0 then return false end
    if state.FruitResetWait then
        if workspace:GetServerTimeNow() < state.FruitResetWait then return false end
        state.FruitResetWait = nil
    end
    if TreeModule:GetAttribute("CurtainClosed") == true then return false end
    if not settings.FruitFarm then
        state.FruitDropOnly = true
        return urgentFruitAvailable()
    end
    local reset = TreeModule:GetAttribute("CurtainOpenAt")
    local scheduled = state.FruitRunRequested or (reset ~= nil and reset ~= lastFruitReset)
        or (reset == nil and workspace:GetServerTimeNow() >= nextFruitFallback)
    state.FruitDropOnly = not scheduled
    if scheduled or urgentFruitAvailable() then return true end
    if securedFruitCount() < Config.InventoryMax.Fruits then
        for _, entry in ipairs(availableFruitTargets(false, false)) do if entry.Kind == "Drop" then return true end end
    end
    return false
end

task.spawn(function()
    setthreadidentity(8)
    local previousMessage
    while STATE.alive() do
        local ok, err = pcall(function()
            local message
            if not settings.Enabled then message = "Paused: turn on Run All Automation in Egg cycle."
            elseif settings.MutationHunter then message = state.HunterStatus
            elseif not settings.FruitFarm and not settings.FruitPriority then message = "Fruit collection is off."
            elseif #settings.FruitZones == 0 then message = "Choose zones in Zones And Fruits To Farm."
            elseif securedFruitCount() >= Config.InventoryMax.Fruits then message = "Fruit bag is full."
            elseif state.FruitResetWait and workspace:GetServerTimeNow() < state.FruitResetWait then message = "Waiting for tree reset: not enough time for a safe round trip. Bunny cycle continues."
            elseif state.FruitPhase then message = state.Status
            else
                local selected = {}
                local unloaded = {}
                local treeCount = 0
                for _, index in ipairs(settings.FruitZones) do
                    table.insert(selected, Trees.Zones[index].Fruit)
                    local load = state.FruitZoneLoads[index]
                    if workspace.StreamingEnabled and (not load or not load.Loaded) then table.insert(unloaded, Trees.Zones[index].Fruit) end
                    treeCount += load and load.Trees or 0
                end
                local target = availableFruitTargets(false, false)[1]
                if target then message = "Available: " .. (target.Drop:GetAttribute("Mutation") or "Normal") .. " " .. target.Drop:GetAttribute("Fruit")
                elseif #unloaded > 0 then message = "Loading distant zones: " .. table.concat(unloaded, ", ")
                else message = "Watching " .. table.concat(selected, ", ") .. ": " .. (settings.FruitFarm and "waiting for matching drops." or "waiting for rare mutations.") .. " Loaded trees: " .. treeCount end
            end
            state.FruitWatchStatus = message
            if message ~= previousMessage then
                previousMessage = message
                if fruitConsole then fruitConsole:Append(message) end
            end
        end)
        if not ok then warn("[MossEggAuto] Fruit status: " .. tostring(err)) end
        task.wait(1)
    end
end)

local function collect(plot, stopAt)
    local function canCollect()
        return settings.Collect and not settings.AutoTrain and active() and not eggBagFull()
            and not urgentFruitAvailable()
            and (not stopAt or workspace:GetServerTimeNow() + 0.4 < stopAt)
    end
    if not canCollect() then return false end
    if not enterPlot(plot, canCollect) then return false end
    local incubators = plot:FindFirstChild("Incubators")
    if not incubators then return false end
    for _, incubator in ipairs(incubators:GetChildren()) do
        if incubator:GetAttribute("OwnerUserId") == player.UserId
            and incubator:GetAttribute("Locked") ~= true
            and incubator:GetAttribute("EggInside") == true
            and type(incubator:GetAttribute("EggTier")) == "string"
            and (incubator:GetAttribute("EggMutation") or "Normal") == "Normal"
            and (incubator:GetAttribute("EggGiant") or 0) == 0 then
            local prompt = incubator:FindFirstChild("EggPrompt", true)
            local nest = incubator:FindFirstChild("Nest")
            local _, humanoid, root = characterParts()
            if not prompt or not nest or not humanoid or not root then return false end
            humanoid:UnequipTools()
            status(stopAt and "Stocking Moss Eggs while pen grows" or "Taking Moss Egg from incubator")
            if Zones.isInPen(plot, root.Position) then
                local pen = Zones.pen(plot)
                if not walkTo(penPoint(plot, pen.d1 + 4), canCollect) then return false end
                if not walkTo(penPoint(plot, pen.d1 - 10), canCollect) then return false end
            end
            if (root.Position - nest.Position).Magnitude > prompt.MaxActivationDistance - 2 then
                local offset = Vector3.new(root.Position.X - nest.Position.X, 0, root.Position.Z - nest.Position.Z)
                if offset.Magnitude < 0.1 then offset = Vector3.new(1, 0, 0) end
                local target = nest.Position + offset.Unit * 6
                if not walkTo(Vector3.new(target.X, root.Position.Y, target.Z), canCollect) then return false end
            end
            -- The prompt's native hold already allows movement/replication to settle.
            RunService.Heartbeat:Wait()
            if not canCollect() or not prompt.Enabled then return false end
            local expectedTier = incubator:GetAttribute("EggTier")
            local before = eggIds()
            prompt:InputHoldBegin()
            local pickupStarted = os.clock()
            local holdUntil = pickupStarted + prompt.HoldDuration + 0.15
            while canCollect() and os.clock() < holdUntil do RunService.Heartbeat:Wait() end
            prompt:InputHoldEnd()
            local deadline = os.clock() + prompt.HoldDuration + 3
            while active() and os.clock() < deadline do
                for _, container in ipairs({player.Backpack, player.Character}) do
                    for _, tool in ipairs(container:GetChildren()) do
                        local id = tool:GetAttribute("EggId")
                        if tool:IsA("Tool") and type(id) == "string" and not before[id] and tool:GetAttribute("Locked") ~= true
                            and tool:GetAttribute("EggTier") == expectedTier and (tool:GetAttribute("EggMutation") or "Normal") == "Normal"
                            and (tool:GetAttribute("EggGiant") or 0) == 0 then
                            managedEggs[id] = {Tier = expectedTier, Mutation = "Normal", Giant = 0}
                            saveManagedEggs()
                            state.Collected += 1
                            if stopAt then state.CollectedWhileGrowing += 1 end
                            state.LastCollection = {Id = id, Tier = expectedTier, At = workspace:GetServerTimeNow(), GrowingBatchReadyAt = stopAt, PickupSeconds = os.clock() - pickupStarted}
                            status(stopAt and "Stocked an extra normal egg during growth" or "Collected normal " .. expectedTier .. " egg")
                            return true
                        end
                    end
                end
                RunService.Heartbeat:Wait()
            end
            status("Incubator did not release the egg; retrying")
        end
    end
    return false
end

local function place(plot)
    if not settings.Place or urgentFruitAvailable() then return false end
    local tool = mossTool()
    if not tool then return false end
    local _, humanoid, root = characterParts()
    if not humanoid or not root then return false end
    if not enterPen(plot, function() return settings.Place end) then return false end
    if not active() or not settings.Place or not tool.Parent or not Zones.isInPen(plot, root.Position) then return false end
    local eggId = tool:GetAttribute("EggId")
    status("Putting Moss Egg in pen")
    humanoid:EquipTool(tool)
    task.wait(0.2)
    if not active() or not settings.Place then return false end
    tool:Activate()
    local deadline = os.clock() + 3
    while active() and os.clock() < deadline do
        for _, egg in ipairs(penEggs()) do
            if egg.Id == eggId then
                state.Placed += 1
                status("Placed Moss Egg; waiting for hatch timer")
                return true
            end
        end
        task.wait(0.15)
    end
    status("Placement was not confirmed; retrying")
    return false
end

local hatchAttempts = {}
local placingBatch = false
local function hatchReady(plot)
    if not settings.Hatch or placingBatch then return end
    if petInventoryFull() then
        if not state.Selling then status(petSpaceMessage()) end
        return
    end
    if plot:GetAttribute("OwnerUserId") ~= player.UserId then return end
    local batch = {}
    local readyAt = 0
    for _, egg in ipairs(penEggs()) do
        if cyclePenEgg(egg) and type(egg.ReadyAt) == "number" then
            table.insert(batch, egg.Id)
            readyAt = math.max(readyAt, egg.ReadyAt)
        end
    end
    if #batch == 0 then
        return
    end
    if readyAt > workspace:GetServerTimeNow() then
        status("Growing Moss Egg batch: " .. #batch .. " eggs")
        return
    end
    for _, id in ipairs(batch) do
        if os.clock() < (hatchAttempts[id] or 0) then return end
    end
    local inventoryCount = 0
    for _, container in ipairs({player.Backpack, player.Character}) do
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("PetId") then inventoryCount += 1 end
        end
    end
    if Config.InventoryMax.Pets - inventoryCount < #batch then
        -- Complete as much of this batch as the bag can hold, then let the full-bag sale run.
        while #batch > Config.InventoryMax.Pets - inventoryCount do table.remove(batch) end
    end
    if #batch == 0 or not active() or not settings.Hatch then return end
    status("Returning to pen to hatch the ready batch")
    if not enterPen(plot, function() return settings.Hatch and not petInventoryFull() end) then return end
    status("Hatching Moss Egg batch (" .. #batch .. " eggs)")
    state.HatchOperationActive = true
    local pending = {}
    state.LastHatchBatch = {Requested = #batch, Confirmed = 0, At = workspace:GetServerTimeNow(), Ids = table.clone(batch)}
    for index, id in ipairs(batch) do
        if not active() or not settings.Hatch then break end
        hatchAttempts[id] = os.clock() + 5
        pending[id] = true
        hatchRemote:FireServer(id)
        if index < #batch then task.wait(0.75) end
    end
    local deadline = os.clock() + 3
    while active() and os.clock() < deadline and next(pending) do
        local remaining = {}
        for _, egg in ipairs(penEggs()) do remaining[egg.Id] = true end
        for id in pairs(pending) do
            if not remaining[id] then
                pending[id] = nil
                state.Hatched += 1
                state.LastHatchBatch.Confirmed += 1
                if managedEggs[id] then managedEggs[id] = nil;saveManagedEggs() end
            end
        end
        task.wait(0.1)
    end
    state.HatchOperationActive = false
    state.LastHatchPending = pending
    if next(pending) then status("Some hatches were not confirmed; retrying in the pen") end
    return true
end

local function hunterHopSafe()
    return active() and not settings.AutoTrain and settings.MutationHunter and settings.HunterHop and not state.HunterGoalSecured
        and not state.FruitPhase and not state.PuddlesPhase and not puddlesPriority() and not state.Selling and not placingBatch and not state.HatchOperationActive and not state.SnipeBuying
        and player:GetAttribute("CarriedFruit") == nil and player:GetAttribute("CarriedGift") == nil
        and securedFruitCount() < Config.InventoryMax.Fruits
        and not (settings.Hatch and not petInventoryFull() and cyclePenPending())
end

local function fetchHunterServers()
    local cursor
    for _ = 1, 3 do
        local url = "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
        if cursor then url ..= "&cursor=" .. HttpService:UrlEncode(cursor) end
        local done, body, failure = false, nil, nil
        local thread = task.spawn(function()
            setthreadidentity(8)
            local ok, answer = pcall(function() return game:HttpGet(url) end)
            if ok then body = answer else failure = tostring(answer) end
            done = true
        end)
        local deadline = os.clock() + 10
        while STATE.alive() and settings.MutationHunter and not done and os.clock() < deadline do task.wait(0.1) end
        if not done then pcall(task.cancel, thread);return nil, "Server list timed out" end
        if failure then return nil, failure end
        local ok, page = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok or type(page) ~= "table" or type(page.data) ~= "table" then return nil, "Server list unavailable; retrying later" end
        local candidates = {}
        for _, server in ipairs(page.data) do
            if type(server.id) == "string" and server.id ~= game.JobId and not hunterHistory.Visited[server.id]
                and type(server.playing) == "number" and type(server.maxPlayers) == "number" and server.playing < server.maxPlayers then
                table.insert(candidates, server.id)
            end
        end
        if #candidates > 0 then return candidates[math.random(1, #candidates)] end
        cursor = page.nextPageCursor
        if type(cursor) ~= "string" or cursor == "" then break end
    end
    return nil, "No unvisited open server found; retrying later"
end

local teleportFailureConnection = TeleportService.TeleportInitFailed:Connect(function(who, _, message)
    if who == player and state.HunterTeleporting then
        state.HunterTeleporting = false
        state.HunterNextHopAt = os.clock() + 30
        hunterStatus("Server join failed: " .. tostring(message) .. "; retrying later")
    end
end)
STATE.onCleanup(function() teleportFailureConnection:Disconnect() end)

local function finishMutationHunt()
    local found = state.HunterGoalSecured
    if not found then return end
    -- Acknowledge each secured tool once; leave the hunter enabled.
    state.HunterGoalSecured = nil
    state.HunterPickupAttempt = nil
    hunterHistory.Secured += 1
    hunterHistory.LastSecured = {Fruit = found.Fruit, Mutation = found.Mutation, At = os.time()}
    state.HunterFound = found
    local foundZone = zoneByFruit[found.Fruit]
    if foundZone then state.HunterZoneScans[foundZone] = nil end
    state.HunterLocatedTarget = nil
    saveHunterHistory()
    hunterStatus("SECURED: " .. tostring(found.Mutation) .. " " .. tostring(found.Fruit) .. "; continuing hunt (total " .. hunterHistory.Secured .. ")")
end

local function mutationHunterStep(plot)
    state.HunterHopDrain = false
    if not settings.MutationHunter then return false end
    if state.HunterGoalSecured then finishMutationHunt();return false end
    if state.HunterTeleporting then
        if os.clock() - (state.HunterTeleportStartedAt or os.clock()) > 20 then
            state.HunterTeleporting = false
            state.HunterNextHopAt = os.clock() + 30
            hunterStatus("Server join did not complete; retrying later")
        end
        return true
    end
    if securedFruitCount() >= Config.InventoryMax.Fruits then hunterStatus("Hunter paused: fruit bag is full");return false end
    if TreeModule:GetAttribute("CurtainClosed") == true then hunterStatus("Waiting for the curtain to reopen");return false end
    if state.FruitResetWait and workspace:GetServerTimeNow() < state.FruitResetWait then
        hunterStatus("Waiting for reset before a safe rare-fruit trip; Bunny cycle continues")
        return false
    end
    local target = hunterCurrentTarget()
    if target then
        hunterStatus("FOUND: " .. tostring(target.Drop:GetAttribute("Mutation")) .. " " .. tostring(target.Drop:GetAttribute("Fruit")) .. " in Zone " .. target.Index .. " - collecting")
        state.FruitPhase = true
        farmFruitPass(plot, true)
        state.FruitPhase = false
        if state.HunterGoalSecured then finishMutationHunt() end
        return true
    end
    local covered, _, seen = hunterScanSummary()
    state.HunterCoverage = covered
    local elapsed = os.clock() - state.HunterScanStartedAt
    local complete = covered == #Trees.Zones and state.HunterScanPasses >= 1
    local result
    if seen then
        local availability = seen.Availability
        if seen.Drop and not targetAvailable(seen) and availability == "collectable" then availability = "last seen; now unavailable or unloaded" end
        result = "FOUND IN SCAN: " .. tostring(seen.Mutation) .. " " .. tostring(seen.Fruit) .. " in Zone " .. seen.Index .. " - " .. availability
    elseif complete then
        result = "NONE OBSERVED: no Glitched, Divine, Nebula or Astral in this scan"
    else
        result = "SCAN INCOMPLETE: " .. covered .. "/" .. #Trees.Zones .. " zones inspected; no target observed yet"
    end
    state.HunterScanResult = result
    hunterStatus(result)
    -- One complete pass plus a short grace replaces the old two-pass/30-second wait.
    -- Unknown zones stay unknown; after 25 seconds we can move on without claiming NONE.
    if elapsed < 8 or (not complete and elapsed < 25) then return false end
    if not settings.HunterHop then hunterStatus(result .. "; hopping is off");return false end
    if os.clock() < state.HunterNextHopAt then return false end
    if settings.Hatch and not petInventoryFull() and cyclePenPending() then
        state.HunterHopDrain = true
        hunterStatus("Finishing the current egg batch before server hopping")
        return false
    end
    if not hunterHopSafe() then hunterStatus("Waiting for the current farming action before hopping");return false end
    hunterStatus(result .. "; choosing another server")
    state.HunterNextHopAt = os.clock() + 30
    local serverId, err = fetchHunterServers()
    if not serverId then hunterStatus(tostring(err));return false end
    -- Check again after the HTTP request; a rare may have appeared while it yielded.
    if not hunterHopSafe() or hunterCurrentTarget() then return false end
    state.HunterTeleporting = true
    state.HunterTeleportStartedAt = os.clock()
    saveSettings()
    hunterHistory.Visited[serverId] = os.time()
    hunterHistory.Hops += 1
    saveHunterHistory()
    queueScriptResume()
    if not hunterHopSafe() or hunterCurrentTarget() then state.HunterTeleporting = false;return false end
    hunterStatus("Joining another public server; hunter settings will resume")
    local ok, failure = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, serverId, player) end)
    if not ok then state.HunterTeleporting = false;hunterStatus("Server join failed: " .. tostring(failure)) end
    return true
end

task.spawn(function()
    setthreadidentity(8)
    while STATE.alive() do
        if active() then
            local ok, err = pcall(function()
                local plot = Zones.plotOf(player)
                if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
                    status("Waiting for your plot")
                    return
                end
                if player:GetAttribute("CarriedFruit") ~= nil then
                    state.FruitPhase = true
                    bringFruitHome(plot, function() return true end)
                    state.FruitPhase = false
                    return
                end
                if settings.Puddles and not settings.AutoTrain then puddles.step(plot);return end
                if settings.AutoTrain then
                    if settings.MutationHunter and state.HunterGoalSecured and not settings.Puddles then finishMutationHunt() end
                    STATE.trainOrChop(plot)
                    return
                end
                if hatchReady(plot) then return end

                if not puddlesPriority() and mutationHunterStep(plot) then return end
                if not puddlesPriority() and fruitRunDue() then
                    state.FruitPhase = true
                    state.FruitRunRequested = false
                    local reset = TreeModule:GetAttribute("CurtainOpenAt")
                    local dropsOnly = state.FruitDropOnly
                    farmFruitPass(plot, dropsOnly)
                    state.FruitPhase = false
                    if active() and settings.FruitFarm and not dropsOnly then
                        lastFruitReset = reset
                        nextFruitFallback = workspace:GetServerTimeNow() + 300
                    end
                    return
                end
                if sellOtherPets(plot) then return end
                if petInventoryFull() then
                    status(petSpaceMessage())
                    return
                end
                if state.HunterHopDrain then
                    status("Waiting for the pen batch before server hopping")
                    return
                end
                if #penEggs() < Config.PenEggsMax then
                    local freeSlots = Config.PenEggsMax - #penEggs()
                    -- Gather a pen-sized batch before walking from the incubator to the pen.
                    if settings.Collect then
                        for _ = 1, freeSlots do
                            if not active() or not settings.Collect or mossCount() >= freeSlots then break end
                            if not collect(plot) then break end
                            task.wait()
                        end
                    end
                    if settings.Place and mossCount() > 0 then
                        placingBatch = true
                        state.LastPlaceBatch = {Requested = math.min(freeSlots, mossCount()), Confirmed = 0, At = workspace:GetServerTimeNow()}
                        for _ = 1, state.LastPlaceBatch.Requested do
                            if not active() or settings.AutoTrain or not settings.Place or #penEggs() >= Config.PenEggsMax then break end
                            if not place(plot) then break end
                            state.LastPlaceBatch.Confirmed += 1
                        end
                        placingBatch = false
                        status("Pen batch filled: " .. #penEggs() .. "/" .. Config.PenEggsMax)
                    elseif not settings.Place then
                        status("Moss Eggs collected; placement paused")
                    else
                        status(not settings.Collect and "Egg collection is off: enable Take Normal Eggs From My Incubator" or eggBagFull() and "Egg bag is full of preserved eggs; free a slot to collect" or "Waiting for an ordinary egg in your incubator")
                    end
                else
                    local readyAt = 0
                    for _, egg in ipairs(penEggs()) do
                        if cyclePenEgg(egg) and type(egg.ReadyAt) == "number" then
                            readyAt = math.max(readyAt, egg.ReadyAt)
                        end
                    end
                    if settings.Collect and not eggBagFull() and readyAt > workspace:GetServerTimeNow() + 0.4 then
                        while active() and not settings.AutoTrain and not settings.Puddles and settings.Collect and not state.HatchOperationActive and not eggBagFull()
                            and not urgentFruitAvailable()
                            and workspace:GetServerTimeNow() + 0.4 < readyAt do
                            if not collect(plot, readyAt) then break end
                            task.wait()
                        end
                    elseif eggBagFull() then
                        status("Egg bag full; waiting for the pen batch")
                    else
                        status(not cyclePenPending() and "Pen contains preserved eggs outside the automatic cycle" or "Pen batch full; waiting for the farmed eggs to be ready")
                    end
                end
            end)
            placingBatch = false
            state.HatchOperationActive = false
            state.Selling = false
            state.FruitPhase = false
            state.PuddlesPhase = false
            if not ok then
                if settings.AutoTrain then STATE.trainMessage("Training error: " .. tostring(err)) end
                status("Error: " .. tostring(err))
                warn("[MossEggAuto] " .. tostring(err))
            end
        end
        task.wait(0.75)
    end
end)

STATE.onCleanup(function()
    settings.Enabled = false
    local _, humanoid, root = characterParts()
    if humanoid and root then humanoid:MoveTo(root.Position) end
    if window then pcall(function()
        window:Unload()
        window.screenGui:Destroy()
    end) end
    if genv.ChopTreeMossEggAuto == state then genv.ChopTreeMossEggAuto = nil end
end)

return "Moss Egg cycle started"

