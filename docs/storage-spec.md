# Storage spec (milestone 6: cleaning up old data)

`GuildSlotsDB` is account-wide. `GuildSlotsDB.guild` is the session store (`env.store`), and
`GuildSlotsDB.bank[guild]` is the officer's bank book. Most per-guild tables already have a count
or age limit (`docs/witness-spec.md`, `docs/follow-spec.md`, `docs/payout-spec.md`), but those
limits applied only to the guild of the current session, and a few tables had no limit at all.
`Guild.prune(store, guild, me, now)` runs once before every session is created and fixes both.

## 1. Visits

`store.visited[guild]` is the time of the last session created for that guild. The current guild
gets `floor(now)`. A guild found in any per-guild table without a visit time gets `floor(now)`
too (migration: data from before this milestone starts its 60 days now).

## 2. Other guilds

For every guild other than the current one:

- **Not visited for 60 days** (`STALE_AGE`): everything of that guild goes except
  `accounts[guild]` and `open[guild]`. Those two hold the own tokens and an open win, and they
  are needed if the character comes back. `Guild.prune` returns the names of the guilds it
  dropped this way, and `Main` also removes `GuildSlotsDB.bank[guild]` for each of them.
- **Otherwise** the age rules of the current guild apply to it as well: witness rows, alerts and
  samples older than 14 days go (`WITNESS_AGE`).

## 3. Players of the current guild

The data about another player that is needed to check that player's payout stays as long as the
guild does: `anchors`, `seen`, `heard` and the `follow` snapshot. Dropping any of these would
turn a red finding into a missing one when a player comes back after a long break, which is
exactly the moment a rewritten history would pass. What only serves the display goes after 60
days:

- `keys[guild][player]` (ticker) when its `time` is 60 days old.
- `follow[guild][player].entries` and `.base` (luck index, officers only) when the officer last
  heard the player (`heard[guild][player].time`) 60 days ago. A record without a heard time keeps
  them.

## 4. Per guild and character

`purchases` and `requests` were one list each for every guild and character on the WoW account.
They are now `purchases[guild][me]` and `requests[guild][me]`, with the same count limits (100 and
50). A list in the old form (a plain array) is moved to the current guild and character once.

## 5. Commits in memory

`commits` (the latest HELLO commit per sender) is no longer stored. Since a commit counts only
when it was heard in the current session (`liveCommit`, `docs/follow-spec.md` section 2), a stored
one had no use after a reload. `Guild.prune` removes `store.commits`.

## Not changed

- `accounts[guild][me]` grows with every spin. The payout `LOG` sends the whole account, so it
  cannot be shortened without a protocol change.
- `secret` is one value for the WoW account, shared by every character and guild. It is small and
  rotates daily; keying it per guild would change the witness protocol and is left for later.
- `info` keeps only the last guild's settings line. It is one value and does not grow.
