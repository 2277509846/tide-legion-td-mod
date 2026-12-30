-- Only one shop or the guard editor is visible. The server chooses which
-- shop can open. The selection and placement cursor stay local.
local T = require("tlt_locale")
local D = require("tlt_defs")
local S = require("widgets/tlt_skin")
local fmt = string.format
local menus = {}

local function watch(h, button, x, fn)
    h:Watch(button, x, -125, fn)
end

-- Keep the portrait at the centre of a square. A separate hit surface
-- below it passes focus back to the same button via SetFocusFromChild.
local function card(p, x, rows, action, colour)
    local b = S.slot(p, x, rows == 2 and 7 or -4, 64, 64, action, colour)
    local height = 2 + rows * 22
    b.footer = S.box(b, 0, -32 - height / 2, 64, height, S.dim, true)
    return b
end

local function unitCard(p, x, rows, action, colour)
    local b = card(p, x, rows, action, colour)
    b.model = S.portrait(b, 0, 0, 52, 52)
    b.elementIcon = S.elementIcon(b, 22, 20, 20)
    function b:Troop(kind, id, level)
        self.model:Model(kind, id, nil, level)
        self.element = self.model.element
        self.elementIcon:Element(self.element)
    end
    return b
end

local function shop(h, id, width, height)
    local p = S.panel(h.game, 0, -350 + height / 2, width, height)
    p.closeX, p.closeY = width / 2 - 21, -350 + height - 20
    h.stations[id] = p
    return p
end

local function guard(id, level)
    local u = D.units[id]
    local hp, damage = D.Stats(id, level)
    return T("%s    %d 级   ·   %s / %s", u.name, level, T(u.attack), T(u.armor)),
        T("生命 %d    攻击 %d    间隔 %.2f 秒    射程 %g", hp, damage, u.interval, u.range),
        u.desc
end

local function barracks(h)
    local p = shop(h, 1, 558, 136)
    S.text(p, -217, 48, 21, S.gold, T("招募兵营"), 100)
    h.guide = S.text(p, 33, 48, 18, S.pale, "", 391)
    h.cards = {}
    for i = 1, 6 do
        local x = (i-4)*77
        local b = unitCard(p, x, 1, function()
            local id = h.data.lane.hand[i]
            h.buy = h.buy ~= id and id or nil
            h:Redraw()
        end)
        b.price = S.badge(b, 0, -45, "goldnugget")
        b.cursor = S.box(b, 0, 30, 62, 3, S.sea)
        h.cards[i] = b
        watch(h, b, x, function(d, l)
            local id = l.hand[i]
            local title, stats, desc = guard(id, 1)
            local u = D.units[id]
            local mult = D.Multiplier(u.attack, D.waves[d.wave].armor)
            if id == 5 then mult = math.max(1, mult) end -- ignores armour resistance
            return title, stats, desc, T("%s    ·    对本波护甲造成 %d%% 伤害",
                l.gold < u.cost and T("金币不足") or T("左键选取"), mult * 100), u.element
        end)
    end
    h.reroll = card(p, 231, 1, function()
        if not h.reroll.enabled or h.rerollUntil then return end
        -- Suppress double clicks even if a local host responds immediately.
        h.rerollUntil = GetTime() + .4
        h.reroll:Paint(nil, false)
        h.send("reroll", h.data.lane.rerollsUsed)
    end, S.copper)
    h.reroll.icon = S.item(h.reroll, "reskin_tool", -4, -5, 44)
    S.box(h.reroll, 14, 20, 32, 19, S.black)
    h.reroll.count = S.text(h.reroll, 14, 20, 17, S.sea, "", 30)
    S.box(h.reroll, 0, -45, 62, 21, S.black)
    h.reroll.coin = S.item(h.reroll, "goldnugget", -19, -45, 21)
    h.reroll.label = S.text(h.reroll, 0, -45, 19, S.gold, "", 40)
    watch(h, h.reroll, 231, function(d, l)
        local cost = D.RerollCost(l.rerollsUsed)
        return T("重抽兵种   ·   本局剩余 %d 次", D.MaxRerolls - l.rerollsUsed),
            T("至少换 3 种，保底前排、远程和 3 种元素"),
            T("首次免费，之后每次 %d 金，场上守军不变", D.RerollPrice),
            not cost and T("本局重抽次数已用尽") or cost > l.gold and T("金币不足") or T("点击重抽")
    end)
    function p:Refresh(d, l)
        h.guide:Write(h.buy and T("左键连续放置   ·   点击守军管理   ·   右键退出")
            or T("选兵后左键点击空地格   ·   右键退出"))
        for i, b in ipairs(h.cards) do
            local id = l.hand[i]
            local price = D.units[id].cost
            local selected = h.buy == id
            b:Paint(nil, true, selected and S.active or l.gold < price and S.dim or S.normal)
            b:Troop("guard", id)
            b.price:Cost(price, price <= l.gold)
            S.show(b.cursor, selected)
        end
        local cost = D.RerollCost(l.rerollsUsed)
        local paid = cost and cost > 0
        local b = h.reroll
        b:Paint(nil, not h.rerollUntil and cost ~= nil and l.gold >= cost)
        if b.enabled then b.icon:SetTint(1, 1, 1, 1)
        else b.icon:SetTint(.5, .5, .5, .65) end
        b.count:Write(fmt("%d/%d", D.MaxRerolls - l.rerollsUsed, D.MaxRerolls))
        b.count:SetColour(cost and S.sea or S.muted)
        S.show(b.coin, paid)
        b.label:SetPosition(paid and 9 or 0, -45)
        b.label:Write(not cost and T("用尽") or paid and cost or T("免费"))
        b.label:SetColour(not cost and S.muted or cost > l.gold and S.coral or S.gold)
    end
end

local function improvement(p, x, item, gold, action)
    local b = S.slot(p, x, -15, 76, 98, action)
    b.level = S.text(b, 0, 36, 18, S.pale, nil, 68)
    S.item(b, item, 0, 1, 48)
    b.price = S.badge(b, 0, -34, gold and "goldnugget" or "log")
    function b:Refresh(level, limit, price, wallet)
        self:Paint(nil, price ~= nil and price <= wallet)
        self.level:Write(fmt("%d / %d", level, limit))
        self.price:Cost(price, price and price <= wallet)
    end
    return b
end

local function mill(h)
    local p = shop(h, 2, 196, 144)
    S.text(p, -14, 51, 21, S.gold, T("伐 木 场"), 134)
    h.worker = improvement(p, -43, "axe", true, function() h.send("worker") end)
    h.tech = improvement(p, 43, "gears", true, function() h.send("tech") end)
    watch(h, h.worker, -43, function(d, l)
        local cost = D.WorkerCost(l.workers)
        return T("招募伐木工"), T("工人 %d / %d    ·    每人每波采伐 %d 木",
            l.workers, D.MaxWorkers, D.Wood(1, l.tech)), T("每波结束后结算木材"),
            not cost and T("工人已满") or cost > l.gold and T("金币不足") or T("点击招募一名工人")
    end)
    watch(h, h.tech, 43, function(d, l)
        local cost = D.TechCost(l.tech)
        return T("改良伐木工具"), T("科技 %d / %d    ·    每人每波多采伐 4 木", l.tech, D.MaxTech),
            T("所有伐木工共享工具等级"),
            not cost and T("科技已满") or cost > l.gold and T("金币不足") or T("点击升级")
    end)
    function p:Refresh(d, l)
        h.worker:Refresh(l.workers, D.MaxWorkers, D.WorkerCost(l.workers), l.gold)
        h.tech:Refresh(l.tech, D.MaxTech, D.TechCost(l.tech), l.gold)
    end
end

local function outpost(h)
    local p = shop(h, 3, 484, 158)
    S.text(p, -172, 59, 20, S.gold, T("发往敌方"), 101)
    h.sendTitle = S.text(p, 136, 59, 18, S.pale, "", 125)
    h.targets, h.merc = {}, {}
    for i = 1, 4 do
        h.targets[i] = S.button(p, -142+46*i, 59, 41, 27, 18, T("%d路",i), function()
            h.target = i
            h:Redraw()
        end)
    end
    for i, s in ipairs(D.sends) do
        local x = (i-3.5)*77
        local b = unitCard(p, x, 2, function() h.send("send", i, h.target) end)
        b.price = S.badge(b, 0, -45, "log")
        S.item(b, "goldnugget", -19, -67, 19)
        b.income = S.text(b, 9, -67, 17, S.gold, "+"..s.income, 37)
        h.merc[i] = b
        watch(h, b, x, function(d, l)
            local w = D.waves[d.wave]
            local full = (d.loads[h.target] or 0) + s.count > D.MaxSends
            return fmt("%s   ·   %s / %s", s.name, T(s.attack), T(s.armor)),
                T("生命 %d    攻击 %d    每波收入 +%d 金",
                    math.floor(w.hp*s.health+.5), math.floor(w.damage*s.damage+.5), s.income),
                s.desc, full and T("该路本波增援已满") or s.cost > l.wood and T("木材不足")
                    or T("派往敌方 %d 路", h.target), s.element
        end)
    end
    function p:Refresh(d, l)
        local count = d.loads[h.target] or 0
        h.sendTitle:Write(T("已派 %d / %d", count, D.MaxSends))
        for i, b in ipairs(h.targets) do
            b:Paint(nil, i <= d.n, i == h.target and S.danger or S.normal)
        end
        for i, b in ipairs(h.merc) do
            local s = D.sends[i]
            b:Paint(nil, count+s.count <= D.MaxSends and s.cost <= l.wood)
            b:Troop("send", i)
            b.price:Cost(s.cost, s.cost <= l.wood)
        end
    end
end

local stats = {T("生命上限"), T("攻击力"), T("每波回复")}
local function altar(h)
    local p = shop(h, 4, 282, 144)
    S.text(p, -10, 51, 21, S.gold, T("王 座 祭 坛"))
    h.king = {}
    for i, item in ipairs({"amulet", "ruins_bat", "healingstaff"}) do
        local x = (i-2)*86
        local b = improvement(p, x, item, false, function() h.send("king", i) end)
        h.king[i] = b
        watch(h, b, x, function(d, l)
            local levels = d.kings[1].levels
            local price = D.KingCost(i, levels[i])
            local now = {D.KingStats(d.n, d.wave, levels)}
            local nextLevels = {unpack(levels)}
            nextLevels[i] = nextLevels[i] + 1
            local future = {D.KingStats(d.n, d.wave, nextLevels)}
            return T("王座强化   ·   ")..stats[i],
                T("当前 %d", now[i])..(price and T("    升级后 %d", future[i]) or ""),
                i == 1 and T("增加上限的同时恢复等量生命") or T("全队共享此项强化"),
                not price and T("强化已满") or l.wood < price and T("木材不足") or T("点击强化王座")
        end)
    end
    function p:Refresh(d, l)
        for i, b in ipairs(h.king) do
            local level = d.kings[1].levels[i]
            b:Refresh(level, D.MaxKingLevel, D.KingCost(i, level), l.wood)
        end
    end
end

local function editor(h)
    local p = S.panel(h.game, 0, -282, 352, 136)
    h.editor = p
    local guide = S.text(p, -13, 48, 18, S.gold, "", 280)
    local selected = unitCard(p, -126, 1, nil, S.active)
    p.unit = selected
    selected.level = S.text(selected, 0, -45, 18, S.sea)
    local function unit(d, l) return l.board[h.cell] end
    watch(h, selected, -126, function(d, l)
        local u = unit(d, l)
        if u then
            local title, values, desc = guard(u.id, u.level)
            return title, values, desc, T("当前守军"), D.units[u.id].element
        end
    end)
    h.editClose = S.button(p, 155, 48, 26, 26, 23, "×", function()
        h.cell, h.move = nil, nil
        h:Redraw()
    end)
    h.moveButton = card(p, -40, 1, function()
        h.move = not h.move
        h:Redraw()
    end)
    S.item(h.moveButton, "cane", 0, 0, 47)
    local move = S.text(h.moveButton, 0, -45, 17, S.sea, "", 58)
    watch(h, h.moveButton, -40, function()
        return T("移动守军"), T("左键点击空地格可移动"), T("点击另一名守军可交换位置"), T("不消耗金币")
    end)
    h.upgrade = card(p, 40, 1, function() h.send("upgrade", h.cell) end)
    S.item(h.upgrade, "yellowstaff", 0, 0, 47)
    local price = S.badge(h.upgrade, 0, -45, "goldnugget")
    watch(h, h.upgrade, 40, function(d, l)
        local u = unit(d, l)
        if not u then return end
        local cost = D.UpgradeCost(u.id, u.level)
        local title, values, desc = guard(u.id, u.level + (cost and 1 or 0))
        return title, values, desc, not cost and T("已达最高等级") or cost > l.gold and T("金币不足") or T("点击升级"),
            D.units[u.id].element
    end)
    h.sell = card(p, 121, 1, function() h.send("sell", h.cell) end, S.danger)
    S.item(h.sell, "hammer", 0, 0, 46)
    local refund = S.badge(h.sell, 0, -45, "goldnugget")
    watch(h, h.sell, 121, function(d, l)
        local u = unit(d, l)
        if u then
            return T("出售%s", D.units[u.id].name), T("返还招募和升级花费的 80%"),
                T("当前可收回 %d 金", D.SellPrice(u.id, u.level)), T("点击立即出售")
        end
    end)
    function p:Refresh(d, l, u)
        selected:Troop("guard", u.id, u.level)
        selected.level:Write(T("%d 级", u.level))
        guide:Write(h.move and T("左键移动或交换   ·   右键退出")
            or d.station == 1 and T("管理守军   ·   点 × 返回兵营") or T("管理守军"))
        move:Write(h.move and T("取消") or T("移动"))
        h.moveButton:Paint(nil, true, h.move and S.active or S.normal)
        local cost = D.UpgradeCost(u.id, u.level)
        h.upgrade:Paint(nil, not h.move and cost ~= nil and l.gold >= cost)
        price:Cost(cost, cost and l.gold >= cost)
        h.sell:Paint(nil, not h.move)
        refund:Cost("+"..D.SellPrice(u.id, u.level))
    end
end

function menus.Build(h)
    h.stations = {}
    barracks(h)
    mill(h)
    outpost(h)
    altar(h)
    h.close = S.button(h.game, 0, 0, 26, 26, 23, "×", function() h:Cancel() end)
    editor(h)
end

function menus.Refresh(h, active)
    local d = h.data
    local l = d.lane
    local u = active and l.board[h.cell]
    local current = active and not u and not h.closing and h.stations[d.station]
    for _, p in ipairs(h.stations) do S.show(p, p == current) end
    S.show(h.close, current)
    S.show(h.editor, u)
    if current then
        current:Refresh(d, l)
        h.close:SetPosition(current.closeX, current.closeY)
    elseif u then
        h.editor:Refresh(d, l, u)
    end
end

return menus
