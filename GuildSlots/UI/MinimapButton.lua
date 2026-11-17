local _, ns = ...

-- Round button on the minimap edge: left click opens or closes the slot window, right click the
-- officer window (officers only), dragging moves it around the edge. GuildSlotsDB.minimap =
-- { angle, hide }; "/gs minimap" shows or hides it. No library: a plain button with the client's
-- own minimap button border, the way most add-ons draw it.

local L, Theme, Layout = ns.L, ns.Theme, ns.Layout

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local SIZE = 31
local RADIUS_EXTRA = 10 -- pixels outside the minimap's own radius
local DEFAULT_ANGLE = 200

local button

local function settings()
	if type(GuildSlotsDB) ~= "table" then
		GuildSlotsDB = {}
	end
	local m = GuildSlotsDB.minimap
	if type(m) ~= "table" then
		m = {}
		GuildSlotsDB.minimap = m
	end
	if type(m.angle) ~= "number" then
		m.angle = DEFAULT_ANGLE
	end
	return m
end

local function place()
	local radius = (Minimap:GetWidth() or 140) / 2 + RADIUS_EXTRA
	local x, y = Layout.minimapOffset(settings().angle, radius)
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While dragging: the angle follows the cursor around the minimap centre.
local function follow()
	local cx, cy = Minimap:GetCenter()
	local x, y = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	if not (cx and cy and x and y and scale and scale > 0) then
		return
	end
	settings().angle = Layout.minimapAngle(x / scale - cx, y / scale - cy)
	place()
end

local function showTip(self)
	local tip = GameTooltip
	if type(tip) ~= "table" or type(tip.SetOwner) ~= "function" then
		return
	end
	pcall(tip.SetOwner, tip, self, "ANCHOR_LEFT")
	pcall(tip.SetText, tip, L.TITLE)
	if type(tip.AddLine) == "function" then
		pcall(tip.AddLine, tip, L.MINIMAP_LEFT, 1, 1, 1)
		if ns.Main and ns.Main.isOfficer() then
			pcall(tip.AddLine, tip, L.MINIMAP_RIGHT, 1, 1, 1)
		end
		pcall(tip.AddLine, tip, L.MINIMAP_DRAG, 0.7, 0.7, 0.7)
	end
	pcall(tip.Show, tip)
end

local function hideTip()
	local tip = GameTooltip
	if type(tip) == "table" and type(tip.Hide) == "function" then
		pcall(tip.Hide, tip)
	end
end

local function create()
	if button or type(Minimap) ~= "table" then
		return
	end
	button = CreateFrame("Button", "GuildSlotsMinimapButton", Minimap)
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")

	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(20, 20)
	bg:SetPoint("CENTER", button, "CENTER", 0, 0)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(Theme.icons.coin)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER", button, "CENTER", 0, 0)
	button.icon = icon
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	button:SetScript("OnClick", function(_, which)
		if ns.Roster then ns.Roster.refreshInfo() end -- a click is a hardware event
		if which == "RightButton" then
			if ns.OfficerFrame and ns.Main and ns.Main.isOfficer() then
				ns.OfficerFrame.toggle()
			end
		elseif ns.SlotFrame then
			ns.SlotFrame.toggle()
		end
	end)
	button:SetScript("OnDragStart", function(self)
		hideTip()
		self:SetScript("OnUpdate", follow)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", showTip)
	button:SetScript("OnLeave", hideTip)
	MinimapButton.widget = button
	place()
end

function MinimapButton.update()
	local hide = settings().hide == true
	if not hide then
		create()
	end
	if button then
		button:SetShown(not hide)
	end
end

-- "/gs minimap": shows or hides the button. Returns true when it is now shown.
function MinimapButton.toggle()
	local m = settings()
	m.hide = not m.hide
	MinimapButton.update()
	return not m.hide
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	MinimapButton.update()
end)
