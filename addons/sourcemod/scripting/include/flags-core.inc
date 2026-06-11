#if defined _flags_core_included
	#endinput
#endif
#define _flags_core_included

/**
 * Fired when the core database connection and schema are ready.
 */
forward void Flags_OnFlagsDatabaseLoaded();

/**
 * Fired after the core has loaded ALL plugin entries for this player into memory cache.
 *
 * @param client                   Client index.
 */
forward void Flags_OnFlagsClientLoaded(int client);

/**
 * Fired whenever access is granted or changed for a (steamid, plugin) pair,
 * from any path (native, admin menu, console command, group apply). Useful for
 * side effects like recording an expiry date.
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param flags                    The flags now stored.
 * @param limit                    The limit now stored (-1 = unlimited).
 * @param grantedBy                Steam account ID of the granter (0 = system).
 */
forward void Flags_OnFlagsGranted(int steamid, const char[] plugin, const char[] flags, int limit, int grantedBy);

/**
 * Fired whenever access is removed for a steamid, from any path. A plugin of ""
 * means the player's ENTIRE access was wiped (e.g. by a strict group apply).
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace, or "" if all were removed.
 */
forward void Flags_OnFlagsRemoved(int steamid, const char[] plugin);

/**
 * Fired when the new map is started. (Current Map != Previous Map)
 *
 * @param client                   Client index.
 */
forward void Flags_OnNewMapStarted();

/**
 * Upserts flags & limit for a specific plugin and player by steamid.
 * Call after Flags_OnFlagsDatabaseLoaded().
 *
 * @param grantedBy                Steam account ID of the admin who grants (0 if system).
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Logical plugin name (namespace), e.g. "map-decals".
 * @param flags                    Letters a-z (no separators). Replaces whole set.
 * @param limit                    New limit value.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_GrantBySteamID(int grantedBy, int steamid, const char[] plugin, const char[] flags, int limit);

/**
 * Sets flags (full replace) for a player and plugin.
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param flags                    Letters a-z.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_SetFlagsBySteamID(int steamid, const char[] plugin, const char[] flags);

/**
 * Adds (merges unique letters) to current flags.
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param addflags                 Letters a-z to add.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_AddFlagsBySteamID(int steamid, const char[] plugin, const char[] addflags);

/**
 * Removes letters from current flags.
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param rmflags                  Letters a-z to remove.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_RemoveFlagsBySteamID(int steamid, const char[] plugin, const char[] rmflags);

/**
 * Sets limit value (flags unchanged).
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param limit                    New limit.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_SetLimitBySteamID(int steamid, const char[] plugin, int limit);

/**
 * Reads flags & limit from in-memory cache.
 * Safe after Flags_OnFlagsClientLoaded() or after explicit LoadAllForSteamID().
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param outFlags                 Buffer to receive flags string.
 * @param maxlen                   Size of outFlags.
 * @param limit                    [out] Limit value.
 * @return                         true if entry is present in cache.
 */
native bool Flags_GetBySteamID(int steamid, const char[] plugin, char[] outFlags, int maxlen, int &limit);

/**
 * Checks if player's cached flags have any of required bits set.
 * Internally uses ReadFlagString.
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @param requiredFlags            Letters a-z mask to check.
 * @return                         true if (have & required) != 0 and entry is cached.
 */
native bool Flags_HasBySteamID(int steamid, const char[] plugin, const char[] requiredFlags);

/**
 * Deletes row for (plugin, steamid).
 *
 * @param steamid                  Target Steam account ID.
 * @param plugin                   Plugin namespace.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_DeleteBySteamID(int steamid, const char[] plugin);

/**
 * Loads all rows for steamid into cache (no forward with client).
 * Useful for offline updates. Safe after Flags_OnFlagsDatabaseLoaded().
 *
 * @param steamid                  Target Steam account ID.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_LoadAllForSteamID(int steamid);

/**
 * Upserts flags & limit for a client.
 *
 * @param grantedBy                Steam account ID of the admin who grants (0 if system).
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param flags                    Letters a-z (full replace).
 * @param limit                    New limit.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_GrantForClient(int grantedBy, int client, const char[] plugin, const char[] flags, int limit);

/**
 * Sets flags (full replace) for a client.
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param flags                    Letters a-z.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_SetFlagsForClient(int client, const char[] plugin, const char[] flags);

/**
 * Adds letters to client's flags.
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param addflags                 Letters a-z to add.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_AddFlagsForClient(int client, const char[] plugin, const char[] addflags);

/**
 * Removes letters from client's flags.
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param rmflags                  Letters a-z to remove.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_RemoveFlagsForClient(int client, const char[] plugin, const char[] rmflags);

/**
 * Sets limit for a client (flags unchanged).
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param limit                    New limit.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_SetLimitForClient(int client, const char[] plugin, int limit);

/**
 * Reads client's flags & limit from cache.
 * Safe after Flags_OnFlagsClientLoaded(client) or after explicit LoadForClient().
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param outFlags                 Buffer to receive flags string.
 * @param maxlen                   Size of outFlags.
 * @param limit                    [out] Limit value.
 * @return                         true if entry is present in cache.
 */
native bool Flags_GetForClient(int client, const char[] plugin, char[] outFlags, int maxlen, int &limit);

/**
 * Checks if client's cached flags have any of required bits set.
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @param requiredFlags            Letters a-z mask to check.
 * @return                         true if (have & required) != 0 and entry is cached.
 */
native bool Flags_HasForClient(int client, const char[] plugin, const char[] requiredFlags);

/**
 * Deletes row for (plugin, steamid(client)).
 *
 * @param client                   Target client index.
 * @param plugin                   Plugin namespace.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_DeleteForClient(int client, const char[] plugin);

/**
 * Loads all plugin rows for this client into cache.
 * After loading, Flags_OnFlagsClientLoaded(client) will be fired by core.
 *
 * @param client                   Target client index.
 * @return                         true if DB query was dispatched.
 */
native bool Flags_LoadForClient(int client);

/**
 * Invalidates in-memory cache for this steamid and (optionally) plugin.
 * Use when you need to force a fresh read on next access.
 *
 * @param steamid                  Steam account ID.
 * @param pluginOrEmpty            Plugin namespace or "" to drop all entries for steamid.
 * @return                         true on local cache invalidation request accepted.
 */
native bool Flags_InvalidateCache(int steamid, const char[] pluginOrEmpty);

/**
 * Register a plugin with the flags system registry.
 * Call from OnAllPluginsLoaded() or OnMapStart().
 *
 * @param pluginID                 Unique plugin identifier (e.g. "map-decals").
 * @param displayName              Human-readable name for menus (e.g. "Map Decals").
 * @param availableFlags           String of available flag letters (e.g. "abcdef").
 * @param hasLimit                 Whether this plugin uses the limit field.
 * @param limitDesc                Short description of what the limit controls.
 * @param limitMax                 Maximum allowed limit value.
 * @return                         Registry index (>= 0) or -1 on failure.
 */
native int Flags_RegisterPlugin(const char[] pluginID, const char[] displayName, const char[] availableFlags = "", bool hasLimit = false, const char[] limitDesc = "", int limitMax = 0);

/**
 * Get count of registered plugins.
 *
 * @return                         Number of registered plugins.
 */
native int Flags_GetRegisteredPluginCount();

/**
 * Basic client validity check (connected, in game, not SourceTV).
 *
 * @param client                    Client index.
 * @param inGame                    Also require IsClientInGame.
 * @return                          true if the client is usable.
 */
stock bool Flags_IsValidClient(int client, bool inGame = true)
{
    if (client < 1 || client > MaxClients)
    {
        return false;
    }

    if (inGame && !IsClientInGame(client))
    {
        return false;
    }

    if (IsClientSourceTV(client))
    {
        return false;
    }

    return true;
}

public SharedPlugin __pl_flags_core =
{
	name = "flags-core",
	file = "flags-core.smx",
#if defined REQUIRE_PLUGIN
	required = 1
#else
	required = 0
#endif
};

#if !defined REQUIRE_PLUGIN
public void __pl_flags_core_SetNTVOptional()
{
	// SteamID-based
	MarkNativeAsOptional("Flags_GrantBySteamID");
	MarkNativeAsOptional("Flags_SetFlagsBySteamID");
	MarkNativeAsOptional("Flags_AddFlagsBySteamID");
	MarkNativeAsOptional("Flags_RemoveFlagsBySteamID");
	MarkNativeAsOptional("Flags_SetLimitBySteamID");
	MarkNativeAsOptional("Flags_GetBySteamID");
	MarkNativeAsOptional("Flags_HasBySteamID");
	MarkNativeAsOptional("Flags_DeleteBySteamID");
	MarkNativeAsOptional("Flags_LoadAllForSteamID");

	// Client-based
	MarkNativeAsOptional("Flags_GrantForClient");
	MarkNativeAsOptional("Flags_SetFlagsForClient");
	MarkNativeAsOptional("Flags_AddFlagsForClient");
	MarkNativeAsOptional("Flags_RemoveFlagsForClient");
	MarkNativeAsOptional("Flags_SetLimitForClient");
	MarkNativeAsOptional("Flags_GetForClient");
	MarkNativeAsOptional("Flags_HasForClient");
	MarkNativeAsOptional("Flags_DeleteForClient");
	MarkNativeAsOptional("Flags_LoadForClient");

	// Misc
	MarkNativeAsOptional("Flags_InvalidateCache");

	// Registry
	MarkNativeAsOptional("Flags_RegisterPlugin");
	MarkNativeAsOptional("Flags_GetRegisteredPluginCount");
}
#endif
