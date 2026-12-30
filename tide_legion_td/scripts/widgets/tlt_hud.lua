local T = require("tlt_locale")
local Widget = require("widgets/widget")
local D = require("tlt_defs")
local S = require("widgets/tlt_skin")
local menus = require("widgets/tlt_stations")
local standings = require("widgets/tlt_standings")
local buffbar = require("widgets/tlt_buffbar")
local text, button, panel = S.text, S.button, S.panel
local fmt = string.format
local waveInfo = require("widgets/tlt_waveinfo")
local sides = {T("我方"), T("敌方")}
local colours = {S.sea, S.coral}
local mapW, mapH = 156, 176

local function canBuild(d)
    return d.phase == "build" and d.lane and not d.paused and not d.lane.ready
end

local function canEdit(d)
    return canBuild(d) and d.inlane
end

local function kingTip(d, side)
    local k = d.kings[side]
    local hp, damage, heal = D.KingStats(d.n, d.wave, k.levels)
    return side == 1 and T("我方王座") or T("敌方王座"), T("生命 %d / %d     攻击 %d     每波回复 %d", k.hp, hp, damage, heal),
        T("累计漏怪 %d    ·    王座免疫元素附着", k.leaks), T("点击前往王座")
end

local function buildTop(self)
    local r = panel(self.game, 0, 316, 710, 68)
    self.kings = {}
    for side = 1, 2 do
        local sign = side == 1 and -1 or 1
        local colour = colours[side]
        local b = button(r, sign*233, 0, 226, 53, 20, nil, function() self:Jump(side, 0) end, S.dim)
        S.item(b, "ruinshat", sign*86, 2, 44)
        local x = -sign*24
        S.box(b, x, -11, 162, 10, S.black)
        self.kings[side] = {
            bar = S.box(b, x, -11, 160, 8, colour),
            label = text(b, x, 9, 20, colour, "", 162),
            x = x, sign = sign,
        }
        self:Watch(b, side == 1 and -170 or 168, 216, function(d) return kingTip(d, side) end)
    end
    self.wave = text(r, -61, 13, 21, S.gold, "", 105)
    self.timer = text(r, -61, -12, 23, S.pale, "", 105)
    S.box(r, -5, 0, 1, 45, S.rim)
    local preview = S.node(r, 58, 0)
    self.preview = preview
    S.box(preview, 0, 0, 112, 53, S.normal, true)
    preview.frame = S.frame(preview, -30, 0, 49, 49)
    preview.model = S.portrait(preview, -30, 0, 42, 42)
    preview.count = text(preview, 13, 9, 19, S.pale, "", 32)
    preview.tag = text(preview, 13, -11, 16, S.coral, "", 32)
    preview.elements = {S.elementIcon(preview, 43, 12, 22), S.elementIcon(preview, 43, -12, 22)}
    self:Watch(preview)

    local p = panel(self.game, -501, 316, 254, 68)
    self.wallet = p
    S.item(p, "goldnugget", -101, 14, 30)
    S.item(p, "log", -101, -14, 30)
    self.gold = text(p, -54, 14, 23, S.gold, "", 62)
    self.wood = text(p, -54, -14, 23, S.wood, "", 62)
    self.income = text(p, 13, 14, 19, S.gold, "", 59)
    self.harvest = text(p, 13, -14, 19, S.wood, "", 59)
    S.box(p, 49, 0, 1, 49, S.rim)
    S.item(p, "axe", 71, 0, 32)
    self.workers = text(p, 102, 0, 22, S.pale, "", 33)
    self:Watch(p, -170, 216, function(d, l)
        return T("我的防线   ·   第 %d 路", d.me),
            T("每波收入 %d 金    ·    采伐 %d 木", l.income, D.Wood(l.workers, l.tech)),
            T("工人 %d    科技 %d    发兵 %d    支援 %d", l.workers, l.tech, l.sent, l.support),
            T("击杀 %d    漏怪 %d", l.kills, l.leaks)
    end)
end

-- The two halves use the same local x axis as the island. Lanes have fixed
-- positions even in a one-player match so the tracking marker stays accurate.
local function buildMap(self)
    local r = panel(self.game, 537, -248, 182, 204)
    self.map, self.views = r, {{}, {}}
    S.box(r, 0, 0, 159, 1, S.brass)
    for side = 1, 2 do
        local sign = side == 1 and -1 or 1
        local colour = colours[side]
        local line = {colour[1], colour[2], colour[3], .36}
        S.box(r, 0, sign*56, 119, 2, line)
        S.box(r, 0, sign*66, 2, 19, line)
        local b = S.slot(r, 0, sign*76, 42, 34, function() self:Jump(side, 0) end)
        S.item(b, "ruinshat", 0, 0, 34)
        text(r, -54, sign*75, 17, colour, sides[side])
        self.views[side][0] = b
        self:Watch(b, 247, -95, function(d) return kingTip(d, side) end)
        for lane = 1, 4 do
            local x = (lane-2.5)*mapW/4
            S.box(r, x, sign*30, 2, 51, line)
            local v = button(r, x, sign*34, 33, 30, 20, tostring(lane), function()
                self:Jump(side, lane)
            end)
            v:SetTextColour(colour)
            v.mine = S.box(v, 0, -12, 14, 2, S.gold)
            if side == 1 then v.bot = S.box(v, 11, 10, 6, 6, S.gold) end
            self.views[side][lane] = v
            self:Watch(v, 247, -95, function(d)
                local p = side == 1 and d.people[lane]
                local cap = T("%s   ·   第 %d 路", sides[side], lane)
                if lane > d.n then return cap, T("本局未启用") end
                local note = p and (lane == d.me and T("  ·  你") or p.ai and T("  ·  补位")
                    or p.bot and T("  ·  代管，席位保留") or "")
                local action = p and p.ai and d.me == 0 and (d.paused and T("等待原参战者返回")
                    or d.canClaim and T("点击前往，再点地图上方接管") or T("准备期可接管")) or T("点击传送到此处")
                return cap, p and p.name..note
                    or T("电脑军团"), p and T("击杀 %d    漏怪 %d    发兵 %d", p.kills or 0, p.leaks or 0, p.sent or 0)
                    or T("我方已派出 %d 名增援", d.loads[lane] or 0), action
            end)
        end
    end
    -- Keep the lane number legible when the player stands in its centre.
    self.marker = S.image(r, "images/global_redux.xml", "radiobutton_gold_off.tex", 0, 0, 25, 25)
    self.claim = button(self.game, 537, -119, 178, 37, 19, "", function()
        local d = self.data
        if self.claim.enabled and d.canClaim then self.send("claim", d.viewlane) end
    end, S.active)
    self:Watch(self.claim, 247, -95, function()
        return T("加入守军"), T("金色标记代表电脑补位，灰色代表临时代管"),
            T("接管后保留阵容、手牌、金木和本路战绩"), T("本局将为你保留该席位")
    end)
end

local function buildShortcuts(self)
    self.exit = S.slot(self, -602, -324, 49, 48, function() self.send("leave") end, S.danger)
    S.item(self.exit, "oar", 0, 0, 41)
    self:Watch(self.exit, -424, -125, function()
        return T("离开岛屿"), T("返回登岛前的位置"), T("恢复原有生存界面"), T("点击离岛")
    end)
    self.home = S.slot(self.game, -547, -324, 49, 48, function() self:Jump(1, self.data.me) end)
    S.item(self.home, "townportaltalisman", 0, 0, 42)
    self:Watch(self.home, -424, -125, function(d)
        return T("返回我的兵营   ·   第 %d 路", d.me), T("点击传送回己方防区"),
            T("靠近建筑后右键打开菜单"), T("左键点击守军可移动、升级或出售")
    end)
    self.ready = button(self.game, -455, -324, 122, 48, 20, T("准备"), function()
        self:ClearSelection()
        self.send("ready")
    end, S.active)
    self.ready.text:SetPosition(14, 0)
    S.image(self.ready, "images/global_redux.xml", "shop_checkmark.tex", -39, 0, 26, 26)
    self:Watch(self.ready, -424, -125, function(d, l)
        return l.ready and T("取消准备") or T("准备开战"), T("所有在线指挥官准备后立即开战"),
            T("准备后暂时无法招募或调整守军"), l.ready and T("点击继续布阵")
                or l.buffOptions and not l.buff and T("未选增益时自动选择防守增益") or T("点击确认布阵")
    end)
    self.reset = S.slot(self.game, -602, -266, 44, 43, function()
        if self.confirm and self.confirm > GetTime() then
            self.confirm = nil
            self.send("reset")
        else
            self.confirm = GetTime() + 4
            self:Flash(T("再次点击重置将结束整局游戏"))
        end
        self:Redraw()
    end)
    S.image(self.reset, "images/frontend.xml", "reset_icon.tex", 0, 0, 31, 31)
    self:Watch(self.reset, -424, -125, function()
        return T("管理员重置"), T("结束所有人的当前对局"), T("四秒内再次点击确认"),
            self.confirm and T("再次点击将立即重置") or T("仅管理员可用")
    end)
end

local function buildPromotion(self)
    -- Only the local package supplies a destination. Never accept one from a server.
    local offer = T.en and require("tlt_promotion")
    if type(offer) ~= "table" or type(offer.domain) ~= "string"
        or not offer.domain:match("^[%w.%-]+$") or offer.url ~= "https://"..offer.domain.."/" then return end

    local url = offer.url
    local ad = panel(self.modal, 0, -264, 740, 64)
    self.ad = ad
    S.box(ad, -330, 0, 42, 27, S.copper)
    text(ad, -330, 0, 19, S.gold, "Ad")
    S.box(ad, -292, 0, 1, 36, S.rim)
    text(ad, -86, 11, 20, S.pale, "Need help buying products from China?", 384)
    text(ad, -86, -12, 18, S.muted, "Visit the website for inquiries.", 384)

    -- Keep confirmation under this HUD so normal island teardown owns it.
    -- Hide the lobby controls while it is open, including the original link.
    local prompt = panel(self, 0, 0, 560, 202)
    ad.prompt = prompt
    prompt:Hide()
    text(prompt, 0, 59, 25, S.gold, "Open an external website?")
    prompt.address = text(prompt, 0, 10, 22, S.sea, url, 516)
    local function dismiss(open)
        if not prompt.inst:IsValid() or not prompt:IsVisible() then return end
        ad.phase = nil
        self:Redraw()
        if open then
            local ok, opened = pcall(function() return VisitURL(url) end)
            if not ok or opened == false then self:Flash("Unable to open the website.") end
        end
    end
    prompt.cancel = button(prompt, -116, -53, 215, 44, 21, "Cancel", function() dismiss(false) end)
    prompt.open = button(prompt, 116, -53, 215, 44, 21, "Open Website", function() dismiss(true) end, S.active)
    ad.link = button(ad, 234, 0, 234, 41, 21, offer.domain, function()
        if not ad.inst:IsValid() or not ad:IsVisible() then return end
        ad.phase, ad.epoch = self.data.phase, self.data.epoch
        self:Redraw()
    end, S.dim)
    ad.link:SetTextColour(S.sea)
end

local function buildDialog(self)
    local p = panel(self, 0, 0, 740, 448)
    self.modal = p
    S.item(p, "ruinshat", -190, 178, 52)
    S.item(p, "ruinshat", 190, 178, 52)
    self.title = text(p, 0, 178, 39, S.gold, "", 315)
    self.sub = text(p, 0, 129, 22, S.pale, "", 675)
    S.divider(p, 103, 600)
    self.rows = {}
    for i = 1, 4 do
        local row = S.node(p, 0, 73-(i-1)*43)
        S.box(row, 0, 0, 670, 38, S.normal)
        row.nameLabel = text(row, -206, 0, 21, S.pale, "", 230)
        row.stats = text(row, 114, 0, 20, S.pale, "", 410)
        self.rows[i] = row
    end
    self.rules = text(p, 0, -103, 20, S.gold, "", 677)
    self.rules2 = text(p, 0, -134, 19, S.muted, "", 677)
    self.primary = button(p, 120, -181, 220, 45, 23, T("准备"), function()
        local d = self.data
        self.send(d.phase == "result" and "again" or d.me == 0 and "join" or "ready")
    end, S.active)
    self.secondary = button(p, -120, -181, 220, 45, 21, T("转为观众"), function()
        self.send(self.data.phase == "lobby" and self.data.me > 0 and "unjoin" or "leave")
    end)
    buildPromotion(self)
end

local HUD = Class(Widget, function(self, send)
    Widget._ctor(self, "TideLegion")
    self:SetScaleMode(SCALEMODE_PROPORTIONAL)
    self:SetHAnchor(ANCHOR_MIDDLE)
    self:SetVAnchor(ANCHOR_MIDDLE)
    self.send = send
    self.game = S.node(self, 0, 0)
    buildTop(self)
    self.buffs = buffbar.Build(self)
    buildMap(self)
    self.standings = standings.Build(self)
    buildShortcuts(self)
    menus.Build(self)
    buildDialog(self)
    self.toast = panel(self, 0, 251, 472, 36, true)
    self.message = text(self.toast, 0, 0, 20, S.gold, "", 450)
    self.toast:Hide()
    self.tip = panel(self, 0, 0, 374, 114, true)
    self.tip.combo = panel(self.tip, 0, 70, 374, 29, true)
    self.tip.match = text(self.tip.combo, 0, 0, 17, S.pale, "", 356)
    self.tip.lines = {
        text(self.tip, 0, 35, 21, S.gold, "", 350),
        text(self.tip, 0, 8, 18, S.pale, "", 350),
        text(self.tip, 0, -14, 18, S.pale, "", 350),
        text(self.tip, 0, -37, 17, S.sea, "", 350),
    }
    self.tip:Hide()
    self.waveInfo = waveInfo(self)
    self:StartUpdating()
end)

function HUD:Watch(widget, x, y, fn)
    -- Widget:ClearHoverText owns self.hover and calls :Kill() on it.
    -- This table only describes our hint, it is not a widget.
    local target = {widget = widget, x = x, y = y, fn = fn}
    widget:SetOnGainFocus(function()
        self._tltTipTarget = target
        self:Hint()
    end)
    widget:SetOnLoseFocus(function()
        if self._tltTipTarget == target then
            self._tltTipTarget = nil
            self.tip:Hide()
            self.waveInfo:Hide()
        end
    end)
end

function HUD:Hint()
    local hover = self._tltTipTarget
    if not self.data or not hover or not hover.widget:IsVisible() then
        self._tltTipTarget = nil
        self.tip:Hide()
        self.waveInfo:Hide()
        return
    end
    if hover.widget == self.preview then
        self.tip:Hide()
        self.waveInfo:Refresh(self.data, self.toast.shown)
        return
    end
    self.waveInfo:Hide()
    local lines = {hover.fn(self.data, self.data.lane)}
    local element = D.elements[lines[5]]
    S.show(self.tip.combo, element)
    if element then
        local c = element.colour
        self.tip.match:SetColour(c[1], c[2], c[3], 1)
        self.tip.match:Write(element.name.."  ·  "..element.hint)
    end
    self.tip:SetPosition(hover.x, self.toast.shown and hover.y > 0 and 168 or hover.y)
    for i, line in ipairs(self.tip.lines) do line:Write(lines[i]) end
    S.show(self.tip, lines[1])
end

function HUD:Flash(msg)
    self.expiry = GetTime() + 3
    self.message:Write(msg)
    self.toast:Show()
    if self.waveInfo.shown then self:Hint() end
end

function HUD:ClearSelection()
    self.buy, self.move, self.cell = nil, nil, nil
end

function HUD:Cancel()
    self:ClearSelection()
    local id = self.data.station or 0
    if id > 0 and not self.closing then
        self.closing, self.closeTime = id, GetTime()
        self.send("close")
    end
    self:Redraw()
end

function HUD:Jump(side, lane)
    self:ClearSelection()
    self.send("view", side, lane)
    self:Redraw()
end

function HUD:Pick(cell)
    local d = self.data
    if not canEdit(d) then return end
    local l = d.lane
    if self.move then
        if cell == self.cell then return end
        local source = self.cell
        self.move, self.cell = nil, cell
        self.send("move", source, cell)
    elseif l.board[cell] then
        self.cell, self.buy = cell, nil
    elseif self.buy and d.station == 1 and not self.closing then
        if D.units[self.buy].cost > l.gold then
            self:Flash(T("金币不足"))
        else
            -- Keep the cursor armed for repeated clicks, including across
            -- server snapshots. Only the server changes the board or funds.
            self.send("buy", cell, self.buy)
        end
    end
    self:Redraw()
end

function HUD:Dialog()
    local d = self.data
    local result = d.phase == "result"
    local outcome = d.winner == 1 and T("我方获胜") or d.winner == 2 and T("防线失守") or T("平局")
    self.title:Write(result and outcome or T("潮 汐 军 团"))
    self.sub:Write(result and T("第 %d 波   ·   远征战报", d.wave)
        or T("真人指挥官    %d / 4    ·    全员准备后开战，电脑补齐四路", d.n))
    for i, row in ipairs(self.rows) do
        local p = d.people[i]
        row.nameLabel:Write(p and T("%d路  %s%s",i,i == d.me and T("你 · ") or "",p.name) or T("第 %d 路",i))
        row.stats:Write(not p and (result and T("本局未启用") or T("开局由电脑补位")) or result and T("击杀 %d    漏怪 %d    发兵 %d    支援 %d    收入 %d",
            p.kills,p.leaks,p.sent,p.support,p.income or 0) or p.ready and T("已准备") or T("等待准备"))
        row.stats:SetColour(not p and S.muted or p.ready and S.sea or S.pale)
    end
    if result then
        local a,b = d.kings[1],d.kings[2]
        self.rules:Write(T("我方王座 %.2f%%   漏怪 %d     /     敌方王座 %.2f%%   漏怪 %d",
            100*a.hp/a.maxhp, a.leaks, 100*b.hp/b.maxhp, b.leaks))
        self.rules2:Write(a.hp*b.hp == 0 and T("王座已倒下   ·   返回大厅可重新组队")
            or T("终潮已过   ·   王座剩余血量比例高者胜，同分时漏怪少者胜"))
    else
        self.rules:Write(T("1 至 4 人对抗电脑   ·   各守一路，共护王座，迎战 20 波潮汐"))
        self.rules2:Write(T("WASD 移动   ·   靠近己方建筑后右键打开   ·   点击右下角地图传送"))
    end
    self.primary:Paint(result and T("再来一局") or d.me == 0 and T("加入守军")
        or d.people[d.me] and d.people[d.me].ready and T("取消准备") or T("准备开战"), result or d.me > 0 or d.n < 4)
    self.secondary:Paint((result or d.me == 0) and T("离开岛屿") or T("转为观众"), true)
end

function HUD:Clock()
    local d = self.data
    local elapsed = d.paused and 0 or GetTime() - self.synced
    local seconds = math.max(0, math.ceil((d.time or 0) - elapsed))
    if seconds == self.seconds then return end
    self.seconds = seconds
    self.timer:Write(fmt("%s  %02d:%02d", d.paused and T("暂停") or d.phase == "fight" and T("交战") or T("布阵"),
        math.floor(seconds/60), seconds%60))
    self.timer:SetColour(not d.paused and seconds <= 10 and S.coral or S.pale)
end

function HUD:Score()
    local d, l = self.data, self.data.lane
    self:Clock()
    self.wave:Write(T("第 %02d / %d 波", d.wave, #D.waves))
    local w, pair = D.waves[d.wave], d.waveElements
    self.preview.model:Model("creep", d.wave, w.boss, nil, pair and pair.boss)
    self.preview.elements[1]:Element(pair and pair.a)
    self.preview.elements[2]:Element(pair and pair.b)
    self.preview.count:Write("×"..w.count)
    self.preview.tag:Write(w.boss and T("首领") or T(w.armor))
    self.preview.tag:SetColour(w.boss and S.coral or S.pale)
    for side, ui in ipairs(self.kings) do
        local k = d.kings[side]
        local width = math.max(.1, 160 * k.hp / math.max(1, k.maxhp))
        ui.label:Write(fmt("%s  %d / %d", sides[side], k.hp, k.maxhp))
        ui.bar:SetSize(width, 8)
        ui.bar:SetPosition(ui.x + ui.sign*(160-width)/2, -11)
        for lane = 0, 4 do
            local b = self.views[side][lane]
            local here = d.viewside == side and d.viewlane == lane
            local colour = here and (side == 1 and S.active or S.danger) or S.normal
            b:Paint(nil, lane <= d.n, colour)
            if b.mine then S.show(b.mine, side == 1 and lane == d.me) end
            if b.bot then
                local p = d.people[lane]
                S.show(b.bot, p and p.bot)
                if p and p.bot then b.bot:SetTint(unpack(p.ai and S.gold or S.muted)) end
            end
        end
    end
    S.show(self.wallet, l)
    S.show(self.claim, d.canClaim)
    if d.canClaim then
        local seat = d.viewside == 1 and d.people[d.viewlane]
        local available = seat and seat.ai or false
        self.claim:Paint(available and T("接管第 %d 路", d.viewlane) or T("请选择我方金标路线"), available)
    end
    if l then
        self.gold:Write(l.gold)
        self.wood:Write(l.wood)
        self.income:Write("+"..l.income)
        self.harvest:Write("+"..D.Wood(l.workers, l.tech))
        self.workers:Write(l.workers)
    end
end

function HUD:Redraw()
    local d, l = self.data, self.data.lane
    local play = d.phase == "build" or d.phase == "fight"
    S.show(self.game, play)
    local ad = self.ad
    if ad then
        local allowed = T.en and (d.phase == "lobby" or d.phase == "result")
        if not allowed or ad.phase ~= d.phase or ad.epoch ~= d.epoch then ad.phase = nil end
        S.show(ad, allowed)
        S.show(ad.prompt, ad.phase ~= nil)
    end
    S.show(self.modal, not play and not (ad and ad.phase))
    menus.Refresh(self, canBuild(d))
    self.buffs:Refresh(d, canBuild(d))
    self.standings:Refresh(d)
    if play then
        self:Score()
        S.show(self.home, l)
        S.show(self.reset, d.admin)
        self.reset:Paint(nil, true, self.confirm and S.danger or S.normal)
        S.show(self.ready, d.phase == "build" and l)
        if l then
            self.ready:Paint(l.ready and T("取消准备") or T("准备"), not d.paused, l.ready and S.copper or S.active)
        end
    else
        self:Dialog()
    end
    self:Hint()
end

function HUD:Apply(d)
    local prev = self.data
    if not prev or prev.epoch ~= d.epoch or prev.phase ~= d.phase or prev.me ~= d.me or prev.wave ~= d.wave then
        self:ClearSelection()
        self.confirm, self.closing, self.rerollUntil = nil, nil, nil
    end
    if not prev or prev.me ~= d.me or d.phase == "lobby" or self.target > d.n then
        self.target = math.max(1, d.me)
    end
    -- A rejected close (e.g. a rate-limited RPC) must not lock this menu
    -- out for the rest of the round. Reconcile with the next server state.
    if self.closing and (self.closing ~= d.station or GetTime() - self.closeTime > 1) then
        self.closing = nil
    end
    local redrawn = prev and prev.lane and d.lane and prev.lane.rerollsUsed ~= d.lane.rerollsUsed
    if redrawn or not canEdit(d) or (prev and prev.station ~= d.station and (d.station or 0) > 0) then
        self:ClearSelection()
    else
        if d.station ~= 1 then self.buy = nil end
        if not d.lane.board[self.cell] then self.cell, self.move = nil, nil end
    end
    self.data, self.synced, self.seconds = d, GetTime(), nil
    if d.notice and d.notice ~= "" then self:Flash(d.notice) end
    self:Redraw()
end

function HUD:OnUpdate()
    if not self.data then return end
    if self.tick then self.tick() end
    if self.game.shown then
        self:Clock()
        if self.px and self.pz then
            self.marker:SetPosition((self.px-.5)*mapW, (self.pz-.5)*mapH)
        end
    end
    if self.expiry and GetTime() >= self.expiry then
        self.expiry = nil
        self.toast:Hide()
        self:Hint()
    end
    if self.confirm and GetTime() >= self.confirm then
        self.confirm = nil
        self:Redraw()
    end
    if self.rerollUntil and GetTime() >= self.rerollUntil then
        self.rerollUntil = nil
        self:Redraw()
    end
end

return HUD
