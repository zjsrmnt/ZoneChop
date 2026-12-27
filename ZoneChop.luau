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
local REVISION = "ZoneChop 2.23"
-- Resolve executor capabilities once. Preserve the optional host runner.
local sharedEnvironment = type(getgenv) == "function" and getgenv() or _G
local api = {
    readfile=readfile, writefile=writefile, isfile=isfile, queue_on_teleport=queue_on_teleport,
    queueonteleport=queueonteleport, queue_on_tp=queue_on_tp, queueontp=queueontp,
    setthreadidentity=setthreadidentity, set_thread_identity=set_thread_identity,
    setidentity=setidentity, setthreadcontext=setthreadcontext, syn=syn,
    fireproximityprompt=fireproximityprompt, firesignal=firesignal, getconnections=getconnections
}
local function executorFunction(names)
    for _, name in ipairs(names) do
        local value = api[name] or sharedEnvironment[name]
        if type(value) == "function" then return value end
    end
    return nil
end

local identityFunction = executorFunction({"setthreadidentity", "set_thread_identity", "setidentity", "setthreadcontext"})
local function hostSetthreadidentity(level)
    if identityFunction then pcall(identityFunction, level) end
end
local nativeRead = executorFunction({"readfile"})
local nativeWrite = executorFunction({"writefile"})
local nativeIsFile = executorFunction({"isfile"})
local hasPersistentFiles = nativeRead ~= nil and nativeWrite ~= nil
local cacheKey = "ChopTreeSessionFiles-" .. player.UserId
local sessionFiles = sharedEnvironment[cacheKey]
if type(sessionFiles) ~= "table" then sessionFiles = {};sharedEnvironment[cacheKey] = sessionFiles end
local function hostReadfile(path)
    if nativeRead then
        local ok, result = pcall(nativeRead, path)
        if ok and type(result) == "string" then return result end
        if hasPersistentFiles then error("Failed to read " .. path) end
    end
    if type(sessionFiles[path]) == "string" then return sessionFiles[path] end
    error("File unavailable: " .. path)
end
local function hostIsfile(path)
    if not hasPersistentFiles and type(sessionFiles[path]) == "string" then return true end
    if nativeIsFile then
        local ok, exists = pcall(nativeIsFile,path)
        if not ok then return nil end
        return exists == true
    end
    if nativeRead then
        local ok = pcall(nativeRead,path)
        return ok
    end
    return false
end
local function hostWritefile(path, content)
    if hasPersistentFiles then
        local ok, verified = pcall(function()
            nativeWrite(path,content)
            return nativeRead(path) == content
        end)
        if ok and verified then sessionFiles[path] = nil; return true end
        warn("[ZoneChop] Could not verify " .. path)
    end
    sessionFiles[path] = content
    return false
end
local queueFunction = executorFunction({"queue_on_teleport", "queueonteleport", "queue_on_tp", "queueontp"})
local synApi = api["syn"] or sharedEnvironment["syn"]
if not queueFunction and type(synApi) == "table" and type(synApi.queue_on_teleport) == "function" then queueFunction = synApi.queue_on_teleport end
local nativePrompt = executorFunction({"fireproximityprompt"})
local function hostFireproximityprompt(prompt)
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
    zoneByFruit[zone.Fruit] = if zoneByFruit[zone.Fruit] == nil then index else false
end
local genv = sharedEnvironment
local runner = genv.ZoneChopRunner
if type(runner) ~= "table" or type(runner.alive) ~= "function" or type(runner.onCleanup) ~= "function" then runner = nil end
local running = true
local cleanup = {}
local runId = HttpService:GenerateGUID(false)

local function stopRun()
    if not running then return end
    running = false
    for _, callback in ipairs(cleanup) do pcall(callback) end
end
local STATE = {
    alive = function()
        return running and player:GetAttribute("MossEggAutoRun") == runId and (not runner or runner.alive())
    end,
    onCleanup = function(callback) if running then table.insert(cleanup, callback) else pcall(callback) end end,
}
if runner then runner.onCleanup(stopRun) end

local settings = {Enabled = true, Collect = true, Place = true, Hatch = true, Sell = false, Market = false, AutoRejoin = true, FruitFarm = true, FruitPriority = true, FruitZones = {}, FruitMarket = false, MarketFruitNames = {}, MutationHunter = false, HunterHop = true, ProtectHunterFruit = true}
settings.Puddles = false
settings.PuddlesFilters = false
local function wholePoints(value)
    return type(value) == "number" and value == value and value >= 0 and value <= 1000000000000 and value % 1 == 0
end
settings.SnipeEnabled = false
settings.SnipeTargetGiant = true
settings.SnipeTargetNebula = true
settings.SnipeTargetDivine = true
settings.SnipeTotalLimit = 0
settings.SnipeCaps = {}
settings.SnipeFruits = table.clone(fruitNames)
settings.ZoneChop = {}
settings.ZoneGiantMin = {}
settings.GlobalGiantMin = 1
settings.AutoTrain = false

local settingsPath = "ChopTreeMossEggSettings-" .. player.UserId .. ".json"
local settingsExist = hostIsfile(settingsPath)
if settingsExist == nil then error("Cannot verify settings file. No automation started.") end
if settingsExist then
    local ok, saved = pcall(function() return HttpService:JSONDecode(hostReadfile(settingsPath)) end)
    if not ok or type(saved) ~= "table" or type(saved.Enabled) ~= "boolean" then
        error("Unreadable ZoneChop settings preserved. Restore or rename " .. settingsPath)
    end
    do
        -- Translate earlier Market Snipe settings without expanding auto-buy.
        if saved.SnipeTargetGiant == nil and type(saved.SnipeGiant1000) == "boolean" then
            settings.SnipeTargetGiant = saved.SnipeGiant1000
        end
        local legacy = type(saved.SnipeMutations) == "table" and saved.SnipeMutations or nil
        local combinedProfile = type(saved.SnipeTargetNebulaDivine) == "boolean"
        for _, name in ipairs({"Nebula","Divine"}) do
            local key = "SnipeTarget" .. name
            if saved[key] == nil then
                settings[key] = not combinedProfile and (not legacy or table.find(legacy,name) ~= nil)
            end
        end
        for key, value in pairs(saved) do
            if type(value) == "boolean" and type(settings[key]) == "boolean" then settings[key] = value end
    
            if key == "SnipeCaps" and type(value) == "table" then
                for _, category in ipairs({"Nebula","Divine","Giant"}) do
                    if wholePoints(value[category]) then settings.SnipeCaps[category] = value[category] end
                end
                if combinedProfile and wholePoints(value.NebulaDivine) then
                    settings.SnipeCaps.Nebula = settings.SnipeCaps.Nebula or value.NebulaDivine
                    settings.SnipeCaps.Divine = settings.SnipeCaps.Divine or value.NebulaDivine
                end
            end
            if key == "SnipeTotalLimit" and wholePoints(value) then settings[key] = value end
            if key == "SnipeFruits" and type(value) == "table" then
                settings[key] = {}
                for _, name in ipairs(value) do
                    if type(name) == "string" and validFruitNames[name]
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
            if not (names.all or names.giant) or size < (settings.ZoneGiantMin["zone" .. index] or settings.GlobalGiantMin) then return false end
        end
        if names.all then return true end
        local mutation = tree:GetAttribute("Mutation")
        if not mutation or mutation == "" or clean(mutation) == "normal" then
            return size > 0 or names.normal == true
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
    local ok, err = pcall(function() return hostWritefile(settingsPath, HttpService:JSONEncode(settings)) end)
    if not ok then warn("[MossEggAuto] Save settings: " .. tostring(err)) end
    if ok and not err and hasPersistentFiles then warn("Settings not saved to disk") end
end
local function setSetting(key, value)
    settings[key] = value
    if not initializing then saveSettings() end
end
local state = {Settings = settings, Status = "Starting", Collected = 0, CollectedWhileGrowing = 0, Placed = 0, Hatched = 0, Sold = 0, Listed = 0}
state.Revision = REVISION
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
    local saved = HttpService:JSONDecode(hostReadfile(hunterPath))
    if type(saved) == "table" then
        if type(saved.Hops) == "number" then hunterHistory.Hops = saved.Hops end
        if type(saved.Secured) == "number" then hunterHistory.Secured = saved.Secured end
        if type(saved.Visited) == "table" then
            for id, at in pairs(saved.Visited) do if type(id) == "string" and type(at) == "number" and os.time() - at < 3600 then hunterHistory.Visited[id] = at end end
            if saved.PendingHop == game.JobId and game.JobId ~= "" then hunterHistory.Hops += 1 end
        end
    end
end)
hunterHistory.Visited[game.JobId] = os.time()
state.HunterHistory = hunterHistory
local function saveHunterHistory()
    for id, at in pairs(hunterHistory.Visited) do if os.time() - at > 3600 then hunterHistory.Visited[id] = nil end end
    pcall(function() hostWritefile(hunterPath, HttpService:JSONEncode(hunterHistory)) end)
end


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
    STATE.watchForce = function()
        refresh()
        local connection = player:GetAttributeChangedSignal("Force"):Connect(refresh)
        STATE.onCleanup(function() connection:Disconnect() end)
    end
end
local function active()
    return STATE.alive() and settings.Enabled
end

local function queueScriptResume()
    if state.HunterBootstrapQueued then return true end
    if not queueFunction then return false end
    local bootstrap = string.format([[task.spawn(function()
        if not game:IsLoaded() then game.Loaded:Wait() end
        local p=game:GetService("Players").LocalPlayer
        while not p do task.wait(0.25);p=game:GetService("Players").LocalPlayer end
        if p.UserId~=%d then return end

        task.wait(6)
        if p:GetAttribute("MossEggAutoRun")==nil then
            local ok,err=pcall(function()
                local code=game:HttpGet("https://raw.githubusercontent.com/zjsrmnt/ZoneChop/main/ZoneChop.luau?t=" .. os.time())
                local run,compileError=loadstring(code)
                assert(run,compileError)
                run()
            end)
            if not ok then warn("[MossEggAuto] Resume failed; run the loader again: "..tostring(err)) end
        end
    end)]], player.UserId)
    local ok, queued = pcall(queueFunction, bootstrap)
    state.HunterBootstrapQueued = ok and queued ~= false
    return state.HunterBootstrapQueued
end

-- Purchase records survive reloads, disconnects and uncertain remote replies.
local snipePath = "ChopTreeMarketSnipe-" .. player.UserId .. ".json"
local snipeLedger = {Spent = 0, Bought = 0, Pending = {}, Protected = {}}
local snipeLedgerError
local snipeLoadOk = pcall(function()
    local exists = hostIsfile(snipePath)
    if exists == nil then error("Cannot check ledger") end
    if exists then
        local ok, saved = pcall(function() return HttpService:JSONDecode(hostReadfile(snipePath)) end)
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
    local ok, saved = pcall(function() return hostWritefile(snipePath, HttpService:JSONEncode(snipeLedger)) end)
    if not ok or not saved then
        snipeLedgerError = "Purchase record not durable. Buying blocked until storage is restored."
        return false
    end
    return true
end
if not snipeLedgerError and (not hasPersistentFiles or not nativeIsFile) then
    state.NoLedgerSupport = true
    snipeLedgerError = "Auto-buy requires verified read, write and file-existence support. Preview available."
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
    local caps = settings.SnipeCaps
    local limit = settings.SnipeTargetGiant and snipeGiant(giant) and caps.Giant or nil
    if type(mutation) == "string" then
        local parts = Config.mutationParts(mutation)
        for _, name in ipairs({"Nebula","Divine"}) do
            local cap = caps[name]
            if settings["SnipeTarget" .. name] and cap ~= nil and table.find(parts,name) then
                limit = limit and math.min(limit,cap) or cap
            end
        end
    end
    return limit
end

local function snipeHasTargets()
    return (settings.SnipeTargetNebula and settings.SnipeCaps.Nebula ~= nil)
        or (settings.SnipeTargetDivine and settings.SnipeCaps.Divine ~= nil)
        or (settings.SnipeTargetGiant and settings.SnipeCaps.Giant ~= nil)
end
local function snipeMatches(mutation, giant)
    return STATE.snipeCap(mutation, giant) ~= nil
end
function STATE.inventory()
    local tools = {}
    for _, bag in pairs({player:FindFirstChildOfClass("Backpack"),player.Character}) do
        for _, item in ipairs(bag:GetChildren()) do
            if item:IsA("Tool") then table.insert(tools,item) end
        end
    end
    return tools
end
local function fruitAxe()
    for _, tool in ipairs(STATE.inventory()) do
        if tool:IsA("Tool") and CollectionService:HasTag(tool, "EggGameAxe") then return tool end
    end
    return nil
end

function STATE.petIds()
    local ids, count = {},0
    for _, tool in ipairs(STATE.inventory()) do
        local id = tool:GetAttribute("PetId")
        if id and not ids[id] then ids[id]=true; count+=1 end
    end
    return ids,count
end
function STATE.protectionKey(fruit, mutation, giant, uid)
    if uid ~= nil then return "id:"..tostring(uid) end
    return table.concat({"type",fruit or "",mutation or "Normal",tostring(giant or 0)},":")
end
local function snipeProtected(tool)
    local protected = snipeLedger.Protected
    if (snipeLedgerError and not state.NoLedgerSupport) or next(snipeLedger.Pending) then return true end
    local fruit,mutation,giant,uid = tool:GetAttribute("Fruit"),tool:GetAttribute("Mutation"),tool:GetAttribute("Giant"),tool:GetAttribute("FruitUid")
    if (uid and protected[STATE.protectionKey(fruit,mutation,giant,uid)]) or protected[STATE.protectionKey(fruit,mutation,giant)] then return true end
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
local snipeIndicator
state.SnipeChecks = 0
state.SnipePhase = "Off"
local configuredReadEvery = tonumber(MarketConfig.ReadEvery)
local readFloor = math.max(2,configuredReadEvery and configuredReadEvery < math.huge and configuredReadEvery or 2)
state.SnipeReadDelay = readFloor + 0.5
local cleanMarketReads = 0
function STATE.report(key, panel, text, replace)
    if state[key] == text then return end
    state[key] = text
    if panel then pcall(function() if replace then panel:Set(text) else panel:Append(text) end end) end
end
local function snipeStatus(message, phase)
    state.SnipeStatus = message
    if state.SnipeDryRun and phase == "Error" then state.SnipeTestError = message end
    state.SnipePhase = phase or state.SnipePhase
    local time = state.SnipeLastCheck and os.date("!%H:%M:%S",state.SnipeLastCheck) .. " UTC" or "never"
    local fruit = state.SnipeCurrentFruit or "—"
    local indicator = string.format("%s | %s | Delay %.2f s\nChecks %d | Last %s\n%s",state.SnipePhase,fruit,state.SnipeReadDelay,state.SnipeChecks,time,message)
    STATE.report("SnipeIndicator",snipeIndicator,indicator,true)
    local text = string.format("[%s] %s | %s | %.2f s | %s | Spent %s P | Pending %s P | Bought %s",time,state.SnipePhase,fruit,state.SnipeReadDelay,message,
        tostring(snipeLedger.Spent), tostring(snipeReserved()), tostring(snipeLedger.Bought))
    STATE.report("SnipeStatusLine",snipeConsole,text)
end

local function marketReason(reply)
    if type(reply) ~= "table" then return "no response (" .. type(reply) .. ")" end
    local parts = {}
    for _, key in ipairs({"code","reason","message","error","detail"}) do
        if type(reply[key]) == "string" and reply[key] ~= "" and not table.find(parts,reply[key]) then
            table.insert(parts,reply[key])
        end
    end
    return #parts > 0 and table.concat(parts," | ") or "server provided no error details"
end

function STATE.sellable(tool,kind)
    if not tool or not tool.Parent or (tool.Parent ~= player.Character and tool.Parent ~= player:FindFirstChildOfClass("Backpack"))
        or tool:GetAttribute("Locked") == true then return false end
    if kind == "Pet" then return settings.Market and tool:GetAttribute("PetSpecies") == "Bunny" end
    return kind == "Fruit" and settings.FruitMarket and tool:GetAttribute("Secured") == true
        and not snipeProtected(tool) and not (settings.ProtectHunterFruit and isRareFruit(tool))
        and table.find(settings.MarketFruitNames,tool:GetAttribute("Fruit")) ~= nil
end
function STATE.saleReady(handle,kind)
    if not active() or state.HunterTeleporting or state.FruitPhase or state.SaleUncertain then return false end
    if kind == "Fruit" then return STATE.sellable(handle,kind) end
    for _, tool in ipairs(STATE.inventory()) do
        if tool:GetAttribute("PetId") == handle and STATE.sellable(tool,kind) then return true end
    end
    return false
end

-- Serialize calls. An unanswered mutation is never replayed automatically.
local marketBusy = false
local marketNextCall = 0
local marketNextRead = 0
local function marketCall(action, ...)
    local readAction = action == "groups" or action == "offers"
    while STATE.alive() and (marketBusy or os.clock() < marketNextCall or readAction and os.clock() < marketNextRead) do task.wait(0.05) end
    if not STATE.alive() then return nil end
    if action == "sell" and not STATE.saleReady(...) then return {ok=false,code="Cancelled"} end
    if action == "buy" then
        local args = {...}
        if state.SnipeDryRun then return {ok=false,code="Cancelled",reason="Dry run blocks purchases"} end
        if settings.SnipeTotalLimit > 0 and snipeLedger.Spent + snipeReserved() > settings.SnipeTotalLimit then
            return {ok=false,code="Cancelled"}
        end
        if not active() or (state.QuoteExpires and state.QuoteExpires <= workspace:GetServerTimeNow()) or not settings.SnipeEnabled or state.HunterTeleporting
            or not wholePoints(args[3]) or args[3] > (STATE.snipeCap(state.SnipePurchaseMutation, state.SnipePurchaseGiant) or -1)
            or not table.find(settings.SnipeFruits, state.SnipePurchaseFruit) then

            return {ok = false, code = "Cancelled"}
        end
    end
    local args = table.pack(...)
    local done, ok, answer = false,false,nil
    marketBusy, state.MarketBusy = true,true
    local job = task.spawn(function()
        ok,answer = pcall(marketRemote.InvokeServer,marketRemote,action,table.unpack(args,1,args.n))
        done = true
    end)
    local deadline = os.clock()+15
    while not done and STATE.alive() and os.clock() < deadline do task.wait(0.05) end
    marketBusy, state.MarketBusy = false,false
    marketNextCall = os.clock()+0.3
    if not done then pcall(task.cancel,job) end
    if not done or not ok or type(answer) ~= "table" then
        if action == "sell" then
            state.SaleUncertain = true
            warn("Listing result unknown. Check the market before restarting listings.")
        end
        local reason = not done and "market request timed out after 15 seconds"
            or (not ok and tostring(answer)) or "unexpected response type " .. type(answer)
        answer = {ok=false,code="Uncertain",reason=reason}
    end
    if readAction then
        local payload = action == "groups" and "groups" or "entries"
        if answer.ok and type(answer[payload]) == "table" then
            cleanMarketReads += 1
            if cleanMarketReads == 3 then
                state.SnipeReadDelay = math.max(readFloor,state.SnipeReadDelay - 0.25)
                cleanMarketReads = 0
            end
        else
            cleanMarketReads = 0
            local retryAfter = tonumber(answer.retryAfter or answer.RetryAfter or answer.retryAfterSeconds)
            if not retryAfter or retryAfter ~= retryAfter or retryAfter == math.huge then retryAfter = 0 end
            state.SnipeReadDelay = math.max(retryAfter, math.min(math.max(state.SnipeReadDelay,30,readFloor*4),state.SnipeReadDelay*1.5 + 0.5))
            local reason = answer.ok and (payload .. " payload missing") or marketReason(answer)
            snipeStatus(string.format("%s rejected or incomplete | %s | cooling down %.2f s",action,reason,state.SnipeReadDelay),"Backoff")
            marketNextCall = math.max(marketNextCall,os.clock()+state.SnipeReadDelay)
        end
        marketNextRead = os.clock()+state.SnipeReadDelay
    end
    return answer
end

local window
local console
local fruitConsole
local hunterConsole
local puddlesConsole
local puddlesPriority = function() return false end
local function hunterStatus(message) STATE.report("HunterStatus",hunterConsole,message) end
local function status(message) STATE.report("Status",console,message) end
function STATE.trainMessage(text) STATE.report("TrainStatus",state.TrainConsole,text,true) end
function STATE.resetTraining()
    state.TrainOnPad = false
    state.TrainPoint, state.TrainStart, state.TrainLast, state.TrainScan = nil, nil, nil, nil
    state.TrainPad, state.TrainRoot, state.TrainConfirmed = nil, nil, false
end

-- Verify the exact Rayfield Gen2 1.3.2 build before executing external code.
function STATE.uiDigest(data)
    local band, bxor, bnot, r, shr = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift
    local k = {0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0xfc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x6ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2}
    local h = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
    local n = #data
    data ..= string.char(128)..string.rep(string.char(0),(55-n)%64)..string.pack(">I4I4",0,n*8)
    local w = table.create(64)
    for i=1,#data,64 do
        for j=1,16 do w[j] = string.unpack(">I4",data,i+(j-1)*4) end
        for j=17,64 do
            local x,y = w[j-15],w[j-2]
            w[j] = (w[j-16]+bxor(r(x,7),r(x,18),shr(x,3))+w[j-7]+bxor(r(y,17),r(y,19),shr(y,10)))%4294967296
        end
        local a,b,c,d,e,f,g,z = table.unpack(h)
        for j=1,64 do
            local u=z+bxor(r(e,6),r(e,11),r(e,25))+bxor(band(e,f),band(bnot(e),g))+k[j]+w[j]
            local v=bxor(r(a,2),r(a,13),r(a,22))+bxor(band(a,b),band(a,c),band(b,c))
            a,b,c,d,e,f,g,z=(u+v)%4294967296,a,b,c,(d+u)%4294967296,e,f,g
        end
        for j,value in ipairs({a,b,c,d,e,f,g,z}) do h[j]=(h[j]+value)%4294967296 end
    end
    for j,value in ipairs(h) do h[j]=string.format("%08x",value) end
    return table.concat(h)
end
STATE.onCleanup(function()
    settings.Enabled = false
    if genv.ChopTreeMossEggAuto == state then
        local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if human and root then human:MoveTo(root.Position) end
        genv.ChopTreeMossEggAuto = nil
        if player:GetAttribute("MossEggAutoRun") == runId then player:SetAttribute("MossEggAutoRun",nil) end
    end
    if window then pcall(function() window:Unload() end) end
end)
function STATE.resetHunterScan()
    state.HunterScanStartedAt, state.HunterScanPasses = os.clock(), 0
    state.HunterZoneScans, state.HunterLocatedTarget = {}, nil
end
local uiOk, uiError = pcall(function()
    local menuSource = game:HttpGet("https://sirius.menu/gen2")
    assert(STATE.uiDigest(menuSource) == "4af75ef2a420b48af786c44cf52f2c200dbf613142030dbea16a40365e6026bf",
        "Menu build changed. Review its version before updating the pin.")
    local Rayfield = assert(loadstring(menuSource))()
    -- Reuse Rayfield's theme roles for the stock controls and the custom rows.
    local palette = {
        canvas = Color3.fromRGB(23, 25, 27),
        surface = Color3.fromRGB(33, 37, 40),
        raised = Color3.fromRGB(45, 50, 54),
        border = Color3.fromRGB(62, 69, 73),
        hover = Color3.fromRGB(88, 100, 103),
        ink = Color3.fromRGB(241, 241, 236),
        muted = Color3.fromRGB(181, 188, 187),
        accent = Color3.fromRGB(153, 201, 179),
        accentBorder = Color3.fromRGB(180, 218, 200),
        accentInk = Color3.fromRGB(23, 41, 34),
        enabled = Color3.fromRGB(50, 93, 75),
    }
    window = Rayfield:CreateWindow({
        name = "ZoneChop",
        subtitle = "Chop a Tree and Grow an Egg",
        sidebarLayout = true,
        theme = {
            WindowColor = palette.canvas,
            ContentColor = palette.ink,
            PlaceholderColor = palette.muted,
            CornerRoundness = UDim.new(0, 10),
            SurfaceStroke = palette.border,
            ElementGradient = palette.surface,
            ElementStroke = palette.border,
            ElementStrokeGradient = palette.border,
            ElementStrokeHover = palette.hover,
            TabBackground = palette.raised,
            TabStroke = palette.border,
            StatBackground = palette.canvas,
            AccentColor = palette.accent,
            AccentStroke = palette.accentBorder,
            ToggleKnobOff = palette.muted,
            DropdownHighlight = palette.accent,
            SliderBackground = palette.raised,
            SliderBackgroundHover = palette.hover,
            SliderProgress = palette.accent,
            NeutralButton = palette.raised,
            NeutralButtonHover = palette.hover,
            NeutralButtonStroke = palette.border,
        },
    })
    local cycleTab = window:CreateTab({name = "Egg cycle"})
    local toggles = {}
    cycleTab:CreateSection({name = "Automation", collapsible = false, forgetState = true})
    toggles.Enabled = cycleTab:CreateToggle({name = "Run All Automation", description = "Pause or resume the enabled automation features.", value = settings.Enabled, forgetState = true, callback = function(v)
        setSetting("Enabled", v)
        if not v then
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if humanoid and root then humanoid:MoveTo(root.Position) end
            status("Paused")
        end
    end})
    cycleTab:CreateSection({name = "Collect and hatch", collapsible = false, forgetState = true})
    toggles.Collect = cycleTab:CreateToggle({name = "Collect normal Moss Eggs", description = "Collects normal Moss Eggs from your own incubator.", value = settings.Collect, forgetState = true, callback = function(v) setSetting("Collect", v) end})
    toggles.Place = cycleTab:CreateToggle({name = "Fill pen with Moss Eggs", description = "Place collected Moss Eggs into open pen slots.", value = settings.Place, forgetState = true, callback = function(v) setSetting("Place", v) end})
    toggles.Hatch = cycleTab:CreateToggle({name = "Hatch ready Moss Eggs", description = "Hatch the batch once the eggs are ready.", value = settings.Hatch, forgetState = true, callback = function(v) setSetting("Hatch", v) end})
    cycleTab:CreateSection({name = "Activity", collapsible = false, forgetState = true})
    console = cycleTab:CreateConsole({name = "Egg cycle status", text = "Starting", height = 120, follow = true, maxLines = 35})
    do
        local train = window:CreateTab({name = "Auto Train"})
        train:CreateSection({name = "Training routine", collapsible = false, forgetState = true})
        toggles.AutoTrain = train:CreateToggle({name = "Auto Train", description = "Train at your base between chopping trips. Egg runs, pet sales, and server hopping pause.", value = settings.AutoTrain, forgetState = true, callback = function(v)
            setSetting("AutoTrain", v)
            state.NextTrainCheck = nil
            STATE.resetTraining()
            STATE.trainMessage(v and "Checking for trees" or "Training off")
        end})
        train:CreateSection({name = "Diagnostics and status", collapsible = false, forgetState = true})
        train:CreateButton({name = "Log visible training bubbles", description = "Write a short diagnostic report to the console.", callback = function()
            state.BubbleLogUntil = os.clock() + 15
            state.BubbleLogSeen = {}
            print("[ZoneChop] Collecting training bubble information for 15 seconds.")
        end})
        state.TrainingBubbleConsole = train:CreateConsole({name = "Training bubble status", text = "Background activation for training bubbles. Skips x50, x1000 and x10000.", height = 70})
        state.TrainConsole = train:CreateConsole({name = "Training status", text = "Detects the Training sign and nearby stump automatically.", height = 88})
    end
    local fruitTab = window:CreateTab({name = "Fruit Farm & Zones"})
    fruitTab:CreateSection({name = "Farming behavior", collapsible = false, forgetState = true})
    toggles.FruitFarm = fruitTab:CreateToggle({name = "Chop and collect on tree reset", description = "After a tree reset, chop and collect fruit that matches its zone checklist.", value = settings.FruitFarm, forgetState = true, callback = function(v) setSetting("FruitFarm", v) end})
    toggles.FruitPriority = fruitTab:CreateToggle({name = "Prioritize checked mutations", description = "Scan distant zones for checked mutations and prioritize eligible matches.", value = settings.FruitPriority, forgetState = true, callback = function(v) setSetting("FruitPriority", v) end})
    fruitTab:CreateSection({name = "Zone selection", collapsible = false, forgetState = true})
    local chosenLabels = {}
    for _, index in ipairs(settings.FruitZones) do table.insert(chosenLabels, labelByZone[index]) end
    state.FruitZoneControl = fruitTab:CreateDropdown({name = "Zones to farm", description = "Select the zones for regular chopping and collection.", options = zoneOptions, multiSelect = true, value = chosenLabels, forgetState = true, callback = function(labels)
        local selected = {}
        for _, label in ipairs(labels) do if zoneByLabel[label] then table.insert(selected, zoneByLabel[label]) end end
        table.sort(selected)
        setSetting("FruitZones", selected)
        state.FruitRunRequested = true
    end})
    fruitTab:CreateButton({name = "Run selected zones now", description = "Request a run through the selected zones.", callback = function() state.FruitRunRequested = true end})
    fruitTab:CreateSection({name = "Activity and strength", collapsible = false, forgetState = true})
    fruitConsole = fruitTab:CreateConsole({name = "Fruit farming status", text = "Checking selected zones", height = 90, follow = true, maxLines = 8})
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
        local panel = fruitTab:CreateConsole({name = "Zone strength requirements", text = accessText(), height = 220})
        state.refreshAccess = function() panel:Set(accessText()) end
    end
    do
        local tab = fruitTab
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
                if type(field) == "string" and field:lower():match("mutations$") and type(list) == "table" then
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
        tab:CreateSection({name = "Giant size and checklist transfer", collapsible = false, forgetState = true})
        tab:CreateInput({
            name = "Default Giant minimum (%)",
            description = "Used where Giant is checked and the zone minimum is blank.",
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
        local from = tab:CreateDropdown({name = "Source zone", description = "Choose the checklist and Giant minimum to copy.", options = table.clone(zoneOptions),
            value = {zoneOptions[1]}, forgetState = true, callback = function(label)
                if source and zoneByLabel[label] ~= source then
                    copied, source = nil, nil
                    note("Press Copy")
                end
            end})
        local targets = tab:CreateDropdown({name = "Destination zones", description = "Choose the zones that will receive the copied settings.", options = table.clone(zoneOptions),
            multiSelect = true, value = {}, placeholder = "Choose zones", forgetState = true})
        local function storePicks(index, values)
            local picks = {}
            for _, name in ipairs(values) do
                if table.find(options,name) and not table.find(picks,name) then table.insert(picks,name) end
            end
            STATE.setChopFilter(index, #picks == 0 and "None" or table.concat(picks,","))
        end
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
                    storePicks(index,copied)
                    count += 1
                end
            end
            if count == 0 then note("Pick other zones"); return end
            saveSettings()
            state.FruitRunRequested = true
            note("Updated " .. count .. (count == 1 and " zone" or " zones"))
        end
        tab:CreateCustom({name = "Copy zone checklist", value = false, height = 42, forgetState = true,
            render = function(frame, control)
                local function button(title, offset, fill, ink, action)
                    local b = Instance.new("TextButton")
                    b.Size = UDim2.fromOffset(64, 32)
                    b.Position = UDim2.fromOffset(offset, 5)
                    b.BackgroundColor3, b.TextColor3 = fill, ink
                    b.Text, b.TextSize, b.Font = title, 13, Enum.Font.GothamMedium
                    b.BorderSizePixel = 0
                    b.Parent = frame
                    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
                    control:Connect(b.Activated, action)
                end
                button("Copy", 0, palette.raised, palette.ink, copyZone)
                button("Paste", 72, palette.accent, palette.accentInk, pasteZones)
                summary = Instance.new("TextLabel")
                summary.Position = UDim2.fromOffset(148, 0)
                summary.Size = UDim2.new(1,-148,1,0)
                summary.BackgroundTransparency = 1
                summary.TextXAlignment = Enum.TextXAlignment.Left
                summary.TextTruncate = Enum.TextTruncate.AtEnd
                summary.TextColor3 = palette.muted
                summary.TextSize, summary.Font = 13, Enum.Font.Gotham
                summary.Text = "Press Copy"
                summary.Parent = frame
            end})
        tab:CreateSection({name = "Mutation checklist by zone", collapsible = false, forgetState = true})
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
                    storePicks(index,values)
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
                box.BackgroundColor3 = palette.raised
                box.TextColor3 = palette.ink
                box.PlaceholderColor3 = palette.muted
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
            local function attach(row)
                local ok, err = pcall(attachSize,row)
                if not ok then warn("Giant override unavailable: " .. tostring(err)) end
            end
            local build = dropdown._buildOption
            if type(build) == "function" and type(dropdown._optionFrames) == "table" then
                dropdown._buildOption = function(name)
                    local row = build(name)
                    attach(row)
                    return row
                end
                for _, row in ipairs(dropdown._optionFrames) do attach(row) end
            else
                warn("Inline Giant control unavailable. Existing limits remain active.")
            end
        end
        function STATE.learnMutation(mutation)
            if type(mutation) ~= "string" or mutation == "" then return end
            for _, name in ipairs(Config.mutationParts(mutation)) do
                local oldCount = #options
                add(name)
                if #options > oldCount then
                    for index, control in ipairs(controls) do
                        local saved = settings.ZoneChop["zone"..index]
                        local selected = table.clone(control.value)
                        if saved == "All" then table.insert(selected,options[#options]) end
                        local ok = pcall(function()
                            control:Add(options[#options])
                            control:Set(selected,true)
                        end)
                        if not ok then warn("Could not refresh mutation choices") end
                    end
                end
            end
        end
    end
    local hunterTab = window:CreateTab({name = "Mutation Hunter"})
    hunterTab:CreateSection({name = "Hunt and protect", collapsible = false, forgetState = true})
    toggles.MutationHunter = hunterTab:CreateToggle({name = "Hunt rare mutations", description = "Look for Glitched, Divine, Nebula, and Astral fruit.", value = settings.MutationHunter, forgetState = true, callback = function(v)
        setSetting("MutationHunter", v)
        if v then
            STATE.resetHunterScan()
            state.HunterGoalSecured = nil
            state.HunterPickupAttempt = nil

            state.HunterNextHopAt = 0
        else hunterStatus("Hunter off; saved farming settings continue") end
    end})
    toggles.HunterHop = hunterTab:CreateToggle({name = "Switch servers when no target is found", description = "Try another public server if no reachable target turns up.", value = settings.HunterHop, forgetState = true, callback = function(v) setSetting("HunterHop", v) end})
    toggles.ProtectHunterFruit = hunterTab:CreateToggle({name = "Keep hunted fruit out of auto-sell", description = "Protect Glitched, Divine, Nebula, and Astral fruit from automatic selling.", value = settings.ProtectHunterFruit, forgetState = true, callback = function(v) setSetting("ProtectHunterFruit", v) end})
    hunterTab:CreateButton({name="Rescan this server", callback=function()
        STATE.resetHunterScan()
        state.HunterNextHopAt = 0
    end})
    hunterTab:CreateSection({name = "Scan activity", collapsible = false, forgetState = true})
    hunterConsole = hunterTab:CreateConsole({name = "Hunter status", text = "Continuous hunter: FOUND / NONE OBSERVED / SCAN INCOMPLETE. Only Glitched, Divine, Nebula and Astral.", height = 160, follow = true, maxLines = 20})
    local puddlesTab = window:CreateTab({name = "Puddles Event"})
    puddlesTab:CreateSection({name = "Event rules", collapsible = false, forgetState = true})
    toggles.Puddles = puddlesTab:CreateToggle({name = "Chop snowy trees only", description = "While the event is open, chop snowy trees starting with the highest zone your Force allows.", value = settings.Puddles, forgetState = true, callback = function(v) setSetting("Puddles", v) end})
    toggles.PuddlesFilters = puddlesTab:CreateToggle({name = "Apply zone mutation and Giant filters", description = "Require the same mutation and Giant settings you use in each zone.", value = settings.PuddlesFilters, forgetState = true, callback = function(v) setSetting("PuddlesFilters", v) end})
    puddlesConsole = puddlesTab:CreateConsole({name = "Puddles status", text = "Chop only mode is off", height = 100, follow = true, maxLines = 12})
    local snipeTab = window:CreateTab({name = "Market Snipe"})
    snipeTab:CreateSection({name = "Buying and price limits", collapsible = false, forgetState = true})
    toggles.SnipeEnabled = snipeTab:CreateToggle({name = "Automatically buy matching fruit", description = "Buy only eligible listings within an enabled target’s price limit.", value = settings.SnipeEnabled, forgetState = true, callback = function(v)
        if v and state.SnipeDryRun then
            if state.Controls then state.Controls.SnipeEnabled:Set(false,true) end
            snipeStatus("Wait for the dry run to finish before enabling auto-buy.","Dry Run")
            return
        end
        setSetting("SnipeEnabled", v)
    end})
    do
        local function targetRow(key, label)
            local switch = "SnipeTarget" .. key
            snipeTab:CreateCustom({name=label,value=false,height=46,forgetState=true,render=function(frame, control)
                local name = Instance.new("TextLabel")
                name.Size = UDim2.new(0.42,-8,1,0)
                name.TextTruncate = Enum.TextTruncate.AtEnd
                name.BackgroundTransparency = 1
                name.TextXAlignment = Enum.TextXAlignment.Left
                name.TextColor3 = palette.ink
                name.TextSize, name.Font = 13, Enum.Font.GothamMedium
                name.Text = label
                name.Parent = frame

                local cap = Instance.new("TextBox")
                cap.Position, cap.Size = UDim2.new(0.42,0,0,5), UDim2.new(0.34,-6,1,-10)
                cap.BackgroundColor3 = palette.raised
                cap.BorderSizePixel = 0
                cap.TextColor3, cap.PlaceholderColor3 = palette.ink, palette.muted
                cap.TextSize, cap.Font = 13, Enum.Font.GothamMedium
                cap.PlaceholderText = "Max points"
                cap.ClearTextOnFocus = false
                cap.Parent = frame
                Instance.new("UICorner",cap).CornerRadius = UDim.new(0,6)

                local enabled = Instance.new("TextButton")
                enabled.Position, enabled.Size = UDim2.new(0.76,0,0,5), UDim2.new(0.24,0,1,-10)
                enabled.TextSize, enabled.Font = 13, Enum.Font.GothamMedium
                enabled.TextColor3 = palette.ink
                enabled.BorderSizePixel = 0
                enabled.Parent = frame
                Instance.new("UICorner",enabled).CornerRadius = UDim.new(0,6)

                local function renderCap()
                    local value = settings.SnipeCaps[key]
                    cap.Text = value == nil and "" or tostring(value)
                end
                local function renderToggle()
                    enabled.Text = settings[switch] and "On" or "Off"
                    enabled.BackgroundColor3 = settings[switch] and palette.enabled or palette.raised
                end
                renderCap()
                renderToggle()
                control:Connect(enabled.Activated,function()
                    setSetting(switch,not settings[switch])
                    renderToggle()
                end)
                control:Connect(cap.FocusLost,function()
                    local text = cap.Text:match("^%s*(.-)%s*$")
                    local value = tonumber(text)
                    if text == "" or wholePoints(value) then
                        settings.SnipeCaps[key] = value
                        saveSettings()
                    else
                        snipeStatus(label .. " needs a whole Points cap or a blank field.","Setup Required")
                    end
                    renderCap()
                end)
            end})
        end
        targetRow("Nebula","Nebula")
        targetRow("Divine","Divine")
        targetRow("Giant","Giant 1000%+")
    end
    snipeTab:CreateInput({name = "Total spending limit (Points)", numeric = true, min = 0,
    value = tostring(settings.SnipeTotalLimit), forgetState = true,
    description = "Counts recorded spending and pending purchases. Enter 0 to disable the limit.",
    validate = function(text) return wholePoints(tonumber(text)), "Use whole Points" end,
    callback = function(text)
        local limit = tonumber(text)
        if not initializing and wholePoints(limit) then setSetting("SnipeTotalLimit",limit) end
    end})
    state.SnipeFruitControl = snipeTab:CreateDropdown({name = "Fruit types to buy", description = "The scan checks every fruit type. Pick which types it may buy.", options = fruitNames, multiSelect = true, value = table.clone(settings.SnipeFruits), forgetState = true,
        callback = function(names) local selected = {};for _, name in ipairs(names) do if validFruitNames[name] then table.insert(selected, name) end end;setSetting("SnipeFruits", selected) end})
    snipeTab:CreateSection({name = "Dry run and activity", collapsible = false, forgetState = true})
    snipeTab:CreateButton({name = "Test Market Snipe (No Purchases)", description = "Scan listings without buying. Auto-buy stays off after the test.", callback = function()
        if state.SnipeBuying then
            snipeStatus("A purchase was already submitted or queued. Wait for its result, then run the test.")
            return
        end
        state.SnipeDryRun = true
        state.SnipeTestError = nil
        state.SnipePreviewRequested = true
        setSetting("SnipeEnabled",false)
        if state.Controls then state.Controls.SnipeEnabled:Set(false,true) end
        snipeStatus("Queued a read-only scan. Auto-buy is off.","Dry Run")
    end})
    snipeTab:CreateButton({name = "Record reserved Points as spent", description = "With the buyer off, mark pending purchases as spent after checking your market history.", callback = function()
        if settings.SnipeEnabled or state.SnipeBuying or snipeLedgerError then snipeStatus("Turn buyer off before resolving pending purchases");return end
        if snipeLedger.ReservedKey then
            snipeLedger.Protected[snipeLedger.ReservedKey] = true
            snipeLedger.ReservedKey = nil
        end
        snipeLedger.Spent += snipeReserved();table.clear(snipeLedger.Pending)
        if saveSnipeLedger() then snipeStatus("Pending amounts recorded") else snipeStatus(snipeLedgerError) end
    end})
    snipeIndicator = snipeTab:CreateConsole({name = "Market scan status", text = "Off | Checks 0 | Last never", height = 98})
    snipeConsole = snipeTab:CreateConsole({name = "Market activity log", text = "The lowest configured cap applies. Listings without an applicable cap are skipped.", height = 180, follow = true, maxLines = 60})
    local salesTab = window:CreateTab({name = "Sales"})
    salesTab:CreateSection({name = "Pet sales", collapsible = false, forgetState = true})
    toggles.Sell = salesTab:CreateToggle({name = "Sell non-Bunnies when bag is full", description = "Waits for the 100-pet bag limit; keeps locked and placed pets", value = settings.Sell, forgetState = true, callback = function(v) setSetting("Sell", v) end})
    toggles.Market = salesTab:CreateToggle({name = "List Bunnies for 10 Points", description = "Uses open market slots; listing does not guarantee a buyer", value = settings.Market, forgetState = true, callback = function(v) setSetting("Market", v) end})
    salesTab:CreateSection({name = "Fruit listings", collapsible = false, forgetState = true})
    toggles.FruitMarket = salesTab:CreateToggle({name = "List selected fruit for 10 Points", description = "Lists only secured, unlocked fruits chosen below", value = settings.FruitMarket, forgetState = true, callback = function(v) setSetting("FruitMarket", v) end})
    state.FruitMarketControl = salesTab:CreateDropdown({name = "Fruit types to list", options = fruitNames, multiSelect = true, value = table.clone(settings.MarketFruitNames), forgetState = true, callback = function(names)
        local selected = {}
        for _, name in ipairs(names) do if validFruitNames[name] then table.insert(selected, name) end end
        setSetting("MarketFruitNames", selected)
    end})
    local connectionTab = window:CreateTab({name = "Reconnect"})
    toggles.AutoRejoin = connectionTab:CreateToggle({name = "Rejoin on disconnect", description = "With automation running, retry a recognized disconnect up to three times.", value = settings.AutoRejoin, forgetState = true, callback = function(v) setSetting("AutoRejoin", v) end})
    connectionTab:CreateConsole({name = "Reconnect support", text = (hasPersistentFiles and "Local settings enabled." or "Session settings only.") .. "\n" .. (queueFunction and "On teleport, retry the GitHub loader. Internet access required." or "No teleport queue. Run the loader again after reconnecting."), height = 80})
    for key, control in pairs(toggles) do control:Set(startupSettings[key],true) end
    state.Controls = toggles
    state.Window = window
end)
initializing = false
if not uiOk or not running or not window or not state.Controls then
    stopRun()
    error("ZoneChop stopped before starting automation: " .. tostring(uiError))
end
local previous = genv.ChopTreeMossEggAuto
if type(previous) == "table" and type(previous.Stop) == "function" then pcall(previous.Stop) end
player:SetAttribute("MossEggAutoRun",runId)
player:SetAttribute("MossEggAutoRevision",REVISION)
genv.ChopTreeMossEggAuto = state
STATE.watchForce()
saveHunterHistory()
saveSettings()

task.spawn(function()
    hostSetthreadidentity(8)
    task.wait(1)
    if STATE.alive() and window and window.minimised and not window.animating then window:ToggleMinimise() end
end)

task.spawn(function()
    hostSetthreadidentity(8)
    local nextAttempt, attempts = 0, 0
    while STATE.alive() do
        if state.HunterTeleporting and os.clock() - state.HunterTeleportStartedAt > 20 then
            state.HunterTeleporting = false
            hunterHistory.PendingHop=nil;saveHunterHistory()
            state.HunterNextHopAt = os.clock() + 30
            hunterStatus("Teleport timeout. Retrying later.")
        end
        local gui = game.CoreGui:FindFirstChild("RobloxPromptGui")
        local prompt = gui and gui:FindFirstChild("ErrorPrompt",true)
        local title = prompt and prompt:FindFirstChild("ErrorTitle",true)
        local disconnected = prompt and prompt:IsA("GuiObject") and prompt.Visible and title and title:IsA("TextLabel")
            and title.Text:lower():find("disconnect",1,true)
        if not disconnected then attempts = 0 end
        if disconnected and active() and settings.AutoRejoin and not state.HunterTeleporting and attempts < 3 and os.clock() >= nextAttempt then
            attempts += 1
            nextAttempt = os.clock()+15
            saveSettings()
            if not queueScriptResume() then warn("Rejoin requires manual script restart") end
            local ok, err = pcall(function() TeleportService:Teleport(game.PlaceId,player) end)
            if not ok then warn(tostring(err)) end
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
local streamJobs = {}
local function requestArea(point)
    if not workspace.StreamingEnabled then return true end
    local key = tostring(point)
    local job = streamJobs[key]
    if not job then
        job = {expires=os.clock()+1.25}
        streamJobs[key]=job
        job.thread=task.spawn(function()
            hostSetthreadidentity(8)
            job.ok=pcall(function() player:RequestStreamAroundAsync(point,1) end)
            job.done=true
        end)
    end
    while STATE.alive() and not job.done and os.clock()<job.expires do task.wait(0.05) end
    if streamJobs[key]==job then
        streamJobs[key]=nil
        if not job.done then pcall(task.cancel,job.thread) end
    end
    return job.done and job.ok
end
STATE.onCleanup(function()
    for _,job in pairs(streamJobs) do if not job.done then pcall(task.cancel,job.thread) end end
end)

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

function STATE.arrived(startPoint, destination)
    local delta = destination - startPoint
    return math.abs(delta.Y) < 4 and Vector2.new(delta.X,delta.Z).Magnitude < 4
end
local function walkSegment(destination, stillNeeded, forcePath)
    local _, humanoid, root = characterParts()
    if not humanoid or not root or humanoid.Health <= 0 then return false end
    local function needed()
        return root.Parent == player.Character and humanoid.Health > 0 and active() and stillNeeded() and (state.FruitPhase or state.PuddlesPhase or not urgentFruitAvailable())
    end
    local function stopWalking()
        humanoid:MoveTo(root.Position)
        return false
    end
    if not needed() then return stopWalking() end
    if STATE.arrived(root.Position,destination) then return true end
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
        local fetchingFruit = state.FruitRouteActive and player:GetAttribute("CarriedFruit") == nil
        local deadline = os.clock() + 5
        local progressAt = os.clock()
        local previousPosition = root.Position
        local bestDistance = math.huge
        local nextMoveRefresh = os.clock() + 4
        -- Fruit routes time out on stalled progress toward the current waypoint.
        while needed() and (fetchingFruit or os.clock() < deadline) do
            local delta = root.Position - waypoint.Position
            local distance = Vector2.new(delta.X, delta.Z).Magnitude
            if distance < 2.2 then break end
            if fetchingFruit then
                local now = os.clock()
                if distance < bestDistance - 0.5 then
                    bestDistance, progressAt = distance, now
                elseif now - progressAt >= 5 then
                    if direct then
                        humanoid:MoveTo(root.Position)
                        return walkSegment(destination, stillNeeded, true)
                    end
                    return stopWalking()
                end
                if now >= nextMoveRefresh then
                    humanoid:MoveTo(waypoint.Position)
                    nextMoveRefresh = now + 4
                end
            elseif (root.Position - previousPosition).Magnitude > 1 then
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
    return needed() and STATE.arrived(root.Position,destination)
end

local function walkTo(destination, stillNeeded)
    if not destination then return false end
    local best, stalled = math.huge,0
    while active() and stillNeeded() do
        local _, _, root = characterParts()
        if not root then return false end
        local delta = destination - root.Position
        if STATE.arrived(root.Position,destination) then return true end
        if delta.Magnitude < best-1 then best,stalled=delta.Magnitude,0 else stalled+=1 end
        if stalled>=3 then return false end
        local nextPoint = delta.Magnitude > 160 and root.Position + delta.Unit * 160 or destination
        if not active() or not stillNeeded() then return false end
        if not walkSegment(nextPoint, stillNeeded) then return false end
    end
    return false
end

do
    local cooldown = setmetatable({}, {__mode="k"})
    local function trainingActive() return active() and settings.AutoTrain and not state.HunterTeleporting end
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
            if math.abs(part.CFrame.RightVector.Y) < 0.8 then return nil end
            width = size.Y
        end
        local radius = math.max(width, depth)/2
        if radius < 1 or radius > 9 or math.min(width, depth) < radius * 1.25 then return nil end
        local name = part.Name:lower()
        if name:find("stump") or name:find("log") or name:find("trunk") then return radius end
        local c = part.Color
        if c and c.R > c.G * 1.15 and c.G > c.B * 1.15 and c.R > 0.3
            and (size.Y >= 1.5 or part:IsA("MeshPart") or (part:IsA("Part") and part.Shape == Enum.PartType.Cylinder)) then
            return radius
        end
    return nil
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
    return nil
    end

    local preferredPad, preferredRadius, preferredPlot
    local function locate(root, cooldown, plot)
        if preferredPad and preferredPlot==plot and preferredPad:IsDescendantOf(workspace)
            and Zones.plotAt(preferredPad.Position)==plot and (cooldown[preferredPad] or 0)<=os.clock() then
            return preferredPad, preferredRadius
        end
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
        if typeof(plot) == "Instance" then
            for _,item in ipairs(plot:GetDescendants()) do
                if item:IsA("BasePart") then
                    local rank = partScore(item)
                    if rank then consider(item,rank+40,stumpRadius(item)) end
                else inspectText(item) end
            end
        end
        for i, obj in ipairs(workspace:GetDescendants()) do
            if best and score >= 120 then break end
            if i % 1500 == 0 then task.wait(); if not trainingActive() then return end end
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
        state.TrainOnPad = false
        local pad = state.TrainPad
        if pad then
            attempts[pad] = ((attempts[pad] or 0) + 3) % 8
            cooldown[pad] = os.clock() + 8
            if preferredPad==pad then preferredPad=nil end
        end
        state.TrainPad, state.TrainPoint, state.TrainLast = nil, nil, nil
        state.TrainScan = os.clock() + 8
        STATE.trainMessage("Trying a different training position")
    end
    function STATE.ownsBase(plot)
        return plot ~= nil and plot:GetAttribute("OwnerUserId") == player.UserId and Zones.plotOf(player) == plot
    end
    function STATE.trainStep(plot)
        local force = tonumber(player:GetAttribute("Force") or "")
        if not force then STATE.trainMessage("Waiting for Force");return end
        local character, humanoid, root = characterParts()
        if not root or not humanoid or humanoid.Health <= 0 then STATE.trainMessage("Waiting for character");return end
        local function inside()
            return trainingActive() and STATE.ownsBase(plot) and player.Character == character and humanoid.Health > 0 and root.Parent == character and Zones.plotAt(root.Position) == plot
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
            state.TrainPad, state.TrainRadius = pad, radius
            state.TrainPoint = destination(pad, character, humanoid, root, radius)
            if not state.TrainPoint or Zones.plotAt(state.TrainPoint) ~= plot then retryPad();return end
        end
        local point = state.TrainPoint
        local function needed()
            return inside() and state.TrainPoint == point and state.TrainPad:IsDescendantOf(workspace)
                and Zones.plotAt(point) == plot and Zones.plotAt(state.TrainPad.Position) == plot and STATE.trainingIdle(plot)
        end
        if not needed() then return end
        local delta = point-root.Position
        if delta.Magnitude > 4 then
            state.TrainOnPad = false
            STATE.trainMessage("Walking to training area | Force " .. force)
            state.TrainLast = nil
            local dest = delta.Magnitude > 150 and root.Position + delta.Unit * 150 or point
            if not walkSegment(dest,needed) and needed() then retryPad() end
            return
        end
        if state.TrainPad:GetAttribute("TrainingZone") == true and not state.TrainRadius then
            local localPos = state.TrainPad.CFrame:PointToObjectSpace(root.Position)
            local extent = state.TrainPad.Size
            if math.abs(localPos.X)>extent.X/2 or math.abs(localPos.Z)>extent.Z/2 then
                humanoid:MoveTo(point)
                state.TrainLast=nil
                return
            end
        end
        if delta.Magnitude > 1.5 then
            state.TrainLast = nil
            humanoid:MoveTo(point)
            STATE.trainMessage("Entering training area")
            return
        end
        local axe = fruitAxe()
        if axe and axe.Parent ~= character then humanoid:EquipTool(axe) end
        state.TrainOnPad = true
        state.TrainStart = state.TrainStart or force
        if not state.TrainLast then
            state.TrainTicks = 0
            state.TrainChange, state.TrainConfirmed = os.clock(), false
        elseif force > state.TrainLast then
            state.TrainTicks = (state.TrainTicks or 0)+1
            state.TrainChange, state.TrainConfirmed = os.clock(),state.TrainTicks>=2
            if state.TrainConfirmed then
                preferredPad,preferredRadius,preferredPlot = state.TrainPad,state.TrainRadius,plot
            end
        end
        state.TrainLast = force
        local label = "Force " .. force .. " | Gained " .. (force-state.TrainStart)
        if not state.TrainConfirmed and os.clock() - state.TrainChange >= 25 then retryPad();return end
        STATE.trainMessage((state.TrainConfirmed and "Training | " or "Near pad, verifying Force | ") .. label)
    end
end

local function penEggs()
    local ok, eggs = pcall(function()
        return HttpService:JSONDecode(player:GetAttribute("PenEggs"))
    end)
    if not ok or type(eggs) ~= "table" then error("Pen unavailable. Waiting for a valid snapshot.") end
    for key,egg in pairs(eggs) do
        if type(key) ~= "number" or type(egg) ~= "table" or type(egg.Id) ~= "string" then error("Incomplete pen snapshot") end
    end
    return eggs
end

local managedEggPath = "ChopTreeManagedEggs-" .. player.UserId .. ".json"
local managedEggs = {}
pcall(function()
    local saved = HttpService:JSONDecode(hostReadfile(managedEggPath))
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
    pcall(function() hostWritefile(managedEggPath, HttpService:JSONEncode({JobId = game.JobId, Eggs = managedEggs})) end)
end
function STATE.mossTier(tier)
    -- Orchard is the legacy internal name used by the original cycle.
    return tier == "Orchard" or tier == "Moss" or tier == "Moss Egg"
end
local function cycleEgg(id, tier, mutation, giant)
    if not STATE.mossTier(tier) or (mutation or "Normal") ~= "Normal" or (giant or 0) ~= 0 then return false end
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

    for _, tool in ipairs(STATE.inventory()) do
        if cycleTool(tool) then
            return tool
        end
    end
    return nil
end

local function mossCount()
    local count = 0
    for _, tool in ipairs(STATE.inventory()) do
        if cycleTool(tool) then count += 1 end
    end
    return count
end

local function eggIds()
    local ids = {}
    for _, tool in ipairs(STATE.inventory()) do
        local id = tool:GetAttribute("EggId")
        if tool:IsA("Tool") and id then ids[id] = true end
    end
    return ids
end

local function eggBagFull()
    local count = 0
    for _ in pairs(eggIds()) do count += 1 end
    return count >= Config.InventoryMax.Eggs
end

local function petInventoryFull()
    local _,count = STATE.petIds()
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
    for _, tool in ipairs(STATE.inventory()) do
        local species = tool:GetAttribute("PetSpecies")
        if tool:IsA("Tool") and type(tool:GetAttribute("PetId")) == "string"
            and type(species) == "string" and tool:GetAttribute("Locked") ~= true
            and (species == "Bunny") == bunnies then
            table.insert(result, tool)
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

local function leavePlot(plot, stillNeeded)
    local _, _, root = characterParts()
    if not root then return false end
    if Zones.isInPen(plot, root.Position) then
        local pen = Zones.pen(plot)
        if not pen then return false end
        if not walkTo(penPoint(plot, pen.d1 + 4), stillNeeded) then return false end
        if not walkTo(penPoint(plot, pen.d1 - 10), stillNeeded) then return false end
    end
    if Zones.plotAt(root.Position) == plot then
        if not walkTo(penPoint(plot, 18), stillNeeded) then return false end
        if not walkTo(penPoint(plot, -18), stillNeeded) then return false end
    end
    return true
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
        if not leavePlot(plot,walkingNeeded) and not withinReach() then return true end
        local front = Vector3.new(-spot.X, 0, -spot.Z)
        if front.Magnitude < 0.1 then front = Vector3.new(1, 0, 0) end
        local destination = spot + front.Unit * math.min(14, reach * 0.6) + Vector3.new(0, 3, 0)
        if not withinReach() then walkTo(destination, walkingNeeded) end
        if not withinReach() then
            status("Pet seller route blocked; retrying from the open side")
            return true
        end
    end
    if not active() or not settings.Sell or settings.AutoTrain or puddlesPriority() or not STATE.ownsBase(plot) then return true end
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
    if player.Character ~= humanoid.Parent or humanoid.Health <= 0 or player:GetAttribute("InventoryReady") ~= true then
        status("Pet sale unconfirmed. Waiting for inventory.")
        return true
    end
    local remaining = STATE.petIds()
    local sold = 0
    for _, id in ipairs(ids) do if not remaining[id] then sold += 1 end end
    state.Sold += sold
    state.LastPetSale.Confirmed = sold
    salePending = sold == 0
    status("Removed from inventory: " .. sold .. " pets. Bunnies kept")
    if active() and settings.Sell and sold > 0 then
        status("Returning to your plot after sale")
        enterPlot(plot, stillNeeded)
    end
    return true
end

local function snipeQuoteAllowed(fruit, group, offer)
    if not validFruitNames[fruit] or not table.find(settings.SnipeFruits, fruit) then return false,"fruit is unchecked" end
    if type(group) ~= "table" or group.Tier ~= fruit or group.Name ~= fruit or type(group.Key) ~= "string" then return false,"invalid group" end
    local cap = STATE.snipeCap(group.Mutation, group.Giant)
    if cap == nil then return false,"no applicable cap" end
    if type(offer) ~= "table" or type(offer.Id) ~= "string" or offer.Id == "" then return false,"listing ID missing" end
    if offer.Mine ~= false then return false,offer.Mine and "your own listing" or "listing ownership missing" end
    if offer.Currency ~= nil and offer.Currency ~= "Points" then return false,"listing currency is not Points" end
    if (offer.GroupKey ~= nil and offer.GroupKey ~= group.Key)
        or (offer.Fruit ~= nil and offer.Fruit ~= fruit)
        or (offer.Mutation ~= nil and offer.Mutation ~= group.Mutation)
        or (offer.Giant ~= nil and offer.Giant ~= (group.Giant or 0)) then return false,"listing differs from its group" end
    if not wholePoints(offer.Price) or offer.Price < MarketConfig.MinPrice then return false,"invalid listing price" end
    if offer.Price > cap then return false,"over cap of " .. cap .. " P" end
    if offer.EndsAt ~= nil and (type(offer.EndsAt) ~= "number" or offer.EndsAt <= workspace:GetServerTimeNow()) then return false,"listing expired or expiry invalid" end
    if snipeLedger.Pending[offer.Id] then return false,"listing purchase already pending" end
    return true
end
state.SnipeQuoteAllowed = snipeQuoteAllowed
local snipeSeen = {}
local function buyerLimit(price)
    if settings.SnipeTotalLimit > 0 and snipeLedger.Spent + price > settings.SnipeTotalLimit then
        return "total spending cap reached"
    end
    local balance = player:GetAttribute("TimePoints")
    if type(balance) ~= "number" then return "Points balance unavailable" end
    if balance < price then return "insufficient Points" end
    return nil
end

local function snipeBuy(fruit, group, offer)
    if state.SnipeDryRun or not active() or not settings.SnipeEnabled or state.HunterTeleporting or snipeLedgerError
        or next(snipeLedger.Pending) or not snipeQuoteAllowed(fruit, group, offer) or (snipeSeen[offer.Id] or 0) > os.clock() then return end
    local blocked = buyerLimit(offer.Price)
    if blocked then snipeStatus(fruit .. " | " .. blocked,"Skipped");return end
    state.SnipeBuying = true
    state.SnipePurchaseMutation = group.Mutation
    state.SnipePurchaseGiant = group.Giant or 0
    state.SnipePurchaseFruit = fruit
    snipeLedger.Pending[offer.Id] = offer.Price
    snipeLedger.ReservedKey = STATE.protectionKey(fruit,group.Mutation,group.Giant,offer.FruitUid)
    state.QuoteExpires = offer.EndsAt
    if not saveSnipeLedger() then
        snipeLedger.Pending[offer.Id],snipeLedger.ReservedKey=nil,nil
        state.SnipeBuying = false
        snipeStatus(snipeLedgerError)
        return
    end
    snipeStatus(fruit .. " at " .. offer.Price .. " P","Snipe Attempted")
    local ok, answer = pcall(marketCall, "buy", offer.Id, "Points", offer.Price)
    local code = ok and type(answer) == "table" and answer.code or "Uncertain"
    if code == "Bought" or code == "Inbox" then
        snipeLedger.Spent += offer.Price
        snipeLedger.Bought += 1
        snipeLedger.Pending[offer.Id] = nil
        snipeSeen[offer.Id] = os.clock()+300
        snipeLedger.Protected[snipeLedger.ReservedKey] = true
        snipeLedger.ReservedKey = nil
        state.SnipeLastPurchase = {Id = offer.Id, Fruit = fruit, Mutation = group.Mutation, Giant = group.Giant or 0, Price = offer.Price, Code = code}
        saveSnipeLedger()
        snipeStatus(string.format("%s: %s%s %s for %s P%s", code, snipeGiant(group.Giant) and "Giant " .. tostring(group.Giant) .. "% " or "", group.Mutation, fruit, tostring(offer.Price), code == "Inbox" and " (claim in market inbox)" or ""),"Bought")
    elseif code == "Gone" or code == "PriceUp" or code == "Later" or code == "Cancelled" or code == "Refunded" then
        snipeLedger.Pending[offer.Id] = nil
        snipeLedger.ReservedKey = nil
        if code=="Gone" then snipeSeen[offer.Id] = os.clock()+60 end
        saveSnipeLedger();snipeStatus("Skipped listing | " .. marketReason(answer),"Skipped")
    else
        setSetting("SnipeEnabled", false)
        if state.Controls and state.Controls.SnipeEnabled then pcall(function() state.Controls.SnipeEnabled:Set(false, true) end) end
        snipeStatus("Buyer paused with points reserved | " .. (ok and marketReason(answer) or tostring(answer)),"Error")
    end
    state.SnipeBuying = false
end

task.spawn(function()
    hostSetthreadidentity(8)
    local index = 0
    local previewRemaining = 0
    local nextScan = 0
    while STATE.alive() do
        for id,expiry in pairs(snipeSeen) do if expiry <= os.clock() then snipeSeen[id]=nil end end
        if state.SnipePreviewRequested then
            state.SnipePreviewRequested = false
            previewRemaining = #fruitNames
            if #fruitNames==0 or not snipeHasTargets() then
                previewRemaining=0
                state.SnipeDryRun = false
                snipeStatus("Enable a target and set its Points cap.","Test Cancelled")
                task.wait(2)
                continue
            end
            index = 0
        end
        local preview = previewRemaining > 0
        if (active() and settings.SnipeEnabled or preview) and not state.HunterTeleporting and os.clock() >= math.max(nextScan,marketNextRead) then
            nextScan = os.clock() + 0.25
            local ok, err = pcall(function()
                if not preview and (snipeLedgerError or next(snipeLedger.Pending)) then
                    snipeStatus(snipeLedgerError or "Uncertain purchase reserved; check history and resolve with buyer off");return
                end
                local selected = fruitNames
                if #selected == 0 or not snipeHasTargets() then previewRemaining=0; snipeStatus("Enable a target and set its Points cap.","Setup Required");return end
                index = index % #selected + 1
                local scanLabel = selected[index]
                state.SnipeCurrentFruit = scanLabel
                if preview then previewRemaining -= 1 end
                state.SnipeChecks += 1
                state.SnipeLastCheck = os.time()
                snipeStatus(string.format("#%d %s (%d/%d)",state.SnipeChecks,scanLabel,index,#selected),preview and "Dry Run" or "Scanning")
                local answer = marketCall("groups","Fruit","Points",scanLabel,true)
                if type(answer) ~= "table" or not answer.ok or type(answer.groups) ~= "table" then
                    local reason = type(answer) == "table" and answer.ok and "groups payload missing" or marketReason(answer)
                    snipeStatus("Could not read " .. scanLabel .. " | " .. reason,"Error")
                    return
                end
                local matches = {}
                for _, group in pairs(answer.groups) do
                    if type(group) ~= "table" or not validFruitNames[group.Name] or group.Tier ~= group.Name or type(group.Key) ~= "string"
                        or not wholePoints(group.Lowest) or type(group.Count) ~= "number" or type(group.Mine) ~= "number" then
                        snipeStatus(scanLabel .. " | skipped malformed listing group","Skipped")
                        continue
                    end
                    if group.Name == scanLabel then
                        table.insert(matches,group)
                    end
                end
                table.sort(matches, function(a,b) return a.Lowest < b.Lowest end)
                local passed = 0
                if #matches == 0 then snipeStatus(scanLabel .. " | no listing groups returned","Scanning") end
                for _, group in ipairs(matches) do
                    if not STATE.alive() or state.HunterTeleporting then break end
                    local fruit = group.Name
                    local label = string.format("%s%s %s",snipeGiant(group.Giant) and ("Giant " .. group.Giant .. "% ") or "",tostring(group.Mutation or "Normal"),fruit)
                    local cap = STATE.snipeCap(group.Mutation, group.Giant)
                    local reason = not table.find(settings.SnipeFruits,fruit) and "fruit is unchecked"
                        or (group.Count <= group.Mine and "only your listings") or (not cap and "no applicable cap")
                        or (group.Lowest > (cap or -1) and ("over cap of " .. tostring(cap) .. " P"))
                    if reason then
                        snipeStatus(label .. " | " .. group.Lowest .. " P | skipped: " .. reason,preview and "Dry Run" or "Skipped")
                        continue
                    end
                    snipeStatus(label .. " | from " .. group.Lowest .. " P | checking offers", "Listing Found")
                    if not preview and (state.SnipeDryRun or not active() or not settings.SnipeEnabled) then break end
                    local offers = marketCall("offers","Fruit","Points",fruit,group.Key,1)
                    if type(offers) ~= "table" or not offers.ok or type(offers.entries) ~= "table" then
                        local details = type(offers) == "table" and offers.ok and "entries payload missing" or marketReason(offers)
                        snipeStatus(label .. " | could not load offers | " .. details,"Error")
                        continue
                    end
                    if #offers.entries == 0 then snipeStatus(label .. " | the listing is no longer available","Skipped") end
                    local function price(entry)
                        return type(entry) == "table" and wholePoints(entry.Price) and entry.Price or math.huge
                    end
                    table.sort(offers.entries,function(a,b) return price(a)<price(b) end)
                    for _, offer in ipairs(offers.entries) do
                        if not STATE.alive() then break end
                        local allowed, why = snipeQuoteAllowed(fruit,group,offer)
                        if allowed then
                            why = buyerLimit(offer.Price)
                            allowed = why == nil
                        end
                        local labelWithPrice = label .. " | " .. (type(offer) == "table" and tostring(offer.Price) or "?") .. " P"
                        snipeStatus(labelWithPrice .. (allowed and " | passed filter" or " | skipped: " .. why),preview and "Dry Run" or (allowed and "Listing Found" or "Skipped"))
                        if allowed then
                            passed += 1
                            if not preview and not state.SnipeDryRun and not next(snipeLedger.Pending) then snipeBuy(fruit,group,offer) end
                        end
                    end
                end
                state.SnipeLastScan = {Fruit=scanLabel,At=state.SnipeLastCheck,Matches=passed,Preview=preview,Partial=answer.more==true}
                if answer.more == true then snipeStatus(scanLabel .. " | server returned a partial market snapshot; more may exist") end
            end)
            if not ok then
                if state.SnipeBuying then
                    state.SnipeBuying = false
                    setSetting("SnipeEnabled",false)
                    if state.Controls then state.Controls.SnipeEnabled:Set(false,true) end
                end
                snipeStatus("Scan error | " .. tostring(err),"Error")
                nextScan = os.clock() + 5
            end
            if preview and previewRemaining == 0 and not state.SnipePreviewRequested then
                state.SnipeDryRun = false
                local errorMessage = state.SnipeTestError
                snipeStatus(errorMessage or "Test finished. Auto-buy is off. See the activity log.",errorMessage and "Test Finished With Errors" or "Test Complete")
            end
        elseif not settings.SnipeEnabled and not preview then
            if state.SnipePhase ~= "Test Complete" and state.SnipePhase ~= "Test Cancelled" and state.SnipePhase ~= "Test Finished With Errors" then snipeStatus("Auto-buy is off.","Off") end
        elseif not settings.Enabled then
            snipeStatus("Paused by main automation switch","Paused")
        end
        task.wait(0.25)
    end
end)

local preferFruitListing = true
local function marketFruitTool()
    if not settings.FruitMarket then return nil end
    for _,tool in ipairs(STATE.inventory()) do
        if STATE.sellable(tool,"Fruit") then return tool end
    end
    return nil
end

task.spawn(function()
    hostSetthreadidentity(8)
    while STATE.alive() do
        if active() and not state.SaleUncertain and (settings.Market or settings.FruitMarket) and not state.FruitPhase and not state.HunterTeleporting then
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
                    if not STATE.sellable(tool,"Fruit") then return end
                    handle, kind = tool, "Fruit"
                else
                    if not STATE.sellable(tool,"Pet") then return end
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
    for _, tool in ipairs(STATE.inventory()) do
        if tool:IsA("Tool") and tool:GetAttribute("Fruit") and tool:GetAttribute("Secured") == true then count += 1 end
    end
    return count
end

local securedTools = setmetatable({}, {__mode = "k"})
local function updateSecuredFruitTools(initial)
    for _, tool in ipairs(STATE.inventory()) do
        if tool:IsA("Tool") and tool:GetAttribute("Fruit") and tool:GetAttribute("Secured") == true and not securedTools[tool] then
            securedTools[tool] = true
            if not initial then
                state.FruitSecured += 1
                state.LastSecuredFruit = {Uid=tool:GetAttribute("FruitUid"), Giant=tool:GetAttribute("Giant") or 0, Fruit = tool:GetAttribute("Fruit"), Mutation = tool:GetAttribute("Mutation"), At = os.clock()}
                local attempt = state.HunterPickupAttempt
                if settings.MutationHunter and isRareFruit(tool) and attempt and attempt.RunId == runId
                    and attempt.Fruit == tool:GetAttribute("Fruit") and attempt.Mutation == tool:GetAttribute("Mutation")
                    and os.clock() - attempt.At < 180 then state.HunterGoalSecured = state.LastSecuredFruit end
                state.LastFruitOutcome = "Secured " .. tool:GetAttribute("Fruit")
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
    if settings.MutationHunter and not settings.AutoTrain then
        local all = {}
        for index in ipairs(Trees.Zones) do table.insert(all, index) end
        return all
    end
    return table.clone(settings.FruitZones)
end

local function fruitAllowed(index)
    if not active() or puddlesPriority() or not Trees.Zones[index] then return false end
    if settings.MutationHunter and not settings.AutoTrain then return true end
    return (settings.MutationHunter or settings.FruitFarm or settings.FruitPriority)
        and table.find(settings.FruitZones, index) ~= nil
end

local function priorityMutation(target)
    local mutation = target:GetAttribute("Mutation")
    return (mutation and mutation ~= "" and mutation ~= "Normal") or (tonumber(target:GetAttribute("Giant")) or 0) > 0
end

local function fruitTargetAllowed(target, index)
    if settings.FruitPriority and active() and not puddlesPriority() and Trees.Zones[index] and priorityMutation(target) then return true end
    if settings.MutationHunter then return fruitAllowed(index) and isRareFruit(target) end
    return fruitAllowed(index) and (settings.FruitFarm or (settings.FruitPriority and isRareFruit(target)))
end

function STATE.dropZone(drop)
    local fruit = drop:GetAttribute("Fruit")
    local index = tonumber(drop:GetAttribute("ZoneIndex") or drop:GetAttribute("Zone") or "")
    if index and Trees.Zones[index] and Trees.Zones[index].Fruit==fruit then return index end
    return zoneByFruit[fruit] or nil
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
STATE.zoneSamples=setmetatable({}, {__mode="k"})
function STATE.observedZone(zone)
    local folder=zone and zone:FindFirstChild("Trees")
    if not folder or not zone:FindFirstChild("Ground") then return false,0 end
    local count=0
    for _,tree in ipairs(folder:GetChildren()) do
        if tree:IsA("Model") then
            if tree:GetAttribute("Health")==nil or not tree:FindFirstChild("TrunkBase") then return false,count end
            count+=1
            if STATE.learnMutation then STATE.learnMutation(tree:GetAttribute("Mutation")) end
        end
    end
    if not workspace.StreamingEnabled then return true,count end
    local previous=STATE.zoneSamples[folder]
    local epoch=TreeModule:GetAttribute("CurtainOpenAt")
    if not previous or previous.count~=count or previous.epoch~=epoch or os.clock()-previous.last>45 then
        STATE.zoneSamples[folder]={count=count,epoch=epoch,at=os.clock(),last=os.clock()}
        return false,count
    end
    previous.last=os.clock()
    return os.clock()-previous.at >= (count==0 and 1 or 0.3),count
end
task.spawn(function()
    hostSetthreadidentity(8)
    local requestedReset = {}
    while STATE.alive() do
        if active() and not puddlesPriority() and (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter) then
            local scanned, scanError = pcall(function()
            local scanZones = effectiveFruitZones()
            if settings.FruitPriority then
                scanZones = {}
                for index in ipairs(Trees.Zones) do scanZones[index] = index end
            end
            local resetNow = TreeModule:GetAttribute("CurtainOpenAt") or 0
            if settings.MutationHunter and state.HunterObservationReset ~= resetNow then
                state.HunterObservationReset = resetNow
                STATE.resetHunterScan()
            end
            if not settings.FruitPriority and settings.MutationHunter and state.FruitPhase and state.FruitTarget then
                local targetZone = state.FruitTarget.Index or zoneByFruit[state.FruitTarget.Fruit]
                if targetZone then scanZones = {targetZone} end
            end
            local visited = 0
            for _, index in ipairs(scanZones) do
                if not active() or puddlesPriority() then break end
                if not settings.FruitPriority and not fruitAllowed(index) then continue end
                local point = zoneStreamPoint(index)
                if point then
                    state.FruitZoneLoading = Trees.Zones[index].Fruit
                    local ok = requestArea(point)
                    if not STATE.alive() then return end
                    local lobby=workspace:FindFirstChild("Lobby")
                    local zones=lobby and lobby:FindFirstChild("TreeZones")
                    local zone=zones and zones:FindFirstChild("Zone"..index)
                    local loaded,count = STATE.observedZone(zone)
                    loaded = loaded and ok == true
                    state.FruitZoneLoads[index] = {Loaded=loaded,Trees=count,At=os.clock(),Error=not ok and "Area not loaded" or nil}
                    if settings.MutationHunter and loaded then inspectHunterZone(index) end
                    local reset = TreeModule:GetAttribute("CurtainOpenAt") or 0
                    if loaded and fruitAllowed(index) and settings.FruitFarm and requestedReset[index] ~= reset then
                        requestedReset[index] = reset
                        state.FruitRunRequested = true
                    end
                end
                visited += 1
                local located = state.HunterLocatedTarget
                if not settings.FruitPriority and settings.MutationHunter and located and located.Drop and located.Drop.Parent and not state.FruitPhase then break end
                task.wait(settings.MutationHunter and 0.04 or 0.15)
            end
            if settings.MutationHunter and visited == #Trees.Zones then
                state.HunterScanPasses += 1
                state.HunterScanCompletedAt = os.clock()
            end
            end)
            if not scanned and STATE.alive() then warn("Zone scan: "..tostring(scanError)) end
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
-- Orient the return route using the zone and the lobby, even on rotated maps.
function STATE.gate()
    local lobby = workspace:FindFirstChild("Lobby")
    local curtain = lobby and lobby:FindFirstChild("ForestCurtain")
    if not curtain then return nil end
    local center = curtain:GetPivot().Position
    local first = zoneStreamPoint(1)
    local heading = first and (first-center) or center
    local flat = Vector3.new(heading.X,0,heading.Z)
    if flat.Magnitude<1 then return nil end
    local axis = flat.Unit
    local gate=Vector3.new(center.X,first and first.Y or 3,center.Z)
    return gate,axis,gate-axis*18
end

do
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

    local function pathTo(startPoint, goal, agent)
        local path = PathfindingService:CreatePath(agent)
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
                print(string.format("[Fruit Route] %s | %.1f studs | ~%.1fs at current WalkSpeed",route.name,route.distance,route.distance/speed))
                if not best or (best.tight and not route.tight)
                    or (best.tight==route.tight and not preferEntrance and route.distance<best.distance) then best=route end
                if preferEntrance and not route.tight then break end
            else
                print("[Fruit Route] " .. spec.name .. " unavailable | " .. reason)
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
            print(string.format("[Fruit Route] LOOKAHEAD | tier %s | %d zone(s) | Zone%d to Zone%d%s",tier,span,currentZone,currentZone+direction*span,
                #skipped>0 and ((reduced and " | fallback; skipped " or " | skipped ")..table.concat(skipped,", ")) or ""))
            chosen.lookaheadSpan, chosen.lookaheadTier = span, tier
            return chosen,goal
        end
        if #skipped>0 then
            print("[Fruit Route] LOOKAHEAD | original checkpoints | skipped "..table.concat(skipped,", "))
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
            print("[Fruit Route] LOOKAHEAD | fallback to original checkpoint reroute")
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

    local function navigate(destination, zone, needed, running)
        local fruit = player:GetAttribute("CarriedFruit")
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local human = character and character:FindFirstChildOfClass("Humanoid")
        if not root or not human or human.Health <= 0 then return "Character is unavailable" end
        local center, axis
        if destination then
            local delta = root.Position-destination
            local flat = Vector3.new(delta.X,0,delta.Z)
            if flat.Magnitude<=WAYPOINT_REACH then return "Reached" end
            axis = flat.Unit
            center = destination+axis*18
        else
            center, axis = STATE.gate()
            if not center then return "ForestCurtain return reference is unavailable" end

        end
        local sideways = Vector3.new(-axis.Z,0,axis.X)

        local avoidedParts, avoidedSpots = {}, {}
        local function routeClearance()
            local folders, parts, spots = treeFolders(), {}, {}
            local now = os.clock()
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
            return TreeModule and TreeModule:GetAttribute("CurtainClosed") == true
        end
        local function stillCarrying()
            return running() and sameCharacter() and (not needed or needed())
                and player:GetAttribute("CarriedFruit")==fruit and not curtainClosed()
        end
        -- Main inventory accounting verifies the fruit after the crossing.
        local function waitForDelivery()
            if player:GetAttribute("CarriedFruit")~=nil then
                local limit=os.clock()+2
                while stillCarrying() and os.clock()<limit do task.wait(0.05) end
            end
            if player:GetAttribute("CarriedFruit")~=nil then return "Still carrying" end
            if sameCharacter() and safeSide(root.Position) then return "Crossed" end
            return "Carry ended outside the safe corridor"
        end
        local function walk(route, onStart)
            for index, step in ipairs(route.waypoints) do
                if not stillCarrying() then return false,"carry ended, curtain closed, or test stopped" end
                if horizontal(root.Position,step.Position) <= WAYPOINT_REACH then continue end
                if step.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
                human:MoveTo(step.Position)
                if onStart then
                    onStart()
                    onStart = nil
                end
                local best, progressAt, refreshAt = horizontal(root.Position,step.Position),os.clock(),os.clock()+4
                while stillCarrying() do
                    local distance, now = horizontal(root.Position,step.Position),os.clock()
                    if distance <= WAYPOINT_REACH then break end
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
                avoidedParts[trunk] = os.clock()+AVOID_SECONDS
                print("[Fruit Route] TRUNK | possible collision at "..trunk.Name.." | temporarily avoiding it")
            else
                table.insert(avoidedSpots,{position=origin+forward*math.min(5,horizontal(origin,blockedPoint)),untilTime=os.clock()+AVOID_SECONDS})
                print("[Fruit Route] RECOVERY | obstacle not identified | avoiding the stalled approach")
            end
        end

        local function chooseRoute(origin, depth, maxSpan, recovering, active)
            local clearance = routeClearance()
            local distance = horizontal(origin,center-axis*depth)
            -- Retain the main player-avoidance lanes when the inward lane is threatened.
            local ahead = (origin-center):Dot(axis)
            if not destination and ahead>120 then
                local threats = carryThreats()
                local lane = math.clamp((origin-center):Dot(sideways),-40,40)
                local middle = center+axis*(ahead-90)
                local straight = middle+sideways*lane
                local best, score = straight, carryRouteScore(origin,straight,threats)
                for _, offset in ipairs({-40,-22,0,22,40}) do
                    local point = middle+sideways*offset
                    local cost = carryRouteScore(origin,point,threats)
                    if cost<score then best,score=point,cost end
                end
                if best~=straight then
                    local detour = candidate("player avoidance",origin,{best},active,clearance)
                    if detour then return detour,best,true end
                end
            end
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
                    print("[Fruit Route] PREFETCH | Ready: "..nextRoute.name)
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
            print("[Fruit Route] [Fallback: Brute-Force]")
            local target = center-axis*depth
            local side = Vector3.new(-axis.Z,0,axis.X)
            local sign = stalls%2==0 and 1 or -1
            local last = root.Position
            local nextCheck = os.clock()+0.45
            local nextScan = 0
            local job
            while stillCarrying() do
                local position, now = root.Position, os.clock()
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
                                print("[Fruit Route] [Route Found: Auto-Resuming Route] "..route.name)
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
                                print("[Fruit Route] Scan error | "..tostring(route))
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
            while stillCarrying() and player.GameplayPaused do task.wait(0.1) end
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
                            print("[Fruit Route] PREFETCH | Handoff: "..route.name)
                        end
                    end
                end
                if not route then
                    needPush = true
                    print("[Fruit Route] PREFETCH | Replanning from current position: "..reason)
                end
            end
            if not route and not needPush then
                route, goal, checkpoint = chooseRoute(origin,depth,maxSpan,stalls>0,stillCarrying)
            end
            if not running() then return "Stopped" end
            if not route then
                if not needPush then maxSpan = maxSpan>3 and 3 or 1 end
                route, goal, checkpoint = pushUntilRoute(stalls>0)
                if not route then break end
                origin = root.Position
            end
            do
                local activeTier = route.lookaheadTier and (" | active tier "..route.lookaheadTier) or ""
                if route.tight then
                    print("[Fruit Route] CLEARANCE | tight passage; using a standard walkable route")
                end
                print(string.format("[Fruit Route] %s %d | %s | %.1f studs%s",checkpoint and "Checkpoint leg" or destination and "Outbound leg" or "Safe-zone leg",leg,route.name,route.distance,activeTier))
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
                    print("[Fruit Route] Safe side reached. Checking delivery.")
                    local result = waitForDelivery()
                    if result ~= "Still carrying" then return result end
                    stalls += 1
                    if depth==34 then return "Fruit still carried inside safe zone" end
                    if depth == 18 then
                        depth = 34
                        print("[Fruit Route] Still carrying. Checking the deeper lobby waypoint.")
                    end
                elseif not reached then
                    if not stillCarrying() then break end
                    stalls += 1
                    local span = route.lookaheadSpan or maxSpan
                    maxSpan = span>=5 and 3 or 1
                    print("[Fruit Route] Replan | "..reason)
                    print("[Fruit Route] LOOKAHEAD | blocked; fallback to tier "..(maxSpan==3 and "2-3" or "1"))
                    if blockedPoint then rememberBlock(blockedPoint) end
                else
                    stalls += 1
                    maxSpan = 1
                    print("[Fruit Route] Route ended without enough inward progress. Replanning.")
                end
            end
        end
        if sameCharacter() and STATE.alive() then
            human:MoveTo(root.Position)
        end
        if not destination and player:GetAttribute("CarriedFruit") == nil then return waitForDelivery() end
        if not running() then return "Stopped" end
        if not sameCharacter() then return "Character changed before delivery" end
        if curtainClosed() then return "Curtain closed before delivery" end
        return destination and "Target changed" or "Carried fruit changed before delivery"
    end


    function STATE.routeFruit(destination, index, needed)
        local token = {}
        state.RouteToken = token
        local function valid()
            return state.RouteToken==token and active() and not state.HunterTeleporting
        end
        local ok, result = pcall(navigate,destination,index,needed,valid)
        if state.RouteToken==token then state.RouteToken=nil end
        if not ok then
            warn("[Fruit Route] "..tostring(result))
            return false
        end
        return result=="Reached" or result=="Crossed"
    end
end

local function bringFruitHome()
    local carried = player:GetAttribute("CarriedFruit")
    if carried == nil then return true end
    local center,_,exit = STATE.gate()
    if not center then return false end
    local expected = state.PendingDelivery
    local before = expected and expected.Before or state.FruitSecured
    state.FruitReturnPoint = exit
    local crossed = STATE.routeFruit(nil,nil,nil)
    if player:GetAttribute("CarriedFruit") ~= nil then return false end
    local deadline = os.clock()+3
    local function delivered()
        local found = state.LastSecuredFruit
        if state.FruitSecured<=before or not found then return false end
        if not expected then return found.Fruit == carried end
        if expected.Uid and found.Uid then return tostring(found.Uid)==tostring(expected.Uid) end
        return expected.Fruit==found.Fruit and (expected.Mutation or "Normal")== (found.Mutation or "Normal")
            and expected.Giant==found.Giant
    end
    repeat updateSecuredFruitTools(false); if delivered() then break end; task.wait(0.05) until os.clock()>=deadline
    state.PendingDelivery=nil
    if crossed and delivered() then
        state.LastFruitOutcome = "Secured " .. tostring(carried)
        status(state.LastFruitOutcome)
    else
        state.FruitUnconfirmed=(state.FruitUnconfirmed or 0)+1
        state.LastFruitOutcome = "Delivery not confirmed for " .. tostring(carried)
        status(state.LastFruitOutcome)
        return false
    end
    return true
end



local function fruitGuidePoints(center, outward, target)
    local lobby = workspace:FindFirstChild("Lobby")
    for _, name in ipairs({"FruitGuideTrail","FruitGuide","ChevronPath"}) do
        local guide = (lobby and lobby:FindFirstChild(name)) or workspace:FindFirstChild(name)
        if not guide then continue end
        local points, seen = {}, {}
        for _, marker in ipairs(guide:GetDescendants()) do
            if not marker:IsA("Attachment") and not marker:IsA("BasePart") then continue end
            local order = tonumber(marker:GetAttribute("PathOrder") or marker:GetAttribute("WaypointIndex") or marker.Name:match("(%d+)$"))
            if not order then continue end
            if seen[order] then points={};break end
            seen[order] = true
            local position = marker:IsA("Attachment") and marker.WorldPosition or marker.Position
            if position then table.insert(points,{order=order,point=position}) end
        end
        if #points < 2 then continue end
        table.sort(points,function(a,b) return a.order<b.order end)
        local first, last = points[1].point, points[#points].point
        if (first-center).Magnitude > 28 or (last-target).Magnitude > 18 then continue end
        local valid, depth = true, -math.huge
        for _, point in ipairs(points) do
            local nextDepth = (point.point-center):Dot(outward)
            if nextDepth < depth-2 then valid=false;break end
            depth = nextDepth
        end
        if valid then return points end
    end
    return nil
end

local function walkFruitLine(point, needed)
    if walkTo(point,needed) then return true end
    if not active() or not needed() then return false end
    local _, human, root = characterParts()
    if not human or not root then return false end
    local dx, dz = point.X-root.Position.X, point.Z-root.Position.Z
    local direction = Vector3.new(dx,0,dz)
    if direction.Magnitude < 0.5 then return false end
    local side = Vector3.new(-direction.Unit.Z,0,direction.Unit.X)
    for _, sign in ipairs({1,-1}) do
        local nudge = root.Position + side * (5*sign)
        if directRouteClear(root.Position,nudge,human,root) then
            status("Fruit route blocked. Nudging clear and retrying.")
            if walkTo(nudge,needed) then return walkTo(point,needed) end
            return false
        end
    end
    return false
end

local function approachForest(plot, stillNeeded, target)
    if not leavePlot(plot, stillNeeded) then return false end
    local _, _, root = characterParts()
    local center,outward = STATE.gate()
    if not root or not center then return false end
    if target then
        local guide = fruitGuidePoints(center,outward,target)
        if guide then
            status("Following ordered fruit guide markers.")
            local rootDepth = (root.Position-center):Dot(outward)
            for _, marker in ipairs(guide) do
                if (marker.point-center):Dot(outward) < rootDepth-3 then continue end
                if not walkFruitLine(marker.point,stillNeeded) then return false end
            end
            return true
        end
    end
    if (root.Position-center):Dot(outward) < 8 then
        status("Crossing the border along the farm entrance.")
        if not walkFruitLine(center-outward*12,stillNeeded) then return false end
        if not walkFruitLine(center+outward*16,stillNeeded) then return false end
    end
    return true
end

local dropRetries = setmetatable({}, {__mode = "k"})
local treeRetries = setmetatable({}, {__mode = "k"})
local function dropAvailable(drop, index, sourceId)
    if not drop.Parent or not drop:IsA("Model") or not fruitTargetAllowed(drop, index) then return false end
    if not STATE.canChop(drop, index) then return false end
    local info = Trees.Zones[index]
    if not info or drop:GetAttribute("Fruit") ~= info.Fruit then return false end
    local zone=STATE.dropZone(drop)
    if zone ~= index then
        local source=drop:GetAttribute("TreeId") or drop:GetAttribute("SourceTreeId")
        if zone or (drop:GetAttribute("ZoneIndex") or drop:GetAttribute("Zone")) ~= nil or not sourceId or not source or tostring(sourceId)~=tostring(source) then return false end
    end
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

-- Both modes scan the forest folders. Also reject trunks inside any player plot,
-- including the stump used as a training pad.
local function forestTrunk(tree)
    local trunk = tree:FindFirstChild("TrunkBase")
    if not trunk or not trunk:IsA("BasePart") or Zones.plotAt(trunk.Position) then return nil end
    return trunk
end

local function treeAvailable(tree, index)
    return STATE.zoneStrength(index) and tree.Parent ~= nil and forestTrunk(tree) ~= nil
        and STATE.canChop(tree, index) and fruitTargetAllowed(tree, index)
        and (tree:GetAttribute("Health") or 0) > 0
        and TreeModule:GetAttribute("CurtainClosed") ~= true
        and os.clock() >= (treeRetries[tree] or 0)
end

local function targetAvailable(entry)
    if entry.Kind == "Drop" then return dropAvailable(entry.Drop, entry.Index) end
    return treeAvailable(entry.Drop, entry.Index)
end

local function availableFruitTargets(includeTrees, rareOnly, treesOnly, mutationsOnly)
    local _, _, root = characterParts()
    local ranked = {}
    local function add(target, index, kind)
        local entry = fruitPriority(target, root and root.Position)
        entry.Index, entry.Kind = index, kind
        table.insert(ranked, entry)
    end
    local folder = not treesOnly and workspace:FindFirstChild("GroundFruits")
    if folder then
        for _, drop in ipairs(folder:GetChildren()) do
            local index = STATE.dropZone(drop)
            if dropAvailable(drop, index) and (not mutationsOnly or priorityMutation(drop)) and (not rareOnly or isRareFruit(drop)) then add(drop, index, "Drop") end
        end
    end
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    if zones and fruitAxe() then
        local indices = effectiveFruitZones()
        if settings.FruitPriority then
            indices = {}
            for index in ipairs(Trees.Zones) do indices[index] = index end
        end
        for _, index in ipairs(indices) do
            if not STATE.zoneStrength(index) then continue end
            local zone = zones:FindFirstChild("Zone" .. index)
            local trees = zone and zone:FindFirstChild("Trees")
            if trees then
                for _, tree in ipairs(trees:GetChildren()) do
                    if treeAvailable(tree, index) and (not mutationsOnly or priorityMutation(tree)) and (not rareOnly or isRareFruit(tree))
                        and (includeTrees or ((settings.FruitPriority or settings.MutationHunter) and isRareFruit(tree))) then add(tree, index, "Tree") end
                end
            end
        end
    end
    table.sort(ranked, higherFruitPriority)
    return ranked
end

inspectHunterZone = function(index)
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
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
            if drop:IsA("Model") and STATE.dropZone(drop) == index then observe(drop, "Drop") end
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

local readyFruitTarget
local nextMutationScan = 0
local mutationTargets = {}
local function urgentMutationTarget()
    if not active() or puddlesPriority() or not settings.FruitPriority
        or TreeModule:GetAttribute("CurtainClosed") == true or securedFruitCount() >= Config.InventoryMax.Fruits then return nil end
    if os.clock() >= nextMutationScan then
        nextMutationScan = os.clock() + 0.2
        mutationTargets = availableFruitTargets(true, false, false, true)
    end
    return readyFruitTarget and readyFruitTarget(mutationTargets, true)
end

urgentFruitAvailable = function(current)
    local best = urgentMutationTarget()
    if not best then return false end
    if not current then return true end
    if best.Drop == current then return false end
    if not priorityMutation(current) then return true end
    local existing = fruitPriority(current)
    return best.Multiplier > existing.Multiplier
        or (best.Multiplier == existing.Multiplier and best.Price > existing.Price)
end

local function retrieveFruitDrop(plot, drop, index, fromChop, sourceId)
    local uid = drop:GetAttribute("FruitUid")
    local fruit, mutation = drop:GetAttribute("Fruit"), drop:GetAttribute("Mutation")
    local function carrying() return player:GetAttribute("CarriedFruit") ~= nil end
    local function pending()
        return not puddlesPriority() and not carrying() and drop.Parent ~= nil
            and drop:GetAttribute("FruitUid") == uid and fruitTargetAllowed(drop,index) and STATE.canChop(drop,index)
    end
    local function deliver()
        state.LastFruitPickup = {Fruit = fruit, Mutation = mutation, At = workspace:GetServerTimeNow()}
        return bringFruitHome()
    end
    if carrying() then return deliver() end
    if not pending() or securedFruitCount() >= Config.InventoryMax.Fruits then return false end
    -- A freshly felled tree is already on the forest side of the entrance.
    if not fromChop and not approachForest(plot, pending, drop:GetPivot().Position) then
        dropRetries[drop] = {Uid = uid, At = os.clock() + 4}
        return false
    end
    local _, humanoid = characterParts()
    if not humanoid then return false end
    humanoid:UnequipTools()
    status("Picking up " .. (mutation or "Normal") .. " " .. Trees.Zones[index].Fruit)
    local function pickupNeeded()
        return pending() and dropAvailable(drop,index,sourceId) and (fromChop or not urgentFruitAvailable(drop))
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
            if STATE.routeFruit(target,index,pickupNeeded) and pickupNeeded() and prompt.Parent and prompt.Enabled then
                if settings.MutationHunter then
                    state.HunterPickupAttempt = {RunId = runId, Fruit = fruit, Mutation = mutation, At = os.clock()}
                end
                state.PendingDelivery = {Before=state.FruitSecured, Uid=uid, Fruit=fruit, Mutation=mutation, Giant=drop:GetAttribute("Giant") or 0}
                hostFireproximityprompt(prompt)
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

local function collectFruitDrop(plot, drop, index, fromChop, sourceId)
    state.FruitRouteActive = true
    state.TrainIdleSince = nil
    local ok, result = pcall(retrieveFruitDrop,plot,drop,index,fromChop,sourceId)
    state.FruitRouteActive = false
    state.TrainIdleSince = nil
    state.TrainLastTargetAt = os.clock() -- Start the idle grace period after pickup or cancellation.
    if not ok then
        warn("[ZoneChop] Fruit route: " .. tostring(result))
        status("Fruit route interrupted. Rechecking the target.")
        return false
    end
    return result
end

function STATE.collectAfterChop(plot, index, origin, id, before)
    local deadline = os.clock() + (Trees.FallSeconds or 0) + 8
    local fallbackAt = os.clock()+0.45
    status("Waiting for " .. Trees.Zones[index].Fruit .. " from Zone " .. index)
    while active() and not puddlesPriority() and (fruitAllowed(index) or settings.FruitPriority) and TreeModule:GetAttribute("CurtainClosed") ~= true and os.clock() < deadline do
        if player:GetAttribute("CarriedFruit") ~= nil then
            return bringFruitHome()
        end
        if securedFruitCount() >= Config.InventoryMax.Fruits then return false end
        local folder = workspace:FindFirstChild("GroundFruits")
        local best, nearest, linkedMatch, nearby = nil, 18, false, 0
        if folder then
            for _, drop in ipairs(folder:GetChildren()) do
                if before[drop] == (drop:GetAttribute("FruitUid") or false) or not drop:IsA("Model") then continue end
                local source = drop:GetAttribute("TreeId") or drop:GetAttribute("SourceTreeId")
                local linked = id ~= nil and source ~= nil
                if linked and tostring(source) ~= tostring(id) then continue end
                if not dropAvailable(drop, index, id) then

                    continue
                end
                if linked then best, linkedMatch = drop, true; break end
                local p = drop:GetPivot().Position
                local distance = Vector3.new(p.X - origin.X, 0, p.Z - origin.Z).Magnitude
                if distance < nearest then nearby+=1; best=drop end
            end
        end
        if best and (linkedMatch or (nearby==1 and os.clock()>=fallbackAt)) then
            state.DropMatch = linkedMatch and "Tree ID" or "Nearby candidate"
            state.FruitTarget = {Index = index, Fruit = best:GetAttribute("Fruit"), Mutation = best:GetAttribute("Mutation"), Kind = "Drop"}
            if collectFruitDrop(plot, best, index, true, id) then return true end
            if player:GetAttribute("CarriedFruit") ~= nil then return false end
        end
        task.wait(0.08)
    end
    status("No confirmed fruit pickup in Zone " .. index)
    return false
end

-- Both farming modes use the same geometry and final checks. Only normal mode collects drops.
function STATE.cutTree(tree,index,axe,humanoid,root,needed,seconds,fruitRoute)
    local base = tree:FindFirstChild("TrunkBase")
    local id = tree:GetAttribute("TreeId")
    if not base or not needed() then return "changed" end
    local origin=base.Position
    local delta = Vector3.new(root.Position.X-origin.X,0,root.Position.Z-origin.Z)
    if delta.Magnitude < 0.1 then delta=Vector3.new(1,0,0) end
    local spot=origin + delta.Unit*math.max(1,math.min(7,Trees.Reach-3))
    spot=Vector3.new(spot.X,origin.Y-base.Size.Y/2+3,spot.Z)
    humanoid:EquipTool(axe)
    local function approach(point)
        if fruitRoute then return STATE.routeFruit(point,index,needed) end
        return walkTo(point,needed)
    end
    if not approach(spot) then return "path blocked" end
    if (root.Position-origin).Magnitude > Trees.Reach and not approach(spot-delta.Unit*3) then return "out of range" end
    local seen = {}
    if not puddlesPriority() then
        local folder = workspace:FindFirstChild("GroundFruits")
        if folder then
            for _,drop in ipairs(folder:GetChildren()) do seen[drop]=drop:GetAttribute("FruitUid") or false end
        end
    end
    local health, lastHit, deadline = tree:GetAttribute("Health"), os.clock(), os.clock()+seconds
    if type(health)~="number" or health<=0 then return "changed" end
    local swung=false
    while os.clock()<deadline and needed() do
        if tree:GetAttribute("TreeId")~=id or humanoid.Health<=0 or root.Parent~=player.Character then break end
        if (root.Position-base.Position).Magnitude > Trees.Reach+3 then return "out of range" end
        local now=tree:GetAttribute("Health")
        if not now or now<=0 then break end
        if now<health then health,lastHit=now,os.clock() end
        if os.clock()-lastHit>math.max(5,Trees.HitCooldown*4) then return "no damage" end
        if axe.Parent~=player.Character then humanoid:EquipTool(axe) end
        if axe.Parent~=player.Character then return "axe unavailable" end
        if not STATE.zoneStrength(index) then break end
        eggGame.Remotes.TreeChop:FireServer(tree)
        swung=true
        task.wait(Trees.HitCooldown+0.05)
    end
    if not swung or TreeModule:GetAttribute("CurtainClosed")==true then return "interrupted" end
    if tree:GetAttribute("TreeId")==id and tree:GetAttribute("Health")==0 then
        return "cut",origin,id,seen
    end
    if not tree.Parent or tree:GetAttribute("TreeId")~=id or tree:GetAttribute("Health")==nil then
        return "unconfirmed",origin,id,seen
    end
    return "interrupted"
end

local function chopFruitTree(plot, tree, index)

    local chopNeeded = function() return treeAvailable(tree, index) and not urgentFruitAvailable(tree) end
    if not treeAvailable(tree, index) then return true end
    if not bringFruitHome() then return false end
    local _, humanoid, root = characterParts()
    if not humanoid or not root then return false end
    local axe = fruitAxe()
    if not axe then
        status("Waiting for an axe")
        return false
    end
    if not approachForest(plot, chopNeeded, tree:GetPivot().Position) then
        if not urgentFruitAvailable(tree) then treeRetries[tree] = os.clock() + 12 end
        return true
    end
    status("Chopping "..(tree:GetAttribute("Mutation") or "Normal").." "..Trees.Zones[index].Fruit)
    local outcome,origin,id,seen=STATE.cutTree(tree,index,axe,humanoid,root,chopNeeded,45,true)
    if outcome=="cut" or outcome=="unconfirmed" then
        if outcome=="cut" then state.TreesChopped+=1 end
        return STATE.collectAfterChop(plot,index,origin,id,seen)
    end
    if tree.Parent and not urgentFruitAvailable(tree) then treeRetries[tree]=os.clock()+12 end
    return true
end

local puddles = {NextScan = 0, Retries = setmetatable({}, {__mode = "k"})}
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
    if shared:GetAttribute("SnowmanOpen")==nil and type(ends)~="number" then return {Kind="Loading"} end
    if shared:GetAttribute("SnowmanOpen") == false or (type(ends) == "number" and workspace:GetServerTimeNow() >= ends)
        or (player:GetAttribute("TutorialStep") and player:GetAttribute("TutorialStep") ~= 0) then return {Kind = "Waiting"} end
    return {Kind = "Farm", Snow = player:GetAttribute("Snow") or 0}
end
puddlesPriority = function() return puddles.current().Kind == "Farm" end
function puddles.message(text)
    STATE.report("PuddlesStatus",puddlesConsole,text,true)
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
            if part.Material == Enum.Material.Snow or name=="snow" or name=="snowcap" or name=="snowlayer"
                or (part.Parent ~= tree and part.Parent and part.Parent.Name:lower()=="snow") then return "Snow" end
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
    return nil
end

puddles.snowCache=setmetatable({}, {__mode="k"})
function puddles.classify(tree,base)
    local id,marker = tree:GetAttribute("TreeId"), tree:GetAttribute("Snowy")
    local entry=puddles.snowCache[tree]
    if entry and entry.id==id and entry.marker==marker and entry.expires>os.clock() then return entry.kind end
    local kind=puddles.snowKind(tree,base)
    puddles.snowCache[tree]={id=id,marker=marker,kind=kind,expires=os.clock()+0.35}
    return kind
end
function puddles.treeAvailable(tree, index, id)
    if not tree or not tree.Parent or not Trees.Zones[index] then return false end
    local base = forestTrunk(tree)
    if not base or (id and tree:GetAttribute("TreeId") ~= id) then return false end
    if (tree:GetAttribute("Health") or 0) <= 0 then return false end
    local kind = puddles.classify(tree, base)
    if not kind then return false end
    if TreeModule:GetAttribute("CurtainClosed") == true then return false, "forest closed" end
    if not STATE.zoneStrength(index) then return false, "needs more strength" end
    if settings.AutoTrain and not table.find(settings.FruitZones,index) then return false end
    if (settings.PuddlesFilters or settings.AutoTrain) and not STATE.canChop(tree, index) then return false, "zone filter" end
    if os.clock() < (puddles.Retries[tree] or 0) then return false, "retry pending" end
    return true, kind
end

function puddles.findTree(loadedOnly)
    puddles.Scan = "Waiting for character or tree zones"
    puddles.complete=false
    local _, humanoid, root = characterParts()
    if not root or not humanoid then return nil end
    local zones = workspace:FindFirstChild("Lobby") and workspace.Lobby:FindFirstChild("TreeZones")
    if not zones then return nil end
    local reason
    local scanned, eligible = 0, 0
    local complete=true
    if not fruitAxe() then puddles.Scan="Waiting for axe";return nil end
    for index = #Trees.Zones, 1, -1 do
        if puddles.current().Kind ~= "Farm" or state.HunterTeleporting then return nil end
        if not STATE.zoneStrength(index) or (settings.AutoTrain and not table.find(settings.FruitZones,index)) then continue end
        eligible += 1
        local zone = zones:FindFirstChild("Zone" .. index)
        local folder = zone and zone:FindFirstChild("Trees")
        if not loadedOnly and workspace.StreamingEnabled and not STATE.observedZone(zone) then
            local point = zoneStreamPoint(index)
            if point then
                puddles.message("Checking Zone " .. index .. " for snow")
                local ok=requestArea(point)
                for _=1,5 do
                    task.wait(0.1)
                    if puddles.current().Kind~="Farm" or state.HunterTeleporting then return nil end
                    zone=zones:FindFirstChild("Zone"..index)
                    folder=zone and zone:FindFirstChild("Trees")
                    if ok and STATE.observedZone(zone) then break end
                end
                if not ok then complete=false end
            end
        end
        if not STATE.observedZone(zone) then
            complete = false
            if not loadedOnly then puddles.Scan="Waiting for Zone "..index;return nil end
            -- A zone that is still streaming does not hold up training or a loaded target.
            continue
        end
        if folder and STATE.zoneStrength(index) then
            local best
            for _, tree in ipairs(folder:GetChildren()) do
                if not tree:IsA("Model") then continue end
                scanned += 1
                local ready, kind = puddles.treeAvailable(tree, index)
                if kind=="retry pending" or kind=="forest closed" then complete=false end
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
    puddles.complete=complete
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
    local before=player:GetAttribute("Snow") or 0
    puddles.message("Chopping snow tree in Zone "..index)
    local outcome=STATE.cutTree(tree,index,axe,humanoid,root,needed,30)
    local after=player:GetAttribute("Snow") or 0
    if outcome=="unconfirmed" and after>before then outcome="cut" end
    state.PuddlesLastChop={Zone=index,TreeId=id,SnowBefore=before,SnowAfter=after,At=workspace:GetServerTimeNow(),Result=outcome}
    if outcome~="cut" then return retry(outcome) end
    return true
end
function puddles.step(plot, selected)
    local plan = puddles.current()
    if plan.Kind ~= "Farm" then puddles.complete=false;return false end
    if state.HunterTeleporting then return true end
    state.PuddlesPhase = true
    local ok, consumed = pcall(function()

        if not selected and os.clock() < puddles.NextScan then return false end
        puddles.complete=false
        local target = selected or puddles.findTree()
        if target then return puddles.chop(plot, target) end
        if not puddles.complete then return false end
        puddles.NextScan = os.clock() + 1
        puddles.message("Snow " .. plan.Snow .. " | " .. puddles.Scan)
        return false
    end)
    state.PuddlesPhase = false
    if not ok then puddles.complete=false;puddles.NextScan=os.clock()+3;puddles.message("Event retry: "..tostring(consumed));return false end
    return consumed
end
state.Puddles = puddles
task.spawn(function()
    while STATE.alive() do
        local plan = puddles.current()
        state.PuddlesProgress = plan
        if plan.Kind == "Farm" and settings.AutoTrain and workspace.StreamingEnabled and not state.PuddlesPhase then
            local zones = table.clone(settings.FruitZones)
            table.sort(zones, function(a,b) return a>b end)
            for _,index in ipairs(zones) do
                if not active() or not settings.AutoTrain or not puddlesPriority() or state.PuddlesPhase then break end
                if STATE.zoneStrength(index) then
                    local point = zoneStreamPoint(index)
                    if point then requestArea(point) end
                end
            end
        end
        if not state.PuddlesPhase then
            if plan.Kind == "Off" then puddles.message("Chop only mode is off")
            elseif plan.Kind == "Loading" then puddles.message("Waiting for event information")
            elseif plan.Kind == "Waiting" then puddles.message("Waiting for event or tutorial completion")
            end
        end
        task.wait(1)
    end
end)

readyFruitTarget = function(entries, mutationsOnly)
    local _, human, root = characterParts()
    if not human or human.Health <= 0 or not root then return nil end
    local _, _, exit = STATE.gate()
    if settings.AutoTrain and not exit then return nil end
    local closesAt = TreeModule:GetAttribute("CurtainNextClose")
    for _,candidate in ipairs(entries) do
        if not targetAvailable(candidate) or (mutationsOnly and not priorityMutation(candidate.Drop)) then continue end
        if type(closesAt)=="number" and exit then
            local position=candidate.Drop:GetPivot().Position
            local travel=((position-root.Position).Magnitude+(exit-position).Magnitude)/math.max(8,human.WalkSpeed*0.5)
            local chop=candidate.Kind=="Tree" and math.min(30,Trees.recommendedForce(candidate.Index)/math.max(1,tonumber(player:GetAttribute("Force")) or 0)*30) or 0
            if closesAt-workspace:GetServerTimeNow()<travel+chop+12 then continue end
        end
        return candidate
    end
    return nil
end

local function farmFruitPass(plot, dropsOnly, initial)
    local previousTarget = initial
    while active() and not puddlesPriority() and (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter) and TreeModule:GetAttribute("CurtainClosed") ~= true do
        if settings.MutationHunter and state.HunterGoalSecured then break end
        if securedFruitCount() >= Config.InventoryMax.Fruits then
            status("Fruit bag full")
            return false
        end
        local entries=previousTarget or availableFruitTargets(not dropsOnly,settings.MutationHunter,settings.AutoTrain and not dropsOnly)
        previousTarget=nil
        if #entries==0 and not urgentMutationTarget() then return true end
        local closesAt = TreeModule:GetAttribute("CurtainNextClose")
        local entry = urgentMutationTarget() or readyFruitTarget(entries)
        if not entry then
            state.FruitResetWait=closesAt and math.min(closesAt,workspace:GetServerTimeNow()+2)
            status("Waiting for a safe fruit trip")
            return false
        end
        if settings.AutoTrain then state.TrainFruitLock = {entry=entry,expires=os.clock()+10} end
        state.FruitTarget = {Index = entry.Index, Fruit = entry.Drop:GetAttribute("Fruit"), Mutation = entry.Drop:GetAttribute("Mutation"), Kind = entry.Kind}
        if entry.Kind=="Drop" then
            if not collectFruitDrop(plot,entry.Drop,entry.Index) and player:GetAttribute("CarriedFruit")~=nil then return false end
        elseif not chopFruitTree(plot,entry.Drop,entry.Index) then return false end
        task.wait(0.1)
    end
    return false
end

function STATE.runFruit(plot,dropsOnly,entries)
    state.FruitPhase=true
    local ok,completed=pcall(farmFruitPass,plot,dropsOnly,entries)
    state.FruitPhase=false
    state.FruitTarget=nil
    if not ok then error(completed) end
    if completed then status("Fruit pass complete") end
    return completed
end

-- Only a target ready for immediate dispatch can interrupt training.
function STATE.farmTarget()
    if TreeModule:GetAttribute("CurtainClosed") == true then return nil end
    if puddlesPriority() then return puddles.findTree(true) end
    local priority = urgentMutationTarget()
    if priority then return priority, {priority} end
    if not (settings.FruitFarm or settings.FruitPriority or settings.MutationHunter) then return nil end
    if settings.MutationHunter and state.HunterGoalSecured then return nil end
    if securedFruitCount() >= Config.InventoryMax.Fruits then return nil end
    local entries = availableFruitTargets(true, settings.MutationHunter, true)
    return readyFruitTarget(entries), entries
end

function STATE.trainingIdle(plot)
    if not active() or not settings.AutoTrain or not STATE.ownsBase(plot) or state.HunterTeleporting then return false end
    if os.clock() >= (state.NextTrainCheck or 0) then
        state.TrainBlocked = STATE.farmTarget() ~= nil
        state.NextTrainCheck = os.clock() + 0.25
    end
    return not state.TrainBlocked
end

function STATE.trainOrChop(plot)
    if not active() or not settings.AutoTrain or not STATE.ownsBase(plot) or state.HunterTeleporting then return end
    -- RouteToken covers outbound travel, fallback recovery and the return trip.
    if state.RouteToken or state.FruitRouteActive or state.FruitPhase or player:GetAttribute("CarriedFruit") ~= nil then
        state.TrainIdleSince = nil
        state.TrainLastTargetAt = os.clock()
        return
    end
    local character, humanoid, root = characterParts()
    if not character or not character:IsDescendantOf(workspace)
        or not humanoid or humanoid.Health <= 0 or not root or root.Parent ~= character or root.Anchored then
        STATE.trainMessage("Waiting for a live character")
        return
    end

    local target, entries = STATE.farmTarget()
    state.TrainBlocked = target ~= nil
    state.NextTrainCheck = os.clock() + 0.25
    local atBase = Zones.plotAt(root.Position) == plot
    local now = os.clock()
    local travel = state.TrainTravel
    if travel then
        local arrived = not atBase
        if not arrived and now < travel.deadline then return end
        state.TrainTravel = nil
        if arrived then state.TrainTravelAttempt = nil end
    end

    if not target then state.TrainTravelAttempt = nil end
    if target then
        state.TrainIdleSince = nil
        state.TrainIdleReset = nil
        state.TrainLastTargetAt = now
        STATE.resetTraining()
        if atBase and state.TrainTravelAttempt ~= "Farm" then
            state.TrainTravelAttempt = "Farm"
            if STATE.travelButton("Farm") then
                state.TrainTravel = {destination="Farm",deadline=now+3}
                STATE.trainMessage("Going to the farm")
                return
            end
        end
        STATE.trainMessage("Chopping target in Zone " .. target.Index)
        if puddlesPriority() then
            puddles.step(plot, target)
        else
            STATE.runFruit(plot, false, entries)
        end
        return
    end

    if not atBase then
        state.TrainOnPad, state.TrainLast = false, nil
        -- Require ten stationary seconds on the same character after routing ends.
        if not state.TrainIdleSince or state.IdleRoot ~= root
            or (root.Position - state.IdlePosition).Magnitude >= 0.25
            or (state.TrainLastTargetAt or 0) > state.TrainIdleSince then
            state.IdleRoot, state.IdlePosition = root, root.Position
            state.TrainIdleSince = now
            return
        end
        -- Movement intent can persist against a wall. Only real progress restarts the clock.
        local idleLimit = humanoid.MoveDirection.Magnitude > 0 and 12 or 10
        if now - state.TrainIdleSince < idleLimit then return end
        if not state.TrainIdleReset then
            state.TrainIdleReset = true
            STATE.trainMessage("No ready tree. Resetting to base.")
            humanoid.Health = 0
        else
            STATE.trainMessage("Waiting to respawn at your base.")
        end
        return
    end
    state.TrainIdleSince, state.IdleRoot, state.IdlePosition = nil, nil, nil
    state.TrainIdleReset = nil
    state.TrainTravelAttempt = nil
    STATE.trainStep(plot)
end

do
    local ignored = {[50]=true, [1000]=true, [10000]=true}
    local activated = setmetatable({}, {__mode="k"})
    local dispatchSignal = executorFunction({"firesignal"})
    local inspectListeners = executorFunction({"getconnections"})
    local dispatchBlocked = false

    local function bubbleStatus(message)
        STATE.report("TrainingBubbleStatus", state.TrainingBubbleConsole, message, true)
    end

    local function multiplier(text)
        local cleaned = text:lower():gsub("×","x"):gsub("[%s,]","")
        local digits = cleaned:match("^x(%d+%.?%d*)$")
        local value = digits and tonumber(digits)
        if not value or value <= 0 or value == math.huge then return nil end
        return "x" .. tostring(value), value
    end

    local function livePop(button)
        local card = button.Parent
        if button.Name ~= "Button" or not button:IsA("TextButton") or not card
            or card.Name ~= "Pop" or not card:IsA("Frame") then return nil end
        local body = button:FindFirstChild("Body")
        local disc = body and body:FindFirstChild("Disc")
        local times = disc and disc:FindFirstChild("Times")
        if not body or not body:IsA("Frame") or not disc or not disc:IsA("Frame")
            or not times or not times:IsA("TextLabel") or not (card.Visible and button.Visible and body.Visible and disc.Visible and times.Visible) then
            return nil
        end
        return times, disc
    end

    function STATE.trainingBubbleLabel(button, playerGui)
        local times = livePop(button)
        if not times or not button.Active or not button.Interactable or button.Modal then return nil end
        local node = button
        local layer
        while node and node ~= playerGui do
            if node:IsA("GuiObject") and (not node.Visible or not node.Interactable) then return nil end
            if node:IsA("ScreenGui") or node:IsA("BillboardGui") or node:IsA("SurfaceGui") then
                if not node.Enabled then return nil end
                layer = node
            end
            node = node.Parent
        end
        if not layer or node ~= playerGui then return nil end
        local label, value = multiplier(times.Text)
        if not label then return nil, "invalid multiplier" end
        if ignored[value] then return nil, "ignored " .. label end
        return label
    end

    local function trainingBubbleBlocker()
        if not active() then return "main automation is off" end
        if not settings.AutoTrain then return "Auto Train is off" end
        if state.TrainBlocked then return "a chopping target is ready" end
        if state.TrainTravel or state.FruitPhase or state.FruitRouteActive or state.PuddlesPhase
            or state.HunterTeleporting or player:GetAttribute("CarriedFruit") ~= nil then
            return "travel or fruit work is active"
        end
        local _, humanoid, root = characterParts()
        if not root or not humanoid or humanoid.Health <= 0 then return "waiting for character" end
        local plot = Zones.plotOf(player)
        if not STATE.ownsBase(plot) or Zones.plotAt(root.Position) ~= plot then return "outside your own base" end
        return nil
    end

    -- A live, recognized training popup establishes that it can be acted on.
    -- Standing beside the pad can be valid even before Auto Train marks arrival.
    local function trainingAtPad()
        return trainingBubbleBlocker() == nil
    end

    -- Replay the old hit checks without sending input, so the log identifies a real blocker.
    function STATE.bubbleHitStatus(playerGui, button)
        local size = button.AbsoluteSize
        if size.X <= 1 or size.Y <= 1 then return "button has no hittable size" end
        local point = button.AbsolutePosition + size * 0.5
        local hits = playerGui:GetGuiObjectsAtPosition(math.floor(point.X), math.floor(point.Y))
        local function describe(control)
            local ancestor = control
            while ancestor and ancestor ~= playerGui do
                if ancestor:IsA("GuiButton") then
                    local times = livePop(ancestor)
                    if times then return (multiplier(times.Text) or times.Text) .. " " .. ancestor.Name end
                end
                ancestor = ancestor.Parent
            end
            return control.Name
        end
        local top = hits[1]
        if not top then return "no GUI at the button center" end
        if not table.find(hits,button) or (top ~= button and not top:IsDescendantOf(button)) then
            return "top control is " .. describe(top)
        end
        for _, hit in ipairs(hits) do
            if hit ~= button and not hit:IsDescendantOf(button) and (hit:IsA("GuiButton") or hit.Active) then
                return "overlaps " .. describe(hit)
            end
        end
        return "button center clear"
    end

    local function connected(signal)
        if not signal or not inspectListeners then return nil end
        local ok, connections = pcall(inspectListeners, signal)
        if not ok or type(connections) ~= "table" then return nil end
        for _, connection in pairs(connections) do
            local readable, enabled = pcall(function() return connection.Enabled end)
            if not readable or enabled ~= false then return true end
        end
        return false
    end

    function STATE.travelButton(destination)
        local gui = player:FindFirstChildOfClass("PlayerGui")
        if not gui or not dispatchSignal then return false end
        local groups = {}
        for _, node in ipairs(gui:GetDescendants()) do
            if not node:IsA("TextLabel") and not node:IsA("TextButton") then continue end
            local label = node.Text:match("^%s*(.-)%s*$")
            if label ~= "Base" and label ~= "Farm" then continue end
            local ancestor, button, screen, visible = node, nil, nil, true
            while ancestor and ancestor ~= gui do
                if ancestor:IsA("GuiObject") and not ancestor.Visible then visible = false; break end
                if not button and ancestor:IsA("GuiButton") then button = ancestor end
                if ancestor:IsA("ScreenGui") then
                    if ancestor.Enabled then screen = ancestor end
                    break
                end
                ancestor = ancestor.Parent
            end
            if visible and screen and button and button.Interactable and button.Active and not button.Modal then
                local group = groups[screen] or {}
                if group[label] and group[label] ~= button then group.ambiguous = true end
                group[label] = button
                groups[screen] = group
            end
        end
        local selected
        for _, group in pairs(groups) do
            if not group.ambiguous and group.Base and group.Farm and group.Base ~= group.Farm then
                if selected then return false end
                selected = group[destination]
            end
        end
        if not selected then return false end
        if connected(selected.Activated) ~= false and selected.Activated then
            return pcall(dispatchSignal,selected.Activated,nil,0)
        end
        if selected.MouseButton1Click and connected(selected.MouseButton1Click) == true then
            return pcall(dispatchSignal,selected.MouseButton1Click)
        end
        return false
    end

    function STATE.triggerTrainingBubble(playerGui)
        if not trainingAtPad() or dispatchBlocked then return false end
        if not dispatchSignal then
            bubbleStatus("Background activation is unavailable in this runner. No screen taps are sent.")
            return false
        end
        for _, button in ipairs(playerGui:GetDescendants()) do
            if not button:IsA("TextButton") or button.Name ~= "Button" then continue end
            local label = STATE.trainingBubbleLabel(button,playerGui)
            if not label then activated[button] = nil; continue end
            if activated[button] == label then continue end

            local event, activatedEvent = button.Activated, true
            local listening = connected(event)
            if listening == false then
                event, activatedEvent = button.MouseButton1Click, false
                if connected(event) ~= true then continue end
            end
            if not event then continue end
            if not trainingAtPad() or STATE.trainingBubbleLabel(button,playerGui) ~= label then continue end
            activated[button] = label
            local ok, err
            if activatedEvent then
                ok, err = pcall(dispatchSignal,event,nil,0)
            else
                ok, err = pcall(dispatchSignal,event)
            end
            if not ok then
                dispatchBlocked = true
                bubbleStatus("Runner blocked background activation. No screen taps were sent.")
                warn("[ZoneChop] Bubble signal: " .. tostring(err))
                return false
            end
            bubbleStatus("Sent " .. label .. " to its button in the background.")
            return true
        end
        return false
    end

    local function logBubbleUI(playerGui)
        local visible = playerGui:GetDescendants()
        local plot = Zones.plotOf(player)
        if STATE.ownsBase(plot) then
            for _, node in ipairs(plot:GetDescendants()) do
                if (node:IsA("TextLabel") or node:IsA("TextButton")) and node.Visible then
                    table.insert(visible, node)
                end
            end
        end
        for _, label in ipairs(visible) do
            if not (label:IsA("TextLabel") or label:IsA("TextButton")) or not label.Visible then continue end
            local value = multiplier(label.Text)
            if not value then continue end
            local button = label
            while button and button ~= playerGui and not button:IsA("GuiButton") do button = button.Parent end
            local result, reason
            if button and button ~= playerGui then result, reason = STATE.trainingBubbleLabel(button, playerGui) end
            local details = result and "eligible by multiplier" or reason or "training Pop button not identified"
            if button and button ~= playerGui and livePop(button) then
                details ..= " | " .. STATE.bubbleHitStatus(playerGui,button)
                local blocker = trainingBubbleBlocker()
                if blocker then details ..= " | " .. blocker end
            end
            local key = value .. ":" .. label.Name .. ":" .. details
            if state.BubbleLogSeen[key] then continue end
            state.BubbleLogSeen[key] = true
            local path, node = {}, label
            for _=1,5 do
                if not node or node == playerGui or node == plot then break end
                table.insert(path,node.ClassName .. " " .. node.Name)
                node = node.Parent
            end
            print("[ZoneChop] " .. value .. " | " .. details .. " | " .. table.concat(path," < "))
        end
    end

    task.spawn(function()
        while STATE.alive() do
            local gui = player:FindFirstChildOfClass("PlayerGui")
            if state.BubbleLogUntil then
                if os.clock() >= state.BubbleLogUntil then
                    if not next(state.BubbleLogSeen) then print("[ZoneChop] No matching bubble labels found in PlayerGui or your plot.") end
                    state.BubbleLogUntil, state.BubbleLogSeen = nil, nil
                    print("[ZoneChop] Bubble log finished.")
                elseif gui then
                    local ok, err = pcall(logBubbleUI, gui)
                    if not ok then
                        state.BubbleLogUntil, state.BubbleLogSeen = nil, nil
                        warn("[ZoneChop] Bubble log failed: " .. tostring(err))
                    end
                end
            end
            task.wait(0.2)
        end
    end)

    -- Training bubble activation runs independently of the optional logging window.
    local function trainingBubbleLoop()
        while STATE.alive() do
            if trainingAtPad() then
                local gui = player:FindFirstChildOfClass("PlayerGui")
                if gui then STATE.triggerTrainingBubble(gui) end
            end
            task.wait(0.2)
        end
    end
    task.spawn(trainingBubbleLoop)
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
    hostSetthreadidentity(8)
    while STATE.alive() do
        local ok, err = pcall(function()
            local message
            if not settings.Enabled then message = "Paused: turn on Run All Automation in Egg cycle."
            elseif settings.AutoTrain then message = state.TrainStatus or "Auto Train"
            elseif puddlesPriority() then message = state.PuddlesStatus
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
            STATE.report("FruitWatchStatus",fruitConsole,message)
        end)
        if not ok then warn("[MossEggAuto] Fruit status: " .. tostring(err)) end
        task.wait(1)
    end
end)

local function collect(plot, stopAt)
    local function canCollect()
        return settings.Collect and not settings.AutoTrain and not puddlesPriority() and STATE.ownsBase(plot) and active() and not eggBagFull()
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
            and STATE.mossTier(incubator:GetAttribute("EggTier"))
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
                if not pen then return false end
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
            if not STATE.mossTier(expectedTier) or incubator:GetAttribute("OwnerUserId") ~= player.UserId
                or incubator:GetAttribute("Locked") == true or (incubator:GetAttribute("EggMutation") or "Normal") ~= "Normal"
                or (incubator:GetAttribute("EggGiant") or 0) ~= 0 then return false end
            local before = eggIds()
            prompt:InputHoldBegin()
            local pickupStarted = os.clock()
            local holdUntil = pickupStarted + prompt.HoldDuration + 0.15
            while canCollect() and os.clock() < holdUntil do RunService.Heartbeat:Wait() end
            prompt:InputHoldEnd()
            local deadline = os.clock() + prompt.HoldDuration + 3
            while active() and os.clock() < deadline do
                for _, tool in ipairs(STATE.inventory()) do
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
    if not active() or not settings.Place or settings.AutoTrain or puddlesPriority() or not STATE.ownsBase(plot)
        or root.Parent ~= player.Character or tool.Parent ~= player.Character or not cycleTool(tool)
        or tool:GetAttribute("EggId") ~= eggId or not Zones.isInPen(plot,root.Position) then return false end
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
    local _,inventoryCount = STATE.petIds()
    local capacity = math.max(0,Config.InventoryMax.Pets-inventoryCount)
    while #batch > capacity do table.remove(batch) end
    if #batch == 0 or not active() or not settings.Hatch then return end
    status("Returning to pen to hatch the ready batch")
    if not enterPen(plot, function() return settings.Hatch and not petInventoryFull() end) then return end
    status("Hatching Moss Egg batch (" .. #batch .. " eggs)")
    state.HatchOperationActive = true
    local pending = {}
    state.LastHatchBatch = {Requested = #batch, Confirmed = 0, At = workspace:GetServerTimeNow(), Ids = table.clone(batch)}
    for index, id in ipairs(batch) do
        if not active() or not settings.Hatch or settings.AutoTrain or puddlesPriority() or not STATE.ownsBase(plot)
            or petInventoryFull() then break end
        local valid=false
        for _,egg in ipairs(penEggs()) do
            if egg.Id==id and cyclePenEgg(egg) and type(egg.ReadyAt)=="number" and egg.ReadyAt<=workspace:GetServerTimeNow() then valid=true end
        end
        if not valid then continue end
        hatchAttempts[id] = os.clock() + 5
        pending[id] = true
        hatchRemote:FireServer(id)
        if index < #batch then task.wait(0.75) end
    end
    local deadline = os.clock() + 3
    local missing = {}
    while active() and os.clock() < deadline and next(pending) do
        local remaining = {}
        for _, egg in ipairs(penEggs()) do remaining[egg.Id] = true end
        for id in pairs(pending) do
            if remaining[id] then missing[id]=nil
            elseif not missing[id] then missing[id]=true
            else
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
        and not state.FruitPhase and not state.PuddlesPhase and not puddlesPriority() and not state.MarketBusy and not state.SaleUncertain and not next(snipeLedger.Pending) and not state.Selling and not placingBatch and not state.HatchOperationActive and not state.SnipeBuying
        and player:GetAttribute("CarriedFruit") == nil and player:GetAttribute("CarriedGift") == nil
        and securedFruitCount() < Config.InventoryMax.Fruits
        and not (settings.Hatch and not petInventoryFull() and cyclePenPending())
end

local function fetchHunterServers()
    local cursor
    local deadlineAll=os.clock()+30
    while os.clock()<deadlineAll and hunterHopSafe() do
        local url = "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
        if cursor then url ..= "&cursor=" .. HttpService:UrlEncode(cursor) end
        local done, body, failure = false, nil, nil
        local thread = task.spawn(function()
            hostSetthreadidentity(8)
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
            if type(server.id) == "string" and server.id ~= game.JobId and (os.time() - (hunterHistory.Visited[server.id] or 0) >= 3600)
                and type(server.playing) == "number" and type(server.maxPlayers) == "number" and server.playing < server.maxPlayers then
                table.insert(candidates, server.id)
            end
        end
        if #candidates > 0 then return candidates[math.random(1, #candidates)] end
        cursor = page.nextPageCursor
        if type(cursor) ~= "string" or cursor == "" then break end
    end
    return nil, "No unvisited open server within the search time limit. Retrying later"
end

local teleportFailureConnection = TeleportService.TeleportInitFailed:Connect(function(who, _, message)
    if who == player and state.HunterTeleporting then
        state.HunterTeleporting = false
        hunterHistory.PendingHop=nil;saveHunterHistory()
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
    if state.HunterTeleporting then return true end
    if securedFruitCount() >= Config.InventoryMax.Fruits then hunterStatus("Hunter paused: fruit bag is full");return false end
    if TreeModule:GetAttribute("CurtainClosed") == true then hunterStatus("Waiting for the curtain to reopen");return false end
    if state.FruitResetWait and workspace:GetServerTimeNow() < state.FruitResetWait then
        hunterStatus("Waiting for reset before a safe rare-fruit trip; Bunny cycle continues")
        return false
    end
    local target = hunterCurrentTarget()
    if target then
        hunterStatus("FOUND: " .. tostring(target.Drop:GetAttribute("Mutation")) .. " " .. tostring(target.Drop:GetAttribute("Fruit")) .. " in Zone " .. target.Index .. " - collecting")
        STATE.runFruit(plot,true)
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
    local queued=queueScriptResume()
    if not hunterHopSafe() or hunterCurrentTarget() then state.HunterTeleporting = false;return false end
    hunterHistory.PendingHop = serverId
    saveHunterHistory()
    hunterStatus(queued and "Joining another public server with automatic resume" or "Run ZoneChop again after joining")
    local ok, failure = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, serverId, player) end)
    if not ok then state.HunterTeleporting = false;hunterHistory.PendingHop=nil;saveHunterHistory();hunterStatus("Server join failed: " .. tostring(failure)) end
    return true
end

task.spawn(function()
    hostSetthreadidentity(8)
    while STATE.alive() do
        if active() then
            local ok, err = pcall(function()
                local plot = Zones.plotOf(player)
                if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
                    status("Waiting for your plot")
                    return
                end
                if player:GetAttribute("CarriedFruit") ~= nil and not (settings.AutoTrain and state.TrainOnPad) then
                    state.FruitPhase = true
                    bringFruitHome()
                    state.FruitPhase = false
                    return
                end
                if puddlesPriority() and not settings.AutoTrain then puddles.step(plot);return end
                if settings.AutoTrain then
                    if settings.MutationHunter and state.HunterGoalSecured and not puddlesPriority() then finishMutationHunt() end
                    STATE.trainOrChop(plot)
                    return
                end
                local priority = urgentMutationTarget()
                if priority then
                    STATE.runFruit(plot, false, {priority})
                    return
                end
                if hatchReady(plot) then return end

                if not puddlesPriority() and mutationHunterStep(plot) then return end
                if not puddlesPriority() and fruitRunDue() then
                    local reset = TreeModule:GetAttribute("CurtainOpenAt")
                    local dropsOnly = state.FruitDropOnly
                    local completed = STATE.runFruit(plot,dropsOnly)
                    if completed then state.FruitRunRequested=false end
                    if completed and active() and settings.FruitFarm and not dropsOnly then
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
                            if not active() or settings.AutoTrain or puddlesPriority() or not settings.Collect or mossCount() >= freeSlots then break end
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
                        while active() and not settings.AutoTrain and not puddlesPriority() and settings.Collect and not state.HatchOperationActive and not eggBagFull()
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



return REVISION .. " started"

