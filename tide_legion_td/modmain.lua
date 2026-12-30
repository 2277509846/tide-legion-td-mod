local G = GLOBAL
local json = require("json")
local ns = "tide_legion_td_v2"
local T = require("tlt_locale")
local dedicated = G.TheNet:IsDedicated()
T.Configure(GetModConfigData("language"), not dedicated and GetModConfigData("language_override", true) or nil)
local client = not dedicated and require("tlt_client") or nil

Assets = { Asset("ANIM", "anim/gridplacer.zip") }
PrefabFiles = { "tlt_island", "tlt_actor" }
require("tlt_visit").Register(env)
G.STRINGS.NAMES.TLT_ACTOR = T("潮汐军团")

-- One snapshot per recipient. Reassemble only the latest complete state.
-- Register RPCs in the same order on every peer.
local issued, received, pending, current, request = 0, 0, nil, nil, 0
local function deliver(data)
    if client then
        current = data.present and data or nil
        if current then T.View(current) end
        client.Update(current)
    end
end

AddClientModRPCHandler(ns, "state", function(seq, part, count, payload)
    if seq <= received or (pending and pending.seq > seq) then return end
    if not pending or pending.seq ~= seq then
        pending = {seq=seq, parts={}, count=0}
    end
    if pending.parts[part] then return end
    pending.parts[part] = payload
    pending.count = pending.count + 1
    if pending.count == count then
        local data = json.decode(table.concat(pending.parts))
        received, pending = seq, nil
        deliver(data)
    end
end)

-- Gate failures occur before a player has a HUD or a snapshot ticket.
local function alert(code)
    local p = G.ThePlayer
    local talker = p and p.components and p.components.talker
    if talker then talker:Say(T.Message(code),nil,true,true,true) end
end
AddClientModRPCHandler(ns, "alert", alert)
local function sendAlert(player, code)
    if player == G.ThePlayer then
        alert(code)
    else
        SendModRPCToClient(GetClientModRPC(ns, "alert"), player.userid, code)
    end
end

-- Reaction bursts are disposable. They cannot advance snapshot sequencing
-- or replay after leaving the island or entering the next round.
local function effects(ticket, epoch, batch)
    if current and current.ticket==ticket and current.epoch==epoch and current.phase=="fight" then
        client.Effects(batch)
    end
end

AddClientModRPCHandler(ns, "effects", function(ticket, epoch, payload)
    if client then effects(ticket, epoch, json.decode(payload)) end
end)

local function sendEffects(player, ticket, epoch, batch)
    if player == G.ThePlayer then
        effects(ticket, epoch, batch)
    else
        SendModRPCToClient(GetClientModRPC(ns, "effects"), player.userid, ticket, epoch, json.encode(batch))
    end
end

local function transmit(player, state)
    if player == G.ThePlayer then
        deliver(state)
        return
    end
    local body = json.encode(state)
    -- Keep names and notices valid UTF-8 even at an RPC boundary.
    local first, parts = 1, {}
    while first <= #body do
        local last = math.min(first+799, #body)
        while last > first and last < #body do
            local b = string.byte(body, last+1)
            if b < 128 or b >= 192 then break end
            last = last - 1
        end
        parts[#parts+1] = string.sub(body, first, last)
        first = last+1
    end
    issued = issued + 1
    for i=1,#parts do
        SendModRPCToClient(GetClientModRPC(ns, "state"), player.userid,
            issued, i, #parts, parts[i])
    end
end

AddModRPCHandler(ns, "order", function(player, op, a, b, ticket, epoch, serial)
    local game = G.TheWorld and G.TheWorld.components.tlt_game
    if game then game:Request(player, op, a, b, ticket, epoch, serial) end
end)

AddPrefabPostInit("world", function(inst)
    if inst.ismastersim and inst:HasTag("forest") then
        inst:AddComponent("tlt_game")
        inst.components.tlt_game.send = transmit
        inst.components.tlt_game.sendFx = sendEffects
        inst.components.tlt_game.sendAlert = sendAlert
    end
end)

if client then
    client.Install(env, function(op, a, b)
        if not current then return end
        request = request + 1
        SendModRPCToServer(GetModRPC(ns, "order"), op, a or 0, b or 0,
            current.ticket, current.epoch, request)
    end)
    AddPlayerPostInit(function(inst)
        inst:DoTaskInTime(1, function()
            if inst == G.ThePlayer then
                SendModRPCToServer(GetModRPC(ns, "order"), "sync")
            end
        end)
    end)
end
