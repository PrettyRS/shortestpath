package.path = "./?.lua;./?/init.lua;" .. package.path

local viewOptions
local viewInstance
local mountedParent
local nativeParent = {
    width = 420, height = 300, visibleGlobal = true,
    Destroy = function() error("the native parent belongs to the client") end,
}
local tabEntries
local tabOptions
local buttons = {}
local buttonOptions = {}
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

local function makePage(kind)
    local page = {}
    function page:AddText(options)
        return textComponent(options)
    end
    function page:AddTitle(options)
        if kind == "settings" then settingsTitles[#settingsTitles + 1] = options end
        return textComponent(options)
    end
    function page:AddCheckboxButton(choices, options)
        assert(kind == "settings")
        settingsCheckboxes[choices[1].value] = { choice = choices[1], options = options }
        return {}
    end
    function page:AddSlider(options)
        assert(kind == "settings")
        sliderOptions = options
        return {}
    end
    function page:AddSimpleButton(label, callback, options)
        for _, width in ipairs({ 300, 520 }) do
            local left = options.x or 0
            -- SimpleButton uses fixed dimensions; its root does not apply widthAnchor.
            local right = left + options.width
            assert(left >= 0 and right > left and right <= width,
                "route actions must remain visible in narrow and wide native panels")
        end
        buttons[label] = callback
        buttonOptions[label] = options
        return {}
    end
    return page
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
            local pages = { makePage("route"), makePage("settings") }
            local instance = {
                width = options.width,
                height = options.height,
                resizes = 0,
                SetSize = function(self, width, height)
                    self.width, self.height = width, height
                    self.resizes = self.resizes + 1
                end,
                AddTabs = function(_, entries, tabSettings)
                    tabEntries = entries
                    tabOptions = tabSettings
                    return { GetPage = function(_, index) return pages[index] end }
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
local clearCount = 0
local inspections = 0
local RoutefinderUI = require("src/ui")
local view = RoutefinderUI.new({
    getPlayerEntity = function() return currentPlayerEntity end,
    onClear = function() clearCount = clearCount + 1 end,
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

local function testNativeContent()
    view:SetMenuInspectionStatus("Capture armed")
    view:Mount(nativeParent)
    local original = viewInstance
    assert(mountedParent == nativeParent)
    assert(viewOptions.categoryID == "auto")
    assert(original.width == nativeParent.width and original.height == nativeParent.height,
        "the mounted view must start at the actual content panel size, not zero")
    assert(view.menuInspectionText.content == "Capture armed")
    view:Mount(nativeParent)
    assert(original.destroyed and viewInstance ~= original,
        "a repeated ready event must rebuild children cleared by the native host")
    assert(view.menuInspectionText.content == "Capture armed",
        "capture instructions must survive native layer remounting")
    assert(tabEntries[1].text == "Route" and tabEntries[2].text == "Settings")
    assert(tabOptions.scrollable == false)
    view:AdvanceLogicTick()
    assert(viewInstance.resizes == 0, "unchanged panel dimensions should not trigger layout work")
    nativeParent.width, nativeParent.height = 300, 240
    view:AdvanceLogicTick()
    assert(viewInstance.width == 300 and viewInstance.height == 240,
        "native panel resizing must resize the mounted view")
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
    assert(#settingsTitles == 2)
    assert(settingsTitles[1].text == "Teleports")
    assert(settingsTitles[2].text == "Transports")
    assert(settingsCheckboxes.icons == nil and settingsCheckboxes.track_player == nil)
    assert(settingsCheckboxes.lodestones.choice.selected == false)
    assert(settingsCheckboxes.spellbooks.choice.selected == true)
    assert(settingsCheckboxes.boats.choice.selected == true)
    assert(settingsCheckboxes.charters.choice.selected == false)
    assert(settingsCheckboxes.spirit_trees.choice.selected == true)
    assert(settingsCheckboxes.fairy_rings.choice.selected == true)
    assert(settingsCheckboxes.orthen_devices.choice.selected == true)
    assert(settingsCheckboxes.magic_carpets.choice.selected == true)
    settingsCheckboxes.charters.options.onChange(nil, { "charters" })
    settingsCheckboxes.orthen_devices.options.onChange(nil, {})
    settingsCheckboxes.magic_carpets.options.onChange(nil, {})
    assert(changedTransportSettings.charters == true)
    assert(changedTransportSettings.orthen_devices == false)
    assert(changedTransportSettings.magic_carpets == false)
    assert(sliderOptions.min == 0 and sliderOptions.max == 250)
    assert(sliderOptions.step == 10 and sliderOptions.value == 100)
    sliderOptions.onChange(nil, 250)
    assert(selectedTeleportDistance == 250)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: 250 tiles")
end

local function testRouteControls()
    local inspector = buttonOptions["Inspect world map"]
    assert(inspector.y + inspector.height + 60 <= nativeParent.height,
        "the inspector must be visible below the tab header without scrolling")
    buttons["Inspect world map"]()
    assert(inspections == 1, "the inspector button should arm a capture")
    view:SetMenuInspectionStatus("Right-click a map tile")
    assert(view.menuInspectionText.content == "Right-click a map tile")
end

local function testDestination()
    local tile = { x = 3201, z = 3202, level = 0, mapSquareX = 50, mapSquareZ = 50, localX = 1, localZ = 2 }
    view:SetDestination(tile, false)
    assert(view.selectionText.content == "Chosen destination: 0,50,50,1,2")
    view:SetDestination(tile, true)
    assert(view.selectionText.content == "Adjusted destination: 0,50,50,1,2")
    view:SetStatus("Following route")
    assert(view.statusText.content == "Following route")
    buttons["Clear route"]()
    assert(clearCount == 1)
    view:ClearPin()
    assert(view.destination == nil)
    assert(view.selectionText.content == "No destination selected.")
    view:SetDestination(tile, false)
    view:ClearPin()
    assert(view.selectionText.content == "No destination selected.")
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
    local oldContent = viewInstance
    view:Mount(nativeParent)
    assert(oldContent.destroyed and not instruction.destroyed
        and not indicator.destroyed and not message.destroyed,
        "remounting native controls must not dismiss player-anchored route feedback")
    local content = viewInstance
    view:Destroy()
    assert(instruction.destroyed and indicator.destroyed and message.destroyed)
    assert(logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(content.destroyed)
    assert(view.view == nil and view.contentPanel == nil)
    assert(view.menuInspectionText == nil, "teardown should discard the diagnostic status component")
    local later = RoutefinderUI.new({
        onClear = function() end,
    })
    later:SetMenuInspectionStatus("Capture armed before opening")
    later:Mount(nativeParent)
    assert(later.menuInspectionText.content == "Capture armed before opening")
    later:Destroy()
end

testNativeContent()
testSettings()
testRouteControls()
testDestination()
testTransportTooltip()
testCalculationIndicator()
testPlayerMessages()
testTeardownAndRebuild()
print("ui route controls tests passed")
