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
local originalColors = {} -- [keycap.PrimaryPart] = Color3, captured before the first color flash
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

-- Visual-only, snappier variant of a normal press: used for effects like
-- landing on a keycap from a jump, where the emphasis should read as a slam
-- rather than a regular walk-over press. Reuses the same restCFrames/
-- activeTweens bookkeeping as OnKeycapPressed/OnKeycapReleased so it doesn't
-- fight the normal press/release cycle if the player is also standing on it.
function PressKeycaps.PlaySlam(keycap: Model, depthMultiplier: number?, downTime: number?, upTime: number?)
    if RunService:IsServer() then return end

    local restCFrame = restCFrames[keycap]
    if not restCFrame then
        restCFrame = keycap.PrimaryPart.CFrame
        restCFrames[keycap] = restCFrame
    end

    CancelTween(keycap)
    local sizeMulti = keycap:GetAttribute(SIZE_MULTI_ATTRIBUTE) or 1
    local depth = KeycapsConfigs.PressDepth * sizeMulti * (depthMultiplier or 1)
    local pressedCFrame = restCFrame - restCFrame.UpVector * depth

    local downTween = TweenService:Create(
        keycap.PrimaryPart,
        TweenInfo.new(downTime or KeycapsConfigs.PressDownTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {CFrame = pressedCFrame}
    )
    activeTweens[keycap] = downTween
    downTween:Play()

    downTween.Completed:Once(function()
        -- Only spring back if nothing else (a real press, or another slam)
        -- has taken over this keycap's tween in the meantime.
        if activeTweens[keycap] ~= downTween then return end

        local upTween = TweenService:Create(
            keycap.PrimaryPart,
            TweenInfo.new(upTime or KeycapsConfigs.PressUpTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            {CFrame = restCFrame}
        )
        activeTweens[keycap] = upTween
        upTween:Play()
    end)
end

-- Triggers a lighter PlaySlam on every other keycap within radius of
-- originKeycap, staggered by distance so it reads as an outward wave.
function PressKeycaps.PlayRipple(originKeycap: Model, radius: number?)
    if RunService:IsServer() then return end

    local keycapsFolder = originKeycap.Parent
    if not keycapsFolder then return end

    local originPos = originKeycap:GetPivot().Position
    local searchRadius = radius or KeycapsConfigs.RippleRadius

    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { keycapsFolder }

    local size = Vector3.new(searchRadius * 2, 6, searchRadius * 2)
    local parts = workspace:GetPartBoundsInBox(CFrame.new(originPos), size, params)

    local seen = {}
    for _, part in parts do
        local keycap = part.Parent
        if not keycap or keycap == originKeycap then continue end
        if not CollectionService:HasTag(keycap, Tags.KEYCAP) then continue end
        if seen[keycap] then continue end
        seen[keycap] = true

        local distance = (keycap:GetPivot().Position - originPos).Magnitude
        if distance > searchRadius then continue end

        local delay = (distance / searchRadius) * KeycapsConfigs.RippleMaxDelay
        task.delay(delay, function()
            if keycap.Parent then
                PressKeycaps.PlaySlam(
                    keycap,
                    KeycapsConfigs.RippleDepthMultiplier,
                    KeycapsConfigs.RippleDownTime,
                    KeycapsConfigs.RippleUpTime
                )
            end
        end)
    end
end

-- Pure read-only query (no press/release side effects, unlike CheckHitbox) -
-- which keycaps the character's hitbox currently overlaps. Used by effects
-- that need "the keycap(s) landed on" without pretending a press happened.
function PressKeycaps.GetOverlappingKeycaps(character: Model): { Model }
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { character }

    local parts = workspace:GetPartBoundsInBox(character:GetPivot(), KeycapsConfigs.PressHitboxSize, params)

    local found = {}
    local seen = {}
    for _, part in parts do
        local keycap = part.Parent
        if keycap and not seen[keycap] and CollectionService:HasTag(keycap, Tags.KEYCAP) then
            seen[keycap] = true
            table.insert(found, keycap)
        end
    end
    return found
end

-- Briefly tints a keycap's PrimaryPart, then eases back to whatever color it
-- had before the first flash (cached so repeated flashes don't drift).
function PressKeycaps.FlashColor(keycap: Model, color: Color3, flashTime: number?, holdTime: number?)
    if RunService:IsServer() then return end

    local primaryPart = keycap.PrimaryPart
    if not primaryPart then return end

    if originalColors[primaryPart] == nil then
        originalColors[primaryPart] = primaryPart.Color
    end
    local restColor = originalColors[primaryPart]
    local inTime = flashTime or KeycapsConfigs.InfectionFlashTime

    TweenService:Create(
        primaryPart,
        TweenInfo.new(inTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        { Color = color }
    ):Play()

    task.delay(inTime + (holdTime or KeycapsConfigs.InfectionHoldTime), function()
        if primaryPart.Parent then
            TweenService:Create(
                primaryPart,
                TweenInfo.new(inTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                { Color = restColor }
            ):Play()
        end
    end)
end

-- "Infection" spread: the keycaps actually landed on flash immediately
-- (ring 0), then each successive discrete ring of surrounding keycaps
-- flashes in turn - a grid distance bucketed into rings by cell size, rather
-- than PlayRipple's continuous distance-based stagger.
function PressKeycaps.PlayColorInfection(centerKeycaps: { Model }, color: Color3?)
    if RunService:IsServer() then return end
    if #centerKeycaps == 0 then return end

    local keycapsFolder = centerKeycaps[1].Parent
    if not keycapsFolder then return end

    local sum = Vector3.new()
    for _, keycap in centerKeycaps do
        sum += keycap:GetPivot().Position
    end
    local centroid = sum / #centerKeycaps

    local sizeMulti = centerKeycaps[1]:GetAttribute(SIZE_MULTI_ATTRIBUTE) or 1
    local cellSize = (KeycapsConfigs.KeycapBottomBaseSize + KeycapsConfigs.OffsetBetweenKeycaps) * sizeMulti

    local maxRings = KeycapsConfigs.InfectionMaxRings
    local searchRadius = cellSize * (maxRings + 1.5)

    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { keycapsFolder }

    local size = Vector3.new(searchRadius * 2, 6, searchRadius * 2)
    local parts = workspace:GetPartBoundsInBox(CFrame.new(centroid), size, params)

    local centerSet = {}
    for _, keycap in centerKeycaps do
        centerSet[keycap] = true
    end

    local flashColor = color or KeycapsConfigs.InfectionColor
    local seen = {}
    for _, part in parts do
        local keycap = part.Parent
        if not keycap or seen[keycap] then continue end
        if not CollectionService:HasTag(keycap, Tags.KEYCAP) then continue end
        seen[keycap] = true

        local ringIndex
        if centerSet[keycap] then
            ringIndex = 0
        else
            local distance = (keycap:GetPivot().Position - centroid).Magnitude
            ringIndex = math.floor(distance / cellSize + 0.5)
        end
        if ringIndex > maxRings then continue end

        task.delay(ringIndex * KeycapsConfigs.InfectionRingDelay, function()
            if keycap.Parent then
                PressKeycaps.FlashColor(keycap, flashColor)
            end
        end)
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
            if keycap.PrimaryPart then
                originalColors[keycap.PrimaryPart] = nil
            end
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