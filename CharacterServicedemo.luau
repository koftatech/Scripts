--https://youtu.be/Mx-Yyl_TQOY the yt video
-- Services
local repStorage = game:GetService("ReplicatedStorage")
local servStorage = game:GetService("ServerStorage")
local collectionService = game:GetService("CollectionService")
local servScriptService = game:GetService("ServerScriptService")
-- Modules
local playerHitboxes = require(servScriptService.Systems:WaitForChild("PlayerHitboxes"))
local animationService = require(repStorage.Modules.Systems:WaitForChild("AnimationService"))
local ragdoller = require(repStorage.Modules.Shared.RagdollPlayer)
local characters = require(repStorage.Modules.Shared.Characters)

local CharacterService = {}
local inGameCharacters = {}
CharacterService.__index = characters
-- Events
local CreateCharVFX = repStorage.RemoteEvents.Abilities.CreateCharVFX
local CreateVFX = repStorage.RemoteEvents.Abilities.CreateVFX
local AddTimer = servStorage.BindableEvents.AddTimer
local abilCooldown = servStorage.BindableEvents.AbilityCooldown
local AddStatus = servStorage.BindableEvents.AddStatus
local AbilityHit = servStorage.BindableEvents.AbilityHit
local PlayerUsedAbility = servStorage.BindableEvents.PlayerUsedAbility
local RoundEnded = servStorage.BindableEvents.RoundEnded
-- Variables

local function safeCall(callback, ...)
	local ok, result = pcall(callback, ...)
	if not ok then
		warn("[CharacterService]: Couldn't run ability,", result)
	end
end

local function PlayerLoaded(player)
	if player:FindFirstChild("Loaded") then
		return
	end
	local _1 = Instance.new("BoolValue")
	_1.Name = "Loaded"
	_1.Parent = player
end

local function cooldown(characterName, ability, char)
	if not char then return end
	local player = CharacterService:GetCharacter(char)
	if not player then return end
	local CD = player[ability]
	if not CD then return end
	local usrid = game.Players:GetPlayerFromCharacter(char).UserId
	if not usrid then return end
	abilCooldown:Fire(CD, ability, usrid)
end

local function lockPlayerAbilitys(self, duration, Disable)
	self.char:SetAttribute("AbilityLocked", true)
	if Disable then
		if self.char:GetAttribute("Stunned") or self.char:GetAttribute("Busy") then return end
		self.char:SetAttribute("AbilityLocked", false)
	elseif duration then
		task.delay(duration, function()
			if self.char:GetAttribute("Stunned") or self.char:GetAttribute("Busy") then return end
			self.char:SetAttribute("AbilityLocked", false)
		end)
	end
end

local function FixTilt(char)
	local hrp = char.HumanoidRootPart

	local bg = Instance.new("BodyGyro")
	bg.P = 40000
	bg.MaxTorque = Vector3.new(math.huge, 0, math.huge)
	bg.CFrame = CFrame.new(hrp.Position)
	bg.Parent = hrp
end

local function OnDeath(self)
	if self.char then
		if self.char:FindFirstChild("HumanoidRootPart") then
			self.char.HumanoidRootPart.Anchored = false
		end
		if self.char:FindFirstChild("Ice") then
			self.char.Ice:Destroy()
		end
		if self.char:FindFirstChild("Hitbox") then
			self.char.Hitbox:Destroy()
		end
	end
	ragdoller.Ragdoll(self.char)
	self:Destroy()
end

function CharacterService.new(player: Player, charType, charName, chosenMap)
	local self = setmetatable({}, { __index = characters[charName] })
	inGameCharacters[player.UserId] = self

	local skin = player.Data[charType.."Skin"].Value
	local charTypes = charType.."s"
	self.skin = skin
	self.player = player
	self.Folder = repStorage[charTypes][charName].Skins[skin]
	self.Model = repStorage[charTypes][charName].Skins[skin].Model
	self.char = self.Model:Clone()
	self.char.Name = charName
	self.char.HumanoidRootPart.Anchored = true
	self.char.Parent = workspace.Characters
	--Setup attributes
	self.char:SetAttribute("AbilityLocked", false)
	self.char:SetAttribute("CharacterName", charName)
	self.char:SetAttribute("CharacterType", charType)
	player:SetAttribute("CharacterType", charType)
	self.char:SetAttribute("SkinName", skin)
	self.char:SetAttribute("Stamina", self.MaxStamina)
	self.char:SetAttribute("Slowness", 0)
	self.char:SetAttribute("Strength", 0)
	self.char:SetAttribute("Resistance", 0)
	self.char:SetAttribute("Weakness", 0)
	if charType == "Killer" then
		self.char:SetAttribute("Stunned", false)
	else
		self.char:SetAttribute("Frost", 0)
	end
	player.Character = self.char

	FixTilt(self.char)

	--humanoid setup
	local humanoid: Humanoid = self.char:WaitForChild("Humanoid")
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.MaxHealth = self.Health
	humanoid.Health = self.Health
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:GetPropertyChangedSignal("Jump"):Connect(function()
		humanoid.Jump = false
	end)
	humanoid.Died:Once(function() 
		OnDeath(self)
	end)
	--hitbox setup
	local hitbox = repStorage.Assets.PlayerHitbox:Clone()
	hitbox.Parent = self.char
	hitbox.Name = "Hitbox"
	hitbox.Anchored = false
	hitbox:AddTag("PlayerHitbox")
	hitbox.Position = self.char.HumanoidRootPart.Position
	local HitboxWeld = Instance.new("WeldConstraint", self.char.HumanoidRootPart)
	HitboxWeld.Name = "HitboxWeld"
	HitboxWeld.Part0 = HitboxWeld.Parent
	HitboxWeld.Part1 = hitbox
	HitboxWeld.Enabled = true
	--Load animations--
	self.Anims = {}
	if self.Folder:FindFirstChild("Animations") then
		for i, animation in self.Folder.Animations:GetChildren() do
			self.Anims[animation.Name] = animation
		end
	end
	-- LOAD DEFAULT ANIMATION IF THE CURRENT SKIN DOESNT HAVE CUSTOM ONES
	for i, animation in repStorage[charTypes][charName].Skins.Default.Animations:GetChildren() do
		if not self.Anims[animation.Name] then
			self.Anims[animation.Name] = animation
		end
	end
	-- load tracks onto the humanoid
	for name, anim in pairs(self.Anims) do
		self[name.."Track"] = humanoid.Animator:LoadAnimation(anim)
	end

	function self:Destroy()
		player:SetAttribute("CharacterType", nil)
		inGameCharacters[player.UserId] = nil
		local _humanoid = self.char and self.char:FindFirstChild("Humanoid")
		--if humanoid then
		--	humanoid.Health = 0
		--end
	end
	--Map TP--
	local spawnPoints = {}
	local index = 1
	for i, spawnPoint in chosenMap:GetChildren() do
		if string.find(spawnPoint.Name, charType.."SpawnPoint"..index) then
			table.insert(spawnPoints, spawnPoint.Name)
			index += 1
		end
	end
	if #spawnPoints > 0 then
		local randomSpawn = spawnPoints[math.random(1, #spawnPoints)]
		local spawnCFrame = chosenMap:FindFirstChild(randomSpawn).CFrame
		self.char:PivotTo(spawnCFrame)
	end
	--Properties configuration--
	for i, part: Instance in self.char:GetDescendants() do
		if part:IsA("BasePart")
			and part.Name ~= "HumanoidRootPart"
			and part.Name ~= "CollisionHitbox" then
			part.Anchored = false
			part.CanCollide = false
			part.CollisionGroup = charType
			part.Massless = true
		end
	end
	self.char.HumanoidRootPart.Anchored = false
	collectionService:AddTag(self.char, charType)
	self.char:SetAttribute("Ready", true)
	repStorage.RemoteEvents.PlayerAdded:FireAllClients(self.char)
	return self
end

-- returns all ingame player's characters
function CharacterService:GetInGamePlayers()
	local players_ = {}
	for i, table_ in inGameCharacters do
		if table_.char and table_.char:FindFirstChild("Humanoid") and table_.char.Humanoid.Health > 0 then
			table.insert(players_, table_.char)
		end
	end
	return players_
end
-- returns the self of the character
function CharacterService:GetCharacter(char)
	local player = game.Players:GetPlayerFromCharacter(char)
	local userid = nil
	if player then
		userid = player.UserId
	end
	if not userid then
		return 
	end

	return inGameCharacters[userid]
end
-- ABILITIES
function characters.Example1:M1()
	-- code here to do some ability 67
end
function characters.Example1:M1Success(enemy)
	-- damage player if hit idk
end

function characters.Example1:M2()
	-- another example hooray
end

function characters.Example2:M1()
	-- yo i GENIUNELY a cat screaming outside my house :skull: also this is an example ability
	--         ^ here
end

function characters.Example2:M1Success(enemy)
	-- fjiwjqojifji jajwji jiw also i stripped out all the code for abilties
	-- and extra code so it PRECISELY met the 200 line limit
end
function characters.Example2:M2()
	-- example _ 547632 * 543
end
function characters.Example2:M2Success()
	-- you know the deal
end

-- Connections

AbilityHit.Event:Connect(function(ability, char, enemy, hitboxPos)
	local self = CharacterService:GetCharacter(char)
	enemy = CharacterService:GetCharacter(enemy)
	if not enemy then
		enemy = characters.puncherdud --make testing npcs work
	end
	if not self or not enemy then return end
	safeCall(function() self[ability.."Success"](self, enemy, hitboxPos) end)
end)


PlayerUsedAbility.Event:Connect(function(abilityNumber, characterName, char)
	local self = CharacterService:GetCharacter(char)
	if abilityNumber == "Ability1" then
		safeCall(self.M1, self)
	elseif abilityNumber == "Ability2" then
		safeCall(self.M2, self)
	elseif abilityNumber == "Ability3" then
		safeCall(self.M3, self)
	elseif abilityNumber == "Ability4" then
		safeCall(self.M4, self)
	elseif abilityNumber == "Ability5" then
		safeCall(self.M5, self)
	end
end)

RoundEnded.Event:Connect(function()
	for i, char in inGameCharacters do
		char:Destroy()
	end
end)
repStorage.RemoteEvents.PlayerLoaded.OnServerEvent:Connect(PlayerLoaded)
repStorage.RemoteFunctions.GetInGamePlayers.OnServerInvoke = CharacterService.GetInGamePlayers
local player: Player
local a = player:GetMouse()

return CharacterService
