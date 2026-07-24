--[[
	CameraShakeController

	The only place in the codebase allowed to offset workspace.CurrentCamera.CFrame
	for a one-shot impact shake. Other client Controllers call
	CameraShakeController.Shake(...) directly (no remote round-trip - camera
	shake only ever makes sense for the local player's own camera).
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CameraShakeController = {}

local BINDING_NAME = "CameraShake"
local isBound = false

function CameraShakeController.Shake(intensity: number, duration: number)
	local camera = Workspace.CurrentCamera
	if not camera then return end

	-- A new Shake() call always restarts the effect rather than stacking a
	-- second RenderStep binding under the same name - binding again while one
	-- is already active is what causes RunService to warn about removing
	-- multiple different functions registered under the same name.
	if isBound then
		RunService:UnbindFromRenderStep(BINDING_NAME)
	end
	isBound = true

	local startTime = os.clock()

	RunService:BindToRenderStep(BINDING_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		local elapsed = os.clock() - startTime
		if elapsed >= duration then
			RunService:UnbindFromRenderStep(BINDING_NAME)
			isBound = false
			return
		end

		-- Linear decay toward 0 so the shake settles smoothly instead of
		-- cutting off abruptly.
		local falloff = 1 - (elapsed / duration)
		local magnitude = intensity * falloff

		local offset = CFrame.new(
			(math.random() * 2 - 1) * magnitude,
			(math.random() * 2 - 1) * magnitude,
			0
		) * CFrame.Angles(
			math.rad((math.random() * 2 - 1) * magnitude * 5),
			math.rad((math.random() * 2 - 1) * magnitude * 5),
			0
		)

		camera.CFrame = camera.CFrame * offset
	end)
end

return CameraShakeController
