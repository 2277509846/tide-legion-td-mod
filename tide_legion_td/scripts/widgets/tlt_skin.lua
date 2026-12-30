local T = require("tlt_locale")
local Widget = require("widgets/widget")
local Text = require("widgets/text")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local UIAnim = require("widgets/uianim")
local Art = require("tlt_art")
local D = require("tlt_defs")

local S = {
    ink = {.044,.070,.082,.98}, brass = {.64,.49,.26,1},
    gold = {1,.82,.44,1}, pale = {.98,.929,.81,1}, muted = {.74,.76,.75,1},
    sea = {.39,.94,.84,1}, coral = {1,.57,.45,1}, wood = {.76,.89,.50,1},
    active = {.15,.38,.34,1}, copper = {.38,.25,.13,1}, danger = {.42,.19,.15,1},
    normal = {.13,.185,.20,1}, dim = {.075,.106,.119,1},
    black = {.02,.036,.044,.95}, rim = {.36,.322,.235,1},
}

function S.node(parent, x, y)
    local root = parent:AddChild(Widget("TideLegionPanel"))
    root:SetPosition(x, y)
    return root
end

function S.box(parent, x, y, width, height, tint, block)
    local fill = parent:AddChild(Image("images/global.xml", "square.tex"))
    fill:SetPosition(x, y)
    fill:SetSize(width, height)
    fill:SetTint(unpack(tint))
    fill:SetClickable(block == true)
    return fill
end

function S.panel(parent, x, y, w, h, passthrough)
    local p = S.node(parent, x, y)
    S.box(p, 0, -2, w+4, h+4, {0,0,0,.43})
    S.box(p, 0, 0, w, h, S.brass)
    S.box(p, 0, 0, w-3, h-3, S.ink, not passthrough)
    for _, i in ipairs({-1, 1}) do
        for _, j in ipairs({-1, 1}) do
            S.box(p, (w/2-4)*i, (h/2-4)*j, 5, 5, S.gold):SetRotation(45)
        end
    end
    return p
end

function S.image(parent, atlas, texture, x, y, w, h)
    local icon = parent:AddChild(Image(atlas, texture))
    icon:SetPosition(x, y)
    icon:SetSize(w, h)
    icon:SetClickable(false)
    return icon
end

function S.itemTexture(item)
    local tex = item..".tex"
    local atlas = GetInventoryItemAtlas(tex, true)
    if atlas then return atlas, tex end
    return "images/hud.xml", "inv_slot.tex"
end

function S.item(parent, item, x, y, size)
    local atlas, tex = S.itemTexture(item)
    return S.image(parent, atlas, tex, x, y, size, size)
end

-- All four glyphs share one centred, 96 px build. Keep input on the card.
function S.elementIcon(parent, x, y, size)
    local icon = parent:AddChild(UIAnim())
    icon:SetClickable(false)
    icon:SetPosition(x, y)
    icon:SetScale(size / 96)
    icon:SetFacing(FACING_DOWN)
    local state = icon:GetAnimState()
    state:SetBank("tlt_elements")
    state:SetBuild("tlt_elements")
    icon:Hide()
    function icon:Element(id)
        if self.element == id then return end
        self.element = id
        if id then
            state:PlayAnimation(D.elements[id].icon, true)
            self:Show()
        else
            self:Hide()
        end
    end
    return icon
end

-- Raw animation bounds are in build pixels, before the resolution-dependent
-- HUD scale. Different banks have very different origins and dimensions.
function S.portrait(parent, x, y, w, h)
    local slot = S.node(parent, x, y)
    function slot:Model(kind, id, boss, level, element, role)
        if kind == "guard" then element = D.units[id].element
        elseif kind == "send" then element = D.sends[id].element end
        local art = Art.Get(kind, id, boss, level, role)
        if self.art == art and self.element == element then return end
        self.art, self.element = art, element
        if self.anim then self.anim:Kill() end
        local anim = self:AddChild(UIAnim())
        self.anim = anim
        anim:SetClickable(false)
        anim:SetFacing(FACING_DOWN)
        local a = anim:GetAnimState()
        Art.Apply(a, art, element)
        a:MakeFacingDirty()
        local l, b, r, t = a:GetVisualBB()
        if l and b and r and t and r > l and t > b then
            local k = math.min(w / (r - l), h / (t - b))
            anim:SetScale(k)
            -- As in scrapbookscreen, visual bounds use downward Y and
            -- UITransform uses upward Y. Invert the vertical offset once.
            anim:SetPosition(-(l + r) * k / 2, (b + t) * k / 2)
        else
            anim:SetScale(h * art.size / (150 * art.height))
            anim:SetPosition(0, -h / 2)
        end
    end
    return slot
end

function S.text(parent, x, y, size, colour, str, max)
    local t = parent:AddChild(Text(BODYTEXTFONT, size))
    t:SetPosition(x, y)
    t:SetColour(colour or S.pale)
    t:SetClickable(false)
    function t:Write(value)
        value = tostring(value or "")
        if self.raw == value then return end
        self.raw = value
        if max and value ~= "" then
            self:SetSize(size)
            self:SetAutoSizingString(value, max)
        else
            self:SetString(value)
        end
    end
    t:Write(str)
    return t
end

function S.button(parent, x, y, w, h, size, str, onclick, colour)
    local b = parent:AddChild(ImageButton("images/global.xml", "square.tex"))
    b:SetPosition(x, y)
    b.scale_on_focus = false
    b.move_on_click = false
    b:ForceImageSize(w, h)
    b:SetFont(BODYTEXTFONT)
    b:SetDisabledFont(BODYTEXTFONT)
    b:SetTextSize(size)
    b:SetTextColour(S.pale)
    b:SetTextFocusColour(S.gold)
    b:SetTextDisabledColour({.55,.57,.58,1})
    b:SetImageFocusColour({.38,.32,.21,1})
    b:SetImageDisabledColour(S.dim)
    b:SetOnClick(onclick)
    function b:Paint(title, enabled, bg)
        if title and self:GetText() ~= title then
            self:SetText(title)
            self.text:SetSize(size)
            self.text:SetAutoSizingString(title, w-7)
        end
        if enabled == false and self.enabled then self:Disable()
        elseif enabled ~= false and not self.enabled then self:Enable() end
        self:SetImageNormalColour(bg or colour or S.normal)
    end
    b:Paint(str, true)
    return b
end

function S.frame(parent, x, y, w, h)
    local frame = S.image(parent, "images/hud.xml", "inv_slot.tex", x, y, w, h)
    frame:SetTint(1, 1, 1, .38)
    return frame
end

-- The button keeps the full hit area while its portrait animates.
function S.slot(parent, x, y, w, h, onclick, colour)
    local b = S.button(parent, x, y, w, h, 19, nil, onclick, colour)
    b.frame = S.frame(b, 0, 0, w, h)
    return b
end

function S.badge(parent, x, y, resource)
    S.box(parent, x, y, 62, 21, S.black)
    local gold = resource == "goldnugget"
    S.item(parent, resource, x-19, y, 21)
    local t = S.text(parent, x+9, y, 19, S.gold, nil, 39)
    function t:Cost(value, canAfford)
        self:Write(value or T("满"))
        self:SetColour(not value and S.muted or canAfford == false and S.coral
            or gold and S.gold or S.wood)
    end
    return t
end

function S.show(widget, value)
    if value and not widget.shown then widget:Show()
    elseif not value and widget.shown then widget:Hide() end
end

function S.divider(parent, y, width)
    S.image(parent, "images/global_redux.xml", "item_divider.tex", 0, y, width, 8)
end

return S
