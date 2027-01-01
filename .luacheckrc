std = "lua51"
max_line_length = 130
self = false
codes = true
globals = { "GoblinDashDB", "SLASH_GOBLINDASH1", "SLASH_GOBLINDASH2", "SlashCmdList", "GoblinDash_OnCompartmentClick" }
read_globals = {
	"BNGetNumFriends", "C_BattleNet", "C_ChatInfo", "C_DateAndTime", "C_GuildInfo", "C_Map", "C_TaxiMap", "C_Timer", "CreateFrame", "Enum",
	"GameTooltip", "GetBuildInfo", "GetChannelList", "GetChannelName", "GetCursorPosition", "GetGuildInfo", "GetGuildRosterInfo",
	"GetLocale", "GetNumGuildMembers",
	"GetNumRoutes", "GetPhysicalScreenSize", "GetRealmName", "GetServerTime", "GetTaxiMapID", "GetTime", "InCombatLockdown",
	"IsAltKeyDown", "IsControlKeyDown", "IsInGuild", "IsInInstance", "JoinTemporaryChannel", "LeaveChannelByName", "Minimap",
	"NUM_CHAT_WINDOWS", "NumTaxiNodes", "PlaySoundFile", "RemoveChatWindowChannel", "Settings", "StaticPopup_Hide",
	"TaxiGetNodeSlot",
	"TaxiNodeGetType", "TaxiNodeName", "TaxiRequestEarlyLanding", "UIParent", "UnitFactionGroup", "UnitGUID", "UnitName",
	"UnitOnTaxi", "WOW_PROJECT_ID", "date", "geterrorhandler", "hooksecurefunc", "issecretvalue", "wipe",
}
files["tests/**"] = { ignore = { "111", "112", "113", "121", "122", "131", "142", "143" } }
