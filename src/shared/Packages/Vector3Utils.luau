local Vector3Utils = {}

--Sets the up vector of a model to the given direction. The model will be rotated around its pivot point.
function Vector3Utils.setModelUpVector(model: Model, direction: Vector3)
	direction = direction.Unit

	local pivot = model:GetPivot()
	local delta = CFrame.fromRotationBetweenVectors(pivot.UpVector, direction)

	model:PivotTo(CFrame.new(pivot.Position) * delta * pivot.Rotation)
end

--Distance from a point to the closest point on a part's bounding box. Returns 0 when the point is inside the part.
function Vector3Utils.distanceToPart(part: BasePart, point: Vector3): number
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local halfSize = part.Size / 2
	local closest = Vector3.new(
		math.clamp(localPoint.X, -halfSize.X, halfSize.X),
		math.clamp(localPoint.Y, -halfSize.Y, halfSize.Y),
		math.clamp(localPoint.Z, -halfSize.Z, halfSize.Z)
	)
	return (localPoint - closest).Magnitude
end

--Sets the look vector of a model to the given direction. The model will be rotated around its pivot point.
function Vector3Utils.setModelRightVectorMinus90(model: Model, direction: Vector3)
	direction = direction.Unit

	local pivot = model:GetPivot()
	local delta = CFrame.fromRotationBetweenVectors(pivot.RightVector, direction)
	model:PivotTo(CFrame.new(pivot.Position) * delta * pivot.Rotation * CFrame.Angles(0, math.rad(-90), 0))
end

function Vector3Utils.isInsideBox(position: Vector3, box: BasePart): boolean
	local halfSize = box.Size / 2
	local localPosition = box.CFrame:PointToObjectSpace(position)
	return math.abs(localPosition.X) <= halfSize.X
		and math.abs(localPosition.Y) <= halfSize.Y
		and math.abs(localPosition.Z) <= halfSize.Z
end


return Vector3Utils