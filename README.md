# flags-core

Per-plugin access control for SourceMod (CS:S). Each plugin registers
a namespace and a set of flag letters (`a`-`z`) plus an optional numeric limit.  
It does **not** print anything itself beyond a small confirmation; pretty chat
output is delegated to the separate **printer** plugin.

## Dependencies

- [Printer](https://github.com/happydez/printer)

## databases.cfg

flags-core looks for a database config named **`flags-core`**.  
Add this block to `addons/sourcemod/configs/databases.cfg`:

```
"Databases"
{
    ...

    "flags-core"
    {
        "driver"    "mysql"
        "host"      "127.0.0.1"
        "database"  "your_db"
        "user"      "your_user"
        "pass"      "your_password"
        "port"      "3306"
    }
}
```

## Groups

`configs/flags/flags-groups.cfg`  

A group is a named bundle of `(plugin → flags + limit)` grants, applied with
`sm_flags_group <steamid> <group>`. Applying a group is strict, it deletes every
existing grant for that SteamID, then writes only the listed plugins, so plugins
**not** listed end up with no access.

```
"flags-groups"
{
    "VIP"
    {
        "paint"        { "flags" "sc"  "limit" "0"   }
        "map-decals"   { "flags" "ab"  "limit" "100" }
        "weapons"      { "flags" "fsh" "limit" "0"   }
    }

    "ROOT"
    {
        "paint"        { "flags" "sc"     "limit" "-1" }
        "map-decals"   { "flags" "abcdef" "limit" "-1" }
        "weapons"      { "flags" "fsh"    "limit" "-1" }
    }
}
```

- `flags` - letters `a`-`z` (meaning is per-plugin; see each plugin's available flags).
- `limit` - numeric: `-1` = unlimited, `0` = none/default, any other = that cap.
- Plugin ids must match what each plugin passes to `Flags_RegisterPlugin`
  (e.g. `paint`, `map-decals`, `weapons`, `triggers`).


## Using flags-core in your plugin

### 1. Includes

```sourcepawn
#include <flags-core>   // access (required dependency)
#include <printer>      // pretty chat
```

### 2. Register your namespace

Call once after all plugins are loaded (or on map start). Registering again with
the same id just updates the entry.

```sourcepawn
#define MY_PLUGIN "weapons"

public void OnAllPluginsLoaded()
{
    // id, display name, available flags, hasLimit, limit description, limit max
    Flags_RegisterPlugin(MY_PLUGIN, "Weapons", "fsh", false, "", 0);
}
```

Set `hasLimit = true` (+ a description and max) if your plugin uses the numeric
limit; the admin menu then shows limit controls.

### 3. Check access

```sourcepawn
// any of the given letters present?
if (Flags_HasForClient(client, MY_PLUGIN, "f"))
{
    // player has flag 'f' for "weapons"
}

// read the exact flags + limit a player holds
char flags[32]; int limit;
if (Flags_GetForClient(client, MY_PLUGIN, flags, sizeof(flags), limit))
{
    // limit == -1 means unlimited
}
```

### 4. Pretty chat via printer

```sourcepawn
#define MY_TAG "[Weapons]"

printer_colors_t gColors;

public void PP_OnColorsLoaded()
{
    PP_GetColors(gColors);
}

void Notify(int client)
{
    // prefix colour + your tag + text colour, then the message
    PP_PrintToChat(client, "%s%s%s grenades are now %senabled",
        gColors.sPrefix, MY_TAG, gColors.sText, gColors.sVariable2);
}
```

Available colour fields: `sPrefix`, `sText`, `sWarning`, `sVariable`,
`sVariable2`, `sVariable3` (configured in `configs/printer.cfg`). Also:
`PP_PrintToChatAll`, `PP_PrintToAdmins`.
