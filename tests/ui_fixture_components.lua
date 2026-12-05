local Components = {}

function Components.Install(h)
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

    local function addFlowComponent(host, kind, options, text)
        options = options or {}
        assert(options.y == nil and not options.absolute, "native settings controls must remain in scrollable flow")
        local heights = {
            title = 34,
            text = 28,
            checkbox = 44,
            slider = 40,
            button = 44,
            combo = 40,
            collapse = 36,
            tabs = options.height,
        }
        local component = text and textComponent({ text = text }) or {}
        component.owner = host
        component.y = host.contentHeight
        component.height = heights[kind]
        host.contentHeight = host.contentHeight + component.height
        host.scrollbarVisible = host.scrollable and host.contentHeight > host.height
        return component
    end

    local function flowHost(height, scrollable)
        local host = {
            height = height,
            contentHeight = 0,
            scrollY = 0,
            scrollable = scrollable ~= false,
            scrollbarVisible = false,
            collapses = {},
        }
        function host:ScrollBy(delta)
            assert(self.scrollable)
            self.scrollY = math.max(0, math.min(math.max(0, self.contentHeight - self.height), self.scrollY + delta))
        end
        function host:AddTitle(value)
            local title = type(value) == "string" and value or value.text
            local component = addFlowComponent(self, "title", type(value) == "table" and value or nil, title)
            h.settingsTitles[#h.settingsTitles + 1] = component
            return component
        end
        function host:AddText(value)
            local text = type(value) == "string" and value or value.text
            local component = addFlowComponent(self, "text", type(value) == "table" and value or nil, text)
            h.settingsTexts[#h.settingsTexts + 1] = component
            return component
        end
        function host:AddCheckboxButton(choices, options)
            local control = addFlowComponent(self, "checkbox", options)
            control.choice = choices[1]
            control.options = options
            control.disabled = options.disabled == true
            function control.SetSelected(_, value, selected, notify)
                assert(value == choices[1].value)
                control.choice.selected = selected
                if notify then control.options.onChange(control, selected and { value } or {}, value, selected) end
            end
            function control.SetDisabled(_, disabled) control.disabled = disabled end
            h.settingsCheckboxes[choices[1].value] = control
            return control
        end
        function host:AddComboBox(options)
            local combo = addFlowComponent(self, "combo", options)
            combo.entries = options.entries
            combo.options = options
            combo.selectedID = options.selectedID
            combo.disabled = options.disabled == true
            function combo.Select(_, selectedID, notify)
                for _, entry in ipairs(combo.entries) do
                    if entry.id == selectedID then
                        combo.selectedID = selectedID
                        if notify then combo.options.onChange(combo, selectedID, entry.label, "selected") end
                        return true
                    end
                end
                return false
            end
            function combo.SetDisabled(_, disabled) combo.disabled = disabled end
            h.settingsCombos[#h.settingsCombos + 1] = combo
            return combo
        end
        function host:AddSlider(options)
            h.sliderOptions = options
            return addFlowComponent(self, "slider", options)
        end
        function host:AddSimpleButton(label, callback, options)
            local component = addFlowComponent(self, "button", options)
            h.buttons[label] = { callback = callback, owner = self, component = component }
            return component
        end
        function host:AddCollapseButton(label, options)
            local section = flowHost(0, false)
            section.label = label
            section.options = options
            section.owner = self
            section.expanded = options.expanded ~= false
            section.disabled = options.disabled == true
            section.header = addFlowComponent(self, "collapse", options)
            self.collapses[#self.collapses + 1] = section
            function section.SetExpanded(_, expanded)
                expanded = expanded == true
                if section.expanded == expanded then return end
                section.owner.contentHeight = section.owner.contentHeight
                    + (expanded and section.contentHeight or -section.contentHeight)
                section.owner.scrollbarVisible = section.owner.contentHeight > section.owner.height
                section.expanded = expanded
                if section.options.onToggle then section.options.onToggle(section, expanded) end
            end
            function section.Toggle(_)
                if not section.disabled then section:SetExpanded(not section.expanded) end
            end
            function section.SetDisabled(_, disabled) section.disabled = disabled end
            h.settingsCollapses[#h.settingsCollapses + 1] = section
            return section
        end
        return host
    end

    local function overlayComponent(parent)
        local component = { parent = parent }
        function component:SetPos(x, y)
            self.x, self.y = x, y
        end
        function component:SetSize(width, height, widthMode, heightMode)
            self.width = widthMode == 1 and parent.width + width or width
            self.height = heightMode == 1 and parent.height + height or height
        end
        function component:SetAssociatedObject(objectID, ...)
            assert(select("#", ...) == 0, "item icons must omit the optional native Uint64 quantity")
            self.associatedObjectID = objectID
        end
        return component
    end
    return flowHost, overlayComponent, addFlowComponent
end

return Components
