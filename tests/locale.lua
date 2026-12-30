-- A new Lua state (catalogue reset) simulates each player's game.
package.path = "tide_legion_td/scripts/?.lua;"..package.path
dofile("tide_legion_td/modinfo.lua")
assert(configuration_options[1].name=="language" and configuration_options[1].default=="en")
assert(configuration_options[2].name=="language_override" and configuration_options[2].client
    and configuration_options[2].default=="server")
local T = require("tlt_locale")
assert(T.en)
for _,case in ipairs({
    {"en","server",true}, {"zh","server",false}, {"en","zh",false}, {"zh","en",true},
    {"bad","bad",true}, {nil,nil,true},
}) do
    T.Configure(case[1],case[2])
    assert(T.en==case[3])
    package.loaded.tlt_defs, package.loaded.tlt_art = nil, nil
    local D, Art = require("tlt_defs"),require("tlt_art")
    local function localized(str)
        assert(str and #str>0 and (not not str:find("[\228-\233]"))~=T.en,str)
    end
    assert(D.units[1].name==(T.en and "Stoneguard" or "岩甲守卫"))
    for _,list in ipairs({D.units,D.sends,D.waves,D.reactions,D.elements}) do
        for _,spec in ipairs(list) do
            localized(spec.name)
            if spec.desc then localized(spec.desc) end
            if spec.hint then localized(spec.hint) end
            if spec.attack then localized(T(spec.attack)) localized(T(spec.armor)) end
        end
    end
    for i=1,20 do
        localized(Art.CreepName(i,"melee"))
        localized(Art.CreepName(i,"ranged"))
    end
    for id,spec in ipairs(require("tlt_buffs").defs) do
        local name,desc=T.Buff(id)
        localized(name)
        localized(desc)
        assert(desc:find(spec.value.."%",1,true))
        if spec.control then assert(desc:find(spec.control.."%",1,true)) end
        if spec.period then assert(desc:find(T.en and "every 5 seconds" or "每 5 秒",1,true)) end
    end
    local v={notice=T.Code("金币不足"),people={{name="电脑 1"},{ai=true}},
        standings={{lanes={{ai=false,bot=true,name="AI 1"}}},{lanes={{ai=true}}}}}
    T.View(v)
    assert(v.notice==T("金币不足") and v.people[1].name=="电脑 1")
    assert(v.people[2].name==T("电脑 %d",2))
    assert(v.standings[1].lanes[1].name=="AI 1")
    assert(v.standings[2].lanes[1].name==T("敌军电脑 %d",1))
end
print("English default, server language, personal overrides, HUD data and buff text passed")
