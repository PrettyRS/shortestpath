local Fixture = {}

function Fixture.Parent(fields)
    fields.widgets = {}
    function fields:GetChild(categoryID, dynamicID)
        return self.widgets[categoryID .. ":" .. dynamicID]
    end
    return fields
end

function Fixture.Install(namespace)
    namespace.ComponentType = namespace.ComponentType or {}
    namespace.ComponentType.CANVAS = namespace.ComponentType.CANVAS or "canvas"
    local state = { created = {} }
    namespace.Canvas = {
        new = function(parent)
            local canvas = {
                categoryID = 800,
                dynamicID = #state.created + 1,
                type = namespace.ComponentType.CANVAS,
                items = {},
                clears = 0,
            }
            local key = canvas.categoryID .. ":" .. canvas.dynamicID
            parent.widgets[key] = canvas
            state.created[#state.created + 1] = canvas
            function canvas:SetPos(x, y)
                self.x, self.y = x, y
            end
            function canvas:SetSize(width, height)
                self.width, self.height = width, height
            end
            function canvas:Clear()
                assert(not self.destroyed, "an unloaded canvas must not be accessed")
                self.items, self.clears = {}, self.clears + 1
            end
            function canvas:AddLine(x, y, endX, endY, thickness, colour)
                self.items[#self.items + 1] = {
                    kind = "line",
                    x = x,
                    y = y,
                    endX = endX,
                    endY = endY,
                    thickness = thickness,
                    colour = colour,
                }
            end
            function canvas:AddTriangle(x, y, x1, y1, x2, y2, colour)
                self.items[#self.items + 1] = {
                    kind = "triangle",
                    x = x,
                    y = y,
                    x1 = x1,
                    y1 = y1,
                    x2 = x2,
                    y2 = y2,
                    colour = colour,
                }
            end
            function canvas:AddSprite(x, y, width, height, spriteID, uvs, colour)
                if type(uvs) == "number" then
                    colour, uvs = uvs, nil
                end
                self.items[#self.items + 1] = {
                    kind = "sprite",
                    x = x,
                    y = y,
                    width = width,
                    height = height,
                    spriteID = spriteID,
                    uvs = uvs,
                    colour = colour,
                }
            end
            function canvas:Destroy()
                assert(not self.destroyed, "an unloaded canvas must not be destroyed twice")
                parent.widgets[key] = nil
                self.destroyed = true
                self.items = {}
            end
            return canvas
        end,
    }
    Rect = { new = function(x, y, width, height) return { x = x, y = y, width = width, height = height } end }
    return state
end

function Fixture.Covers(canvas, x, y)
    for _, item in ipairs(canvas.items) do
        if item.kind == "triangle" then
            local a = (item.x1 - item.x) * (y - item.y) - (item.y1 - item.y) * (x - item.x)
            local b = (item.x2 - item.x1) * (y - item.y1) - (item.y2 - item.y1) * (x - item.x1)
            local c = (item.x - item.x2) * (y - item.y2) - (item.y - item.y2) * (x - item.x2)
            if (a >= -1e-8 and b >= -1e-8 and c >= -1e-8) or (a <= 1e-8 and b <= 1e-8 and c <= 1e-8) then
                return true
            end
        end
    end
    return false
end

return Fixture
