# KomparaLoot implementation guide

The [loot management specification](spec/gestion-des-loots.md) defines the expected behavior. Follow the steps in order and deliver tests with each step. The reference repository is Next Pull Tracker `v1.4.7`, verified at commit `df57e63ea785edfd1612bb7b0c8472392a05406b`. [Reference tag](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/tree/v1.4.7)

## 1. Set up Lua and the test suite

Install the `KomparaLoot` directory under `Interface/AddOns/` to test in-game. Use `KomparaLoot.toc` at the repository root as the manifest, with `## SavedVariables: KomparaLootDB`. Set `## Interface` to the fourth value returned by `GetBuildInfo()` on the target client. The reference tag declares `120100`, making Retail the initial development target pending confirmation with the guild.

| File | Responsibility | Reference in `v1.4.7` |
| --- | --- | --- |
| `init.lua` | Initialize the namespace received through `local _, addon = ...`, constants, and `addon.L`. | [`init.lua`](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/init.lua) |
| `locales.xml`, `Locales/enUS.lua`, `Locales/frFR.lua` | Load English by default, then apply French on `frFR`. Keep labels, messages, and date formats in the locale files. | [`locales.xml`](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/locales.xml) |
| `Modules/State.lua` | Manage sessions, batches, loot, votes, awards, and transitions. Inject the clock and random draws for tests. | [`State.lua`](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/Modules/State.lua) |
| `Modules/Wow.lua`, `Modules/Comm.lua`, `Modules/Trade.lua` | Encapsulate bags and raid state, the addon protocol, and trades, respectively. | [`Utils/Wow.lua`](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/Utils/Wow.lua) for isolating WoW calls |
| `Modules/UI.lua`, `Core.lua` | Render windows and forward actions to the model. In `Core.lua`, initialize on `ADDON_LOADED` for this addon only and use a frame to route events. | [`Core.lua`](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/Core.lua) |
| `.busted`, `spec/helpers/wow_mocks.lua`, `spec/*_spec.lua` | Run `busted` under Lua 5.1. Load sources with `assert(loadfile(path))("KomparaLoot", addon)` and recreate mocks for each test. Use `busted` in CI as well. | [Busted config](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/.busted) · [Mocks](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/spec/helpers/wow_mocks.lua) · [CI](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/.github/workflows/test.yml) |

Load the communication libraries, `init.lua`, `locales.xml`, `Modules/load_modules.xml`, and `Core.lua` in that order. The module XML follows the table order. Use a plain `SavedVariables` table. MDT, AceDB, and the tracker’s publishing identifiers belong to the reference project. If packaging is added, follow its approach to declaring embedded libraries and excluding `docs/` and `spec/`. [Tracker manifest](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/MythicDungeonTools_NextPullTracker.toc) · [Tracker packaging](https://github.com/KevinCalmant/MythicDungeonTools_NextPullTracker/blob/v1.4.7/.pkgmeta)

## 2. Implement the data model and allocation

### Data

| Object | Fields to keep |
| --- | --- |
| Session | `id`, `leadGUID`, `activeBatchId`, ID and opening-order counters, `batches`, and `lootsById`. Build the session key from the leader's GUID and a persistent session counter. |
| Batch | `id`, `lootIds` in receipt order, `phase` (`collecting`, `allocating`, `allocated`), a queue of contested items, and a cursor for resuming allocation. |
| Loot | `id`, `batchId`, `itemGUID`, `itemLink`, `status`, `attempt`, `openSeq`, `deadline` in server seconds, `eligibleByGUID`, `votesByGUID`, and `winner` or `tie` as applicable. Read current `bag` and `slot` positions on demand. |
| Vote | `kind` (`need`, `greed`, `pass`) and an integer `score` from 1 to 100 for `need` and `greed`. The leader draws the score with `math.random(1, 100)` and keeps the first accepted vote. |
| Winner | GUID, full `Name-Realm`, roll type, and deciding score. Use GUIDs to compare characters and full names for display and routing. |
| History | `historyByLootId[lootId] = { deliveredAt, itemLink, winnerGUID, winnerName, kind, score }`. Sort by date descending, then by `lootId` for display. |

Build an opaque `lootId` for each copy from `sessionId` and a session counter. Keep the `itemGUID → lootId` mapping throughout the session, including after closure or cancellation. Every roll event and button targets a `(lootId, attempt)` pair. A reroll increments `attempt`. If eligible, the leader can vote through the same local validation.

### Transitions

| Starting state | Trigger | New state |
| --- | --- | --- |
| Newly verified copy | Add to the collecting batch and open automatically | `rolling` — Rolling |
| `rolling` | Deadline with at least one Need or Greed | `waiting` — Awaiting allocation |
| `rolling` | Deadline without Need or Greed | `no_winner` — No winner |
| `no_winner` | Leader clicks **Reroll** while the copy is still tradeable | `rolling`, new attempt. Keep the existing batch if it is still collecting. Otherwise, move the copy to the collecting batch and give it a new opening order. |
| `waiting` | Allocation finds a single winner | `pending_delivery` — Pending handoff |
| `waiting` | Tie for first place | `rolling`, new attempt limited to the tied players with the same roll type |
| `pending_delivery` | Handoff confirmed | `delivered` — Handed off, with one history entry |
| `pending_delivery` | Leader cancels distribution | `cancelled` — Cancelled |

Votes expire at `now >= deadline`. The leader closes attempts at the deadline even if everyone voted. Store **Pass** to prevent a second response. Represent an unanswered roll by the absence of a vote. Before mutating state, a timer callback checks `lootId`, `attempt`, status, and time. The initial development duration is **30 seconds**, defined in one place and shared by rerolls.

### Allocate a batch

1. Enable **Allocate batch** when the collecting batch contains items and all its attempts have closed. On click, freeze its `lootIds`, move it to `allocating`, and open a new collecting batch for subsequent items. Run one allocation at a time per session.
2. Count awards by GUID from all `pending_delivery` and `delivered` items across the session. Apply each award immediately and increment the winner's count. Recompute counts when resuming after a tiebreaker to account for intervening cancellations. Awards already made stand until the raid leader cancels them.
3. Process `waiting` items in `openSeq` order. Award every item with exactly one Need or Greed vote first. Keep contested items in that order for the next pass. Items marked `no_winner` remain visible and can be reopened.
4. For each contested item, consider Need votes if there are any, otherwise Greed. Within that group, keep players with the fewest awards, then those with the highest score. Award the item when one player remains.
5. If several players remain, pause allocation at that item and open a new attempt limited to the tied players. Their window offers their original roll type and **Pass**. At the deadline, the highest new score wins. Another tie triggers a reroll for the remaining tied players. No valid responses produce `no_winner`. Continue with the next item and skip awards already applied.
6. Move the batch to `allocated` when the queue is empty. Test allocation and vote validation in `State.lua`, with injected scores and mocked WoW calls at the boundary.

## 3. Connect loot collection to a real raid

Add `/komparaloot` to open the panel. **Start session** requires a raid group and the leader role. Snapshot bag item GUIDs at that point. Pause new rolls and state changes when the character is no longer raid leader. Resume with the same leader and session when the checks pass again. **End session** stops collection once rolls and allocation are finished. Pending handoffs stay accessible to the raid leader who holds the items.

1. Add `Wow.scanBags()` to index items by GUID. On Retail, start with `C_Container.GetContainerNumSlots`, `C_Container.GetContainerItemInfo`, `ItemLocation:CreateFromBagAndSlot`, and `C_Item.GetItemGUID`. Rebuild the index on `BAG_UPDATE_DELAYED`. Moving a copy between slots preserves its GUID. Identical copies in separate slots each have their own GUID. Limit initial validation to unstacked items with a GUID exposed by the client. [Bag API](https://warcraft.wiki.gg/wiki/C_Container) · [Item GUID](https://warcraft.wiki.gg/wiki/API:C_Item.GetItemGUID)
2. Check **raid provenance**, **tradeability**, and **authorized recipients** independently in the WoW adapter. Use `BAG_UPDATE_DELAYED` to trigger matching. Arrival in the bags and an identical link alone do not prove raid provenance. For the collection path being tested, match boss loot evidence to a new copy using the full item identity and available quantity. Check `ENCOUNTER_LOOT_RECEIVED` for a direct drop and verify the receipt sequence when another player hands the item to the leader. Retain signals and new GUIDs long enough to handle both arrival orders. Consume each piece of evidence once per copy. [Client event catalog](https://warcraft.wiki.gg/wiki/Events/Names)
3. For bound items, verify whether `C_TooltipInfo.GetBagItem` exposes `TradeTimeRemaining` on the target client and whether the signal indicates an active trade window. Determine independently which GUIDs can receive that copy. The trade timer describes the item and the roster identifies players present. If individual eligibility or provenance is unknown for a collection path, leave the copy pending verification and record the reason. Keep that case covered by mocks until the actual rule is known. [Tooltip data](https://wowlua.dev/api/C_TooltipInfo) · [Loot trade conditions](https://us.forums.blizzard.com/en/wow/t/cannot-trade-any-item-no-tooltip-shows-up-on-trade-item/1769426)
4. Once all three checks pass, intersect the authorized recipients with the raid roster. For development, limit participants to **the leader's guild**, pending confirmation. Send the roll to those players over the addon protocol. On reroll, filter eligible players again for current raid membership and trade eligibility. Open a batch when the first verified item arrives. Later items join the collecting batch until allocation starts.

**Required validation on the guild client.** Record the edition, build, and actual collection method. For a direct drop and, if used, a transfer to the leader, record event order and usable arguments, the GUID, the tradeability signal, and the source of authorized recipients. Also test a bag move, two identical copies, a non-tradeable raid item, and an ordinary item received during the session. If the collection method cannot provide the necessary evidence, bring the behavior decision to the guild before broadening functional scope. The model, interface, and protocol can be delivered and tested independently of that decision.

## 4. Connect clients and roll windows

Use the `KomparaLoot` prefix and bundle `AceComm-3.0` with its dependencies for queuing and splitting long messages. Register the prefix on initialization. Send `WHISPER` messages to full character names and handle messages to the leader locally. Encapsulate transport in `Comm.lua` so it can be tested without WoW. [Addon messaging API](https://warcraft.wiki.gg/wiki/API:C_ChatInfo.SendAddonMessage) · [AceComm-3.0](https://www.wowace.com/projects/ace3/pages/api/ace-comm-3-0)

| Message | Direction | Body after protocol version `1` |
| --- | --- | --- |
| `OPEN` | Leader → candidate | `sessionId`, `lootId`, `attempt`, `deadline`, `allowedKind` (`any`, `need`, or `greed`), `itemLink` |
| `VOTE` | Candidate → leader | `sessionId`, `lootId`, `attempt`, `kind` |
| `ACK` | Leader → candidate | `sessionId`, `lootId`, `attempt`, stored vote type |
| `CLOSE` | Leader → candidate | `sessionId`, `lootId`, `attempt` |
| `SYNC` | Candidate → current leader | No fields. The leader resends active `OPEN` messages for the candidate, followed by any stored vote `ACK` messages. |

Encode the version, message name, and fields as tab-separated values. Reserve the last `OPEN` field for the full item link. Use ASCII identifiers and technical fields. Validate the version, required fields, values, and size before calling the model. Resolve the actual transport sender in the roster by full name and verify their GUID. The player accepts messages from the current raid leader. The leader requires the active session, current attempt, an eligible candidate, a valid roll type, and an unexpired deadline. A repeated vote for an active attempt returns the ACK for the first response. The player keeps the highest `attempt` seen for each `lootId` and the local state of that attempt. A duplicate `OPEN` preserves this state. A `CLOSE` records closure even if the corresponding `OPEN` arrives later. Ignore older attempts.

The personal roll window shows the item link, WoW tooltip, countdown, and allowed buttons. Clicking records the local choice and disables the buttons until the ACK arrives or the window expires. If the ACK is delayed, retry the same vote once before expiration. Send `SYNC` when a player loads into a raid or the leader changes. When the leader restores a session, send candidates the state of their active attempts. An expired attempt stays closed after `/reload`.

The leader panel shows items, statuses, and available results. Show **Allocate batch** for the collecting batch, **Reroll** for `no_winner`, and **Trade with [player]**, **Mark as handed off**, and **Cancel distribution** when step 5's conditions are met. Add a **History** tab with the columns from the specification and an empty state.

## 5. Hand off items and persist history

1. When the leader clicks **Trade with [player]**, locate the winner by GUID in the raid and the item by GUID in the bags. Verify that no assisted trade is already active and the item is still tradeable. Request the trade from the click using the native API available on the client. If the request fails or no trade opens within ten seconds, release the attempt and keep `pending_delivery`.
2. On `TRADE_SHOW`, verify the partner against the identity exposed by the client and the raid roster. Recheck the item GUID, current slot, state, and cursor. Put the copy in an empty offer slot through native calls verified in-game, starting with `C_Container.PickupContainerItem` and `ClickTradeButton`. If WoW requires a click inside the trade window, provide a **Place item** button with the same checks. If the partner is ambiguous, the item is missing, or the trade opened with someone else, keep the item `pending_delivery`. Both players accept through the native interface. [WoW API](https://warcraft.wiki.gg/wiki/Wow_API) · [RCLootCouncil item placement option](https://rclootcouncil.com/wiki/Options)
3. Start with **Mark as handed off**. After the trade window closes, show a confirmation identifying the item and winner so the leader can confirm the transfer they verified. Enable automatic confirmation only after testing proves that the success signal, partner identity, and placed copy can be tied to the same attempt, even if the notifications arrive in different orders. A close event, two acceptances, or the GUID disappearing from bags is individually insufficient. After interruption, keep the status and allow retrying.
4. Route both confirmation methods through `confirmDelivery(lootId, deliveredAt)`. Require `pending_delivery`, a complete winner record, and an unused history key. In the same Lua call, write `historyByLootId[lootId]` and move the item to `delivered`. A second call for the same key has no effect. `cancelled` ends the handoff without writing history.
5. Initialize `KomparaLootDB` with `schemaVersion = 1`, the session counter, the character's sessions with pending handoffs, the active session if any, and `historyByLootId`. Keep deadlines in server seconds (`GetServerTime()`) to close expired attempts after reload. Rebuild bag positions, raid state, and timers on load. Trade attempts are transient. Closing or reloading the UI never marks them handed off. WoW writes `SavedVariables` on normal logout or `/reload`. [SavedVariables](https://warcraft.wiki.gg/wiki/SavedVariables)

## 6. Verify before shipping

| Level | Scenario and expected result |
| --- | --- |
| Busted, state | Two copies of the same link produce two `lootId` values, independent votes, and independent results. Moving the same GUID keeps its initial ID. |
| Busted, state | Need 38 beats Greed 96 even if the Need candidate already has more awards. Counts include Pending handoff and Handed off. |
| Busted, state | Open two contested drops and a third requested only by Léa. Close that third roll last. Léa still receives it first, Max wins the first contested drop, and the score decides the second contested drop when their award counts match. |
| Busted, state | Tie on roll type, count, and score. Only tied players reroll with their original type. The next item waits and allocation resumes once. Cover repeated ties and a tiebreaker with no responses. |
| Busted, state and transport | Pass and expiration produce No winner without a draw. Duplicate, late, wrong-sender, and stale-attempt votes do not change the result. A stale timer cannot close a reroll. |
| Busted, bags and handoffs | Test both arrival orders for bag scans and loot provenance, delayed data, a moved GUID, identical copies, the wrong trade partner, cancelled trade, repeated confirmation, and cancelled distribution. A history row is created only on confirmation. |
| WoW client, raid group | With the actual collection method, observe automatic roll windows for eligible players with the addon. Check the link, tooltip, three choices, expiry, a tiebreaker, and exclusion of an ineligible player. Test two characters with the same name on different realms if possible. |
| WoW client, handoff | Trade with the winner in range while two identical copies are in the bags. Verify the correct copy is placed, interrupt and retry, confirm the handoffs, and verify one history row per copy after `/reload`. Also test an out-of-range winner and a manual confirmation after trading. |

The first code delivery is validated when `busted` and the client scenarios pass for the chosen collection method. Record the build and the confirmation method actually tested. **30 seconds**, **guild-only participation**, **Retail**, and **manual confirmation initially** are provisional development choices. Confirm them before finalizing the version the guild uses in raids.
