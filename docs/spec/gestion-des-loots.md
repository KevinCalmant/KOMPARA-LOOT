# WoW raid loot management addon specification

## Goal

During guild raids, the raid leader collects loot in their bags. The addon automatically opens **Need / Greed / Pass** rolls, helps hand each item to its winner, and keeps a record of completed handoffs.

The raid leader holds the items and initiates trades. Eligible players with the addon receive the roll windows.

## Beta priorities

This document describes target behavior. P0 covers checks before the first live raid, P1 covers the distribution workflow, and P2 is an optional enhancement that depends on the target WoW client. Use the existing guild-only, 30-second settings for the acceptance tests until the guild confirms its preferences.

### P0 · Check the raid before the first pull

The leader can run **Check raid** before starting a session and repeat it after a roster change. Show each character, reported addon version, protocol version and one of four states.

| State | Evidence | Leader action |
| --- | --- | --- |
| Compatible | The current check received a supported protocol version. | Proceed. |
| Incompatible | The client reported an unsupported protocol version. | Ask the player to update. |
| Offline | The raid roster reports a disconnected player. | Recheck after reconnect. |
| No reply | An online player did not reply before the check closed. | Ask the player to check their addon and retry. |

Show counts and names. Mark guests excluded by guild policy separately. A missing reply cannot establish whether the addon is installed. Ignore stale replies from previous checks. The leader may proceed after a warning. A check neither grants item eligibility nor changes roll deadlines.

For each attempt, show the number of responses among eligible players. Count **Pass** as a response. Keep silence separate from **Pass**, including after a reconnect. Never generate a vote from a compatibility check.

## Feature 1 — Automatic rolls when loot arrives

When the addon can match a raid drop to a specific tradeable copy in the leader’s bags and establish who may receive it, it automatically opens a roll. Other candidate copies enter **Review** first. Eligible players see a window inspired by WoW's loot roll window. It shows the item, its tooltip, the time remaining, and **Need**, **Greed**, and **Pass** buttons.

- Each player can respond once per item. **Need** and **Greed** roll from 1 to 100. **Pass** closes the window for that player. An unanswered roll contributes no score when the timer expires.
- When the timer ends, voting closes and the item waits for batch allocation.
- If nobody chooses Need or Greed, the item becomes **No winner**. The raid leader or the category manager can reopen the roll.
- Every copy has its own roll, including identical items received together. The item stays in the raid leader's bags until handoff.

### P0 · Explain why a copy needs review

Show one row per candidate copy with the item, unique item identifier (GUID), current bag and slot, reason and next action. Update the location if the leader moves the copy.

| Reason | Next action |
| --- | --- |
| Item data still loading | Wait for item details. Keep the row visible until resolved or dismissed. |
| No matching encounter event, including a player transfer | Verify the source and identify the physical copy. |
| Ambiguous match, including identical copies or late events | Resolve each copy separately. Never assign an event to a copy by elimination alone. |
| Bound item or uncertain recipients | Check the remaining trade time and eligible recipients in WoW. |

The leader can confirm a verified copy once or dismiss its review row without moving the item. Block session closure while unresolved rows remain. If the leader cannot verify eligibility for the participating group, leave the item out of automatic distribution. For a bound reroll, require a fresh check and restrict the pool to originally verified players still present. An original recipient who returns may participate again.

### Allocation priority

The raid leader or the manager of a category represented in the batch can start allocation once all rolls in the batch have closed. A batch can group the drops from one boss, for example. Each confirmed copy rolls independently as soon as it clears collection or review.

1. Award every item for which only one player chose **Need** or **Greed**.
2. Process contested items in roll opening order. Consider **Need** first. If nobody chose Need, consider **Greed**.
3. Among players in the highest-priority roll type, award the item to the player with the fewest items already awarded during the raid session. Update the count after each award and include both **Pending handoff** and **Handed off** items. If several players have the same count, the highest roll wins. If the highest score is tied, only the tied players roll again, keeping their original roll type.

**Example.** Léa and Max start with zero awards. Léa chooses Need on three items, and Max chooses Need on two of those same items. Léa first receives the item she is the only player to request. Max then wins the first contested item, even if Léa rolled higher. By the final item, both have one award, so the roll score decides the winner.

### P1 · Explain the winning decision

At calculation time, save the decisive rule for each copy. Show a short explanation beside the proposed or confirmed winner. The leader and the current manager of the category can expand it to see the batch, attempt, roll types, pre-award counts, scores and each tiebreak. Keep the details within the existing permissions.

| Example from the solo simulator | Explanation shown to the leader |
| --- | --- |
| Helm | Léa was the only claimant. The helm counts before either contested ring. |
| First ring | Both chose Need. Max had 0 awards and Léa had 1. Max wins with 22 against 98. |
| Second ring | Both had 1 award. Léa wins with 72 against 48. |
| Robe | Nora and Milo tied at 88 on Need. Nora wins the tiebreak 92 to 35. |

Count a delegated proposal immediately and only once. Confirmation changes its status. Cancellation removes it from future counts. Preserve the original explanation through later confirmations, cancellations, rerolls and UI reloads. If a legacy record lacks a snapshot, show **Decision details unavailable**. Never reconstruct old counts from current totals.

## Feature 2 — Handoff history

When a handoff is confirmed, the addon adds a history entry with the handoff date, the item, the receiving character, the winning roll type, and its score. Each handed-off copy creates one entry. Awards awaiting handoff, interrupted trades, and cancelled distributions produce no handoff entry.

| Handoff date | Item | Character | Roll type | Score |
| --- | --- | --- | --- | ---: |
| 6 Dec 2026 | Boss ring | Léa | Need | 38 |
| 6 Dec 2026 | Boss ring | Max | Greed | 96 |

The raid leader can view history in-game. WoW stores it locally in the addon's `SavedVariables` file, which it writes on normal logout or UI reload. [SavedVariables documentation](https://warcraft.wiki.gg/wiki/SavedVariables)

Link each completed handoff to the decision for that exact copy. Keep decision records separate from handoff history so a proposal, a cancelled award or a confirmation prompt never counts as delivery.

## Feature 3 — Assisted trading and handoff tracking

1. Once the award is confirmed, the addon records the winner and winning roll in the raid leader's list. The item becomes **Pending handoff** and stays in the leader's bags. The raid can continue and the item can be handed off later while WoW's trade window remains open.
2. When the raid leader is ready and the winner is within range, the raid leader clicks **Trade with [player]**. The addon opens WoW's native trade window, verifies the recipient, and places the awarded copy when the client permits safe placement. For bound copies, the leader checks the recipient and deadline and places the item manually using the displayed bag and slot. Both players accept the trade in WoW. [Example of automatic item placement](https://rclootcouncil.com/wiki/Options) · [WoW API for trade acceptance](https://warcraft.wiki.gg/wiki/Wow_API)
3. The leader verifies the handoff and selects **Mark as handed off**. During the beta this explicit confirmation records the delivery, including when a trade success prompt is available.
4. If the winner is out of range, disconnected, or the trade is interrupted, the loot stays **Pending handoff**. The raid leader can retry from the list. If handoff becomes impossible, the raid leader can mark the distribution **Cancelled**.

| Status | Meaning |
| --- | --- |
| **Rolling** | Players can submit their votes. |
| **Awaiting allocation** | Voting is closed. The batch awaits winner calculation or, for a delegated item, confirmation by the category manager. |
| **No winner** | Nobody chose Need or Greed. The raid leader or category manager can reopen the roll. |
| **Pending handoff** | The winner is recorded. The raid leader can start or retry the trade while WoW still allows it. |
| **Handed off** | The handoff is confirmed and appears in history. |
| **Cancelled** | The raid leader closed the distribution. |

### P1 · Group pending handoffs by winner

The **Pending handoffs** view groups copies across bosses by winning character. Show the outstanding count, one row per GUID, location, recipient availability and next action. Keep one trade attempt active at a time. Recheck the target and copy before placement. A missing or locked copy must never cause substitution of an identical item. Only a confirmed delivery or an explicit cancellation removes its row. The session owner can settle pending handoffs locally after the raid disbands.

### P1 · Warn before trade time expires

Sort groups by their earliest reliable deadline and rows by remaining time. Keep unknown deadlines visible with **Check trade time**. Use **No time limit** only when established by the client. Never infer an expiry from loot arrival. For beta testing, warn the leader once per copy at five minutes remaining, including a copy first seen inside that interval. Preserve warning state through reloads. If the deadline expires, block automatic placement, flag the row for review and leave it pending.

### P2 · Suggest confirmation after a successful trade

When the target client provides reliable evidence, show **Confirm handoff** with the winner and exact copy. Require the active attempt, matching recipient, final trade contents, a success event and disappearance of the tracked GUID from the leader’s bags. If any evidence is missing or ambiguous, retain the manual path. Closing the window, accepting an offer or losing an item from the bags alone cannot trigger the prompt. Dismissing a prompt leaves the item pending. Duplicate events and repeated clicks cannot create another entry.

## Feature 4 — Administration and category delegation

An administration screen lets the raid leader select a category manager from raid members running the addon. For example, player A can manage **plate** and player B can manage **cloth**. One player can manage several categories. The raid leader manages any category without a delegate, such as trinkets.

- **Category manager.** Can view their categories' loot and roll results, reopen rolls with no winner, and confirm the suggested winner for each item in their scope. Confirmation moves the item to **Pending handoff**.
- **Raid leader.** Can view all categories and retains allocation rights for all items. Can add, remove, or replace delegates during the raid, and can take over pending allocations if a delegate disconnects. Each item can be confirmed only once.

Winner calculation is shared across all categories in the batch. Items with one claimant are processed first, and each calculated winner counts toward subsequent items. The order in which managers confirm proposed winners therefore does not change the distribution. In categories without a delegate, the calculation confirms the award and the item immediately becomes **Pending handoff**.

**Example.** Player A confirms the award of a plate helm. It becomes **Pending handoff** and remains in the raid leader's bags for an assisted trade later.

## Validation scenarios

- An eligible drop reaches the raid leader's bags. Eligible players see a roll window without intervention from the raid leader.
- Two copies of the same item arrive together. Each copy keeps its votes and result independently.
- Need 38 beats Greed 96 regardless of the number of previous awards. Two Need players tied in both award count and highest score trigger a reroll limited to those players.
- Léa and Max both choose Need on two of three items. Only Léa requests the third. Even when that third roll closes last, Léa receives the sole claim first, and Max wins the first contested item if both started with no awards.
- All players pass or let the timer expire. The raid leader sees **No winner** and can reopen the roll.
- The raid leader awards loot after a boss. It stays in the leader's bags as **Pending handoff** until trade begins, which could be after the next boss. The addon places the correct copy in the trade. A confirmed handoff creates one history entry. A cancelled trade leaves the item **Pending handoff**.
- Player A manages plate and player B manages cloth. A can confirm the winner of a plate helm and B can confirm the winner of a cloth robe. Each has rights in their own category, and the raid leader can take over both awards.
- A player wins a plate item they were the only person to request. This award counts toward a contested cloth item in the same batch, even if the cloth manager confirms first.
- History remains available after a UI reload.

### Beta acceptance checks

| Priority | Scenario | Expected result |
| --- | --- | --- |
| P0 | Check 20 eligible players with 17 compatible, 1 incompatible, 1 offline and 1 silent. Reconnect and repeat. | Counts sum to 20. A late reply from the first check cannot overwrite the second. For 12 Need, 3 Greed and 2 Pass, show 17 responses and 3 unanswered. |
| P0 | Open six copies at once for 40 players during a compatibility check. | On the target client, measure time left on receipt. Every eligible connected compatible client receives its window before expiry. The check never restarts the timer. |
| P0 | Receive a direct drop, a transfer without an event and two identical arrivals with one late event. Move one copy while metadata loads. | Only an unambiguous eligible drop opens automatically. All unresolved copies remain identifiable in Review with an actionable reason. No duplicate rolls or silent loss at closure. |
| P1 | Replay the simulator examples, reverse manager confirmations, cancel an earlier award and reload. | Earlier decisions retain their counts and scores. The next calculation excludes the cancelled award. Need 38 beats Greed 96 by roll type. |
| P1 | Award two identical rings to one character. Interrupt, retry, confirm one and disband. | The group count changes from 2 to 1 only after confirmation. The owner can resolve the remaining row after reload. Only one handoff exists so far. |
| P1 | Compare 8 minutes, 4 minutes and an unknown deadline. Reload and advance time. | The 4-minute copy warns immediately, the 8-minute copy warns once at 5 minutes, and the unknown copy requests verification. No duplicate alerts. |
| P2 | Compare success, cancellation, wrong recipient and ambiguous identical copies. Replay success twice. | Only a verified match offers confirmation. History stays unchanged until the leader confirms and contains one entry afterward. |

Use [the raid validation guide](../raid-validation.md) for live checks and [the simulator guide](../simulateur.md) for deterministic allocation examples. The simulator cannot establish network delivery or native trade behavior.

## Decisions to confirm

- **WoW edition and loot collection.** Confirm which edition the guild plays and how the raid leader obtains items. Arrival in the leader's bags triggers the process. WoW's rules determine which items can be traded and which players can receive them. [Retail group loot](https://www.curseforge.com/wow/addons/rclootcouncil) · [Loot trade conditions](https://us.forums.blizzard.com/en/wow/t/cannot-trade-any-item-no-tooltip-shows-up-on-trade-item/1769426)
- **Eligibility in mixed raids.** Decide whether players outside the guild can participate when they are eligible to receive the item.
- **Roll duration.** Set the countdown duration.
- **Handoff confirmation.** Determine which client events can support the optional confirmation prompt and whether reliable per-copy expiry times are available. Confirm the proposed five-minute warning threshold.
