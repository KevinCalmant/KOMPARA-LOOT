# WoW raid loot management addon specification

## Goal

During guild raids, the raid leader collects loot in their bags. The addon automatically opens **Need / Greed / Pass** rolls, helps hand each item to its winner, and keeps a record of completed handoffs.

The raid leader holds the items and initiates trades. Eligible players with the addon receive the roll windows.

## Feature 1 — Automatic rolls when loot arrives

When a tradeable raid item reaches the raid leader's bags during the session, the addon automatically opens a roll. Eligible players see a window inspired by WoW's loot roll window. It shows the item, its tooltip, the time remaining, and **Need**, **Greed**, and **Pass** buttons.

- Each player can respond once per item. **Need** and **Greed** roll from 1 to 100. **Pass** closes the window for that player. An unanswered roll contributes no score when the timer expires.
- When the timer ends, voting closes and the item waits for batch allocation.
- If nobody chooses Need or Greed, the item becomes **No winner**. The raid leader or the category manager can reopen the roll.
- Every copy has its own roll, including identical items received together. The item stays in the raid leader's bags until handoff.

### Allocation priority

The raid leader or the manager of a category represented in the batch can start allocation once all rolls in the batch have closed. A batch can group the drops from one boss, for example. Each item's roll still opens automatically on receipt.

1. Award every item for which only one player chose **Need** or **Greed**.
2. Process contested items in roll opening order. Consider **Need** first. If nobody chose Need, consider **Greed**.
3. Among players in the highest-priority roll type, award the item to the player with the fewest items already awarded during the raid session. Update the count after each award and include both **Pending handoff** and **Handed off** items. If several players have the same count, the highest roll wins. If the highest score is tied, only the tied players roll again, keeping their original roll type.

**Example.** Léa and Max start with zero awards. Léa chooses Need on three items, and Max chooses Need on two of those same items. Léa first receives the item she is the only player to request. Max then wins the first contested item, even if Léa rolled higher. By the final item, both have one award, so the roll score decides the winner.

## Feature 2 — Handoff history

When a handoff is confirmed, the addon adds a history entry with the handoff date, the item, the receiving character, the winning roll type, and its score. Each handed-off copy creates one entry. Awards awaiting handoff, interrupted trades, and cancelled distributions produce no handoff entry.

| Handoff date | Item | Character | Roll type | Score |
| --- | --- | --- | --- | ---: |
| 6 Dec 2026 | Boss ring | Léa | Need | 38 |
| 6 Dec 2026 | Boss ring | Max | Greed | 96 |

The raid leader can view history in-game. WoW stores it locally in the addon's `SavedVariables` file, which it writes on normal logout or UI reload. [SavedVariables documentation](https://warcraft.wiki.gg/wiki/SavedVariables)

## Feature 3 — Assisted trading and handoff tracking

1. On allocation, the addon records the winner and winning roll in the raid leader's list. The item becomes **Pending handoff** and stays in the leader's bags. The raid can continue and the item can be handed off later while WoW's trade window remains open.
2. When the raid leader is ready and the winner is within range, the raid leader clicks **Trade with [player]**. The addon opens WoW's native trade window, verifies the recipient, and places the awarded copy into it. Both players accept the trade in WoW. [Example of automatic item placement](https://rclootcouncil.com/wiki/Options) · [WoW API for trade acceptance](https://warcraft.wiki.gg/wiki/Wow_API)
3. If the addon can verify that the exact copy reached the winner, it marks the item **Handed off** and records the handoff. If the target edition does not expose a reliable success signal, the raid leader can click **Mark as handed off** after verifying the trade.
4. If the winner is out of range, disconnected, or the trade is interrupted, the loot stays **Pending handoff**. The raid leader can retry from the list. If handoff becomes impossible, the raid leader can mark the distribution **Cancelled**.

| Status | Meaning |
| --- | --- |
| **Rolling** | Players can submit their votes. |
| **Awaiting allocation** | Voting is closed. The batch awaits winner calculation or, for a delegated item, confirmation by the category manager. |
| **No winner** | Nobody chose Need or Greed. The raid leader or category manager can reopen the roll. |
| **Pending handoff** | The winner is recorded. The raid leader can start or retry the trade while WoW still allows it. |
| **Handed off** | The handoff is confirmed and appears in history. |
| **Cancelled** | The raid leader closed the distribution. |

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

## Decisions to confirm

- **WoW edition and loot collection.** Confirm which edition the guild plays and how the raid leader obtains items. Arrival in the leader's bags triggers the process. WoW's rules determine which items can be traded and which players can receive them. [Retail group loot](https://www.curseforge.com/wow/addons/rclootcouncil) · [Loot trade conditions](https://us.forums.blizzard.com/en/wow/t/cannot-trade-any-item-no-tooltip-shows-up-on-trade-item/1769426)
- **Eligibility in mixed raids.** Decide whether players outside the guild can participate when they are eligible to receive the item.
- **Roll duration.** Set the countdown duration.
- **Handoff confirmation.** Verify that the target client can automatically confirm the transfer of a specific copy to the correct player.
