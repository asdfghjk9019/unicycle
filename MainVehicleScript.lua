--[[
this script is client side of a unicycle
the vehicle is controled with the mouse
this also showcaes the physics of the unicycle and going upside down is possible
]]


local contextActionService = game:GetService("ContextActionService")
local userInputService = game:GetService("UserInputService")
local collectionService = game:GetService("CollectionService")
local tweenService = game:GetService("TweenService")
local info = TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local player = game.Players.LocalPlayer
local character = script.Parent
local humanoid = character:WaitForChild("Humanoid")

local mouse = player:GetMouse()

--get the roblox vehicle controller because we are making a custom steering
local vehicleController = require(player.PlayerScripts.PlayerModule.ControlModule.VehicleController).new(Enum.ContextActionPriority.Low.Value)

local isTouch = false

local part = Instance.new("Part")
part.Anchored = true
part.CanCollide = false
part.CFrame = CFrame.new()
part.BackSurface = Enum.SurfaceType.Studs
part.Size = Vector3.new(4, 2, 4)
part.Name = "Orientation"
part.Transparency = 1
part.Parent = workspace

Instance.new("Attachment", part)

mouse.TargetFilter = game.Workspace

local model : Model = script:WaitForChild("Model").Value

local raycastInfo = RaycastParams.new()
raycastInfo.FilterType = Enum.RaycastFilterType.Include
raycastInfo.FilterDescendantsInstances = {game.Workspace:FindFirstChild("Loops")}

local primary :Part = model.PrimaryPart
local vectorForce = primary.Attachment.VectorForce
local gravity = primary.GravityAttachment.Gravity
local antiGravity = primary.GravityAttachment.AntiGravity
local angularVelocity : AngularVelocity = primary.Attachment.AngularVelocity
local torque = primary.Attachment.Torque
local alignOrientation : AlignOrientation = primary.Attachment.AlignOrientation

local rotationAttachment = part.Attachment
alignOrientation.Attachment1 = rotationAttachment

local seat : VehicleSeat = model.VehicleSeat
local cylindricalBack = primary.CylindricalBack

local groundCFrame = CFrame.new()

--colone character joints depending on the value (player in vehicle or not)
function setClonedJoints(value)
	if not character.RightUpperLeg:FindFirstChild("RightShoulderClone") then return end
	local rightShoulder = character:WaitForChild("RightUpperLeg"):WaitForChild("RightHip")
	local rightElbow = character:WaitForChild("RightLowerLeg"):WaitForChild("RightKnee")
	local rightWrist	 = character:WaitForChild("RightFoot"):WaitForChild("RightAnkle")

	local leftShoulder = character:WaitForChild("LeftUpperLeg"):WaitForChild("LeftHip")
	local leftElbow	= character:WaitForChild("LeftLowerLeg"):WaitForChild("LeftKnee")
	local leftWrist	= character:WaitForChild("LeftFoot"):WaitForChild("LeftAnkle")

	rightShoulder.Enabled = not value
	rightElbow.Enabled = not value
	rightWrist.Enabled = not value

	leftShoulder.Enabled = not value
	leftElbow.Enabled = not value
	leftWrist.Enabled = not value

	rightShoulder = character:WaitForChild("RightUpperLeg"):WaitForChild("RightShoulderClone")
	rightElbow = character:WaitForChild("RightLowerLeg"):WaitForChild("RightElbowClone")
	rightWrist = character:WaitForChild("RightFoot"):WaitForChild("RightWristClone")

	leftShoulder = character:WaitForChild("LeftUpperLeg"):WaitForChild("LeftShoulderClone")
	leftElbow = character:WaitForChild("LeftLowerLeg"):WaitForChild("LeftElbowClone")
	leftWrist = character:WaitForChild("LeftFoot"):WaitForChild("LeftWristClone")

	rightShoulder.Enabled = value
	rightElbow.Enabled = value
	rightWrist.Enabled = value

	leftShoulder.Enabled = value
	leftElbow.Enabled = value
	leftWrist.Enabled = value
	
	--destroy the clones if not in vehicle
	if not value then
		rightShoulder:Destroy()
		rightElbow:Destroy()
		rightWrist:Destroy()
		
		leftShoulder:Destroy()
		leftElbow:Destroy()
		leftWrist:Destroy()
	end
end

seat:GetPropertyChangedSignal("Occupant"):Connect(function()
	model.PrimaryPart.AssemblyLinearVelocity = Vector3.new()
	model.PrimaryPart.AssemblyAngularVelocity = Vector3.new()

	--reset the forces the control the vehicle
	vectorForce.Force = Vector3.new(0, 0, 0)
	cylindricalBack.MotorMaxTorque = 0
	cylindricalBack.AngularVelocity = 0
	
	vehicleController:Enable(false, seat)
	setClonedJoints(false)
	
	script:Destroy()
end)

local steer = 0
local throttle = 0

local moveVector = Vector3.new()
local ZERO_VECTOR3 = Vector3.new()
local radiusOfDeadZone = 1
local radiusOfMaxSpeed = 350
local mobileAccelration = 1.5

--Set the moveVector based on the mouse position
function doMove(direction)
	local currentMoveVector = direction
	
	local positionOnScreen = game.Workspace.CurrentCamera:WorldToViewportPoint(primary.Position)
	local mousePosition2d = userInputService:GetMouseLocation() - Vector2.new(positionOnScreen.X, game.Workspace.CurrentCamera.ViewportSize.Y)
	
	local inputAxisMagnitude: number = mousePosition2d.Magnitude
	if inputAxisMagnitude < radiusOfDeadZone then
		currentMoveVector = ZERO_VECTOR3
	else
		currentMoveVector = Vector3.new(currentMoveVector.X, 0, currentMoveVector.Y)
		currentMoveVector = currentMoveVector.Unit*math.abs(1 - math.max(0, (radiusOfMaxSpeed - inputAxisMagnitude)/radiusOfMaxSpeed))
	end

	moveVector = currentMoveVector
end

function isUpsideDown(cframe)
	local UpVector = cframe.UpVector
	local position = cframe.Position
	return position.Y > (position + UpVector).Y
end

function rotatedVec(vec, normalVec, angle)
	return CFrame.FromAxisAngle(normalVec.Unit, angle) * vec
end

function alignUpVector(cframe: CFrame, up: Vector3)
	local start = cframe.UpVector
	local angle = math.acos(start:Dot(up))
	local axis = nil
	if angle < 0.00001 or angle > math.pi - 0.00001 then
		axis = Vector3.xAxis
	else
		axis = start:Cross(up)
	end
	return CFrame.fromAxisAngle(axis, angle) * cframe.Rotation + cframe.Position
end

local saved = 0

function update(dt)
	local dir = math.sign(seat.ThrottleFloat)
	vehicleController:Update(moveVector, true, false)
	
	local upperCFrame = primary.CFrame
	local lowerCFrame = upperCFrame * CFrame.new(0, -10, 0)
	
	--get the cframe of the ground so you can go upside down
	local raycastResult = workspace:Raycast(upperCFrame.Position, lowerCFrame.Position - upperCFrame.Position, raycastInfo)
	if raycastResult then
		groundCFrame = alignUpVector(CFrame.new(raycastResult.Position), raycastResult.Normal)
	else
		groundCFrame = game.Workspace.Baseplate.CFrame
	end
	
	--cancel out the gravity based on the mass on the vehicle
	local mass = (primary.Mass + model.Wheel.Mass)
	antiGravity.Force = Vector3.new(0, 196.2 * mass, 0)
	gravity.Force = Vector3.new(0, -196.2 * mass, 0)
	
	part.CFrame = groundCFrame
	
	local steerDirection = 1
	local steerGoal = -seat.SteerFloat * steerDirection
	steer += (steerGoal - steer) * math.min(dt * seat.TurnSpeed, 1)
	
	saved += (steer)/25
	--apply the rotation to the vehicle
	rotationAttachment.CFrame = CFrame.Angles(0, saved, math.rad(-seat.SteerFloat * 15))
	
	local throttleGoal = seat.ThrottleFloat
	
	if isTouch then
		throttle += (throttleGoal - throttle) * math.min(dt, 1)
	else
		throttle += (throttleGoal - throttle) * math.min(dt * 5, 1)
	end
	
	local speed = seat.MaxSpeed * throttle
	if isTouch then
		speed *= mobileAccelration
	end

	--apply rotation to the wheel
	cylindricalBack.MotorMaxTorque = seat.Torque
	cylindricalBack.AngularVelocity = speed
	
	--based on spped control the field of view
	game.Workspace.CurrentCamera.FieldOfView = 70 * math.clamp(speed/25, 1, 2)
	game.Workspace.CurrentCamera.CFrame = primary.CFrame * CFrame.new(0, 8, 12)
end

function camera()
	if game.Workspace.CurrentCamera.CameraSubject == seat and player.Character then
		game.Workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		game.Workspace.CurrentCamera.CameraSubject = humanoid
	end
end

game:GetService("RunService").RenderStepped:Connect(function(t, dt)
	update(t)
end)
camera()

userInputService.InputChanged:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent then return end
	if not (input.UserInputType == Enum.UserInputType.MouseMovement) then return end
	
	local position = mouse.hit.Position
	position = seat.CFrame:PointToObjectSpace(position)
	local direction = Vector2.new(position.X, position.Z)

	if math.abs(direction.X) > 0 or math.abs(direction.Y) > 0 then
		doMove(direction)
	end
end)

function updateVehicleController(lastInputType : Enum.UserInputType)
	if (Enum.UserInputType.Touch == lastInputType) then
		vehicleController:Enable(false, seat)
		isTouch = true
		return
	end
	
	isTouch = false
	vehicleController:Enable(true, seat)
end

userInputService.LastInputTypeChanged:Connect(function(lastInputType)
	updateVehicleController(lastInputType)
end)
updateVehicleController(userInputService:GetLastInputType())

function Jump() humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false) end
userInputService.JumpRequest:Connect(Jump)
