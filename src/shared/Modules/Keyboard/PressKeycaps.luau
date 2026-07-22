--//Services
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

--//Configs
local SIZE_MULTI_ATTRIBUTE = "KeycapSizeMulti"
local KeycapsConfigs = require(ReplicatedStorage.Shared.Configs.KeycapConfigs)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)

--//Cache
local lastSoundPlayTime = nil
local localDownKeycaps = {}
local serverDownKeycaps = {}
local restCFrames = {}
local activeTweens = {}
local cachedKeycapSoundController = nil
-- Built once in Start() (client only): an Include filter on the keycaps
-- folder means the box query returns exclusively keycap parts, instead of
-- all nearby stage geometry that then has to be tag-filtered out.
local clientOverlapParams: OverlapParams? = nil
local PressKeycaps = {}

local function CancelTween(keycap)
    local tween = activeTweens[keycap]
    if tween then
        tween:Cancel()
    end
end

local function OnKeycapReleased(keycap)
    local restCFrame = restCFrames[keycap]
    if not restCFrame then return end

    CancelTween(keycap)
    local tween = TweenService:Create(
        keycap.PrimaryPart,
        TweenInfo.new(KeycapsConfigs.PressUpTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
        {CFrame = restCFrame}
    )
    activeTweens[keycap] = tween
    tween:Play()
end

local function OnKeycapPressed(keycap, player)
    if RunService:IsServer() then
        local LevelService = require(ServerScriptService.Server.Level.LevelService)
        LevelService.GrantClickXp(player)
        return
    end
    local restCFrame = restCFrames[keycap]
    if not restCFrame then
        restCFrame = keycap.PrimaryPart.CFrame
        restCFrames[keycap] = restCFrame
    end

    CancelTween(keycap)
    local pressedCFrame = restCFrame - restCFrame.UpVector * KeycapsConfigs.PressDepth * keycap:GetAttribute(SIZE_MULTI_ATTRIBUTE)
    local tween = TweenService:Create(
        keycap.PrimaryPart,
        TweenInfo.new(KeycapsConfigs.PressDownTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {CFrame = pressedCFrame}
    )
    activeTweens[keycap] = tween
    tween:Play()

    if not lastSoundPlayTime or tick() - lastSoundPlayTime >= KeycapsConfigs.ClickSoundCooldown then
        -- Required inline (not at module top-level) to avoid a circular
        -- require: KeycapSoundController requires KeycapSoundConfig, not
        -- this module, but PressKeycaps is a dual-realm module and this
        -- path only exists client-side - same inline-require idiom
        -- XpPerPress.luau uses for its own live-service lookups. Memoized
        -- so the 5-deep instance indexing only happens on the first press.
        cachedKeycapSoundController = cachedKeycapSoundController
            or require(Players.LocalPlayer.PlayerScripts.Client.KeycapSound.KeycapSoundController)
        SoundUtils.PlayLocalSound(cachedKeycapSoundController.GetActiveSound())
        lastSoundPlayTime = tick()
    end
end

local function ReleaseAll()
    for _, keycap in localDownKeycaps do
        OnKeycapReleased(keycap)
    end
    table.clear(localDownKeycaps)
end

local function CheckHitbox(player: Player,character)

    local params = clientOverlapParams
    if not params then
        -- Server path (dormant, see Update): no keycaps folder to Include,
        -- fall back to the old exclude-self query.
        params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character}
    end

    local characterPivot = character:GetPivot()
    local parts = workspace:GetPartBoundsInBox(characterPivot, KeycapsConfigs.PressHitboxSize, params)
    local currentlyDown = {}

    if RunService:IsServer() then
        if not serverDownKeycaps[player.UserId] then
            serverDownKeycaps[player.UserId] = {}
        end
    end

    local downKeysTable = RunService:IsClient() and localDownKeycaps or serverDownKeycaps[player.UserId]

    for _, part in parts do
        local keycap = part.Parent
        if not keycap or not CollectionService:HasTag(keycap, Tags.KEYCAP) then continue end
        currentlyDown[keycap] = true
        
        if not table.find(downKeysTable, keycap) then
            table.insert(downKeysTable, keycap)
            OnKeycapPressed(keycap, player)
        end
    end

    for i = #downKeysTable, 1, -1 do
        local keycap = downKeysTable[i]
        if not currentlyDown[keycap] then
            local distanceToKeycap = (characterPivot.Position - keycap:GetPivot().Position).Magnitude
            if distanceToKeycap < KeycapsConfigs.ReleaseKeyDistance then
                continue 
            end
            if RunService:IsClient() then
                OnKeycapReleased(keycap)
            end
            table.remove(downKeysTable, i)
        end
    end
end

local function Update(dt)
    if RunService:IsClient() then
        local player = Players.LocalPlayer
        local character = player and player.Character
        if not character then 
            ReleaseAll()
            return
        end
        CheckHitbox(player,character)
    else

        local players = Players:GetPlayers()
        local ids = {}
        for _, _player in players do
            local character = _player.Character
            if character then
                if character:FindFirstChild("Humanoid") and character.Humanoid.MoveDirection.Magnitude > .1 then
                    local LevelService = require(ServerScriptService.Server.Level.LevelService)
                    LevelService.GrantClickXp(_player)
                end
                --CheckHitbox(_player, character)
            end
            table.insert(ids,_player.UserId)
        end

        for playerId , downKeys in pairs(serverDownKeycaps) do 
            if not table.find(ids,playerId) then
                serverDownKeycaps[playerId] = nil
            end
        end
    end
end

function PressKeycaps.Start()
    if RunService:IsClient() then
        -- Keycaps are destroyed freely by GenerateKeycaps' render-distance
        -- loop; without this, restCFrames/activeTweens would retain every
        -- destroyed Model forever.
        CollectionService:GetInstanceRemovedSignal(Tags.KEYCAP):Connect(function(keycap)
            local tween = activeTweens[keycap]
            if tween then
                tween:Cancel()
            end
            activeTweens[keycap] = nil
            restCFrames[keycap] = nil
            local index = table.find(localDownKeycaps, keycap)
            if index then
                table.remove(localDownKeycaps, index)
            end
        end)

        -- Start() runs inside the loader's task.spawn, so waiting here is
        -- fine; GenerateKeycaps parents all keycaps into this folder.
        local keycapsFolder = workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Keycaps")
        clientOverlapParams = OverlapParams.new()
        clientOverlapParams.FilterType = Enum.RaycastFilterType.Include
        clientOverlapParams.FilterDescendantsInstances = { keycapsFolder }

        -- Heartbeat at a fixed rate instead of RenderStepped every frame:
        -- the spatial query is the expensive part and 0.05s of detection
        -- latency is invisible next to the 0.1s press tween.
        local accumulated = 0
        RunService.Heartbeat:Connect(function(dt)
            accumulated += dt
            if accumulated < KeycapsConfigs.ClientPressCheckRate then
                return
            end
            accumulated = 0
            Update()
        end)
    else
        task.spawn(function()
            while task.wait(KeycapsConfigs.ServerTickRate) do
                Update()
            end
        end)
    end
end

return PressKeycaps