-- World actors, placement previews and UIAnim portraits share the same
-- native DST builds. The build stays constant when a guard gains a rank.
local D = require("tlt_defs")
local T = require("tlt_locale")
local Art = {}
local banks = {
    -- Native idle bounds in animation pixels; the marker uses a fixed height
    -- so it doesn't bounce with the sprite during attacks.
    rocky = { 602 },
    beefalo = { 641, six = true, hide = { "HEAT" } },
    pigman = { 361, walk = "run_loop", hide = { "hat", "ARM_carry", "ARM_carry_up" } },
    hound = { 359, idle = "idle", walk = "run_loop" },
    spider = { 248, idle = "idle" },
    knight = { 653 },
    walrus = { 350, walk = "run_loop", strike = "atk_dart" },
    bishop = { 642 },
    lightning_goat = { 790, walk = "walk" },
    slurtle = { 310, idle = "idle" },
    tallbird = { 784, idle = "idle", hide = { "beakfull" } },
    manrabbit = { 430, walk = "run_loop", hide = { "hat", "ARM_carry", "HAIR_HAT" } },
    goosemoose = { 1412, idle = "idle", walk = "hop" },
    deerclops = { 1167, hide = { "head_neutral" } },
    bearger = { 1415 },
    dragonfly = { 956, six = true, idle = "idle", walk = "walk" },
    Pig_King = { 779, idle = "idle", walk = "idle", strike = "happy" },
}

-- Fixed network order. The same bank can use several native builds, so
-- select symbols shared by their idle, walk and attack animations.
local accents = {
    { "rocky", "claw_big_art", "claw_small_art" },
    { "beefalo", "beefalo_antler" },
    { "pigman", "pig_arm", "pig_torso" },
    { "hound", "hound_ear", "hound_upperjaw" },
    { "spider", "body" },
    { "knight", "skull", "neck" },
    { "walrus", "pig_arm", "pig_torso" },
    { "bishop", "bulb", "wing" },
    { "lightning_goat", "lightning_goat_horn", "lightning_goat_neck" },
    { "slurtle", "shell" },
    { "tallbird", "wing", "beak" },
    { "manrabbit", "manrabbit_ear" },
    { "goosemoose", "goosemoose_wing" },
    { "deerclops", "deerclops_antler" },
    { "bearger", "bearger_hand" },
    { "dragonfly", "dragonfly_wing_fly", "dragonfly_tail" },
}
for i, group in ipairs(accents) do banks[group[1]].accent = i end

-- More saturated than the text colours, especially to separate water and ice
-- on dark native sprites. Keep the rest of the body and the team tint intact.
local pigments = {
    { .08, .49, 1 }, { 1, .28, .055 }, { .56, 1, .98 }, { .72, .28, 1 },
}
function Art.Style(art, element)
    local group = banks[art.bank].accent
    return group and D.elements[element] and (group - 1) * 4 + element or 0
end

function Art.Accent(state, style)
    local group = accents[math.floor((style - 1) / 4) + 1]
    if not group then return end
    local element = (style - 1) % 4 + 1
    local c = pigments[element]
    for i = 2, #group do
        state:SetSymbolMultColour(group[i], c[1] * .72, c[2] * .72, c[3] * .72, 1)
        state:SetSymbolAddColour(group[i], c[1] * .39, c[2] * .39, c[3] * .39, 0)
    end
    return element
end

local function look(bank, build, size, tint)
    local def = banks[bank]
    return {
        bank = bank, build = build, size = size, tint = tint,
        idle = def.idle or "idle_loop", walk = def.walk or "walk_loop",
        strike = def.strike or "atk", six = def.six, hide = def.hide,
        height = def[1] * size / 150,
    }
end

local guards = {
    look("rocky", "rocky", .52),
    look("beefalo", "beefalo_build", .56),
    look("pigman", "pig_guard_build", .89),
    look("hound", "hound_ocean", .76),
    look("spider", "spider_warrior_build", 1.03, { .9, 1, .94 }),
    look("knight", "knight_nightmare", .55, { 1, .91, .96 }),
    look("walrus", "walrus_build", .83),
    look("bishop", "bishop_build", .55, { .88, .96, 1 }),
    look("bishop", "bishop_nightmare", .56, { 1, .92, .87 }),
    look("spider", "spider_wolf_build", 1, { .91, 1, .94 }),
    look("pigman", "pigspotted_build", .97, { 1, .96, .88 }),
    look("lightning_goat", "lightning_goat_shocked_build", .49, { .95, .9, 1 }),
}
local foot = look("pigman", "merm_mummy_build", .75)
local tank = look("pigman", "merm_guard_build", .93)
local mage = look("pigman", "merm_lunar_build", .86)
local shell = look("slurtle", "slurtle", .83)
local knight = look("knight", "knight_build", .54)
local hare = look("manrabbit", "manrabbit_build", .68)
local spider = look("spider", "spider_build", .87)
local bird = look("tallbird", "ds_tallbird_basic", .46)
local red = look("hound", "hound_red_ocean", .76)
local ice = look("hound", "hound_ice_ocean", .76)
local sends = {
    foot, shell, bird, mage, red,
    look("knight", "knight_nightmare", .77, { 1, .94, .88 }),
}
-- Use different silhouettes in the two ranks, even when their elements
-- match. The small wave header keeps its original representative.
local archer, bishop, shade = guards[7], guards[8], guards[9]
local names = {
    [foot]="潮涌鱼人", [tank]="鱼人卫兵", [shell]="甲壳爬兵", [hare]="兔人前锋",
    [knight]="发条骑士", [spider]="蜘蛛", [bird]="高脚鸟", [red]="赤牙猎犬", [ice]="苍牙猎犬",
    [mage]="月亮鱼人", [archer]="海象吹箭手", [bishop]="发条主教", [shade]="暗影主教",
}
local function pair(melee, ranged, showRanged)
    return {melee=melee, ranged=ranged, preview=showRanged and ranged or melee}
end
local waves = {
    pair(foot, archer), pair(shell, mage), pair(ice, bishop), pair(spider, mage, true), pair(tank, shade),
    pair(spider, archer), pair(hare, bishop), pair(knight, shade), pair(bird, mage, true), pair(ice, archer),
    pair(red, bishop), pair(tank, archer), pair(knight, bishop, true), pair(bird, shade), pair(shell, archer),
    pair(hare, archer, true), pair(ice, mage), pair(knight, bishop), pair(red, shade, true), pair(shell, mage, true),
}
local bosses = {
    [5] = look("goosemoose", "goosemoose_build", .38),
    [10] = look("deerclops", "deerclops_build", .47),
    [15] = look("bearger", "bearger_build", .40),
    [20] = look("dragonfly", "dragonfly_fire_build", .61),
}
local royal = look("Pig_King", "Pig_King", .83)

function Art.Get(kind, id, boss, level, role)
    if kind == "guard" then return guards[id] end
    if kind == "king" then return royal end
    if kind == "send" then return sends[id] end
    if kind == "creep" then
        if (boss or role == "boss") and bosses[id] then return bosses[id] end
        return waves[id] and waves[id][role or "preview"]
    end
end

function Art.CreepName(id, role)
    if role == "boss" then return D.waves[id].name end
    return T(names[Art.Get("creep", id, false, nil, role)])
end

-- Apply the rank multiplier once to both the sprite and its overhead meter.
function Art.LevelScale(level)
    return 1 + .085 * ((level or 1) - 1)
end

function Art.Apply(state, art, element)
    state:SetBank(art.bank)
    state:SetBuild(art.build)
    if art.hide then
        for _, symbol in ipairs(art.hide) do state:Hide(symbol) end
    end
    local c = art.tint
    if c then state:SetMultColour(c[1], c[2], c[3], 1)
    else state:SetMultColour(1, 1, 1, 1) end
    if element then Art.Accent(state, Art.Style(art, element)) end
    state:PlayAnimation(art.idle, true)
end
return Art
