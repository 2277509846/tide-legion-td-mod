local T = require("tlt_locale")
local S = require("widgets/tlt_skin")
local buffbar = require("widgets/tlt_buffbar")
local sides = {T("我方"), T("敌方")}
local colours = {S.sea, S.coral}
local rowHeight = 27

-- Leave more room between the four economy columns outside combat.
local columns = {
    {key="workers", icon="axe", build=-8, fight=-11, width=22, colour=S.pale,
        title=T("伐木工人数"), hint=T("在伐木场招募工人，提高每波木材产量")},
    {key="tech", icon="gears", build=27, fight=14, width=22, colour=S.pale,
        title=T("工具等级"), hint=T("改良伐木工具，提高每名工人的产量")},
    {key="income", icon="goldnugget", build=64, fight=43, width=34, colour=S.gold,
        title=T("每波金币收入"), hint=T("派出增援可提高收入，击杀奖励另计")},
    {key="woodIncome", icon="log", build=103, fight=78, width=34, colour=S.wood,
        title=T("每波木材产量"), hint=T("由本路的伐木工人数和工具等级决定")},
    {key="remaining", icon="skull_wilson", fight=111, width=26, colour=S.coral,
        title=T("剩余怪物"), hint=T("统计存活的波怪、首领和增援"), note=T("漏怪仍计入原路线，直到被消灭")},
}

local function nickname(p)
    return (p.name:gsub("%c", " "))
end

local function laneTip(d, side, lane)
    local p = d.standings[side].lanes[lane]
    local role = side == 2 and T("电脑军团") or lane == d.me and T("你")
        or p.ai and T("电脑补位") or p.bot and T("电脑代管，席位保留") or T("真人指挥官")
    local monsters = p.remaining and T("    ·    余怪 %d", p.remaining) or ""
    return nickname(p), T("%s第 %d 路    ·    %s%s", sides[side], lane, role, monsters),
        T("伐木工 %d 人    ·    工具 %d 级", p.workers, p.tech),
        T("每波收入 %d 金    ·    采伐 %d 木", p.income, p.woodIncome)
end

local function makeRow(h, team, side, lane)
    local y = -31 - (lane-.5)*rowHeight
    local row = S.node(team, 0, y)
    S.box(row, 0, 0, 256, rowHeight, lane%2 == 1 and S.dim or S.ink, true)
    row.mine = S.box(row, 0, 0, 256, rowHeight-1, S.active)
    row.bot = S.box(row, -120, 0, 6, 6, S.gold)
    S.text(row, -108, 0, 17, colours[side], lane)
    row.nameLabel = S.text(row, -66, 0, 17, S.pale)
    for _, col in ipairs(columns) do
        row[col.key] = S.text(row, col.fight, 0, 18, col.colour, "", col.width)
    end
    h:Watch(row, 168, side == 1 and 184 or 55, function(d) return laneTip(d, side, lane) end)
    row.buff = buffbar.RowIcon(h, team, y, side, lane)
    return row
end

local function makeTeam(h, body, side)
    local team = S.node(body, 0, 0)
    team.frame = S.box(team, 0, 0, 260, 1, S.brass)
    S.box(team, 0, -16, 256, 30, S.normal, true)
    S.text(team, -79, -16, 18, colours[side], side == 1 and T("我方防线") or T("敌方防线"), 94)
    team.headers, team.rows = {}, {}
    for _, col in ipairs(columns) do
        local slot = S.node(team, col.fight, -16)
        S.box(slot, 0, 0, 25, 28, S.normal, true)
        S.item(slot, col.icon, 0, 0, 26)
        h:Watch(slot, 168, side == 1 and 210 or 116, function()
            return col.title, col.hint, col.note
        end)
        team.headers[col.key] = slot
    end
    for i = 1, 4 do team.rows[i] = makeRow(h, team, side, i) end
    return team
end

local function layout(board, n, fight)
    local height = 33 + n*rowHeight
    for side, team in ipairs(board.teams) do
        team:SetPosition(0, -(side-1)*(height+6))
        team.frame:SetSize(260, height)
        team.frame:SetPosition(0, -height/2)
        for _, col in ipairs(columns) do
            local x = fight and col.fight or col.build
            local header = team.headers[col.key]
            S.show(header, x)
            if x then header:SetPosition(x, -16) end
            for _, row in ipairs(team.rows) do
                local field = row[col.key]
                S.show(field, x)
                if x then field:SetPosition(x, 0) end
            end
        end
    end
    board.n, board.fight = n, fight
end

local function refresh(board, d)
    local fight = d.phase == "fight"
    local playing = d.phase == "build" or fight
    if not playing or board.ticket ~= d.ticket then board.folded = false end
    board.ticket = d.ticket
    local stats = d.standings
    if not playing or not (stats and stats[1] and stats[2]) then
        board:Hide()
        return
    end
    S.show(board, true)
    S.show(board.legend, not fight)
    S.show(board.summary, fight)
    S.show(board.plus, board.folded)
    S.show(board.body, not board.folded)
    for side, total in ipairs(board.totals) do
        total:Write(stats[side].remaining)
    end
    if board.n ~= d.n or board.fight ~= fight then layout(board, d.n, fight) end
    for side, rows in ipairs(board.rows) do
        for i, row in ipairs(rows) do
            local p = i <= d.n and stats[side].lanes[i]
            S.show(row, p)
            row.buff:Refresh(fight and p and p.buff or nil)
            if p then
                local mine = side == 1 and d.me == i
                S.show(row.mine, mine)
                S.show(row.bot, p.bot)
                if p.bot then row.bot:SetTint(unpack(p.ai and S.gold or S.muted)) end
                row.nameLabel:SetColour(mine and S.gold or S.pale)
                local width = row.buff.id and 50 or 70
                if row.lastName ~= p.name or row.nameWidth ~= width then
                    row.lastName, row.nameWidth = p.name, width
                    -- Keep generated names and their lane suffix together.
                    -- Player names can be much longer, so give them a tooltip.
                    row.nameLabel:SetSize(17)
                    row.nameLabel:SetPosition(-100+width/2, 0)
                    if p.ai then row.nameLabel:SetAutoSizingString(nickname(p), width)
                    else row.nameLabel:SetTruncatedString(nickname(p), width, nil, "…") end
                end
                for _, col in ipairs(columns) do row[col.key]:Write(p[col.key]) end
                if fight then row.remaining:SetColour(p.remaining == 0 and S.sea or S.coral) end
            end
        end
    end
end

local function build(h)
    local board = S.node(h.game, 498, 350)
    board.Refresh, board.folded = refresh, false
    local head = S.panel(board, 0, -17, 260, 34)
    local legend = S.node(head, 0, 0)
    board.legend = legend
    S.text(legend, -76, 0, 19, S.gold, T("参战军团"), 93)
    S.box(legend, -19, 0, 6, 6, S.gold)
    S.text(legend, 6, 0, 16, S.pale, T("电脑"))
    S.box(legend, 38, 0, 6, 6, S.muted)
    S.text(legend, 67, 0, 16, S.pale, T("代管"), 45)
    board.summary, board.totals = S.node(head, 0, 0), {}
    S.text(board.summary, -98, 0, 18, S.gold, T("余怪"), 53)
    for side = 1, 2 do
        local x = side == 1 and -49 or 30
        S.text(board.summary, x, 0, 18, colours[side], sides[side], 38)
        board.totals[side] = S.text(board.summary, x+38, 0, 20, S.pale, "", 36)
    end
    board.toggle = S.button(head, 107, 0, 28, 24, 18, nil, function()
        board.folded = not board.folded
        h:Redraw()
    end)
    S.box(board.toggle, 0, 0, 14, 2, S.gold)
    board.plus = S.box(board.toggle, 0, 0, 2, 14, S.gold)
    h:Watch(board.toggle, 168, 210, function()
        return board.folded and T("展开参战面板") or T("收起参战面板"), T("战斗时收起面板仍可查看双方余怪总数")
    end)
    board.body = S.node(board, 0, -39)
    board.teams, board.rows = {}, {}
    for side = 1, 2 do
        local team = makeTeam(h, board.body, side)
        board.teams[side], board.rows[side] = team, team.rows
    end
    board.headers = board.teams[1].headers
    board:Hide()
    return board
end

return {Build = build}
