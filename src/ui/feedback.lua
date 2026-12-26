local Feedback = {}
Feedback.__index = Feedback

local PLAYER_MESSAGE_EVENT = "routefinder_ephemeral_player_message"
local PLAYER_MESSAGE_TICKS = 2 * 50
local PLAYER_MESSAGE_FADE_TICKS = 0.5 * 50
local CALCULATION_INDICATOR_DELAY_TICKS = 0.6 * 50
local CALCULATION_INDICATOR_TEXT = "Still calculating..."
local INSTRUCTION_ICON_SIZE = 32
local INSTRUCTION_ICON_GAP = 8

local function instructionText(text)
    return (text:gsub("\r\n", "<br>"):gsub("[\r\n]", "<br>"))
end

local function instructionContent(self, tooltip, content)
    local icon = ui.Sprite.new(content)
    icon:SetSize(INSTRUCTION_ICON_SIZE, INSTRUCTION_ICON_SIZE)
    icon:SetPos(0, math.floor((tooltip.contentHeight - INSTRUCTION_ICON_SIZE) / 2))
    icon.clickthrough = true
    if self.lodestoneInstructionObjectID then
        icon:SetAssociatedObject(self.lodestoneInstructionObjectID)
        icon.associatedObjectQuantityMode = ui.ObjectQuantityDisplayMode.NEVER
    else
        icon.sprite = self.lodestoneInstructionSpriteID
    end
    local textX = INSTRUCTION_ICON_SIZE + INSTRUCTION_ICON_GAP
    local label = ui.Text.new(content)
    label:SetPos(textX, 0)
    label:SetSize(-textX, 0, 1.0, 1.0)
    label.content = tooltip.text
    label.font = id.Font.MUSEO_SANS_13PT_BOLD
    label.rgba = 0xE9E5DDFF
    label.maxLines = 0
    label.alignHorizontal = ui.AlignMode.TOPLEFT
    label.alignVertical = ui.AlignMode.CENTRE
    label.isShadowed = true
    label.clickthrough = true
    return { icon = icon, label = label }
end

function Feedback.new(callbacks)
    return setmetatable({ callbacks = callbacks, logicTick = 0 }, Feedback)
end

function Feedback:_PlayerScreenPosition()
    local player = self.callbacks.getPlayerEntity and self.callbacks.getPlayerEntity() or nil
    if not player or not player.isValid then return nil end
    return ScreenConvert.Vector3ToScreen(player.position)
end

function Feedback:_CreateLodestoneInstruction()
    if self.lodestoneInstruction or not self.lodestoneInstructionText then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return end
    local options = {
        parent = parent,
        text = instructionText(self.lodestoneInstructionText),
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 6,
        maxWidth = 260,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    }
    if self.lodestoneInstructionObjectID or self.lodestoneInstructionSpriteID then
        local font = config.Font.MUSEO_SANS_13PT_BOLD
        local textX = INSTRUCTION_ICON_SIZE + INSTRUCTION_ICON_GAP
        options.width =
            math.min(options.maxWidth, font:GetStringWidth(options.text, false) + textX + options.paddingX * 2)
        local textWidth = options.width - textX - options.paddingX * 2
        local textHeight = font:GetStringHeightAndLineCount(options.text, textWidth, font.baseline, false, false, false)
        options.height = math.max(INSTRUCTION_ICON_SIZE, textHeight) + options.paddingY * 2
        options.buildContent = function(tooltip, content) return instructionContent(self, tooltip, content) end
    end
    self.lodestoneInstruction = prettyui.AnchoredTooltip.show(options)
end

function Feedback:_CreateCalculationIndicator()
    if self.calculationIndicator or not self.calculationStartedTick then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return end
    self.calculationIndicator = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = CALCULATION_INDICATOR_TEXT,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 50,
        -- AnchoredTooltip measures with the regular 15pt font but renders its
        -- default text in bold 13pt. Reserve enough width for the full ellipsis.
        width = 160,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
end

function Feedback:Advance(logicEvent)
    local reportedTick = logicEvent and tonumber(logicEvent.logicTick)
    self.logicTick = reportedTick or (self.logicTick + 1)
    if
        self.calculationStartedTick
        and not self.calculationIndicator
        and self.logicTick - self.calculationStartedTick >= CALCULATION_INDICATOR_DELAY_TICKS
    then
        self:_CreateCalculationIndicator()
    end
end

function Feedback:SetCalculationActive(active)
    if active then
        if not self.calculationStartedTick then self.calculationStartedTick = self.logicTick end
        return
    end
    self.calculationStartedTick = nil
    if self.calculationIndicator then
        self.calculationIndicator:Destroy()
        self.calculationIndicator = nil
    end
end

function Feedback:ClearPlayerMessage()
    Event.Logic.Unsubscribe(PLAYER_MESSAGE_EVENT)
    self.playerMessageTicks = nil
    if self.playerMessage then
        self.playerMessage:Destroy()
        self.playerMessage = nil
    end
end

function Feedback:ShowPlayerMessage(text, colour)
    self:ClearPlayerMessage()
    local player = self.callbacks.getPlayerEntity and self.callbacks.getPlayerEntity() or nil
    if not player or not player.isValid then return false end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return false end
    self.playerMessage = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = tostring(text),
        colour = colour,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 50,
        maxWidth = 300,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
    if not self.playerMessage then return false end
    self.playerMessageTicks = PLAYER_MESSAGE_TICKS
    Event.Logic.Subscribe(PLAYER_MESSAGE_EVENT, function()
        if not self.playerMessage then
            Event.Logic.Unsubscribe(PLAYER_MESSAGE_EVENT)
            return
        end
        self.playerMessageTicks = self.playerMessageTicks - 1
        if self.playerMessageTicks <= 0 then
            self:ClearPlayerMessage()
        elseif self.playerMessageTicks <= PLAYER_MESSAGE_FADE_TICKS then
            local alpha = self.playerMessageTicks / PLAYER_MESSAGE_FADE_TICKS
            local ok = pcall(function()
                self.playerMessage.root.alpha = alpha
            end)
            if not ok then self:ClearPlayerMessage() end
        end
    end)
    return true
end

function Feedback:SetTransportInstruction(text, iconObjectID, iconSpriteID)
    text = tostring(text)
    if
        self.lodestoneInstructionText == text
        and self.lodestoneInstructionObjectID == iconObjectID
        and self.lodestoneInstructionSpriteID == iconSpriteID
        and self.lodestoneInstruction
    then
        return
    end
    local customContent = self.lodestoneInstructionObjectID
        or self.lodestoneInstructionSpriteID
        or iconObjectID
        or iconSpriteID
    self.lodestoneInstructionText = text
    self.lodestoneInstructionObjectID = iconObjectID
    self.lodestoneInstructionSpriteID = iconSpriteID
    if self.lodestoneInstruction and customContent then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
    if self.lodestoneInstruction then
        self.lodestoneInstruction:SetText(instructionText(text))
        self.lodestoneInstruction:Show()
    else
        self:_CreateLodestoneInstruction()
    end
end

function Feedback:ClearInstruction()
    self.lodestoneInstructionText = nil
    self.lodestoneInstructionObjectID = nil
    self.lodestoneInstructionSpriteID = nil
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
end

function Feedback:UpdateAnchors()
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Update()
    elseif self.lodestoneInstructionText then
        self:_CreateLodestoneInstruction()
    end
    if self.calculationIndicator then
        self.calculationIndicator:Update()
    elseif
        self.calculationStartedTick
        and self.logicTick - self.calculationStartedTick >= CALCULATION_INDICATOR_DELAY_TICKS
    then
        self:_CreateCalculationIndicator()
    end
end

function Feedback:ClearAnchors()
    if self.lodestoneInstruction then self.lodestoneInstruction:Update() end
    if self.calculationIndicator then self.calculationIndicator:Update() end
end

function Feedback:Destroy()
    self:ClearInstruction()
    self:ClearPlayerMessage()
    self:SetCalculationActive(false)
end

return Feedback
