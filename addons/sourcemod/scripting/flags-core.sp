#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <flags-core>
#include <printer>

#define DB_CFG_NAME       "flags-core"
#define FLAGS_TAG         "[Flags]"
#define FLAGS_MAXLEN      32
#define PLUGIN_MAXLEN     64
#define COMPOSITE_KEY_MAX 64
#define QUERY_MAX         2048

Database gH_DB;

char gS_Map[PLATFORM_MAX_PATH];
char gS_PreviousMap[PLATFORM_MAX_PATH];

Handle gH_Forwards_OnDatabaseLoaded;
Handle gH_Forwards_OnClientLoaded;
Handle gH_Forwards_OnNewMapStarted;
Handle gH_Forwards_OnFlagsGranted;
Handle gH_Forwards_OnFlagsRemoved;

// Cache keyed by "<steamid>:<plugin>".
StringMap gSM_Flags;
StringMap gSM_Limits;

printer_colors_t gS_Colors;

enum struct flags_regplugin_t
{
    char sPluginID[64];
    char sDisplayName[64];
    char sAvailableFlags[32];
    bool bHasLimit;
    char sLimitDesc[64];
    int  iLimitMax;
}

ArrayList gA_RegisteredPlugins;

// Admin menu state.
int gI_MenuTargetSteamID[MAXPLAYERS + 1];
char gS_MenuTargetName[MAXPLAYERS + 1][MAX_NAME_LENGTH];
int gI_MenuPluginIndex[MAXPLAYERS + 1];

enum FlagsConfirmAction
{
    Confirm_None = 0,
    Confirm_GrantAllPlayers,
    Confirm_RemoveAllPlayers,
    Confirm_GrantAllPlugins,
    Confirm_RemoveAllPlugins,
}

FlagsConfirmAction gI_ConfirmAction[MAXPLAYERS + 1];

// Cached steamid per client, so the cache can be dropped on disconnect.
int gI_ClientSteamID[MAXPLAYERS + 1];

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("Flags_GrantBySteamID", Native_GrantBySteamID);
    CreateNative("Flags_SetFlagsBySteamID", Native_SetFlagsBySteamID);
    CreateNative("Flags_AddFlagsBySteamID", Native_AddFlagsBySteamID);
    CreateNative("Flags_RemoveFlagsBySteamID", Native_RemoveFlagsBySteamID);
    CreateNative("Flags_SetLimitBySteamID", Native_SetLimitBySteamID);
    CreateNative("Flags_GetBySteamID", Native_GetBySteamID);
    CreateNative("Flags_HasBySteamID", Native_HasBySteamID);
    CreateNative("Flags_DeleteBySteamID", Native_DeleteBySteamID);
    CreateNative("Flags_LoadAllForSteamID", Native_LoadAllForSteamID);

    CreateNative("Flags_GrantForClient", Native_GrantForClient);
    CreateNative("Flags_SetFlagsForClient", Native_SetFlagsForClient);
    CreateNative("Flags_AddFlagsForClient", Native_AddFlagsForClient);
    CreateNative("Flags_RemoveFlagsForClient", Native_RemoveFlagsForClient);
    CreateNative("Flags_SetLimitForClient", Native_SetLimitForClient);
    CreateNative("Flags_GetForClient", Native_GetForClient);
    CreateNative("Flags_HasForClient", Native_HasForClient);
    CreateNative("Flags_DeleteForClient", Native_DeleteForClient);
    CreateNative("Flags_LoadForClient", Native_LoadForClient);

    CreateNative("Flags_InvalidateCache", Native_InvalidateCache);

    CreateNative("Flags_RegisterPlugin", Native_RegisterPlugin);
    CreateNative("Flags_GetRegisteredPluginCount", Native_GetRegisteredPluginCount);

    gH_Forwards_OnDatabaseLoaded = CreateGlobalForward("Flags_OnFlagsDatabaseLoaded", ET_Ignore);
    gH_Forwards_OnClientLoaded = CreateGlobalForward("Flags_OnFlagsClientLoaded", ET_Ignore, Param_Cell);
    gH_Forwards_OnNewMapStarted = CreateGlobalForward("Flags_OnNewMapStarted", ET_Ignore);
    gH_Forwards_OnFlagsGranted = CreateGlobalForward("Flags_OnFlagsGranted", ET_Ignore, Param_Cell, Param_String, Param_String, Param_Cell, Param_Cell);
    gH_Forwards_OnFlagsRemoved = CreateGlobalForward("Flags_OnFlagsRemoved", ET_Ignore, Param_Cell, Param_String);

    RegPluginLibrary("flags-core");

    return APLRes_Success;
}

public Plugin myinfo =
{
    name        = "[core] flags",
    author      = "happydez",
    description = "✿˘✧.*☆*✲☆⋆❤˘━✧.*",
    version     = "1.1.0",
    url         = "https://github.com/happydez"
};

public void OnPluginStart()
{
    gA_RegisteredPlugins = new ArrayList(sizeof(flags_regplugin_t));

    CreateCaches();
    SQL_DBConnect();

    RegAdminCmd("sm_flags_add", Command_FlagsAdd, ADMFLAG_RCON, "sm_flags_add <steamid> <plugin> <flags> [limit]");
    RegAdminCmd("sm_flags_del", Command_FlagsDel, ADMFLAG_RCON, "sm_flags_del <steamid> <plugin>");
    RegAdminCmd("sm_flags_inf", Command_FlagsInfo, ADMFLAG_RCON, "sm_flags_inf <steamid> <plugin>");
    RegAdminCmd("sm_flags_group", Command_FlagsGroup, ADMFLAG_RCON, "sm_flags_group <steamid> <group>");

    RegAdminCmd("sm_flags", Command_Flags, ADMFLAG_RCON, "Open Flags admin menu");

    PP_GetColors(gS_Colors);
}

public void PP_OnColorsLoaded()
{
    PP_GetColors(gS_Colors);
}

public any Native_RegisterPlugin(Handle plugin, int numParams)
{
    char pluginID[64], displayName[64], availableFlags[32], limitDesc[64];
    GetNativeString(1, pluginID, sizeof(pluginID));
    GetNativeString(2, displayName, sizeof(displayName));
    GetNativeString(3, availableFlags, sizeof(availableFlags));
    bool hasLimit = GetNativeCell(4);
    GetNativeString(5, limitDesc, sizeof(limitDesc));
    int limitMax = GetNativeCell(6);

    for (int i = 0; i < gA_RegisteredPlugins.Length; i++)
    {
        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(i, rp);

        if (StrEqual(rp.sPluginID, pluginID))
        {
            strcopy(rp.sDisplayName, sizeof(rp.sDisplayName), displayName);
            strcopy(rp.sAvailableFlags, sizeof(rp.sAvailableFlags), availableFlags);
            rp.bHasLimit = hasLimit;
            strcopy(rp.sLimitDesc, sizeof(rp.sLimitDesc), limitDesc);
            rp.iLimitMax = limitMax;
            gA_RegisteredPlugins.SetArray(i, rp);

            return i;
        }
    }

    flags_regplugin_t rp;
    strcopy(rp.sPluginID, sizeof(rp.sPluginID), pluginID);
    strcopy(rp.sDisplayName, sizeof(rp.sDisplayName), displayName);
    strcopy(rp.sAvailableFlags, sizeof(rp.sAvailableFlags), availableFlags);
    rp.bHasLimit = hasLimit;
    strcopy(rp.sLimitDesc, sizeof(rp.sLimitDesc), limitDesc);
    rp.iLimitMax = limitMax;

    return gA_RegisteredPlugins.PushArray(rp);
}

public any Native_GetRegisteredPluginCount(Handle plugin, int numParams)
{
    return gA_RegisteredPlugins.Length;
}

public Action Command_Flags(int client, int args)
{
    if (client == 0)
    {
        ReplyToCommand(client, "[flags] This command can only be used in-game");

        return Plugin_Handled;
    }

    Flags_OpenPlayerMenu(client);

    return Plugin_Handled;
}

void Flags_OpenPlayerMenu(int client)
{
    Menu menu = new Menu(Menu_SelectPlayer_Handler);
    menu.SetTitle("Flags Admin\nSelect a player:\n \n");

    menu.AddItem("grant_all", "Grant ALL Players Full Access");
    menu.AddItem("remove_all", "Remove ALL Players Access\n \n");

    char info[16], display[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || IsFakeClient(i))
        {
            continue;
        }

        int steam = GetSteamAccountID(i);
        if (steam == 0)
        {
            continue;
        }

        IntToString(steam, info, sizeof(info));
        FormatEx(display, sizeof(display), "%N (%d)", i, steam);
        menu.AddItem(info, display);
    }

    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Menu_SelectPlayer_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        if (StrEqual(info, "grant_all"))
        {
            Flags_OpenConfirmMenu(client, Confirm_GrantAllPlayers);

            return 0;
        }

        if (StrEqual(info, "remove_all"))
        {
            Flags_OpenConfirmMenu(client, Confirm_RemoveAllPlayers);

            return 0;
        }

        int steamid = StringToInt(info);
        gI_MenuTargetSteamID[client] = steamid;

        int tgt = Flags_FindClientBySteamID(steamid);
        if (tgt != -1)
        {
            GetClientName(tgt, gS_MenuTargetName[client], MAX_NAME_LENGTH);
        }
        else
        {
            FormatEx(gS_MenuTargetName[client], MAX_NAME_LENGTH, "SteamID:%d", steamid);
        }

        Flags_OpenPluginListMenu(client);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void Flags_OpenPluginListMenu(int client)
{
    int steamid = gI_MenuTargetSteamID[client];

    Menu menu = new Menu(Menu_SelectPlugin_Handler);
    menu.SetTitle("Flags - Plugins for: %s\n \n", gS_MenuTargetName[client]);

    menu.AddItem("grant_all", "Grant ALL plugins");
    menu.AddItem("remove_all", "Remove ALL plugins\n \n");

    for (int i = 0; i < gA_RegisteredPlugins.Length; i++)
    {
        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(i, rp);

        char flags[FLAGS_MAXLEN];
        int lim;
        bool cached = Cache_Get(steamid, rp.sPluginID, flags, sizeof(flags), lim);

        char display[128], idx[8];
        IntToString(i, idx, sizeof(idx));

        if (!cached)
        {
            FormatEx(display, sizeof(display), "%s (no access)", rp.sDisplayName);
        }
        else if (rp.bHasLimit)
        {
            if (lim == -1)
            {
                FormatEx(display, sizeof(display), "%s (flags: %s, lim: inf)", rp.sDisplayName, (strlen(flags) > 0 ? flags : "-"));
            }
            else
            {
                FormatEx(display, sizeof(display), "%s (flags: %s, lim: %d)", rp.sDisplayName, (strlen(flags) > 0 ? flags : "-"), lim);
            }
        }
        else
        {
            FormatEx(display, sizeof(display), "%s (flags: %s)", rp.sDisplayName, (strlen(flags) > 0 ? flags : "-"));
        }

        menu.AddItem(idx, display);
    }

    menu.ExitBackButton = true;
    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Menu_SelectPlugin_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        if (StrEqual(info, "grant_all"))
        {
            Flags_OpenConfirmMenu(client, Confirm_GrantAllPlugins);

            return 0;
        }

        if (StrEqual(info, "remove_all"))
        {
            Flags_OpenConfirmMenu(client, Confirm_RemoveAllPlugins);

            return 0;
        }

        gI_MenuPluginIndex[client] = StringToInt(info);
        Flags_OpenPluginActionsMenu(client);
    }
    else if (action == MenuAction_Cancel)
    {
        if (item == MenuCancel_ExitBack)
        {
            Flags_OpenPlayerMenu(client);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void Flags_OpenConfirmMenu(int client, FlagsConfirmAction confirm)
{
    gI_ConfirmAction[client] = confirm;

    char title[192];
    switch (confirm)
    {
        case Confirm_GrantAllPlayers:
        {
            FormatEx(title, sizeof(title), "Grant ALL online players full access?\nApplies to every player currently online.\n \n");
        }
        case Confirm_RemoveAllPlayers:
        {
            FormatEx(title, sizeof(title), "Remove access from ALL online players?\nApplies to every player currently online.\n \n");
        }
        case Confirm_GrantAllPlugins:
        {
            FormatEx(title, sizeof(title), "Grant ALL plugins to %s?\n \n", gS_MenuTargetName[client]);
        }
        case Confirm_RemoveAllPlugins:
        {
            FormatEx(title, sizeof(title), "Remove ALL plugins from %s?\n \n", gS_MenuTargetName[client]);
        }
        default:
        {
            gI_ConfirmAction[client] = Confirm_None;

            return;
        }
    }

    Menu menu = new Menu(Menu_Confirm_Handler);
    menu.SetTitle(title);

    menu.AddItem("yes", "Yes");
    menu.AddItem("no", "No");

    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

void Flags_ReturnFromConfirm(int client, FlagsConfirmAction confirm)
{
    switch (confirm)
    {
        case Confirm_GrantAllPlugins, Confirm_RemoveAllPlugins:
        {
            Flags_OpenPluginListMenu(client);
        }
        default:
        {
            Flags_OpenPlayerMenu(client);
        }
    }
}

public int Menu_Confirm_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[8];
        menu.GetItem(item, info, sizeof(info));

        FlagsConfirmAction confirm = gI_ConfirmAction[client];
        gI_ConfirmAction[client] = Confirm_None;

        if (StrEqual(info, "yes"))
        {
            switch (confirm)
            {
                case Confirm_GrantAllPlayers:
                {
                    BulkGrantAllPlayers(client);
                }
                case Confirm_RemoveAllPlayers:
                {
                    BulkRemoveAllPlayers();
                }
                case Confirm_GrantAllPlugins:
                {
                    BulkGrantAllPluginsForPlayer(client, gI_MenuTargetSteamID[client]);
                }
                case Confirm_RemoveAllPlugins:
                {
                    BulkRemoveAllPluginsForPlayer(gI_MenuTargetSteamID[client]);
                }
            }
        }

        Flags_ReturnFromConfirm(client, confirm);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void Flags_OpenPluginActionsMenu(int client)
{
    int steamid = gI_MenuTargetSteamID[client];
    int pluginIdx = gI_MenuPluginIndex[client];

    if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
    {
        Flags_OpenPluginListMenu(client);

        return;
    }

    flags_regplugin_t rp;
    gA_RegisteredPlugins.GetArray(pluginIdx, rp);

    char curFlags[FLAGS_MAXLEN];
    int curLimit;
    if (!Cache_Get(steamid, rp.sPluginID, curFlags, sizeof(curFlags), curLimit))
    {
        curFlags[0] = '\0';
        curLimit = 0;
    }

    Menu menu = new Menu(Menu_PluginActions_Handler);

    char limitDisplay[16];
    if (curLimit == -1)
    {
        FormatEx(limitDisplay, sizeof(limitDisplay), "Unlimited");
    }
    else
    {
        FormatEx(limitDisplay, sizeof(limitDisplay), "%d", curLimit);
    }

    if (rp.bHasLimit)
    {
        menu.SetTitle("%s for: %s\nFlags: %s | Limit: %s\n \n", rp.sDisplayName, gS_MenuTargetName[client], (strlen(curFlags) > 0 ? curFlags : "-"), limitDisplay);
    }
    else
    {
        menu.SetTitle("%s for: %s\nFlags: %s\n \n", rp.sDisplayName, gS_MenuTargetName[client], (strlen(curFlags) > 0 ? curFlags : "-"));
    }

    menu.AddItem("grant_all", "Grant All Flags");
    menu.AddItem("remove_all", "Remove All Flags\n \n");
    menu.AddItem("flags", "Manage Flags");

    if (rp.bHasLimit)
    {
        menu.AddItem("limits", "Manage Limits");
    }

    menu.ExitBackButton = true;
    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Menu_PluginActions_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        int steamid = gI_MenuTargetSteamID[client];
        int pluginIdx = gI_MenuPluginIndex[client];

        if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
        {
            Flags_OpenPluginListMenu(client);

            return 0;
        }

        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(pluginIdx, rp);

        int grantedBy = GetClientSteamAccountID(client);

        if (StrEqual(info, "grant_all"))
        {
            char allFlags[FLAGS_MAXLEN];
            BuildAllFlagsForPlugin(pluginIdx, allFlags, sizeof(allFlags));

            int defaultLimit = rp.bHasLimit ? rp.iLimitMax : 0;

            Cache_Set(steamid, rp.sPluginID, allFlags, defaultLimit);
            DB_Upsert(grantedBy, steamid, rp.sPluginID, allFlags, defaultLimit);
            Flags_OpenPluginActionsMenu(client);

            return 0;
        }

        if (StrEqual(info, "remove_all"))
        {
            DB_Delete(steamid, rp.sPluginID);
            Cache_Invalidate(steamid, rp.sPluginID);
            Flags_OpenPluginActionsMenu(client);

            return 0;
        }

        if (StrEqual(info, "flags"))
        {
            Flags_OpenFlagsSubMenu(client);

            return 0;
        }

        if (StrEqual(info, "limits"))
        {
            Flags_OpenLimitsSubMenu(client);

            return 0;
        }
    }
    else if (action == MenuAction_Cancel)
    {
        if (item == MenuCancel_ExitBack)
        {
            Flags_OpenPluginListMenu(client);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void Flags_OpenFlagsSubMenu(int client)
{
    int steamid = gI_MenuTargetSteamID[client];
    int pluginIdx = gI_MenuPluginIndex[client];

    if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
    {
        Flags_OpenPluginActionsMenu(client);

        return;
    }

    flags_regplugin_t rp;
    gA_RegisteredPlugins.GetArray(pluginIdx, rp);

    char curFlags[FLAGS_MAXLEN];
    int curLimit;
    if (!Cache_Get(steamid, rp.sPluginID, curFlags, sizeof(curFlags), curLimit))
    {
        curFlags[0] = '\0';
    }

    Menu menu = new Menu(Menu_FlagsSub_Handler);
    menu.SetTitle("%s - Flags\nPlayer: %s\nCurrent: %s\n \n", rp.sDisplayName, gS_MenuTargetName[client], (strlen(curFlags) > 0 ? curFlags : "-"));

    int flen = strlen(rp.sAvailableFlags);
    char itemInfo[8], itemDisplay[32];

    for (int i = 0; i < flen; i++)
    {
        int c = rp.sAvailableFlags[i];
        bool isOn = (FindCharInString(curFlags, c, false) != -1);

        FormatEx(itemInfo, sizeof(itemInfo), "f_%c", c);
        FormatEx(itemDisplay, sizeof(itemDisplay), "%c %s", c, isOn ? "[+]" : "[-]");
        menu.AddItem(itemInfo, itemDisplay);
    }

    menu.ExitBackButton = true;
    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Menu_FlagsSub_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        int steamid = gI_MenuTargetSteamID[client];
        int pluginIdx = gI_MenuPluginIndex[client];

        if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
        {
            Flags_OpenPluginActionsMenu(client);

            return 0;
        }

        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(pluginIdx, rp);

        int grantedBy = GetClientSteamAccountID(client);

        if (info[0] == 'f' && info[1] == '_')
        {
            int letter = info[2];

            char curFlags[FLAGS_MAXLEN];
            int curLimit;
            if (!Cache_Get(steamid, rp.sPluginID, curFlags, sizeof(curFlags), curLimit))
            {
                curFlags[0] = '\0';
                curLimit = 0;
            }

            char letterStr[2];
            letterStr[0] = letter;
            letterStr[1] = '\0';

            char newFlags[FLAGS_MAXLEN];
            bool isOn = (FindCharInString(curFlags, letter, false) != -1);
            if (isOn)
            {
                RemoveFlags(curFlags, letterStr, newFlags);
            }
            else
            {
                MergeFlags(curFlags, letterStr, newFlags);
            }

            if (strlen(newFlags) == 0)
            {
                Cache_Invalidate(steamid, rp.sPluginID);
                DB_Delete(steamid, rp.sPluginID);
            }
            else
            {
                Cache_Set(steamid, rp.sPluginID, newFlags, curLimit);
                DB_SetFlags(grantedBy, steamid, rp.sPluginID, newFlags);
            }

            Flags_OpenFlagsSubMenu(client);

            return 0;
        }
    }
    else if (action == MenuAction_Cancel)
    {
        if (item == MenuCancel_ExitBack)
        {
            Flags_OpenPluginActionsMenu(client);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void Flags_OpenLimitsSubMenu(int client)
{
    int steamid = gI_MenuTargetSteamID[client];
    int pluginIdx = gI_MenuPluginIndex[client];

    if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
    {
        Flags_OpenPluginActionsMenu(client);

        return;
    }

    flags_regplugin_t rp;
    gA_RegisteredPlugins.GetArray(pluginIdx, rp);

    char curFlags[FLAGS_MAXLEN];
    int curLimit;
    if (!Cache_Get(steamid, rp.sPluginID, curFlags, sizeof(curFlags), curLimit))
    {
        curLimit = 0;
    }

    Menu menu = new Menu(Menu_LimitsSub_Handler);

    char limitDisplay[16];
    if (curLimit == -1)
    {
        FormatEx(limitDisplay, sizeof(limitDisplay), "Unlimited");
    }
    else
    {
        FormatEx(limitDisplay, sizeof(limitDisplay), "%d", curLimit);
    }

    menu.SetTitle("%s - Limits\nPlayer: %s\n%s: %s\n \n", rp.sDisplayName, gS_MenuTargetName[client], rp.sLimitDesc, limitDisplay);

    char maxDisplay[32];
    menu.AddItem("l_+1", "+1");
    menu.AddItem("l_+10", "+10");
    menu.AddItem("l_-1", "-1");
    menu.AddItem("l_-10", "-10");
    menu.AddItem("l_0", "Set to 0");

    FormatEx(maxDisplay, sizeof(maxDisplay), "Set to Max (%d)", rp.iLimitMax);
    menu.AddItem("l_max", maxDisplay);
    menu.AddItem("l_inf", "Set to Unlimited");

    menu.ExitBackButton = true;
    menu.ExitButton = true;
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Menu_LimitsSub_Handler(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        int steamid = gI_MenuTargetSteamID[client];
        int pluginIdx = gI_MenuPluginIndex[client];

        if (pluginIdx < 0 || pluginIdx >= gA_RegisteredPlugins.Length)
        {
            Flags_OpenPluginActionsMenu(client);

            return 0;
        }

        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(pluginIdx, rp);

        int grantedBy = GetClientSteamAccountID(client);

        if (info[0] == 'l' && info[1] == '_')
        {
            char curFlags[FLAGS_MAXLEN];
            int curLimit;
            if (!Cache_Get(steamid, rp.sPluginID, curFlags, sizeof(curFlags), curLimit))
            {
                curFlags[0] = '\0';
                curLimit = 0;
            }

            char op[8];
            strcopy(op, sizeof(op), info[2]);

            int newLimit = curLimit;
            if (StrEqual(op, "+1"))
            {
                newLimit += 1;
            }
            else if (StrEqual(op, "+10"))
            {
                newLimit += 10;
            }
            else if (StrEqual(op, "-1"))
            {
                newLimit -= 1;
            }
            else if (StrEqual(op, "-10"))
            {
                newLimit -= 10;
            }
            else if (StrEqual(op, "0"))
            {
                newLimit = 0;
            }
            else if (StrEqual(op, "max"))
            {
                newLimit = rp.iLimitMax;
            }
            else if (StrEqual(op, "inf"))
            {
                newLimit = -1;
            }

            if (newLimit != -1)
            {
                if (newLimit < 0)
                {
                    newLimit = 0;
                }

                if (rp.iLimitMax > 0 && newLimit > rp.iLimitMax)
                {
                    newLimit = rp.iLimitMax;
                }
            }

            Cache_Set(steamid, rp.sPluginID, curFlags, newLimit);
            DB_SetLimit(grantedBy, steamid, rp.sPluginID, newLimit);
            Flags_OpenLimitsSubMenu(client);

            return 0;
        }
    }
    else if (action == MenuAction_Cancel)
    {
        if (item == MenuCancel_ExitBack)
        {
            Flags_OpenPluginActionsMenu(client);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

void BuildAllFlagsForPlugin(int pluginIdx, char[] out, int maxlen)
{
    flags_regplugin_t rp;
    gA_RegisteredPlugins.GetArray(pluginIdx, rp);
    strcopy(out, maxlen, rp.sAvailableFlags);
}

void BulkGrantAllPlayers(int admin)
{
    int grantedBy = GetClientSteamAccountID(admin);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || IsFakeClient(i))
        {
            continue;
        }

        int steam = GetSteamAccountID(i);
        if (steam == 0)
        {
            continue;
        }

        for (int p = 0; p < gA_RegisteredPlugins.Length; p++)
        {
            flags_regplugin_t rp;
            gA_RegisteredPlugins.GetArray(p, rp);

            char allFlags[FLAGS_MAXLEN];
            BuildAllFlagsForPlugin(p, allFlags, sizeof(allFlags));

            int defaultLimit = rp.bHasLimit ? rp.iLimitMax : 0;
            Cache_Set(steam, rp.sPluginID, allFlags, defaultLimit);
            DB_Upsert(grantedBy, steam, rp.sPluginID, allFlags, defaultLimit);
        }
    }
}

void BulkRemoveAllPlayers()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || IsFakeClient(i))
        {
            continue;
        }

        int steam = GetSteamAccountID(i);
        if (steam == 0)
        {
            continue;
        }

        for (int p = 0; p < gA_RegisteredPlugins.Length; p++)
        {
            flags_regplugin_t rp;
            gA_RegisteredPlugins.GetArray(p, rp);

            DB_Delete(steam, rp.sPluginID);
            Cache_Invalidate(steam, rp.sPluginID);
        }
    }
}

void BulkGrantAllPluginsForPlayer(int admin, int steamid)
{
    int grantedBy = GetClientSteamAccountID(admin);

    for (int p = 0; p < gA_RegisteredPlugins.Length; p++)
    {
        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(p, rp);

        char allFlags[FLAGS_MAXLEN];
        BuildAllFlagsForPlugin(p, allFlags, sizeof(allFlags));

        int defaultLimit = rp.bHasLimit ? rp.iLimitMax : 0;
        Cache_Set(steamid, rp.sPluginID, allFlags, defaultLimit);
        DB_Upsert(grantedBy, steamid, rp.sPluginID, allFlags, defaultLimit);
    }
}

void BulkRemoveAllPluginsForPlayer(int steamid)
{
    for (int p = 0; p < gA_RegisteredPlugins.Length; p++)
    {
        flags_regplugin_t rp;
        gA_RegisteredPlugins.GetArray(p, rp);

        DB_Delete(steamid, rp.sPluginID);
        Cache_Invalidate(steamid, rp.sPluginID);
    }
}

public Action Command_FlagsAdd(int client, int args)
{
    if (args < 3)
    {
        ReplyToCommand(client, "[flags] Usage: sm_flags_add <steamid> <plugin> <flags> [limit]");

        return Plugin_Handled;
    }

    char sSteam[32], sPlugin[PLUGIN_MAXLEN], sFlags[FLAGS_MAXLEN], sLimit[16];
    GetCmdArg(1, sSteam, sizeof(sSteam));
    GetCmdArg(2, sPlugin, sizeof(sPlugin));
    GetCmdArg(3, sFlags, sizeof(sFlags));

    strcopy(sLimit, sizeof(sLimit), "0");
    int limit = 0;
    if (args >= 4)
    {
        GetCmdArg(4, sLimit, sizeof(sLimit));
        limit = StringToInt(sLimit);
    }

    int steamid = StringToInt(sSteam);
    if (steamid <= 0)
    {
        ReplyToCommand(client, "[flags] Invalid steamid");

        return Plugin_Handled;
    }

    if (!IsValidFlags(sFlags))
    {
        ReplyToCommand(client, "[flags] Invalid flags. Use letters a..z only.");

        return Plugin_Handled;
    }

    int grantedBy = (client > 0 && IsClientInGame(client)) ? GetSteamAccountID(client) : 0;
    DB_Upsert(grantedBy, steamid, sPlugin, sFlags, limit);

    int tgt = Flags_FindClientBySteamID(steamid);
    if (tgt != -1)
    {
        PP_PrintToChat(tgt, "%s%s%s Your access for %s%s%s: flags '%s%s%s', limit %s%s", gS_Colors.sPrefix, FLAGS_TAG, gS_Colors.sText, gS_Colors.sVariable, sPlugin, gS_Colors.sText, gS_Colors.sVariable2, sFlags, gS_Colors.sText, gS_Colors.sVariable2, sLimit);
        ReplyToCommand(client, "[flags] Updated for %N (%d) on plugin '%s'", tgt, steamid, sPlugin);
    }
    else
    {
        ReplyToCommand(client, "[flags] Updated for steamid %d on plugin '%s'", steamid, sPlugin);
    }

    return Plugin_Handled;
}

public Action Command_FlagsDel(int client, int args)
{
    if (args < 2)
    {
        ReplyToCommand(client, "[flags] Usage: sm_flags_del <steamid> <plugin>");

        return Plugin_Handled;
    }

    char sSteam[32], sPlugin[PLUGIN_MAXLEN];
    GetCmdArg(1, sSteam, sizeof(sSteam));
    GetCmdArg(2, sPlugin, sizeof(sPlugin));

    int steamid = StringToInt(sSteam);
    if (steamid <= 0)
    {
        ReplyToCommand(client, "[flags] Invalid steamid");

        return Plugin_Handled;
    }

    DB_Delete(steamid, sPlugin);
    Cache_Invalidate(steamid, sPlugin);

    int tgt = Flags_FindClientBySteamID(steamid);
    if (tgt != -1)
    {
        PP_PrintToChat(tgt, "%s%s%s Your access for %s%s%s has been revoked", gS_Colors.sPrefix, FLAGS_TAG, gS_Colors.sText, gS_Colors.sVariable, sPlugin, gS_Colors.sText);
    }

    ReplyToCommand(client, "[flags] Removed for steamid %d on plugin '%s'", steamid, sPlugin);

    return Plugin_Handled;
}

public Action Command_FlagsInfo(int client, int args)
{
    if (args < 2)
    {
        ReplyToCommand(client, "[flags] Usage: sm_flags_inf <steamid> <plugin>");

        return Plugin_Handled;
    }

    char sSteam[32], sPlugin[PLUGIN_MAXLEN];
    GetCmdArg(1, sSteam, sizeof(sSteam));
    GetCmdArg(2, sPlugin, sizeof(sPlugin));

    int steamid = StringToInt(sSteam);
    if (steamid <= 0)
    {
        ReplyToCommand(client, "[flags] Invalid steamid");

        return Plugin_Handled;
    }

    char flags[FLAGS_MAXLEN];
    int lim;
    if (Cache_Get(steamid, sPlugin, flags, sizeof(flags), lim))
    {
        ReplyToCommand(client, "[flags] %d / '%s': flags='%s', limit=%d", steamid, sPlugin, flags, lim);
    }
    else
    {
        ReplyToCommand(client, "[flags] No cached entry for %d / '%s'", steamid, sPlugin);
    }

    return Plugin_Handled;
}

public Action Command_FlagsGroup(int client, int args)
{
    if (args < 2)
    {
        ReplyToCommand(client, "[flags] Usage: sm_flags_group <steamid> <group>");

        return Plugin_Handled;
    }

    char sSteam[32], sGroup[64];
    GetCmdArg(1, sSteam, sizeof(sSteam));
    GetCmdArg(2, sGroup, sizeof(sGroup));

    int steamid = StringToInt(sSteam);
    if (steamid <= 0)
    {
        ReplyToCommand(client, "[flags] Invalid steamid");

        return Plugin_Handled;
    }

    int grantedBy = (client > 0 && IsClientInGame(client)) ? GetSteamAccountID(client) : 0;
    int applied = ApplyGroup(grantedBy, steamid, sGroup);

    if (applied < 0)
    {
        ReplyToCommand(client, "[flags] Group '%s' not found in configs/flags/flags-groups.cfg", sGroup);

        return Plugin_Handled;
    }

    int tgt = Flags_FindClientBySteamID(steamid);
    if (tgt != -1)
    {
        PP_PrintToChat(tgt, "%s%s%s You were granted the %s%s%s group", gS_Colors.sPrefix, FLAGS_TAG, gS_Colors.sText, gS_Colors.sVariable, sGroup, gS_Colors.sText);
    }

    ReplyToCommand(client, "[flags] Applied group '%s' (%d plugin(s)) to steamid %d", sGroup, applied, steamid);

    return Plugin_Handled;
}

int ApplyGroup(int grantedBy, int steamid, const char[] group)
{
    char path[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, path, sizeof(path), "configs/flags/flags-groups.cfg");

    KeyValues kv = new KeyValues("flags-groups");
    if (!kv.ImportFromFile(path))
    {
        delete kv;

        return -1;
    }

    if (!kv.JumpToKey(group))
    {
        delete kv;

        return -1;
    }

    DB_DeleteAllForSteamID(steamid);
    Cache_Invalidate(steamid, "");

    int count = 0;
    if (kv.GotoFirstSubKey())
    {
        do
        {
            char plugin[PLUGIN_MAXLEN];
            kv.GetSectionName(plugin, sizeof(plugin));

            char flags[FLAGS_MAXLEN];
            kv.GetString("flags", flags, sizeof(flags), "");
            int limit = kv.GetNum("limit", 0);

            if (plugin[0] != '\0' && IsValidFlags(flags))
            {
                DB_Upsert(grantedBy, steamid, plugin, flags, limit);
                count++;
            }
        }
        while (kv.GotoNextKey());

        kv.GoBack();
    }

    delete kv;

    return count;
}

public void OnMapStart()
{
    GetLowercaseMapName(gS_Map);

    if (!StrEqual(gS_Map, gS_PreviousMap, false))
    {
        Call_StartForward(gH_Forwards_OnNewMapStarted);
        Call_Finish();
    }
}

public void OnMapEnd()
{
    gS_PreviousMap = gS_Map;
}

public void OnClientPostAdminCheck(int client)
{
    int steamid = GetClientSteamAccountID(client);
    gI_ClientSteamID[client] = steamid;

    if (steamid != 0)
    {
        DB_LoadAllForSteamID(client, steamid);
    }
}

public void OnClientDisconnect(int client)
{
    if (gI_ClientSteamID[client] != 0)
    {
        Cache_Invalidate(gI_ClientSteamID[client], "");
    }

    gI_ClientSteamID[client] = 0;
    gI_MenuTargetSteamID[client] = 0;
    gS_MenuTargetName[client][0] = '\0';
    gI_MenuPluginIndex[client] = 0;
    gI_ConfirmAction[client] = Confirm_None;
}

void SQL_DBConnect()
{
    if (!SQL_CheckConfig(DB_CFG_NAME))
    {
        SetFailState("[flags-core] Missing DB config named \"%s\" in databases.cfg", DB_CFG_NAME);

        return;
    }

    Database.Connect(SQL_OnConnect, DB_CFG_NAME);
}

public void SQL_OnConnect(Database db, const char[] error, any data)
{
    if (db == null)
    {
        SetFailState("[flags-core] DB connect failed: %s", error);

        return;
    }

    gH_DB = db;

    if (!gH_DB.SetCharset("utf8mb4"))
    {
        gH_DB.SetCharset("utf8");
    }

    SQL_CreateTables();
}

void SQL_CreateTables()
{
    char q[QUERY_MAX];
    FormatEx(q, sizeof(q),
        "CREATE TABLE IF NOT EXISTS `flags_core` (\
          `id` INT AUTO_INCREMENT PRIMARY KEY,\
          `plugin` VARCHAR(%d) NOT NULL,\
          `steamid` INT NOT NULL,\
          `flags` VARCHAR(%d) NOT NULL DEFAULT '',\
          `lim` INT NOT NULL DEFAULT 0,\
          `grantedBy` INT NULL,\
          `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,\
          `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,\
          UNIQUE KEY `ux_plugin_steamid` (`plugin`,`steamid`),\
          KEY `ix_steamid` (`steamid`),\
          KEY `ix_plugin` (`plugin`)\
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;",
        PLUGIN_MAXLEN, FLAGS_MAXLEN);

    gH_DB.Query(SQL_CreateTablesCallback, q);
}

public void SQL_CreateTablesCallback(Database db, DBResultSet res, const char[] error, any data)
{
    if (error[0])
    {
        SetFailState("[flags-core] Failed to create table flags_core: %s", error);

        return;
    }

    Call_StartForward(gH_Forwards_OnDatabaseLoaded);
    Call_Finish();

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Flags_IsValidClient(i) || IsFakeClient(i))
        {
            continue;
        }

        int steamid = GetClientSteamAccountID(i);
        if (steamid != 0)
        {
            gI_ClientSteamID[i] = steamid;
            DB_LoadAllForSteamID(i, steamid);
        }
    }
}

void Cache_Set(int steamid, const char[] plugin, const char[] flags, int limit)
{
    CreateCaches();

    char key[COMPOSITE_KEY_MAX];
    MakeKey(steamid, plugin, key);
    gSM_Flags.SetString(key, flags);
    gSM_Limits.SetValue(key, limit);
}

void Cache_SetOnline(int steamid, const char[] plugin, const char[] flags, int limit)
{
    if (Flags_FindClientBySteamID(steamid) != -1)
    {
        Cache_Set(steamid, plugin, flags, limit);
    }
}

bool Cache_Get(int steamid, const char[] plugin, char[] outFlags, int maxlen, int &limit)
{
    CreateCaches();

    char key[COMPOSITE_KEY_MAX];
    MakeKey(steamid, plugin, key);

    if (!gSM_Flags.ContainsKey(key))
    {
        return false;
    }

    if (!gSM_Flags.GetString(key, outFlags, maxlen))
    {
        outFlags[0] = '\0';
    }

    if (!gSM_Limits.GetValue(key, limit))
    {
        limit = 0;
    }

    return true;
}

void Cache_Invalidate(int steamid, const char[] pluginOrEmpty)
{
    CreateCaches();

    if (pluginOrEmpty[0] != '\0')
    {
        char key[COMPOSITE_KEY_MAX];
        MakeKey(steamid, pluginOrEmpty, key);
        gSM_Flags.Remove(key);
        gSM_Limits.Remove(key);

        return;
    }

    StringMapSnapshot snap = gSM_Flags.Snapshot();
    char k[COMPOSITE_KEY_MAX];
    for (int i = 0; i < snap.Length; i++)
    {
        snap.GetKey(i, k, sizeof(k));

        if (StrContains(k, ":", false) > 0 && StringToInt(k) == steamid)
        {
            gSM_Flags.Remove(k);
            gSM_Limits.Remove(k);
        }
    }

    delete snap;
}

void FireGranted(int steamid, const char[] plugin, const char[] flags, int limit, int grantedBy)
{
    Call_StartForward(gH_Forwards_OnFlagsGranted);
    Call_PushCell(steamid);
    Call_PushString(plugin);
    Call_PushString(flags);
    Call_PushCell(limit);
    Call_PushCell(grantedBy);
    Call_Finish();
}

void FireRemoved(int steamid, const char[] plugin)
{
    Call_StartForward(gH_Forwards_OnFlagsRemoved);
    Call_PushCell(steamid);
    Call_PushString(plugin);
    Call_Finish();
}

void DB_LoadAllForSteamID(int client, int steamid)
{
    if (gH_DB == null)
    {
        return;
    }

    char q[256];
    FormatEx(q, sizeof(q), "SELECT plugin, flags, lim FROM flags_core WHERE steamid=%d", steamid);

    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(steamid);

    gH_DB.Query(SQL_LoadAllForSteamID_Callback, q, dp);
}

public void SQL_LoadAllForSteamID_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int userid = data.ReadCell();
    int steamid = data.ReadCell();
    delete data;

    int client = GetClientOfUserId(userid);
    if (!Flags_IsValidClient(client))
    {
        return;
    }

    if (res == null || error[0])
    {
        LogError("[flags-core] LoadAll error for %N(%d): %s", client, steamid, error);

        return;
    }

    char plugin[PLUGIN_MAXLEN], flags[FLAGS_MAXLEN];
    while (res.FetchRow())
    {
        res.FetchString(0, plugin, sizeof(plugin));
        res.FetchString(1, flags, sizeof(flags));
        Cache_Set(steamid, plugin, flags, res.FetchInt(2));
    }

    Call_StartForward(gH_Forwards_OnClientLoaded);
    Call_PushCell(client);
    Call_Finish();
}

void DB_Upsert(int grantedBySteam, int steamid, const char[] plugin, const char[] flags, int limit)
{
    if (gH_DB == null)
    {
        return;
    }

    char escPlugin[PLUGIN_MAXLEN], escFlags[FLAGS_MAXLEN];
    gH_DB.Escape(plugin, escPlugin, sizeof(escPlugin));
    gH_DB.Escape(flags, escFlags, sizeof(escFlags));

    char q[QUERY_MAX];
    FormatEx(q, sizeof(q),
        "INSERT INTO flags_core (plugin, steamid, flags, lim, grantedBy)\
        VALUES ('%s', %d, '%s', %d, %d)\
        ON DUPLICATE KEY UPDATE flags=VALUES(flags), lim=VALUES(lim), grantedBy=VALUES(grantedBy), updated_at=CURRENT_TIMESTAMP",
        escPlugin, steamid, escFlags, limit, grantedBySteam);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);
    dp.WriteString(plugin);
    dp.WriteString(flags);
    dp.WriteCell(limit);
    dp.WriteCell(grantedBySteam);

    gH_DB.Query(SQL_Upsert_Callback, q, dp);
}

public void SQL_Upsert_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    char plugin[PLUGIN_MAXLEN]; data.ReadString(plugin, sizeof(plugin));
    char flags[FLAGS_MAXLEN]; data.ReadString(flags, sizeof(flags));
    int limit = data.ReadCell();
    int grantedBy = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] Upsert error (steamid=%d plugin=%s): %s", steamid, plugin, error);

        return;
    }

    Cache_SetOnline(steamid, plugin, flags, limit);
    FireGranted(steamid, plugin, flags, limit, grantedBy);
}

void DB_SetFlags(int grantedBySteam, int steamid, const char[] plugin, const char[] flags)
{
    if (gH_DB == null)
    {
        return;
    }

    char escPlugin[PLUGIN_MAXLEN], escFlags[FLAGS_MAXLEN];
    gH_DB.Escape(plugin, escPlugin, sizeof(escPlugin));
    gH_DB.Escape(flags, escFlags, sizeof(escFlags));

    char q[QUERY_MAX];
    FormatEx(q, sizeof(q),
        "INSERT INTO flags_core (plugin, steamid, flags, lim, grantedBy)\
        VALUES ('%s', %d, '%s', 0, %d)\
        ON DUPLICATE KEY UPDATE flags=VALUES(flags), grantedBy=VALUES(grantedBy), updated_at=CURRENT_TIMESTAMP",
        escPlugin, steamid, escFlags, grantedBySteam);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);
    dp.WriteString(plugin);
    dp.WriteString(flags);
    dp.WriteCell(grantedBySteam);

    gH_DB.Query(SQL_SetFlags_Callback, q, dp);
}

public void SQL_SetFlags_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    char plugin[PLUGIN_MAXLEN]; data.ReadString(plugin, sizeof(plugin));
    char flags[FLAGS_MAXLEN]; data.ReadString(flags, sizeof(flags));
    int grantedBy = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] SetFlags error (steamid=%d plugin=%s): %s", steamid, plugin, error);

        return;
    }

    int limit = 0;
    char tmp[FLAGS_MAXLEN];
    Cache_Get(steamid, plugin, tmp, sizeof(tmp), limit);
    Cache_SetOnline(steamid, plugin, flags, limit);
    FireGranted(steamid, plugin, flags, limit, grantedBy);
}

void DB_SetLimit(int grantedBySteam, int steamid, const char[] plugin, int limit)
{
    if (gH_DB == null)
    {
        return;
    }

    char escPlugin[PLUGIN_MAXLEN];
    gH_DB.Escape(plugin, escPlugin, sizeof(escPlugin));

    char q[QUERY_MAX];
    FormatEx(q, sizeof(q),
        "INSERT INTO flags_core (plugin, steamid, flags, lim, grantedBy)\
        VALUES ('%s', %d, '', %d, %d)\
        ON DUPLICATE KEY UPDATE lim=VALUES(lim), grantedBy=VALUES(grantedBy), updated_at=CURRENT_TIMESTAMP",
        escPlugin, steamid, limit, grantedBySteam);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);
    dp.WriteString(plugin);
    dp.WriteCell(limit);
    dp.WriteCell(grantedBySteam);

    gH_DB.Query(SQL_SetLimit_Callback, q, dp);
}

public void SQL_SetLimit_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    char plugin[PLUGIN_MAXLEN]; data.ReadString(plugin, sizeof(plugin));
    int limit = data.ReadCell();
    int grantedBy = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] SetLimit error (steamid=%d plugin=%s): %s", steamid, plugin, error);

        return;
    }

    char flags[FLAGS_MAXLEN];
    int dummy;
    if (!Cache_Get(steamid, plugin, flags, sizeof(flags), dummy))
    {
        flags[0] = '\0';
    }

    Cache_SetOnline(steamid, plugin, flags, limit);
    FireGranted(steamid, plugin, flags, limit, grantedBy);
}

void DB_ModifyFlags(int grantedBySteam, int steamid, const char[] plugin, const char[] delta, bool isAdd)
{
    if (gH_DB == null)
    {
        return;
    }

    char escPlugin[PLUGIN_MAXLEN];
    gH_DB.Escape(plugin, escPlugin, sizeof(escPlugin));

    char q[256];
    FormatEx(q, sizeof(q), "SELECT flags FROM flags_core WHERE steamid=%d AND plugin='%s'", steamid, escPlugin);

    DataPack dp = new DataPack();
    dp.WriteCell(grantedBySteam);
    dp.WriteCell(steamid);
    dp.WriteString(plugin);
    dp.WriteString(delta);
    dp.WriteCell(isAdd);

    gH_DB.Query(SQL_ModifyFlags_Callback, q, dp);
}

public void SQL_ModifyFlags_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int grantedBy = data.ReadCell();
    int steamid = data.ReadCell();
    char plugin[PLUGIN_MAXLEN]; data.ReadString(plugin, sizeof(plugin));
    char delta[FLAGS_MAXLEN]; data.ReadString(delta, sizeof(delta));
    bool isAdd = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] ModifyFlags error (steamid=%d plugin=%s): %s", steamid, plugin, error);

        return;
    }

    char cur[FLAGS_MAXLEN];
    cur[0] = '\0';
    if (res.FetchRow())
    {
        res.FetchString(0, cur, sizeof(cur));
    }

    char out[FLAGS_MAXLEN];
    if (isAdd)
    {
        MergeFlags(cur, delta, out);
    }
    else
    {
        RemoveFlags(cur, delta, out);
    }

    if (strlen(out) == 0)
    {
        DB_Delete(steamid, plugin);
        Cache_Invalidate(steamid, plugin);
    }
    else
    {
        DB_SetFlags(grantedBy, steamid, plugin, out);
    }
}

void DB_Delete(int steamid, const char[] plugin)
{
    if (gH_DB == null)
    {
        return;
    }

    char escPlugin[PLUGIN_MAXLEN];
    gH_DB.Escape(plugin, escPlugin, sizeof(escPlugin));

    char q[256];
    FormatEx(q, sizeof(q), "DELETE FROM flags_core WHERE steamid=%d AND plugin='%s'", steamid, escPlugin);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);
    dp.WriteString(plugin);

    gH_DB.Query(SQL_Delete_Callback, q, dp);
}

public void SQL_Delete_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    char plugin[PLUGIN_MAXLEN]; data.ReadString(plugin, sizeof(plugin));
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] Delete error (steamid=%d plugin=%s): %s", steamid, plugin, error);

        return;
    }

    Cache_Invalidate(steamid, plugin);
    FireRemoved(steamid, plugin);
}

void DB_DeleteAllForSteamID(int steamid)
{
    if (gH_DB == null)
    {
        return;
    }

    char q[128];
    FormatEx(q, sizeof(q), "DELETE FROM flags_core WHERE steamid=%d", steamid);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);

    gH_DB.Query(SQL_DeleteAll_Callback, q, dp);
}

public void SQL_DeleteAll_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] DeleteAll error (steamid=%d): %s", steamid, error);

        return;
    }

    FireRemoved(steamid, "");
}

stock void MergeFlags(const char[] baseFlags, const char[] addFlags, char outFlags[FLAGS_MAXLEN])
{
    char buf[FLAGS_MAXLEN];
    strcopy(buf, sizeof(buf), baseFlags);
    int len = strlen(buf);
    int addLen = strlen(addFlags);

    for (int i = 0; i < addLen; i++)
    {
        int c = addFlags[i];
        if (!IsCharAlpha(c))
        {
            continue;
        }

        if (FindCharInString(buf, c, false) == -1 && len + 1 < FLAGS_MAXLEN)
        {
            buf[len++] = c;
            buf[len] = '\0';
        }
    }

    strcopy(outFlags, FLAGS_MAXLEN, buf);
}

stock void RemoveFlags(const char[] baseFlags, const char[] rmFlags, char outFlags[FLAGS_MAXLEN])
{
    char buf[FLAGS_MAXLEN];
    int len = 0;
    int baseLen = strlen(baseFlags);

    for (int i = 0; i < baseLen; i++)
    {
        int c = baseFlags[i];
        if (FindCharInString(rmFlags, c, false) == -1 && len + 1 < FLAGS_MAXLEN)
        {
            buf[len++] = c;
        }
    }

    buf[len] = '\0';
    strcopy(outFlags, FLAGS_MAXLEN, buf);
}

public any Native_GrantBySteamID(Handle plugin, int numParams)
{
    int grantedBy = GetNativeCell(1);
    int steamid = GetNativeCell(2);
    char plg[PLUGIN_MAXLEN]; GetNativeString(3, plg, sizeof(plg));
    char flg[FLAGS_MAXLEN]; GetNativeString(4, flg, sizeof(flg));
    int limit = GetNativeCell(5);

    if (!IsValidFlags(flg))
    {
        return false;
    }

    DB_Upsert(grantedBy, steamid, plg, flg, limit);

    return true;
}

public any Native_SetFlagsBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char flg[FLAGS_MAXLEN]; GetNativeString(3, flg, sizeof(flg));

    if (!IsValidFlags(flg))
    {
        return false;
    }

    DB_SetFlags(0, steamid, plg, flg);

    return true;
}

public any Native_AddFlagsBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char add[FLAGS_MAXLEN]; GetNativeString(3, add, sizeof(add));

    if (!IsValidFlags(add))
    {
        return false;
    }

    DB_ModifyFlags(0, steamid, plg, add, true);

    return true;
}

public any Native_RemoveFlagsBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char rm[FLAGS_MAXLEN]; GetNativeString(3, rm, sizeof(rm));

    if (!IsValidFlags(rm))
    {
        return false;
    }

    DB_ModifyFlags(0, steamid, plg, rm, false);

    return true;
}

public any Native_SetLimitBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    int limit = GetNativeCell(3);

    DB_SetLimit(0, steamid, plg, limit);

    return true;
}

public any Native_HasBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char req[FLAGS_MAXLEN]; GetNativeString(3, req, sizeof(req));

    char have[FLAGS_MAXLEN];
    int limit;
    if (!Cache_Get(steamid, plg, have, sizeof(have), limit))
    {
        return false;
    }

    return (ReadFlagString(have) & ReadFlagString(req)) != 0;
}

public any Native_DeleteBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));

    DB_Delete(steamid, plg);

    return true;
}

public any Native_LoadAllForSteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    if (steamid <= 0 || gH_DB == null)
    {
        return false;
    }

    char q[256];
    FormatEx(q, sizeof(q), "SELECT plugin, flags, lim FROM flags_core WHERE steamid=%d", steamid);

    DataPack dp = new DataPack();
    dp.WriteCell(steamid);

    gH_DB.Query(SQL_LoadAllForSteamID_NoClient_Callback, q, dp);

    return true;
}

public void SQL_LoadAllForSteamID_NoClient_Callback(Database db, DBResultSet res, const char[] error, DataPack data)
{
    data.Reset();
    int steamid = data.ReadCell();
    delete data;

    if (res == null || error[0])
    {
        LogError("[flags-core] LoadAll (no-client) error for steamid=%d: %s", steamid, error);

        return;
    }

    char plugin[PLUGIN_MAXLEN], flags[FLAGS_MAXLEN];
    while (res.FetchRow())
    {
        res.FetchString(0, plugin, sizeof(plugin));
        res.FetchString(1, flags, sizeof(flags));
        Cache_Set(steamid, plugin, flags, res.FetchInt(2));
    }
}

public any Native_GrantForClient(Handle plugin, int numParams)
{
    int grantedBy = GetNativeCell(1);
    int client = GetNativeCell(2);
    char plg[PLUGIN_MAXLEN]; GetNativeString(3, plg, sizeof(plg));
    char flg[FLAGS_MAXLEN]; GetNativeString(4, flg, sizeof(flg));
    int limit = GetNativeCell(5);

    int steam = GetClientSteamAccountID(client);
    if (!steam || !IsValidFlags(flg))
    {
        return false;
    }

    DB_Upsert(grantedBy, steam, plg, flg, limit);

    return true;
}

public any Native_SetFlagsForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char flg[FLAGS_MAXLEN]; GetNativeString(3, flg, sizeof(flg));

    int steam = GetClientSteamAccountID(client);
    if (!steam || !IsValidFlags(flg))
    {
        return false;
    }

    DB_SetFlags(0, steam, plg, flg);

    return true;
}

public any Native_AddFlagsForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char add[FLAGS_MAXLEN]; GetNativeString(3, add, sizeof(add));

    int steam = GetClientSteamAccountID(client);
    if (!steam || !IsValidFlags(add))
    {
        return false;
    }

    DB_ModifyFlags(0, steam, plg, add, true);

    return true;
}

public any Native_RemoveFlagsForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char rm[FLAGS_MAXLEN]; GetNativeString(3, rm, sizeof(rm));

    int steam = GetClientSteamAccountID(client);
    if (!steam || !IsValidFlags(rm))
    {
        return false;
    }

    DB_ModifyFlags(0, steam, plg, rm, false);

    return true;
}

public any Native_SetLimitForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    int limit = GetNativeCell(3);

    int steam = GetClientSteamAccountID(client);
    if (!steam)
    {
        return false;
    }

    DB_SetLimit(0, steam, plg, limit);

    return true;
}

public any Native_GetBySteamID(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    int maxlen = GetNativeCell(4);

    char flags[FLAGS_MAXLEN];
    int limit;
    if (!Cache_Get(steamid, plg, flags, sizeof(flags), limit))
    {
        SetNativeString(3, "", maxlen, true);
        SetNativeCellRef(5, 0);

        return false;
    }

    SetNativeString(3, flags, maxlen, true);
    SetNativeCellRef(5, limit);

    return true;
}

public any Native_GetForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    int maxlen = GetNativeCell(4);

    int steam = GetClientSteamAccountID(client);
    if (!steam)
    {
        SetNativeString(3, "", maxlen, true);
        SetNativeCellRef(5, 0);

        return false;
    }

    char flags[FLAGS_MAXLEN];
    int limit;
    if (!Cache_Get(steam, plg, flags, sizeof(flags), limit))
    {
        SetNativeString(3, "", maxlen, true);
        SetNativeCellRef(5, 0);

        return false;
    }

    SetNativeString(3, flags, maxlen, true);
    SetNativeCellRef(5, limit);

    return true;
}

public any Native_HasForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));
    char req[FLAGS_MAXLEN]; GetNativeString(3, req, sizeof(req));

    int steam = GetClientSteamAccountID(client);
    if (!steam)
    {
        return false;
    }

    char have[FLAGS_MAXLEN];
    int limit;
    if (!Cache_Get(steam, plg, have, sizeof(have), limit))
    {
        return false;
    }

    return (ReadFlagString(have) & ReadFlagString(req)) != 0;
}

public any Native_DeleteForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));

    int steam = GetClientSteamAccountID(client);
    if (!steam)
    {
        return false;
    }

    DB_Delete(steam, plg);

    return true;
}

public any Native_LoadForClient(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (!Flags_IsValidClient(client))
    {
        return false;
    }

    int steam = GetClientSteamAccountID(client);
    if (!steam)
    {
        return false;
    }

    DB_LoadAllForSteamID(client, steam);

    return true;
}

public any Native_InvalidateCache(Handle plugin, int numParams)
{
    int steamid = GetNativeCell(1);
    char plg[PLUGIN_MAXLEN]; GetNativeString(2, plg, sizeof(plg));

    Cache_Invalidate(steamid, plg);

    return true;
}

stock void GetLowercaseMapName(char sMap[PLATFORM_MAX_PATH])
{
    GetCurrentMap(sMap, sizeof(sMap));
    NormalizeMapDisplayName(sMap, sMap, sizeof(sMap));
}

stock void NormalizeMapDisplayName(const char[] map, char[] displayName, int maxlen)
{
    char temp[PLATFORM_MAX_PATH];
    char temp2[PLATFORM_MAX_PATH];

    strcopy(temp, sizeof(temp), map);
    ReplaceString(temp, sizeof(temp), "\\", "/", true);

    int slashpos = FindCharInString(temp, '/', true);
    strcopy(temp2, sizeof(temp2), temp[slashpos + 1]);

    int ugcpos = StrContains(temp2, ".ugc", true);
    if (ugcpos != -1)
    {
        temp2[ugcpos] = 0;
    }

    LowercaseString(temp2);
    strcopy(displayName, maxlen, temp2);
}

stock void LowercaseString(char[] str)
{
    int i, x;
    while ((x = str[i]) != 0)
    {
        if ('A' <= x <= 'Z')
        {
            str[i] += ('a' - 'A');
        }

        i++;
    }
}

stock int GetClientSteamAccountID(int client)
{
    if (!Flags_IsValidClient(client))
    {
        return 0;
    }

    return GetSteamAccountID(client);
}

stock void MakeKey(int steamid, const char[] plugin, char outKey[COMPOSITE_KEY_MAX])
{
    Format(outKey, COMPOSITE_KEY_MAX, "%d:%s", steamid, plugin);
}

stock bool IsValidFlags(const char[] flags)
{
    int len = strlen(flags);

    for (int i = 0; i < len; i++)
    {
        if (!IsCharAlpha(flags[i]))
        {
            return false;
        }
    }

    return true;
}

stock void CreateCaches()
{
    if (gSM_Flags == null)
    {
        gSM_Flags = new StringMap();
    }

    if (gSM_Limits == null)
    {
        gSM_Limits = new StringMap();
    }
}

stock int Flags_FindClientBySteamID(int steamid)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetSteamAccountID(i) == steamid)
        {
            return i;
        }
    }

    return -1;
}
