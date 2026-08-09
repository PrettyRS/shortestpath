package.path = "./?.lua;./?/init.lua;" .. package.path

local zoomCalls = {}
local positionCalls = {}
local playerTrackingChanges = {}
local mapView
local mapViewOptions
local lineComponents = {}
local spriteComponents = {}
local viewChangeCallback
local edgeMarkers = {}
local ribbonOptions
local ribbonItem
local windowInstance
prettymap = { Map = {
    new = function(_, options)
        mapViewOptions = options
        mapView = {
            onError = options.onError,
            zoomIndex = 6,
            zoomLevelMinimum = 6,
            zoomLevelCount = 9,
            plane = 0,
            ZoomToMapSquare = function(self, coordinate)
                zoomCalls[#zoomCalls + 1] = coordinate
                self.plane = coordinate.level
                return true
            end,
            SetPlane = function(self, level) self.plane = level end,
            GetPlane = function(self) return self.plane end,
            SetZoom = function(self, index)
                self.zoomIndex = math.max(
                    self.zoomLevelMinimum,
                    math.min(self.zoomLevelCount, index)
                )
                if options.onZoomChanged then options.onZoomChanged() end
            end,
            WorldToCanvas = function(self, coordinate)
                if coordinate.level ~= self.plane then return nil, nil end
                return coordinate.x, coordinate.z
            end,
            WorldToScreen = function(self, coordinate)
                if coordinate.level ~= self.plane then return nil, nil end
                return coordinate.x - 3000, coordinate.z - 3000
            end,
            ScreenToCanvas = function(_, x, y) return x, y end,
            Destroy = function() end,
        }
        mapView.tiles = {
            SetIconsVisible = function(_, visible) mapView.iconsVisible = visible end,
        }
        mapView.player = {
            SetPlayerPosition = function(_, coordinate)
                positionCalls[#positionCalls + 1] = coordinate
            end,
            ClearPlayerPosition = function() end,
            SetTrackPlayer = function(_, enabled)
                playerTrackingChanges[#playerTrackingChanges + 1] = enabled
            end,
        }
        mapView.overlays = {
            Redraw = function() end,
            GetViewportSize = function() return 516, 472 end,
            CreateOverlayLayer = function() return {} end,
            AddViewChangeListener = function(_, callback)
                viewChangeCallback = callback
                return "path-listener"
            end,
            RemoveViewChangeListener = function(_, token)
                assert(token == "path-listener")
                viewChangeCallback = nil
            end,
            CreateEdgeMarker = function(_, markerOptions)
                local marker = { options = markerOptions }
                function marker:SetPosition(coordinate)
                    self.position = coordinate
                end
                function marker:Clear()
                    self.position = nil
                    self.cleared = true
                end
                edgeMarkers[#edgeMarkers + 1] = marker
                return marker
            end,
        }
        return mapView
    end,
} }

ui = {
    Interfaces = { GetComponent = function() return {} end },
    AlignMode = { CENTRE = 1 },
    Line = {
        new = function()
            local line = {}
            function line:SetPos(x, y) self.x, self.y = x, y end
            function line:SetSize(width, height) self.componentWidth, self.componentHeight = width, height end
            function line:Destroy() self.destroyed = true end
            lineComponents[#lineComponents + 1] = line
            return line
        end,
    },
    Sprite = {
        new = function()
            local sprite = {}
            function sprite:SetPos(x, y) self.x, self.y = x, y end
            function sprite:SetSize(width, height) self.width, self.height = width, height end
            spriteComponents[#spriteComponents + 1] = sprite
            return sprite
        end,
    },
}
id = {
    Component = { TOPLEVEL_V2__GAME_AREA = 1 },
    Sprite = {
        TOPLEVEL_WORLDMAP_BUTTON_0 = 6,
        YOU_ARE_HERE_ICON_0 = 0,
        YOU_ARE_HERE_ICON_1 = 1,
        YOU_ARE_HERE_ICON_2 = 2,
        YOU_ARE_HERE_ICON_3 = 3,
        YOU_ARE_HERE_ICON_4 = 4,
        YOU_ARE_HERE_ICON_5 = 5,
    },
}
CoordGrid = {
    new = function(level, mapSquareX, mapSquareZ, localX, localZ)
        return {
            x = mapSquareX * 64 + localX,
            z = mapSquareZ * 64 + localZ,
            level = level,
            mapSquareX = mapSquareX,
            mapSquareZ = mapSquareZ,
            localX = localX,
            localZ = localZ,
        }
    end,
}
local function coord(x, z, level)
    return CoordGrid.new(level, x // 64, z // 64, x % 64, z % 64)
end
local projectedPosition
ScreenConvert = {
    Vector3ToScreen = function(position)
        projectedPosition = position
        return { x = position.x, y = position.z }
    end,
}

local buttons = {}
local spriteButtons = {}
local floorPanelOptions
local zoomPanelOptions
local tabEntries
local tabOptions
local windowTextCount = 0
local settingsCheckboxCount = 0
local settingsCheckboxes = {}
local settingsSliderOptions
local settingsTitles = {}
local anchoredTooltipOptions
local anchoredTooltip
local windowOptions
local logicCallbacks = {}
Event = {
    Logic = {
        Subscribe = function(name, callback) logicCallbacks[name] = callback end,
        Unsubscribe = function(name) logicCallbacks[name] = nil end,
    },
}
local function addSpriteButton(_, name, callback)
    local button = {
        action = callback,
        SetDisabled = function(self, disabled) self.disabled = disabled end,
    }
    spriteButtons[name] = button
    return button
end
prettyui = {
    Window = {
        new = function(_, options)
            windowOptions = options
            local function makePage(kind)
                return {
                    content = { kind = kind },
                    AddText = function(_, options)
                        return { content = options.text }
                    end,
                    AddTitle = function(_, options)
                        assert(kind == "settings",
                            "section titles should only be added to Settings")
                        settingsTitles[#settingsTitles + 1] = options
                        return { content = options.text }
                    end,
                    AddCheckboxButton = function(_, choices, checkboxOptions)
                        assert(kind == "settings",
                            "settings toggles should only be added to Settings")
                        settingsCheckboxCount = settingsCheckboxCount + 1
                        settingsCheckboxes[choices[1].value] = {
                            choice = choices[1],
                            options = checkboxOptions,
                        }
                        return {}
                    end,
                    AddSlider = function(_, options)
                        assert(kind == "settings",
                            "the teleport-distance slider should only be added to Settings")
                        settingsSliderOptions = options
                        return { value = options.value }
                    end,
                    AddSimpleButton = function(_, label, callback)
                        buttons[label] = callback
                        return {}
                    end,
                }
            end
            local pages = { makePage("map"), makePage("settings") }
            windowInstance = {
                root = {
                    x = options.x,
                    y = options.y,
                    hidden = false,
                    SetPos = function(self, x, y) self.x, self.y = x, y end,
                },
                content = {},
                AddText = function(_, options)
                    windowTextCount = windowTextCount + 1
                    return { content = options.text }
                end,
                AddTabs = function(_, entries, options)
                    tabEntries = entries
                    tabOptions = options
                    return { GetPage = function(_, index) return pages[index] end }
                end,
                Show = function(self) self.root.hidden = false end,
                Close = function(self)
                    options.onClose(self)
                    self.root.hidden = true
                end,
                Destroy = function() end,
            }
            return windowInstance
        end,
    },
    RibbonBar = {
        Register = function(options)
            ribbonOptions = options
            ribbonItem = {
                active = options.active,
                SetActive = function(self, active) self.active = active end,
                Destroy = function() end,
            }
            return ribbonItem
        end,
    },
    AnchoredTooltip = {
        forLoc = function(loc, options)
            anchoredTooltipOptions = options
            anchoredTooltip = {
                loc = loc,
                root = { alpha = 1 },
                SetText = function(self, text) self.text = text end,
                Show = function(self) self.shown = true end,
                Update = function(self) self.updated = true end,
                Destroy = function(self) self.destroyed = true end,
            }
            return anchoredTooltip
        end,
        show = function(options)
            anchoredTooltipOptions = options
            anchoredTooltip = {
                root = { alpha = 1 },
                SetText = function(self, text) self.text = text end,
                Show = function(self) self.shown = true end,
                Update = function(self) self.updated = true end,
                Destroy = function(self) self.destroyed = true end,
            }
            return anchoredTooltip
        end,
    },
    Panel = {
        new = function(_, options)
            if not floorPanelOptions then
                floorPanelOptions = options
            else
                zoomPanelOptions = options
            end
            return {
                AddSpriteButton = addSpriteButton,
                AddText = function(_, textOptions)
                    return { content = textOptions.text }
                end,
                Destroy = function() end,
            }
        end,
    },
    Sprites = {
        SPRITE_BUTTONS = {},
        SLIDER = {
            decrease = { disabled = 10, normal = 11, hovered = 12 },
            increase = { disabled = 20, normal = 21, hovered = 22 },
        },
    },
}

local currentPlayer = { x = 3200, z = 3201, level = 2 }
local currentPlayerEntity = {
    isValid = true,
    position = { x = 3200.25, z = 3201.5 },
}
local mapPath
local selectedDestinations = {}
local selectedTeleportDistance
local savedWindowPosition
local changedTransportSettings = {}
local RoutefinderUI = require("src/ui")
local view = RoutefinderUI.new({
    getPlayerCoordinate = function() return currentPlayer end,
    getPlayerEntity = function() return currentPlayerEntity end,
    onSelect = function(coordinate, mapID)
        selectedDestinations[#selectedDestinations + 1] = {
            coordinate = coordinate,
            mapID = mapID,
        }
    end,
    onClear = function() end,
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
    onOrthenDevicesChanged = function(value)
        changedTransportSettings.orthen_devices = value
    end,
    getUseMagicCarpets = function() return true end,
    onMagicCarpetsChanged = function(value)
        changedTransportSettings.magic_carpets = value
    end,
    getShowMapIcons = function() return true end,
    onShowMapIconsChanged = function(value) changedTransportSettings.icons = value end,
    getTrackPlayer = function() return false end,
    onTrackPlayerChanged = function(value)
        changedTransportSettings.track_player = value
    end,
    getMinimumTeleportDistance = function() return 100 end,
    onMinimumTeleportDistanceChanged = function(value)
        selectedTeleportDistance = value
    end,
    getWindowPosition = function() return { x = 123, y = 234 } end,
    onWindowPositionChanged = function(x, y)
        savedWindowPosition = { x = x, y = y }
    end,
    getMapPath = function() return mapPath end,
})

assert(view:Build())
assert(ribbonOptions.icon == id.Sprite.TOPLEVEL_WORLDMAP_BUTTON_0,
    "the ribbon button should use the world-map sprite")
assert(windowOptions.x == 123 and windowOptions.y == 234
    and windowInstance.root.hidden == true
    and ribbonOptions.active == false and ribbonItem.active == false,
    "the window should restore its position but remain closed on startup")
windowInstance.root:SetPos(345, 456)
windowInstance:Close()
assert(savedWindowPosition.x == 345 and savedWindowPosition.y == 456,
    "closing the window should persist its current position")
assert(windowOptions.title == "Shortest Path",
    "the window should use the requested title")
assert(windowTextCount == 0, "the instructional line above the map should be removed")
assert(tabEntries[1].text == "Map" and tabEntries[2].text == "Settings"
    and tabOptions.scrollable == false,
    "the window should contain non-scrollable Map and Settings tabs")
assert(settingsCheckboxCount == 10,
    "transport-family and map-icon toggles should be built on the Settings tab")
assert(#settingsTitles == 3
    and settingsTitles[1].text == "Map" and settingsTitles[1].y == 8
    and settingsTitles[2].text == "Teleports" and settingsTitles[2].y == 128
    and settingsTitles[3].text == "Transports" and settingsTitles[3].y == 320,
    "settings should be divided into Map, Teleports, and Transports sections")
assert(settingsCheckboxes.icons.options.y == 36
    and settingsCheckboxes.track_player.options.y == 80
    and settingsSliderOptions.y == 184
    and settingsCheckboxes.lodestones.options.y == 224
    and settingsCheckboxes.spellbooks.options.y == 268
    and settingsCheckboxes.boats.options.y == 350
    and settingsCheckboxes.magic_carpets.options.y == 570,
    "settings controls should follow the requested section order")
assert(settingsCheckboxes.lodestones.choice.selected == false
    and settingsCheckboxes.track_player.choice.selected == false
    and settingsCheckboxes.spellbooks.choice.selected == true
    and settingsCheckboxes.boats.choice.selected == true
    and settingsCheckboxes.charters.choice.selected == false
    and settingsCheckboxes.spirit_trees.choice.selected == true
    and settingsCheckboxes.fairy_rings.choice.selected == true
    and settingsCheckboxes.orthen_devices.choice.selected == true
    and settingsCheckboxes.magic_carpets.choice.selected == true,
    "transport toggles should reflect their saved settings")
settingsCheckboxes.charters.options.onChange(nil, { "charters" })
assert(changedTransportSettings.charters == true,
    "the charter toggle should update the routing setting")
settingsCheckboxes.orthen_devices.options.onChange(nil, {})
assert(changedTransportSettings.orthen_devices == false,
    "the Orthen-device toggle should update the routing setting")
settingsCheckboxes.magic_carpets.options.onChange(nil, {})
assert(changedTransportSettings.magic_carpets == false,
    "the magic-carpet toggle should update the routing setting")
assert(settingsSliderOptions.min == 0 and settingsSliderOptions.max == 250
    and settingsSliderOptions.step == 10 and settingsSliderOptions.value == 100,
    "the teleport-distance slider should load the configured tile radius")
settingsSliderOptions.onChange(nil, 250)
assert(selectedTeleportDistance == 250
    and view.teleportDistanceText.content == "Minimum teleport distance: 250 tiles",
    "changing the teleport radius should update its label and routing callback")
settingsCheckboxes.icons.options.onChange(nil, {})
assert(settingsCheckboxes.icons.choice.selected == true
    and mapViewOptions.showIcons == true
    and mapView.iconsVisible == false
    and changedTransportSettings.icons == false,
    "the map-icon setting should load and update its persisted state")
settingsCheckboxes.icons.options.onChange(nil, { "icons" })
assert(mapView.iconsVisible == true and changedTransportSettings.icons == true,
    "the map-icon setting should enable and persist PrettyMap's icon layer")
assert(mapViewOptions.trackPlayer == false,
    "player tracking should remain disabled by default")
settingsCheckboxes.track_player.options.onChange(nil, { "track_player" })
assert(playerTrackingChanges[#playerTrackingChanges] == true
    and changedTransportSettings.track_player == true,
    "the player-tracking toggle should update PrettyMap and persist its state")
assert(view.statusText == nil, "the bottom status line should be removed")
view:SetLodestoneInstruction("Lumbridge")
local transportAnchor = anchoredTooltipOptions.anchor
local transportScreenPosition = transportAnchor()
assert(anchoredTooltipOptions.text == "Use the Lumbridge lodestone"
    and type(transportAnchor) == "function"
    and projectedPosition == currentPlayerEntity.position
    and transportScreenPosition.x == currentPlayerEntity.position.x,
    "the lodestone instruction should use the live player-entity anchor")
view:SetTransportInstruction("Cast Varrock Teleport")
assert(anchoredTooltipOptions.text == "Use the Lumbridge lodestone"
    and anchoredTooltip.text == "Cast Varrock Teleport",
    "generic transports should replace the anchored instruction text")
assert(#positionCalls == 1 and positionCalls[1].x == 3200)
assert(#zoomCalls == 1 and zoomCalls[1].x == 3200
    and zoomCalls[1].z == 3201 and zoomCalls[1].level == 2,
    "the initial map should center and zoom to the player's mapsquare")
assert(mapViewOptions.y == 4 and mapViewOptions.height == 472,
    "the map should sit directly beneath the tab header")
assert(mapViewOptions.showFloorControls and mapViewOptions.showZoomControls
    and mapViewOptions.showRegionControls == true
    and mapViewOptions.showPlayerMarker == false,
    "Shortest Path should enable PrettyMap's self-owned region picker")
assert(edgeMarkers[1].options.cardinalSprite == id.Sprite.YOU_ARE_HERE_ICON_4
    and edgeMarkers[1].options.diagonalSprite == id.Sprite.YOU_ARE_HERE_ICON_5,
    "the destination edge marker should use its native cardinal and diagonal sprites")
assert(#edgeMarkers == 2
    and edgeMarkers[2].position.x == 3200
    and edgeMarkers[2].position.z == 3201
    and edgeMarkers[2].position.level == 2,
    "the overlay-owned player marker should retain an off-screen edge indicator")

view:AdvanceLogicTick({ logicTick = 100 })
mapViewOptions.onClick(coord(3250, 3251, 2), -1)
assert(#selectedDestinations == 0 and view.destination == nil,
    "a single map click must not mark a destination")
view:AdvanceLogicTick({ logicTick = 110 })
mapViewOptions.onClick(coord(3251, 3250, 2), -1)
assert(#selectedDestinations == 1
    and selectedDestinations[1].coordinate.x == 3251
    and selectedDestinations[1].coordinate.z == 3250
    and selectedDestinations[1].mapID == -1
    and edgeMarkers[1].position.x == 3251,
    "an adjacent second click within 400 ms should mark its tile as the destination")
view:ClearPin()
view:AdvanceLogicTick({ logicTick = 200 })
mapViewOptions.onClick(coord(3260, 3261, 2), -1)
view:AdvanceLogicTick({ logicTick = 221 })
mapViewOptions.onClick(coord(3260, 3261, 2), -1)
assert(#selectedDestinations == 1 and view.destination == nil,
    "clicks outside the double-click window must not mark a destination")
view:ClearPin()
view:AdvanceLogicTick({ logicTick = 300 })
mapViewOptions.onClick(coord(3270, 3270, 2), -1)
view:AdvanceLogicTick({ logicTick = 305 })
mapViewOptions.onClick(coord(3272, 3270, 2), -1)
assert(#selectedDestinations == 2
    and selectedDestinations[2].coordinate.x == 3272,
    "a two-tile deviation should still mark the second click as the destination")
view:ClearPin()
view:AdvanceLogicTick({ logicTick = 400 })
mapViewOptions.onClick(coord(3280, 3280, 2), -1)
view:AdvanceLogicTick({ logicTick = 405 })
mapViewOptions.onClick(coord(3283, 3280, 2), -1)
assert(#selectedDestinations == 2 and view.destination == nil,
    "a deviation larger than two tiles must start a new double-click gesture")

mapPath = {
    route = {
        { x = 3200, z = 3201, level = 2 },
        { x = 3201, z = 3201, level = 2 },
        { x = 3202, z = 3201, level = 2 },
        { x = 3202, z = 3202, level = 2 },
    },
    routeTransitions = {},
    routeCursor = 1,
    routeCursorExact = true,
    connectorRoute = {},
}
view.destination = { x = 3202, z = 3202, level = 2 }
view:RedrawMap()
assert(#lineComponents == 2
    and lineComponents[1].width == 3 and lineComponents[2].width == 3,
    "the map path should use one native line component per straight run")
assert(#spriteComponents == 2
    and not view.mapPlayerMarker.hidden
    and not view.mapDestinationMarker.hidden,
    "the player and destination markers should render on the overlay above the path")

currentPlayerEntity.position = { x = 3202.5, z = 3203.25 }
view:SetPlayerPosition({ x = 3202, z = 3203, level = 2 })
assert(#positionCalls == 2 and #zoomCalls == 1,
    "normal player movement must not repeatedly recenter the map")
assert(edgeMarkers[2].position.x == 3202 and edgeMarkers[2].position.z == 3203,
    "the player edge indicator should follow player movement")
local movedTransportScreenPosition = transportAnchor()
assert(projectedPosition == currentPlayerEntity.position
    and movedTransportScreenPosition.x == 3202.5
    and anchoredTooltip.updated,
    "the transport instruction should follow the latest interpolated player position")
view:ClearLodestoneInstruction()
assert(anchoredTooltip.destroyed and view.lodestoneInstruction == nil,
    "clearing the instruction should remove its tile overlay")

view:SetPathCalculationActive(true)
for _ = 1, 29 do view:AdvanceLogicTick() end
assert(view.calculationIndicator == nil,
    "fast path calculations should not show the delayed indicator")
view:AdvanceLogicTick()
local calculationTooltip = anchoredTooltip
local calculationScreenPosition = anchoredTooltipOptions.anchor()
assert(view.calculationIndicator == calculationTooltip
    and anchoredTooltipOptions.text == "Still calculating..."
    and anchoredTooltipOptions.width == 160
    and calculationScreenPosition.x == currentPlayerEntity.position.x,
    "slow path calculations should show an unclipped tooltip anchored to the player")
view:SetPathCalculationActive(true)
assert(view.calculationIndicator == calculationTooltip,
    "continuing a calculation should not recreate its indicator")
view:SetPathCalculationActive(false)
assert(calculationTooltip.destroyed and view.calculationIndicator == nil,
    "finishing a calculation should remove its indicator")

assert(view:ShowFailure("No route"))
local failureTooltip = anchoredTooltip
local failureScreenPosition = anchoredTooltipOptions.anchor()
assert(anchoredTooltipOptions.text == "No route"
    and anchoredTooltipOptions.colour == 0xFF5A5AFF
    and type(anchoredTooltipOptions.anchor) == "function"
    and projectedPosition == currentPlayerEntity.position
    and failureScreenPosition.x == currentPlayerEntity.position.x,
    "failures should follow the client-side player entity position")
currentPlayerEntity.position = { x = 3200.75, z = 3201.875 }
local movedFailureScreenPosition = anchoredTooltipOptions.anchor()
assert(projectedPosition == currentPlayerEntity.position
    and movedFailureScreenPosition.x == 3200.75,
    "the popup anchor should resolve the player's latest interpolated position")
for _ = 1, 75 do logicCallbacks.routefinder_ephemeral_player_message() end
assert(failureTooltip.root.alpha == 1,
    "the player message should remain fully visible for its first 1.5 seconds")
logicCallbacks.routefinder_ephemeral_player_message()
assert(failureTooltip.root.alpha < 1,
    "the player message should fade during its final half-second")
for _ = 1, 24 do logicCallbacks.routefinder_ephemeral_player_message() end
assert(failureTooltip.destroyed and view.playerMessage == nil
    and logicCallbacks.routefinder_ephemeral_player_message == nil,
    "the player message should disappear after two seconds")

assert(view:ShowDestinationReached())
assert(anchoredTooltipOptions.text == "Destination reached"
    and anchoredTooltipOptions.colour == 0xFFE066FF,
    "destination completion should appear in yellow over the player's tile")
view:ClearPlayerMessage()

currentPlayer = { x = 3300, z = 3301, level = 1 }
buttons["Recentre"]()
assert(#zoomCalls == 2 and zoomCalls[2].x == 3300 and zoomCalls[2].level == 1,
    "the explicit center button should remain reusable")

local lateView = RoutefinderUI.new({
    getPlayerCoordinate = function() return nil end,
    onSelect = function() end,
    onClear = function() end,
    onLodestonesChanged = function() end,
})
assert(lateView:Build())
assert(#zoomCalls == 2, "missing startup coordinates should not center invalid data")
lateView:SetPlayerPosition({ x = 3400, z = 3401, level = 0 })
assert(#zoomCalls == 3 and zoomCalls[3].x == 3400 and zoomCalls[3].level == 0,
    "the first later player update should complete deferred startup centering")
assert(type(mapView.onError) == "function",
    "the map error callback should be installed while the UI is active")
lateView:Destroy()
assert(mapView.onError == nil,
    "destroying the UI must release PrettyMap's retained error callback")

print("ui startup tests passed")
