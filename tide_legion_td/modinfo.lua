name = "Tide Legion TD · 潮汐军团"
description = [[Defend your throne in 20 waves with 1–4 players and AI allies. Pick one of three buffs each wave. Right-click the Tide Gate near spawn. Use a default surface with ocean. All players need this mod. English by default, configurable per player.
1～4 人合作守王，电脑补位。20 波双元素混编，每波免费三选一。右键出生点旁的潮汐之门登岛。新世界保留海洋，已有潮汐岛可续玩。全员需安装同版模组，默认英文，可在模组设置选择简体中文。]]
author = "Tide Legion TD"
version = "2.6.2"
icon_atlas = "modicon.xml"
icon = "modicon.tex"
api_version = 10
dst_compatible = true
dont_starve_compatible = false
reign_of_giants_compatible = false
client_only_mod = false
all_clients_require_mod = true
server_filter_tags = { "潮汐军团", "Tide Legion TD", "合作塔防" }
configuration_options = {
    {
        name = "language",
        label = "Server Language / 房间语言",
        hover = "Default for this world. / 房主在世界的模组设置中选择默认语言。",
        options = {
            {description="English", data="en"},
            {description="简体中文", data="zh"},
        },
        default = "en",
    },
    {
        name = "language_override",
        label = "Personal Language / 个人语言",
        hover = "Only affects your screen. Rejoin to apply. / 仅影响本机，重新进入世界生效。",
        client = true,
        options = {
            {description="Follow Server / 跟随房间", data="server"},
            {description="English", data="en"},
            {description="简体中文", data="zh"},
        },
        default = "server",
    },
}
