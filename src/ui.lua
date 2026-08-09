local RoutefinderUI = {}
RoutefinderUI.__index = RoutefinderUI

local Coordinates = require("src/coordinates")

local PLAYER_MESSAGE_EVENT = "routefinder_ephemeral_player_message"
local PLAYER_MESSAGE_TICKS = 2 * 50
local PLAYER_MESSAGE_FADE_TICKS = 0.5 * 50
local CALCULATION_INDICATOR_DELAY_TICKS = 0.6 * 50
local CALCULATION_INDICATOR_TEXT = "Still calculating..."
local FAILURE_COLOUR = 0xFF5A5AFF
local SUCCESS_COLOUR = 0xFFE066FF
local DESTINATION_MARKER_SIZE = 32
local PATH_COLOUR = 0xFFE066FF
local PATH_WIDTH = 3
local DOUBLE_CLICK_TICKS = 20
local DOUBLE_CLICK_TILE_TOLERANCE = 2
local MAXIMUM_TELEPORT_DISTANCE = 250
local TELEPORT_DISTANCE_STEP = 10
local DEFAULT_WINDOW_X = 24
local DEFAULT_WINDOW_Y = 88
local function direction(value)
    if value < 0 then return -1 end
    if value > 0 then return 1 end
    return 0
end

local function clipLine(x1, y1, x2, y2, maximumX, maximumY)
    local deltaX, deltaY = x2 - x1, y2 - y1
    local lower, upper = 0, 1
    local p = { -deltaX, deltaX, -deltaY, deltaY }
    local q = { x1, maximumX - x1, y1, maximumY - y1 }
    for index = 1, 4 do
        if p[index] == 0 then
            if q[index] < 0 then return nil end
        else
            local ratio = q[index] / p[index]
            if p[index] < 0 then
                if ratio > upper then return nil end
                lower = math.max(lower, ratio)
            else
                if ratio < lower then return nil end
                upper = math.min(upper, ratio)
            end
        end
    end
    return math.floor(x1 + lower * deltaX + 0.5),
        math.floor(y1 + lower * deltaY + 0.5),
        math.floor(x1 + upper * deltaX + 0.5),
        math.floor(y1 + upper * deltaY + 0.5)
end

function RoutefinderUI.new(callbacks)
    return setmetatable({
        callbacks = callbacks,
        status = "Double-click the map to choose a destination.",
        selection = "No destination selected.",
        logicTick = 0,
    }, RoutefinderUI)
end

local function teleportDistanceLabel(value)
    if value <= 0 then return "Minimum teleport distance: none" end
    return string.format("Minimum teleport distance: %d tiles", value)
end

function RoutefinderUI:AdvanceLogicTick(logicEvent)
    local reportedTick = logicEvent and tonumber(logicEvent.logicTick)
    self.logicTick = reportedTick or (self.logicTick + 1)
    if self.pendingMapClick
        and self.logicTick - self.pendingMapClick.tick > DOUBLE_CLICK_TICKS then
        self.pendingMapClick = nil
    end
    if self.calculationStartedTick
        and not self.calculationIndicator
        and self.logicTick - self.calculationStartedTick
            >= CALCULATION_INDICATOR_DELAY_TICKS then
        self:_CreateCalculationIndicator()
    end
end

function RoutefinderUI:_HandleMapClick(coordinate, mapID)
    local previous = self.pendingMapClick
    local isDoubleClick = previous
        and previous.coordinate.level == coordinate.level
        and math.abs(previous.coordinate.x - coordinate.x) <= DOUBLE_CLICK_TILE_TOLERANCE
        and math.abs(previous.coordinate.z - coordinate.z) <= DOUBLE_CLICK_TILE_TOLERANCE
        and self.logicTick >= previous.tick
        and self.logicTick - previous.tick <= DOUBLE_CLICK_TICKS
    if not isDoubleClick then
        self.pendingMapClick = {
            coordinate = coordinate,
            tick = self.logicTick,
        }
        return false
    end

    self.pendingMapClick = nil
    self.destination = coordinate
    self.destinationEdgeMarker:SetPosition(coordinate)
    self:_UpdateMapMarkers()
    self.selection = "Pinned tile: " .. Coordinates.Format(coordinate)
    if self.selectionText then self.selectionText.content = self.selection end
    self.mapView.overlays:Redraw()
    self.callbacks.onSelect(coordinate, mapID)
    return true
end

function RoutefinderUI:_ClearMapPath(destroy)
    for _, line in ipairs(self.mapPathLines or {}) do
        if destroy then line:Destroy() else line.hidden = true end
    end
    if destroy then self.mapPathLines = {} end
    self.mapPathLineCount = 0
end

function RoutefinderUI:_CreateMapPathLine(map, from, to)
    local x1, y1 = map:WorldToScreen(from)
    local x2, y2 = map:WorldToScreen(to)
    if not x1 or not x2 then return end
    local width, height = map.overlays:GetViewportSize()
    x1, y1, x2, y2 = clipLine(x1, y1, x2, y2, width - 1, height - 1)
    if not x1 or (x1 == x2 and y1 == y2) then return end

    self.mapPathLineCount = self.mapPathLineCount + 1
    local line = self.mapPathLines[self.mapPathLineCount]
    if not line then
        line = ui.Line.new(self.pathOverlay)
        self.mapPathLines[self.mapPathLineCount] = line
    end
    line.hidden = false
    line:SetPos(math.min(x1, x2), math.min(y1, y2))
    line:SetSize(math.max(1, math.abs(x2 - x1)), math.max(1, math.abs(y2 - y1)))
    line.invert = (x2 - x1) * (y2 - y1) < 0
    line.width = PATH_WIDTH
    line.rgba = PATH_COLOUR
    line.clickthrough = true
end

function RoutefinderUI:_RedrawMapPath()
    self:_ClearMapPath(false)
    local map = self.mapView
    if not map or not self.pathOverlay then return end
    if not self.callbacks.getMapPath then return end
    local state = self.callbacks.getMapPath()
    if not state or not state.route or #state.route == 0 then return end

    local entries = {}
    local playerCoordinate = self.playerCoordinate or self.callbacks.getPlayerCoordinate()
    if playerCoordinate then entries[#entries + 1] = { coordinate = playerCoordinate } end

    local mainStart
    if state.connectorRoute and #state.connectorRoute > 0 then
        local connectorStart = (state.connectorCursor or 1)
            + (state.connectorCursorExact and 1 or 0)
        for index = connectorStart, #state.connectorRoute do
            entries[#entries + 1] = { coordinate = state.connectorRoute[index] }
        end
        mainStart = (state.connectorTargetIndex or state.routeCursor or 1) + 1
    else
        mainStart = (state.routeCursor or 1) + (state.routeCursorExact and 1 or 0)
    end
    for index = mainStart, #state.route do
        entries[#entries + 1] = {
            coordinate = state.route[index],
            breakBefore = state.routeTransitions and state.routeTransitions[index] ~= nil,
        }
    end

    local viewedFloor = map:GetPlane()
    local runStart, runEnd, previous, directionX, directionZ
    local function drawRun()
        if not runStart or not runEnd
            or (runStart.x == runEnd.x and runStart.z == runEnd.z) then
            return
        end
        self:_CreateMapPathLine(map, runStart, runEnd)
    end
    local function reset(coordinate)
        runStart, runEnd, previous = coordinate, coordinate, coordinate
        directionX, directionZ = nil, nil
    end

    for _, entry in ipairs(entries) do
        local coordinate = entry.coordinate
        if entry.breakBefore then
            drawRun()
            runStart, runEnd, previous = nil, nil, nil
        end
        if coordinate.level ~= viewedFloor then
            drawRun()
            runStart, runEnd, previous = nil, nil, nil
        elseif not previous then
            reset(coordinate)
        else
            local nextDirectionX = direction(coordinate.x - previous.x)
            local nextDirectionZ = direction(coordinate.z - previous.z)
            if nextDirectionX == 0 and nextDirectionZ == 0 then
                previous, runEnd = coordinate, coordinate
            elseif directionX == nil
                or (directionX == nextDirectionX and directionZ == nextDirectionZ) then
                directionX, directionZ = nextDirectionX, nextDirectionZ
                previous, runEnd = coordinate, coordinate
            else
                drawRun()
                runStart, runEnd = previous, coordinate
                previous = coordinate
                directionX, directionZ = nextDirectionX, nextDirectionZ
            end
        end
    end
    drawRun()
end

function RoutefinderUI:_UpdateMapMarkers()
    if not self.mapView or not self.markerOverlay then return end
    local width, height = self.mapView.overlays:GetViewportSize()
    local function update(marker, coordinate)
        marker.hidden = true
        if not coordinate then return end
        local x, y = self.mapView:WorldToScreen(coordinate)
        if not x or x < 0 or y < 0 or x >= width or y >= height then return end
        marker:SetPos(x - DESTINATION_MARKER_SIZE / 2, y - DESTINATION_MARKER_SIZE / 2)
        marker.hidden = false
    end
    update(self.mapPlayerMarker, self.playerCoordinate)
    update(self.mapDestinationMarker, self.destination)
end

function RoutefinderUI:_PlayerScreenPosition()
    local player = self.callbacks.getPlayerEntity
        and self.callbacks.getPlayerEntity()
        or nil
    if not player or not player.isValid then return nil end
    return ScreenConvert.Vector3ToScreen(player.position)
end

function RoutefinderUI:_CreateLodestoneInstruction()
    if self.lodestoneInstruction or not self.lodestoneInstructionText then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = self.gameArea
        or ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return end
    self.lodestoneInstruction = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = self.lodestoneInstructionText,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 6,
        maxWidth = 260,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
end

function RoutefinderUI:_CreateCalculationIndicator()
    if self.calculationIndicator or not self.calculationStartedTick then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = self.gameArea
        or ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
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

function RoutefinderUI:SetPathCalculationActive(active)
    if active then
        if not self.calculationStartedTick then
            self.calculationStartedTick = self.logicTick
        end
        return
    end
    self.calculationStartedTick = nil
    if self.calculationIndicator then
        self.calculationIndicator:Destroy()
        self.calculationIndicator = nil
    end
end

function RoutefinderUI:ClearPlayerMessage()
    Event.Logic.Unsubscribe(PLAYER_MESSAGE_EVENT)
    self.playerMessageTicks = nil
    if self.playerMessage then
        self.playerMessage:Destroy()
        self.playerMessage = nil
    end
end

function RoutefinderUI:ShowPlayerMessage(text, colour)
    self:ClearPlayerMessage()
    local player = self.callbacks.getPlayerEntity
        and self.callbacks.getPlayerEntity()
        or nil
    if not player or not player.isValid then return false end
    local parent = self.gameArea
        or ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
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
            self.playerMessage.root.alpha = self.playerMessageTicks
                / PLAYER_MESSAGE_FADE_TICKS
        end
    end)
    return true
end

function RoutefinderUI:ShowFailure(message)
    return self:ShowPlayerMessage(message, FAILURE_COLOUR)
end

function RoutefinderUI:ShowDestinationReached()
    return self:ShowPlayerMessage("Destination reached", SUCCESS_COLOUR)
end

function RoutefinderUI:_PersistWindowPosition()
    local root = self.window and self.window.root
    local callback = self.callbacks.onWindowPositionChanged
    if not root or type(callback) ~= "function" then return end
    local x = math.tointeger(tonumber(root.x))
    local y = math.tointeger(tonumber(root.y))
    if x and y then callback(x, y) end
end

function RoutefinderUI:Build()
    if self.window then
        return true
    end

    local gameArea = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not gameArea then
        return false
    end
    self.gameArea = gameArea

    local storedPosition
    if type(self.callbacks.getWindowPosition) == "function" then
        storedPosition = self.callbacks.getWindowPosition()
    end
    local windowX = storedPosition
        and math.tointeger(tonumber(storedPosition.x)) or DEFAULT_WINDOW_X
    local windowY = storedPosition
        and math.tointeger(tonumber(storedPosition.y)) or DEFAULT_WINDOW_Y

    self.window = prettyui.Window.new(gameArea, {
        title = "Shortest Path",
        x = windowX,
        y = windowY,
        width = 560,
        height = 680,
        minWidth = 560,
        maxWidth = 560,
        minHeight = 680,
        maxHeight = 680,
        scrollable = false,
        destroyOnClose = false,
        onClose = function()
            self:_PersistWindowPosition()
            if self.ribbonItem then
                self.ribbonItem:SetActive(false)
            end
        end,
    })

    self.tabs = self.window:AddTabs({
        { text = "Map", value = "map", scrollable = false },
        { text = "Settings", value = "settings", scrollable = false },
    }, {
        x = 0,
        y = 0,
        width = 0,
        widthAnchor = 1.0,
        height = 636,
        absolute = true,
        scrollable = false,
    })
    self.mapPage = self.tabs:GetPage(1)
    self.settingsPage = self.tabs:GetPage(2)

    local function selected(getterName, default)
        local getter = self.callbacks[getterName]
        if not getter then return default end
        return getter() == true
    end

    local function addTransportToggle(field, text, value, y, getterName,
        callbackName, default, tooltip)
        self[field] = self.settingsPage:AddCheckboxButton({
            { text = text, value = value, selected = selected(getterName, default) },
        }, {
            x = 14,
            y = y,
            width = 300,
            absolute = true,
            tooltip = tooltip,
            onChange = function(_, values)
                local callback = self.callbacks[callbackName]
                if callback then callback(#values > 0) end
            end,
        })
    end

    self.settingsPage:AddTitle({
        text = "Map",
        x = 14,
        y = 8,
        width = 300,
        height = 28,
        absolute = true,
    })

    local showMapIcons = selected("getShowMapIcons", false)
    self.iconsToggle = self.settingsPage:AddCheckboxButton({
        { text = "Show map icons", value = "icons", selected = showMapIcons },
    }, {
        x = 14,
        y = 36,
        width = 240,
        absolute = true,
        tooltip = "Shows points of interest and other symbols from Mej's map.",
        onChange = function(_, values)
            local visible = #values > 0
            if self.mapView then self.mapView.tiles:SetIconsVisible(visible) end
            if self.callbacks.onShowMapIconsChanged then
                self.callbacks.onShowMapIconsChanged(visible)
            end
        end,
    })

    local trackPlayer = selected("getTrackPlayer", false)
    self.trackPlayerToggle = self.settingsPage:AddCheckboxButton({
        {
            text = "Track player while walking",
            value = "track_player",
            selected = trackPlayer,
        },
    }, {
        x = 14,
        y = 80,
        width = 300,
        absolute = true,
        tooltip = "Keeps the world map centred on the player while they move.",
        onChange = function(_, values)
            local enabled = #values > 0
            if self.mapView then
                self.mapView.player:SetTrackPlayer(enabled)
            end
            if self.callbacks.onTrackPlayerChanged then
                self.callbacks.onTrackPlayerChanged(enabled)
            end
        end,
    })

    self.settingsPage:AddTitle({
        text = "Teleports",
        x = 14,
        y = 128,
        width = 300,
        height = 28,
        absolute = true,
    })

    local minimumTeleportDistance = 0
    if self.callbacks.getMinimumTeleportDistance then
        minimumTeleportDistance = math.max(0, math.min(
            MAXIMUM_TELEPORT_DISTANCE,
            math.tointeger(tonumber(self.callbacks.getMinimumTeleportDistance()) or 0) or 0
        ))
    end
    self.teleportDistanceText = self.settingsPage:AddText({
        text = teleportDistanceLabel(minimumTeleportDistance),
        x = 14,
        y = 158,
        width = 300,
        height = 24,
        absolute = true,
    })
    self.teleportDistanceSlider = self.settingsPage:AddSlider({
        x = 14,
        y = 184,
        width = 300,
        absolute = true,
        min = 0,
        max = MAXIMUM_TELEPORT_DISTANCE,
        step = TELEPORT_DISTANCE_STEP,
        value = minimumTeleportDistance,
        tooltip = "Do not suggest teleports when the destination is within this many tiles.",
        onChange = function(_, value)
            value = math.tointeger(tonumber(value) or 0) or 0
            if self.teleportDistanceText then
                self.teleportDistanceText.content = teleportDistanceLabel(value)
            end
            if self.callbacks.onMinimumTeleportDistanceChanged then
                self.callbacks.onMinimumTeleportDistanceChanged(value)
            end
        end,
    })

    addTransportToggle("lodestoneToggle", "Use lodestones", "lodestones", 224,
        "getUseLodestones", "onLodestonesChanged", true,
        "Uses only lodestones detected as unlocked for this character.")
    addTransportToggle(
        "spellbookToggle", "Use spellbook teleports", "spellbooks", 268,
        "getUseSpellbookTeleports", "onSpellbookTeleportsChanged", true,
        "Uses teleport spells that the ability book reports as currently castable.")

    self.settingsPage:AddTitle({
        text = "Transports",
        x = 14,
        y = 320,
        width = 300,
        height = 28,
        absolute = true,
    })
    addTransportToggle("boatsToggle", "Use boats", "boats", 350,
        "getUseBoatTransports", "onBoatTransportsChanged", true,
        "Uses ferries, passenger boats, and other non-charter sea routes.")
    addTransportToggle("charterShipsToggle", "Use charter ships", "charters", 394,
        "getUseCharterShips", "onCharterShipsChanged", false,
        "Uses paid charter-ship routes when their quest requirements are met.")
    addTransportToggle(
        "spiritTreesToggle", "Use spirit trees", "spirit_trees", 438,
        "getUseSpiritTrees", "onSpiritTreesChanged", true,
        "Uses permanent and detected player-grown spirit trees.")
    addTransportToggle("fairyRingsToggle", "Use fairy rings", "fairy_rings", 482,
        "getUseFairyRings", "onFairyRingsChanged", true,
        "Uses fairy rings when current quest and access requirements are known.")
    addTransportToggle(
        "orthenDevicesToggle", "Use Orthen devices", "orthen_devices", 526,
        "getUseOrthenDevices", "onOrthenDevicesChanged", true,
        "Uses Orthen teleportation devices detected as unlocked for this character.")
    addTransportToggle(
        "magicCarpetsToggle", "Use magic carpets", "magic_carpets", 570,
        "getUseMagicCarpets", "onMagicCarpetsChanged", true,
        "Uses unlocked magic-carpet stations; paid journeys require coins.")
    self.mapView = prettymap.Map.new(self.mapPage.content, {
        x = 14,
        y = 4,
        width = 516,
        height = 472,
        showFloorControls = true,
        showZoomControls = true,
        showRegionControls = true,
        showPlayerMarker = false,
        showIcons = showMapIcons,
        trackPlayer = trackPlayer,
        onClick = function(coordinate, mapID)
            self:_HandleMapClick(coordinate, mapID)
        end,
        onError = function(message)
            self:SetStatus(message)
            self:ShowFailure(message)
        end,
    })
    self.destinationEdgeMarker = self.mapView.overlays:CreateEdgeMarker({
        cardinalSprite = id.Sprite.YOU_ARE_HERE_ICON_4,
        diagonalSprite = id.Sprite.YOU_ARE_HERE_ICON_5,
    })
    self.playerEdgeMarker = self.mapView.overlays:CreateEdgeMarker({
        cardinalSprite = id.Sprite.YOU_ARE_HERE_ICON_1,
        diagonalSprite = id.Sprite.YOU_ARE_HERE_ICON_2,
    })
    self.pathOverlay = self.mapView.overlays:CreateOverlayLayer()
    self.markerOverlay = self.mapView.overlays:CreateOverlayLayer()
    self.mapPlayerMarker = ui.Sprite.new(self.markerOverlay)
    self.mapPlayerMarker:SetSize(DESTINATION_MARKER_SIZE, DESTINATION_MARKER_SIZE)
    self.mapPlayerMarker.spriteID = id.Sprite.YOU_ARE_HERE_ICON_0
    self.mapPlayerMarker.clickthrough = true
    self.mapPlayerMarker.hidden = true
    self.mapDestinationMarker = ui.Sprite.new(self.markerOverlay)
    self.mapDestinationMarker:SetSize(DESTINATION_MARKER_SIZE, DESTINATION_MARKER_SIZE)
    self.mapDestinationMarker.spriteID = id.Sprite.YOU_ARE_HERE_ICON_3
    self.mapDestinationMarker.clickthrough = true
    self.mapDestinationMarker.hidden = true
    self.mapPathLines = {}
    self.mapPathLineCount = 0
    self.pathViewChangeToken = self.mapView.overlays:AddViewChangeListener(function()
        self:_RedrawMapPath()
        self:_UpdateMapMarkers()
    end)
    self:_RedrawMapPath()
    self:_UpdateMapMarkers()
    self.mapView.overlays:Redraw()
    local playerCoordinate = self.callbacks.getPlayerCoordinate() or self.playerCoordinate
    if playerCoordinate then self:SetPlayerPosition(playerCoordinate) end

    self.selectionText = self.mapPage:AddText({
        text = self.selection,
        x = 14,
        y = 484,
        width = 516,
        height = 24,
        absolute = true,
    })
    self.mapPage:AddSimpleButton("Recentre", function()
        local coordinate = self.callbacks.getPlayerCoordinate()
        if coordinate and self.mapView then
            if not self.mapView:ZoomToMapSquare(coordinate) then
                local message = "No world map contains the player's current tile."
                self:SetStatus(message)
                self:ShowFailure(message)
            else
                self.hasCentredOnPlayer = true
            end
        else
            local message = "Waiting for the player position..."
            self:SetStatus(message)
            self:ShowFailure(message)
        end
    end, { x = 14, y = 514, absolute = true, width = 180 })

    self.mapPage:AddSimpleButton("Clear route", function()
        self:ClearPin()
        self.selection = "No destination selected."
        if self.selectionText then self.selectionText.content = self.selection end
        self.callbacks.onClear()
    end, { x = 202, y = 514, absolute = true, width = 150 })

    self.ribbonItem = prettyui.RibbonBar.Register({
        id = "shortest_path",
        icon = id.Sprite.TOPLEVEL_WORLDMAP_BUTTON_0,
        tooltip = "Open Shortest Path",
        active = false,
        onClick = function(_, active)
            if active then
                self.window:Show()
            else
                self.window:Close()
            end
        end,
    })
    self.window:Close()

    return true
end

function RoutefinderUI:SetStatus(status)
    self.status = status
    if self.statusText then
        self.statusText.content = status
    end
end

function RoutefinderUI:SetLodestoneInstruction(name)
    self:SetTransportInstruction("Use the " .. tostring(name) .. " lodestone")
end

function RoutefinderUI:SetTransportInstruction(text)
    text = tostring(text)
    if self.lodestoneInstructionText == text and self.lodestoneInstruction then return end
    self.lodestoneInstructionText = text
    if self.lodestoneInstruction then
        self.lodestoneInstruction:SetText(text)
        self.lodestoneInstruction:Show()
    else
        self:_CreateLodestoneInstruction()
    end
end

function RoutefinderUI:ClearLodestoneInstruction()
    self.lodestoneInstructionText = nil
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
end

function RoutefinderUI:ClearPin()
    self.pendingMapClick = nil
    self.destination = nil
    if self.destinationEdgeMarker then self.destinationEdgeMarker:Clear() end
    self:_UpdateMapMarkers()
    if self.mapView then self.mapView.overlays:Redraw() end
    self.selection = "No destination selected."
    if self.selectionText then self.selectionText.content = self.selection end
end

function RoutefinderUI:SetDestination(coordinate, adjusted)
    self.destination = coordinate
    if self.destinationEdgeMarker then
        self.destinationEdgeMarker:SetPosition(coordinate)
    end
    self:_UpdateMapMarkers()
    self.selection = (adjusted and "Adjusted destination: " or "Pinned tile: ")
        .. Coordinates.Format(coordinate)
    if self.selectionText then self.selectionText.content = self.selection end
    if self.mapView then self.mapView.overlays:Redraw() end
end

function RoutefinderUI:RedrawMap()
    self:_RedrawMapPath()
    self:_UpdateMapMarkers()
    if self.mapView then self.mapView.overlays:Redraw() end
end

function RoutefinderUI:SetPlayerPosition(coordinate)
    self.playerCoordinate = coordinate
    if self.playerEdgeMarker then
        self.playerEdgeMarker:SetPosition(coordinate)
    end
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Update()
    elseif self.lodestoneInstructionText then
        self:_CreateLodestoneInstruction()
    end
    if self.calculationIndicator then
        self.calculationIndicator:Update()
    elseif self.calculationStartedTick
        and self.logicTick - self.calculationStartedTick
            >= CALCULATION_INDICATOR_DELAY_TICKS then
        self:_CreateCalculationIndicator()
    end
    if self.mapView then
        self.mapView.player:SetPlayerPosition(coordinate)
        if not self.hasCentredOnPlayer
            and self.mapView:ZoomToMapSquare(coordinate) then
            self.hasCentredOnPlayer = true
        end
        self:_UpdateMapMarkers()
    end
end

function RoutefinderUI:ClearPlayerPosition()
    self.playerCoordinate = nil
    if self.playerEdgeMarker then self.playerEdgeMarker:Clear() end
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Update()
    end
    if self.calculationIndicator then
        self.calculationIndicator:Update()
    end
    if self.mapView then self.mapView.player:ClearPlayerPosition() end
    self:_UpdateMapMarkers()
end

function RoutefinderUI:Destroy()
    self:_PersistWindowPosition()
    if self.ribbonItem then
        self.ribbonItem:Destroy()
        self.ribbonItem = nil
    end
    self:ClearLodestoneInstruction()
    self:ClearPlayerMessage()
    self:SetPathCalculationActive(false)
    self:_ClearMapPath(true)
    if self.mapView and self.pathViewChangeToken then
        self.mapView.overlays:RemoveViewChangeListener(self.pathViewChangeToken)
    end
    self.pathViewChangeToken = nil
    self.pathOverlay = nil
    self.markerOverlay = nil
    self.mapPlayerMarker = nil
    self.mapDestinationMarker = nil
    if self.mapView then
        -- PrettyMap retains option callbacks after Destroy(). Break the error
        -- callback's reference back to this UI before native teardown.
        self.mapView.onError = nil
        self.mapView:Destroy()
        self.mapView = nil
    end
    self.destinationEdgeMarker = nil
    self.playerEdgeMarker = nil
    self.tabs = nil
    self.mapPage = nil
    self.settingsPage = nil
    self.lodestoneToggle = nil
    self.iconsToggle = nil
    self.trackPlayerToggle = nil
    self.teleportDistanceText = nil
    self.teleportDistanceSlider = nil
    self.pendingMapClick = nil
    self.gameArea = nil
    self.hasCentredOnPlayer = nil
    if self.window then
        self.window:Destroy()
        self.window = nil
    end
end

return RoutefinderUI
