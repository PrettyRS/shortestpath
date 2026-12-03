package.path = "./?.lua;./?/init.lua;" .. package.path

local viewOptions
local viewInstance
local mountedParent
local nativeParent = {
    width = 420, height = 300, visibleGlobal = true,
    Destroy = function() error("the native parent belongs to the client") end,
}
local buttons = {}
local settingsTitles = {}
local settingsCheckboxes = {}
local sliderOptions
local tooltipOptions
local tooltip
local projectedPosition
local logicCallbacks = {}

local function textComponent(options)
    local component = { text = options.text, writes = 0 }
    return setmetatable(component, {
        __index = function(self, key)
            if key == "content" then return self.text end
        end,
        __newindex = function(self, key, value)
            if key == "content" then
                self.text = value
                self.writes = self.writes + 1
            else
                rawset(self, key, value)
            end
        end,
    })
end

local function addFlowComponent(view, kind, options, text)
    options = options or {}
    assert(options.y == nil and not options.absolute, "native settings controls must remain in scrollable flow")
    local heights = { title = 34, text = 28, checkbox = 44, slider = 40, button = 44 }
    local component = text and textComponent({ text = text }) or {}
    component.y = view.contentHeight
    component.height = heights[kind]
    view.contentHeight = view.contentHeight + component.height
    view.scrollbarVisible = view.contentHeight > view.height
    return component
end

ui = { Interfaces = { GetComponent = function() return {} end } }
id = { Component = { TOPLEVEL_V2__GAME_AREA = 1 } }
ScreenConvert = {
    Vector3ToScreen = function(position)
        projectedPosition = position
        return { x = position.x, y = position.z }
    end,
}
Event = {
    Logic = {
        Subscribe = function(name, callback) logicCallbacks[name] = callback end,
        Unsubscribe = function(name) logicCallbacks[name] = nil end,
    },
}
prettyui = {
    SimpleView = {
        new = function(parent, options)
            mountedParent = parent
            viewOptions = options
            settingsTitles = {}
            settingsCheckboxes = {}
            buttons = {}
            local instance = {
                width = options.width,
                height = options.height,
                contentHeight = 0,
                scrollY = 0,
                scrollbarVisible = false,
                resizes = 0,
                SetSize = function(self, width, height)
                    self.width, self.height = width, height
                    self.scrollbarVisible = self.contentHeight > height
                    self.scrollY = math.min(self.scrollY, math.max(0, self.contentHeight - height))
                    self.resizes = self.resizes + 1
                end,
                ScrollBy = function(self, delta)
                    assert(options.scrollable ~= false)
                    self.scrollY = math.max(0, math.min(self.contentHeight - self.height, self.scrollY + delta))
                end,
                AddTitle = function(self, value)
                    local title = type(value) == "string" and value or value.text
                    settingsTitles[#settingsTitles + 1] = title
                    return addFlowComponent(self, "title", type(value) == "table" and value or nil, title)
                end,
                AddText = function(self, value)
                    local text = type(value) == "string" and value or value.text
                    return addFlowComponent(self, "text", type(value) == "table" and value or nil, text)
                end,
                AddCheckboxButton = function(self, choices, controlOptions)
                    settingsCheckboxes[choices[1].value] = { choice = choices[1], options = controlOptions }
                    return addFlowComponent(self, "checkbox", controlOptions)
                end,
                AddSlider = function(self, controlOptions)
                    sliderOptions = controlOptions
                    return addFlowComponent(self, "slider", controlOptions)
                end,
                AddSimpleButton = function(self, label, callback, controlOptions)
                    buttons[label] = callback
                    return addFlowComponent(self, "button", controlOptions)
                end,
                Destroy = function(self) self.destroyed = true end,
            }
            viewInstance = instance
            return instance
        end,
    },
    AnchoredTooltip = {
        show = function(options)
            tooltipOptions = options
            tooltip = {
                root = { alpha = 1 },
                SetText = function(self, text) self.text = text end,
                Show = function(self) self.shown = true end,
                Update = function(self) self.updated = (self.updated or 0) + 1 end,
                Destroy = function(self) self.destroyed = true end,
            }
            return tooltip
        end,
    },
}

local currentPlayerEntity = { isValid = true, position = { x = 3200.25, z = 3201.5 } }
local changedTransportSettings = {}
local selectedTeleportDistance
local inspections = 0
local RoutefinderUI = require("src/ui")
local view = RoutefinderUI.new({
    getPlayerEntity = function() return currentPlayerEntity end,
    onInspectWorldMapMenu = function() inspections = inspections + 1 end,
    getUseLodestones = function() return false end,
    onLodestonesChanged = function(value) changedTransportSettings.lodestones = value end,
    getUseSpellbookTeleports = function() return true end,
    onSpellbookTeleportsChanged = function(value) changedTransportSettings.spellbooks = value end,
    getUseBoatTransports = function() return true end,
    onBoatTransportsChanged = function(value) changedTransportSettings.boats = value end,
    getUseCharterShips = function() return false end,
    onCharterShipsChanged = function(value) changedTransportSettings.charters = value end,
    getUseSpiritTrees = function() return true end,
    onSpiritTreesChanged = function(value) changedTransportSettings.spirit_trees = value end,
    getUseFairyRings = function() return true end,
    onFairyRingsChanged = function(value) changedTransportSettings.fairy_rings = value end,
    getUseOrthenDevices = function() return true end,
    onOrthenDevicesChanged = function(value) changedTransportSettings.orthen_devices = value end,
    getUseMagicCarpets = function() return true end,
    onMagicCarpetsChanged = function(value) changedTransportSettings.magic_carpets = value end,
    getMinimumTeleportDistance = function() return 100 end,
    onMinimumTeleportDistanceChanged = function(value) selectedTeleportDistance = value end,
})

local function testNativeSettings()
    view:SetMenuInspectionStatus("Capture armed")
    view:MountSettings(nativeParent)
    local original = viewInstance
    assert(mountedParent == nativeParent)
    assert(viewOptions.categoryID == "auto" and viewOptions.scrollable ~= false)
    assert(original.width == nativeParent.width and original.height == nativeParent.height,
        "the mounted view must use the actual native settings panel size")
    assert(original.scrollbarVisible, "transport settings should scroll within a short native panel")
    assert(view.menuInspectionText.content == "Capture armed")
    view:MountSettings(nativeParent)
    assert(original.destroyed and viewInstance ~= original,
        "a repeated ready event must rebuild children cleared by the native host")
    assert(view.menuInspectionText.content == "Capture armed",
        "capture instructions must survive native layer remounting")
    view:AdvanceLogicTick()
    assert(viewInstance.resizes == 0, "unchanged panel dimensions should not trigger layout work")
    nativeParent.width, nativeParent.height = 300, 140
    view:AdvanceLogicTick()
    assert(viewInstance.width == 300 and viewInstance.height == 140,
        "native panel resizing must resize the mounted view")
    assert(viewInstance.scrollbarVisible, "a short settings panel must stay scrollable")
    viewInstance:ScrollBy(1000)
    assert(viewInstance.scrollY > 0)
    assert(view.menuInspectionText.y + view.menuInspectionText.height <= viewInstance.scrollY + viewInstance.height,
        "the diagnostic status must be reachable by scrolling")
    view:AdvanceLogicTick()
    assert(viewInstance.resizes == 1, "the resized panel should settle without repeated layouts")
    nativeParent.visibleGlobal = false
    nativeParent.width = 0
    view:AdvanceLogicTick()
    assert(viewInstance.width == 300, "a hidden native panel must not collapse its content")
    nativeParent.visibleGlobal = true
    nativeParent.width, nativeParent.height = 520, 400
    view:AdvanceLogicTick()
    assert(viewInstance.width == 520 and viewInstance.height == 400)
end

local function testSettings()
    assert(#settingsTitles == 3)
    assert(settingsTitles[1] == "Teleports")
    assert(settingsTitles[2] == "Transports")
    assert(settingsTitles[3] == "Diagnostics")
    local expected = {
        lodestones = false,
        spellbooks = true,
        boats = true,
        charters = false,
        spirit_trees = true,
        fairy_rings = true,
        orthen_devices = true,
        magic_carpets = true,
    }
    for value, initial in pairs(expected) do
        local control = assert(settingsCheckboxes[value], "missing transport preference " .. value)
        assert(control.choice.selected == initial)
        assert(type(control.options.tooltip) == "string" and #control.options.tooltip > 0)
        control.options.onChange(nil, initial and {} or { value })
        assert(changedTransportSettings[value] == not initial, "toggle must update " .. value)
    end
    assert(sliderOptions.min == 0 and sliderOptions.max == 250)
    assert(sliderOptions.step == 10 and sliderOptions.value == 100)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: 100 tiles")
    sliderOptions.onChange(nil, 0)
    assert(selectedTeleportDistance == 0)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: none")
    sliderOptions.onChange(nil, 250)
    assert(selectedTeleportDistance == 250)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: 250 tiles")
    assert(sliderOptions.tooltip == "Do not suggest teleports when the destination is within this many tiles.")
end

local function testDiagnostics()
    buttons["Inspect world map"]()
    assert(inspections == 1, "the inspector button should arm a capture")
    view:SetMenuInspectionStatus("Right-click a map tile")
    assert(view.menuInspectionText.content == "Right-click a map tile")
end

local function testTransportTooltip()
    view:SetLodestoneInstruction("Lumbridge")
    local instruction = tooltip
    local anchor = tooltipOptions.anchor
    assert(tooltipOptions.text == "Use the Lumbridge lodestone")
    assert(type(anchor) == "function")
    assert(anchor().x == currentPlayerEntity.position.x)
    assert(projectedPosition == currentPlayerEntity.position)
    view:SetTransportInstruction("Cast Varrock Teleport")
    assert(instruction.text == "Cast Varrock Teleport")
    currentPlayerEntity.position = { x = 3202.5, z = 3203.25 }
    view:SetPlayerPosition({ x = 3202, z = 3203, level = 2 })
    assert(instruction.updated == 1)
    assert(anchor().x == 3202.5)
    view:ClearPlayerPosition()
    assert(instruction.updated == 2)
    view:ClearLodestoneInstruction()
    assert(instruction.destroyed and view.lodestoneInstruction == nil)
end

local function testCalculationIndicator()
    view:SetPathCalculationActive(true)
    for _ = 1, 29 do view:AdvanceLogicTick() end
    assert(view.calculationIndicator == nil)
    view:AdvanceLogicTick()
    local indicator = tooltip
    assert(tooltipOptions.text == "Still calculating...")
    assert(tooltipOptions.width == 160)
    assert(tooltipOptions.anchor().x == currentPlayerEntity.position.x)
    view:SetPathCalculationActive(true)
    assert(view.calculationIndicator == indicator)
    view:SetPlayerPosition({ x = 3203, z = 3204, level = 2 })
    assert(indicator.updated == 1)
    view:SetPathCalculationActive(false)
    assert(indicator.destroyed and view.calculationIndicator == nil)
end

local function testPlayerMessages()
    assert(view:ShowFailure("No route"))
    local failure = tooltip
    local anchor = tooltipOptions.anchor
    assert(tooltipOptions.text == "No route")
    assert(tooltipOptions.colour == 0xFF5A5AFF)
    currentPlayerEntity.position = { x = 3200.75, z = 3201.875 }
    assert(anchor().x == 3200.75)
    assert(projectedPosition == currentPlayerEntity.position)
    for _ = 1, 75 do logicCallbacks.routefinder_ephemeral_player_message() end
    assert(failure.root.alpha == 1)
    logicCallbacks.routefinder_ephemeral_player_message()
    assert(failure.root.alpha < 1)
    for _ = 1, 24 do logicCallbacks.routefinder_ephemeral_player_message() end
    assert(failure.destroyed and view.playerMessage == nil)
    assert(logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(view:ShowDestinationReached())
    assert(tooltipOptions.text == "Destination reached")
    assert(tooltipOptions.colour == 0xFFE066FF)
    view:ClearPlayerMessage()
    currentPlayerEntity.isValid = false
    assert(not view:ShowFailure("No route"))
    currentPlayerEntity.isValid = true
end

local function testTeardownAndRebuild()
    view:SetTransportInstruction("Use portal")
    local instruction = tooltip
    view:SetPathCalculationActive(true)
    for _ = 1, 30 do view:AdvanceLogicTick() end
    local indicator = tooltip
    view:ShowFailure("Temporary")
    local message = tooltip
    view:SetMenuInspectionStatus("Inspection remains")
    local oldSettings = viewInstance
    view:MountSettings(nativeParent)
    assert(oldSettings.destroyed and not instruction.destroyed
        and not indicator.destroyed and not message.destroyed,
        "remounting native settings must not dismiss player-anchored route feedback")
    assert(view.menuInspectionText.content == "Inspection remains")
    local settings = viewInstance
    view:Destroy()
    assert(instruction.destroyed and indicator.destroyed and message.destroyed)
    assert(logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(settings.destroyed)
    assert(view.view == nil and view.settingsPanel == nil)
    assert(view.menuInspectionText == nil, "teardown should discard the diagnostic status component")
    local later = RoutefinderUI.new({})
    later:SetMenuInspectionStatus("Capture armed before opening")
    later:MountSettings(nativeParent)
    assert(later.menuInspectionText.content == "Capture armed before opening")
    later:Destroy()
end

testNativeSettings()
testSettings()
testDiagnostics()
testTransportTooltip()
testCalculationIndicator()
testPlayerMessages()
testTeardownAndRebuild()
print("ui settings tests passed")
