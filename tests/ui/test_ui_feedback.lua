package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui/ui_fixture").new()
local view = h.view

local function testTransportTooltip()
    view:SetLodestoneInstruction("Lumbridge")
    local instruction = h.tooltip
    local anchor = h.tooltipOptions.anchor
    assert(h.tooltipOptions.text == "Use the Lumbridge lodestone")
    assert(type(anchor) == "function")
    assert(anchor().x == h.currentPlayerEntity.position.x)
    assert(h.projectedPosition == h.currentPlayerEntity.position)
    view:SetTransportInstruction("Cast Varrock Teleport")
    assert(instruction.text == "Cast Varrock Teleport")
    h.currentPlayerEntity.position = { x = 3202.5, z = 3203.25 }
    view:SetPlayerPosition({ x = 3202, z = 3203, level = 2 })
    assert(instruction.updated == 1)
    assert(anchor().x == 3202.5)
    view:ClearPlayerPosition()
    assert(instruction.updated == 2)
    view:ClearLodestoneInstruction()
    assert(instruction.destroyed and view.feedback.lodestoneInstruction == nil)
end

local function testTransportIcons()
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 15707)
    local itemTooltip = h.tooltip
    local content = itemTooltip.contentResult
    assert(content.icon.associatedObjectID == 15707)
    assert(content.icon.associatedObjectQuantityMode == ui.ObjectQuantityDisplayMode.NEVER)
    assert(content.icon.width == 32 and content.icon.height == 32)
    assert(content.label.x >= content.icon.x + content.icon.width + 8)
    assert(content.label.width + content.label.x == content.label.parent.width)
    assert(content.label.content == "Use Ring of kinship to Daemonheim")
    assert(content.label.maxLines == 0 and content.label.clickthrough and content.icon.clickthrough)
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 15707)
    assert(h.tooltip == itemTooltip and not itemTooltip.destroyed, "unchanged instructions must reuse the h.tooltip")
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 44542)
    assert(
        itemTooltip.destroyed and h.tooltip.contentResult.icon.associatedObjectID == 44542,
        "an icon change must not leave the previous object displayed"
    )
    view:SetTransportInstruction("Cast Varrock Teleport", nil, 1001)
    local spellTooltip = h.tooltip
    assert(spellTooltip.contentResult.icon.spriteID == 1001)
    assert(spellTooltip.contentResult.icon.associatedObjectID == nil)
    view:SetTransportInstruction("Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars", 44542)
    assert(spellTooltip.destroyed and h.tooltipOptions.width == 260)
    assert(
        h.tooltip.contentResult.label.content
            == "Use Passage of the Abyss<br><br>Slot 2: Ring of duelling to Castle Wars"
    )
    assert(
        h.tooltip.contentResult.label.height >= 4 * 18,
        "the heading, blank line and wrapped slot details must fit without clipping"
    )
    view:SetTransportInstruction("Use portal")
    assert(h.tooltipOptions.buildContent == nil, "suggestions without an icon must restore plain content")
    view:SetTransportInstruction("First line\n\nSecond line")
    assert(
        h.tooltip.text == "First line<br><br>Second line",
        "text-only instruction updates must also preserve paragraph spacing"
    )
    view:SetLodestoneInstruction("Lumbridge", 1002)
    assert(h.tooltip.contentResult.icon.spriteID == 1002)
    view:ClearLodestoneInstruction()
    assert(view.feedback.lodestoneInstructionObjectID == nil and view.feedback.lodestoneInstructionSpriteID == nil)
    h.currentPlayerEntity.isValid = false
    view:SetTransportInstruction("Cast Varrock Teleport", nil, 1001)
    assert(view.feedback.lodestoneInstruction == nil)
    h.currentPlayerEntity.isValid = true
    view:SetPlayerPosition({})
    assert(h.tooltip.contentResult.icon.spriteID == 1001, "deferred suggestions must retain their icon")
    view:ClearLodestoneInstruction()
end

local function testCalculationIndicator()
    view:SetPathCalculationActive(true)
    for _ = 1, 29 do
        view:AdvanceLogicTick()
    end
    assert(view.feedback.calculationIndicator == nil)
    view:AdvanceLogicTick()
    local indicator = h.tooltip
    assert(h.tooltipOptions.text == "Still calculating...")
    assert(h.tooltipOptions.width == 160)
    assert(h.tooltipOptions.anchor().x == h.currentPlayerEntity.position.x)
    view:SetPathCalculationActive(true)
    assert(view.feedback.calculationIndicator == indicator)
    view:SetPlayerPosition({ x = 3203, z = 3204, level = 2 })
    assert(indicator.updated == 1)
    view:SetPathCalculationActive(false)
    assert(indicator.destroyed and view.feedback.calculationIndicator == nil)
end

local function testPlayerMessages()
    assert(view:ShowFailure("No route"))
    local failure = h.tooltip
    local anchor = h.tooltipOptions.anchor
    assert(h.tooltipOptions.text == "No route")
    assert(h.tooltipOptions.colour == 0xFF5A5AFF)
    h.currentPlayerEntity.position = { x = 3200.75, z = 3201.875 }
    assert(anchor().x == 3200.75)
    assert(h.projectedPosition == h.currentPlayerEntity.position)
    for _ = 1, 75 do
        h.logicCallbacks.routefinder_ephemeral_player_message()
    end
    assert(failure.root.alpha == 1)
    h.logicCallbacks.routefinder_ephemeral_player_message()
    assert(failure.root.alpha < 1)
    for _ = 1, 24 do
        h.logicCallbacks.routefinder_ephemeral_player_message()
    end
    assert(failure.destroyed and view.feedback.playerMessage == nil)
    assert(h.logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(view:ShowDestinationReached())
    assert(h.tooltipOptions.text == "Destination reached")
    assert(h.tooltipOptions.colour == 0xFFE066FF)
    view:ClearPlayerMessage()
    h.currentPlayerEntity.isValid = false
    assert(not view:ShowFailure("No route"))
    h.currentPlayerEntity.isValid = true
end

testTransportTooltip()
testTransportIcons()
testCalculationIndicator()
testPlayerMessages()
print("ui feedback tests passed")
