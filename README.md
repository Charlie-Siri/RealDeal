# Real Deal

A WoW Forever addon that won't let you leave a **Tarnished Undermine Real** on a boss's corpse.

Dungeon bosses of level 55+ drop a Real for each player, once a day per boss, but it doesn't pick itself up. When a
boss that drops one dies, Real Deal shows a big, pulsing alert at the top of the screen with the raid warning sound,
and keeps it there until you loot the Real.

![The alert](https://raw.githubusercontent.com/Charlie-Siri/RealDeal/main/docs/alert.png)

## When it alerts, and when it doesn't

- **Only bosses that drop Reals:** about 80 bosses in Blackrock Depths, Blackrock Spire, Dire Maul, Scholomance,
  Stratholme, the Sunken Temple, Blackmaw Hold and Shaper's Terrace (`Data/Bosses.lua`). Final bosses of some dungeons
  drop more than one: Thaurissan and Rivendare 2; Wyrmthalak, Drakkisath and King Gordok 3.
- **Not if you already looted that boss's Real today.** Each character's looted bosses are remembered until the daily
  reset (the same one as daily quests; resetting the instance doesn't reset it).
- **Not if the boss's loot has no Real for you.** If you open a boss's loot and there's no Real in it (you got it earlier
  today, before Real Deal knew, or you can't get one), that boss stays quiet until the reset.
- **Not at the carry cap.** If you already have the maximum, a chat line says so instead (a Real would be lost).
- **New bosses are learned:** if a Real shows up in the loot of a boss that isn't on the list, Real Deal adds it.

The alert says **"It's in this loot window"** when the Real is in the open loot, repeats the sound every 20 seconds (3 times) while the loot is still closed, and goes away as soon as you loot the
Real (just a chat line, no second banner), when the boss's loot has none, when you leave the instance (with a chat line if you left Reals behind), or with
**Dismiss**. Drag it to move it.

Entering one of the dungeons, a chat line says how many Reals are still yours there today.

## Commands

| Command | |
|---|---|
| `/reals` | Bosses still to loot today: in a dungeon, its bosses; outside, every dungeon |
| `/reals all` | Every dungeon, even inside one |
| `/reals test` | Show the alert |
| `/reals sound [on\|off]` | The raid warning sound |
| `/reals summary [on\|off]` | The chat line when entering a dungeon |
| `/reals reset` | Put the alert back at the top of the screen |
| `/reals forget` | Forget today's looted bosses for this character |
| `/reals log [n]`, `/reals log level <debug\|info\|warn\|error>`, `/reals log echo`, `/reals log clear` | The addon's log (saved in `RealDeal.lua` under SavedVariables) |

## How it works

- A boss's death is read from the units the client lets addons see, because WoW Forever doesn't give addons the
  combat log (0.1.0 relied on it, so the alert only came up once the loot window showed the Real). A dead unit whose
  GUID carries a listed boss's NPC ID means that boss died. Units: your target, focus, mouseover, boss frames,
  nameplates (checked as they go away), your party's or raid's targets. Checked on `UNIT_HEALTH`, `UNIT_FLAGS`,
  target and mouseover changes, `NAME_PLATE_UNIT_REMOVED`, `PLAYER_REGEN_ENABLED`, and twice a second inside a dungeon
  with Reals. `ENCOUNTER_END` (success) also counts, matched by boss name, for a boss that dies out of sight.
- In combat the client may hide unit values from addons ("secret values"). Those are skipped and read again when
  combat ends, which killing the boss usually does: worst case the alert comes a second after the fight.
- The combat log isn't asked for at all. On WoW Forever an addon that registers `COMBAT_LOG_EVENT_UNFILTERED` is
  blocked, and every login showed "RealDeal has been blocked from an action only available to the Blizzard UI"
  (0.2.1). It never delivered an event anyway, so 0.2.2 dropped it and nothing else changed. A boss learned from its
  loot takes its name from the dead unit you saw.
- The Real is a currency slot (currency 3469) in the boss's loot; `GetLootSourceInfo` says which corpse it's from.
- A pickup is `LOOT_SLOT_CLEARED` on that slot, or `CURRENCY_DISPLAY_UPDATE` for 3469 (auto loot).
- Looted bosses are saved per character with the time of the next daily reset
  (`C_DateAndTime.GetSecondsUntilDailyReset`).

## Data

- Boss list and how many Reals each drops: [Method's WoW Forever guide](https://www.method.gg/wow-forever/tarnished-undermine-reals-in-wow-forever-how-to-farm-them-and-all-items),
  cross-checked with [Zockify](https://www.zockify.com/forever/tarnished-undermine-real/). Guides disagree a little (Method
  lists 79 bosses, others 76); a missing boss is learned the first time its loot has a Real.
- NPC IDs: [QuestieDB](https://github.com/Questie/QuestieDB)'s Forever database (GPL-3.0).

## Install

`./install.sh` links this folder into WoW Forever's `Interface/AddOns`. Then `/reload`.

## Tests

`addon-sandbox`: `npm run check -- --usecase RealDeal/loot-the-real` , with the combat log off as in game: the
targeted boss dies and the alert shows at once, Real in the loot, looted; a boss dies via its nameplate, already looted
today, stays quiet; a boss that dies out of sight via `ENCOUNTER_END`; `/reals`; Dismiss; and no action blocked, as the
sandbox blocks registering the combat log like the game does).

## License

GPL-3.0 (see LICENSE.md).
