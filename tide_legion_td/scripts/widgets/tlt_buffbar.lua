-- One private choice during deployment. The same glyph and scope appear on
-- the public standings once the server reveals the eight picks.
local T = require("tlt_locale")
local S = require("widgets/tlt_skin")
local defs = require("tlt_buffs").defs
local B = {}

local function detail(id, lane, action)
    if not defs[id] then return end
    local name, effect = T.Buff(id)
    local attack = defs[id].offense
    return (attack and T("进攻") or T("防守")).."  ·  "..name, effect,
        attack and T("对位 %d 路波怪、首领及本路派出的所有增援", lane)
            or T("第 %d 路守军，含回援部队，王座除外", lane), action
end

-- Change the texture in place. This keeps keyboard/mouse focus intact
-- and the category badge and checkmark above each new icon.
local function bindIcon(widget, size)
    widget.item = S.image(widget, "images/hud.xml", "inv_slot.tex", 0, 0, size, size)
    function widget:Refresh(id, selected)
        local def = defs[id]
        S.show(self, def)
        if self.id ~= id then
            self.id = id
            if not def then return end
            self.item:SetTexture(S.itemTexture(def.icon))
            self.item:SetSize(size, size)
            self.stripe:SetTint(unpack(def.offense and S.coral or S.sea))
            if self.sword then
                S.show(self.sword, def.offense)
                S.show(self.helm, not def.offense)
            end
        end
        if def and self.check then
            self:Paint(nil, true, selected and S.copper or S.normal)
            S.show(self.check, selected)
        end
    end
    widget:Hide()
end

function B.RowIcon(h, parent, y, side, lane)
    local node = S.node(parent, -35, y)
    S.box(node, 0, 0, 23, 25, S.black, true)
    bindIcon(node, 22)
    node.stripe = S.box(node, 0, -11, 21, 2, S.sea)
    h:Watch(node, 168, side == 1 and 184 or 55, function(d)
        local p = d.standings[side].lanes[lane]
        return detail(node.id, lane, (p.name:gsub("%c", " ")).."  ·  "..T("仅本波有效"))
    end)
    return node
end

local function button(h, bar, slot)
    local x = slot and (slot-1)*66 or 0
    local b = S.slot(bar, x, 0, 56, 56, function()
        if not bar.editable then return end
        if not slot then
            bar.open = true
            h:Redraw()
        else
            bar.open = false
            local d = h.data
            if d.lane.buff == d.lane.buffOptions[slot] then
                h:Redraw()
            else
                h.send("buff", slot, d.wave)
            end
        end
    end)
    bindIcon(b, 44)
    b.stripe = S.box(b, 0, -26, 54, 4, S.sea)
    b.sword = S.item(b, "glasscutter", -21, 21, 22)
    b.helm = S.item(b, "footballhat", -21, 21, 22)
    b.check = S.image(b, "images/global_redux.xml", "shop_checkmark.tex", 21, 21, 20, 20)
    h:Watch(b, -170, 208, function(d)
        local action = not bar.editable and T("本波增益已锁定")
            or not slot and T("本波已选，点击改选")
            or d.lane.buff == b.id and T("当前选择，点击收起")
            or T("点击免费选择，仅本波有效")
        return detail(b.id, d.me, action)
    end)
    return b
end

function B.Build(h)
    local bar = S.node(h.game, -596, 242)
    bar.options = {}
    for i = 1, 3 do bar.options[i] = button(h, bar, i) end
    bar.current = button(h, bar)
    function bar:Refresh(d, canBuild)
        local l = d.lane
        local cards = l and l.buffOptions
        local pick = l and l.buff
        self.editable = canBuild and cards and #cards == 3
        if not self.editable or self.wave ~= d.wave or self.me ~= d.me or self.ticket ~= d.ticket then
            self.open = false
        end
        self.wave, self.me, self.ticket = d.wave, d.me, d.ticket
        local showCards = self.editable and (not defs[pick] or self.open)
        local current = not showCards and (d.phase == "build" or d.phase == "fight") and pick
        for i, b in ipairs(self.options) do
            local id = showCards and cards[i] or nil
            b:Refresh(id, id == pick)
        end
        self.current:Refresh(current or nil, true)
        S.show(self, showCards or defs[current])
    end
    bar:Hide()
    return bar
end

return B
