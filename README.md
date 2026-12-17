# runtime-gamblers
A casino RPG made in Godot for Capstone II
#rachel push test
#Brendan is pushing >:{
#Hunter is now pushing...

## Play the Game

To play the game on Windows, open the `Builds` folder in the project directory and double-click `RuntimeGamblers.exe`. No Godot installation is required.

## Hold'em buy-ins and wallet

Press **F5**, start or load a game, approach a **left-side table**, and press **X**.
Bottom/middle/top select low/mid/high stakes; stakes stay fixed at that world table.
The game uses the official Wallet autoload, shared with blackjack and the game HUD. NPC hole cards
are face down during play; live hands are revealed at showdown and folded hands
stay hidden. The development reveal setting is off by default.

| Table | Small / big blind | Cap per street | Buy-in |
| --- | --- | --- | --- |
| Low | 1 / 2 | 10 | 25 |
| Mid | 2 / 4 | 20 | 50 |
| High | 4 / 8 | 40 | 100 |

Choose a table and click **Buy In** to transfer that amount from the wallet into
table chips. Each NPC starts the visit with the same selected stack. Stacks carry
between hands; starting another hand does not charge another buy-in. **Cash Out**
between hands returns the player's remaining chips, including winnings, to the
current wallet balance. Cash out before switching stakes. Insufficient funds
prevent a purchase; a failed cash-out preserves the stack and can be retried.
Losing a complete table stack ends the visit automatically, so the player can
buy in again directly if the shared wallet can afford it. In the world,
**Cash Out & Leave** returns to exploring. **C** also leaves between hands,
cashing out first when needed; an active hand must finish before leaving.
Before buying in or after busting, **Leave Table (C)** exits without a transfer.
The world stays paused at the table, and its pixel scaling returns when you leave.

Low stakes are open to Tourist (0 rep), mid to Regular (20), and high to
High Roller (40), matching development's table progression. Profitable completed
hands award the existing 5 poker reputation points, capped at 20 per paid sitting.
Completed poker hands also reset the existing blackjack reputation gate. Simply
buying in and leaving does not. Save from the pause menu after cashing out to
preserve the wallet and reputation using development's existing save system.

For standalone testing, open `tests/holdem/holdem_debug.tscn` and press **F6**.
That scene retains its stakes picker and real Wallet, but starts outside the world
and its save-slot flow. For development-only practice, `use_game_wallet = false`
bypasses wallet transfers. World entry always uses the real Wallet and conceals
NPC cards, regardless of standalone testing settings.

## Hold'em NPC profiles

Open `tests/holdem/holdem_debug.tscn` and press **F6** to play the Hold'em table.
NPCs use the existing preflop tiers with a maximum raise target of **2 BB**.
The shared postflop policy lives in `scripts/holdem/holdem_postflop.gd`.
Settings for **Standard**, **Tight-passive**, **Tight-aggressive**,
**Loose-passive**, and **Loose-aggressive** live in
`scripts/holdem/holdem_npc_profiles.gd`. Every successful buy-in independently
assigns each NPC slot one of the four player types, with **25% probability each**.
Types are drawn with replacement: repeated types are allowed, and a game need
not contain all four. Standard is retained only as an internal reference/default
for policy callers and tests; live rosters never select it.

The roster lasts for the complete game: from successful buy-in until cash-out or
a settled player bust. Dealing another hand, refreshing the screen, wallet balance
updates, or an NPC losing its stack never changes that NPC's type. Failed buy-ins
do not roll; failed cash-outs keep the current roster. A rebuy makes fresh rolls
and may legitimately select the same types again. Seats show neutral NPC numbers;
types are hidden from labels, turn prompts, history, and payouts. The old fixed
seat selectors have been removed.

Roster draws use a separate RNG from both deck shuffling and bluff decisions.
In practice mode without wallet purchases, entering the scene or changing tables
starts a generated roster, which stays fixed across hands at that practice table.

Tight-passive enters paid preflop pots with Playable or better. Only Premium
hands attempt the 2 BB raise; Playable hands call through 2 BB total and Strong
hands through 3 BB total. Weaker hands still check when checking is free.
Postflop it checks one-pair hands, opens two pair for 2 BB and three of a kind or
better for 3 BB, and only attempts an exact 3 BB raise with a full house or better.
Against the first bet, its additional call limits are 1 BB for weaker pairs,
2 BB for overpairs/top pair with the best kicker, 3 BB for two pair, and unlimited
legal calls for three of a kind or better. Strong draws allow 1 BB on flop/turn.
It shares Standard's raise-response limits, dangerous-board caution, legal-action
handling, and absence of bluffing. Draw allowances end on the river.

Tight-aggressive uses the same Playable-or-better starting range, raising Strong
and Premium hands to 2 BB preflop. Postflop it opens weaker top pairs for 1 BB,
overpairs/top pair with the best kicker for 2 BB, and two pair or better for 3 BB.
Qualifying flush/open-ended draws bet 2 BB in unopened flop/turn pots; missed
draws stop betting on the river. There are no pure bluffs or random decisions.
Against the first bet, weaker/lower pairs call up to 1 BB, overpairs/top pair
with the best kicker up to 3 BB, two pair up to 4 BB, and three of a kind or better
any legal amount. Draws retain 2 BB flop and 1 BB turn calling allowances.

On safe boards it can raise overpairs/top pair with the best kicker toward 2 BB
and two pair or better toward 3 BB, increasing to the legal minimum when needed.
Three of a kind or better can re-raise after the street's first raise; after two
or more raises it only calls or folds. Caps, stack limits, reopening rules, and
danger overrides apply throughout. Standard and the passive profiles keep their
exact raise targets and never re-raise.

Loose-passive enters with Weak+ or better: every suited hand plus selected
offsuit hands. It never raises preflop. Its total preflop call limits are 2 BB
for Weak+, 3 BB for Speculative/Playable, 4 BB for Strong, and unlimited legal
calls for Premium. Weak offsuit hands fold when calling costs chips.

Postflop it opens three of a kind or better for only 1 BB and checks all other
hands. It never raises or re-raises, even with a full house or straight flush.
Any qualifying private pair or better calls any legal amount on ordinary boards,
including against raises. Shared board pairs/trips alone do not qualify.
Drawing-only hands check, can call 2 BB on the flop or 1 BB on the turn against
the first bet, and fold to raises. Missed draws get no river allowance. Dangerous
boards still restrict betting and calls. It does not bluff.

Loose-aggressive uses the Loose-passive starting range, raising Playable or
better to 2 BB preflop. Postflop it opens lower/weaker top pairs for 1 BB,
overpairs/top pair with the best kicker for 2 BB, and two pair or better for 3 BB.
Strong draws bet 2 BB on flop/turn and retain 2 BB flop/1 BB turn call limits.
It can raise weaker top pairs or better, meeting the legal minimum when needed,
with the same bounded strong-hand re-raising and board caution as Tight-aggressive.
First-bet call limits are 1 BB for lower pairs, 2 BB for weaker top pairs,
3 BB for overpairs/top pair with the best kicker, 4 BB for two pair, and unlimited
legal calls for three of a kind or better. Raise-response limits match Standard.

Its pure bluff chance is **40% of eligible opportunities**, opening for exactly
2 BB. Eligibility requires a missed hand without a strong draw, exactly one live
opponent, an unopened flop or turn, an unpaired board, fewer than three board
cards of one suit, and fewer than three board ranks in any five-rank straight
window. The bet must be legal and leave chips behind. No river bluffs, bluff
raises, or forced all-in bluffs are attempted. An unimproved bluff folds to a raise.

`Postflop.decide(turn, style, bluff_roll)` takes an explicit random sample; its
default sample of 1.0 suppresses pure bluffs for deterministic direct callers.
The screen checks `can_bluff()` and draws once from that seat's separate RNG only
for an eligible action. Rendering never rerolls, and bluff samples do not consume
deck-shuffle randomness. Tests control samples/seeds to exercise both outcomes.

Standard retains the following opening rules:

| Made hand | Opening target on flop, turn, and river |
| --- | --- |
| Three of a kind or better, with private cards contributing | 3 BB |
| Two pair, with each hole card pairing a different board rank | 2 BB |
| Overpair | 1 BB |
| Top pair, best kicker | 2 BB |
| Top pair, weaker kicker | 1 BB |
| Lower pair, drawing hand, or missed hand | Check |

Against the first bet, strong made hands call any legal amount. Three of a kind
or better can raise to exactly 3 BB, and top pair with the best kicker can raise
to exactly 2 BB; an illegal exact target falls back to calling. Lower pairs call
up to 1 BB in additional chips. Flush/open-ended straight draws can justify up to
2 BB on the flop and 1 BB on the turn, with no drawing allowance on the river.

Against raises, the NPC does not re-raise. Its additional call limits are unlimited
for three of a kind or better, 3 BB for two pair, 2 BB for overpairs/top pair with
the best kicker, and 1 BB for weaker top pairs. Lower pairs and drawing-only hands
fold. Dangerous boards can suppress bets and tighten calls on later streets or
against raises. Shared board combinations are not automatically private strength.
The policy uses only its own hole cards and public information, with no bluffing.

To run the NPC, wallet/display, and world integration suites, open
`tests/holdem/holdem_tests.tscn` and press **F6**. Individual suites can also run:

```text
godot --headless --path . --log-file .godot/holdem-tests.log --script res://tests/holdem/test_holdem_npc.gd
godot --headless --path . --log-file .godot/holdem-wallet-tests.log --script res://tests/holdem/test_holdem_wallet.gd
godot --headless --path . --log-file .godot/holdem-world-tests.log --script res://tests/holdem/test_holdem_world.gd
```

The suite includes complete hands at all three stakes and checks legal NPC actions
and chip conservation. The wallet suite uses the actual Wallet and checks selected
buy-ins, shared HUD updates, payouts/losses, repeated transactions, retries, and
card concealment through showdown/all-in playback. The world suite checks all six
table routes, reputation locks and rewards, dialogue guards, exit/cash-out retries,
scaling restoration, pause-menu balance, and save/load with an isolated test file.
It never writes to the player's save slots. Use your Godot executable's
full path if it is not on PATH.

## Blackjack

The standalone GDScript engine handles one shared-deck table round with optional
generic AI players and exposes copied
state and ordered events for a future display. See [the engine API and tests](docs/blackjack_engine.md).

The [session controller](docs/blackjack_session_controller.md) manages selectable
stakes, up to five hands, leaving between hands, unlocks, and transactions through
a wallet interface. Its tests use a fake wallet. A
[development display](docs/blackjack_debug_display.md) supports manual play.
The gameworld reuses that display through an adapter to the official Wallet.
Final artwork remains future work. Development's pause-menu save slots preserve money.

## Play blackjack in the gameworld

1. Press **F5** to run the gameworld.
2. Approach a **right-side blackjack table** and press **X** to open the green popup.
3. Check the stake shown in the popup, then click **Play** and **Start Hand**.
4. Use **Hit** or **Stand**, then **Next Hand** to continue.
5. After the fifth hand, or a round that leaves you unable to afford another hand,
   review its cards and result, then click
   **Close Session** to return to the green summary: **Hands, Start, End, and Net**.
   **Leave Table** still returns you directly to that popup.
6. Choose **Play Again** to start a new session with the current balance, or
   press **C** on the green popup to resume exploring.

| Right-side table | Stake per hand |
| --- | --- |
| Bottom | 5 |
| Middle | 10 |
| Top | 20 |

Each table's stake stays fixed for its session. **Play Again** uses that same
table and stake; both Play and Play Again require enough money for that stake.
The blackjack display and green summary also show the selected table's stake.

The left tables open Hold'em. Gameworld play uses
the official Wallet, which starts at 100 on a fresh launch and also supplies the
pause menu's balance. Opening Play takes no money; Start Hand deducts one stake.
Play Again is disabled when another stake is unaffordable. Leaving before the
first hand returns a zero-hand summary without a charge.

The world stays paused through blackjack and the green summary. C only exits
the green popup; it does not abandon an active blackjack display. The overlay
temporarily uses a 1280 x 720 UI layout and restores world scaling when it closes.
Testing controls and New Session are hidden in gameworld play. **Retry Return**
remains visible but is enabled only for a pending payout or refund.

## Play the development blackjack table

Open `tests/blackjack/blackjack_debug.tscn` in Godot and press **F6**. The stake
is already set to **5**. Click **Start Hand**, and use **Hit** or **Stand**. Between hands,
choose **Next Hand** or **Leave Table**. Review the summary, then **Close Session**.

Four AI chairs are occupied by default, two on each side. Their Hit/Stand moves
advance automatically. The saved scene waits 2 seconds before an AI's first move
and 1 second before later moves in its turn. Busts and confirmed blackjacks settle immediately, with
faster playback until the rest of the table finishes. Other hands settle after
the dealer. Edit the root's **Ai Seats** array in the Inspector before F6 to
configure occupancy; an empty array gives the original single-player game.

You start with 1,000 fake money units. **New Session** keeps that balance;
**Reset test money** starts over. The testing tools include preset deals and
a one-time failed return to check retry behavior. See the
[manual testing instructions](docs/blackjack_debug_display.md) for expected results.

## Run blackjack tests in Godot

1. Open this project in Godot.
2. In the FileSystem dock, open `tests/blackjack/blackjack_tests.tscn`.
3. Press **F6** (Run Current Scene), then open the **Output** panel at the bottom.

The scene runs all three suites automatically using your current Godot executable.
The test window closes when finished; the results stay in the editor's Output.
You do not need a terminal command, PATH setup, or a main scene for this.

Currently, successful output ends with:

```text
Blackjack: 42 tests, 6391 checks, 0 failures.
Blackjack sessions: 42 tests, 724 checks, 0 failures.
Blackjack display: 24 tests, 336 checks, 0 failures.
Blackjack tests: ALL SUITES PASSED.
```

If a test fails, look for `FAIL` or `SCRIPT ERROR` above the final failure message.
Assertion failures include the test name and expected/actual values. Fix the
reported problem, save, and run the test scene with F6 again. Complete suite logs
are also saved in `.godot/blackjack-tests.log`, `.godot/blackjack-session-tests.log`,
and `.godot/blackjack-debug-tests.log`.

Run these tests after changing blackjack rules, payouts, stakes, or session flow.
They exercise the engine, session, and display automatically. For manual play,
use `tests/blackjack/blackjack_debug.tscn`.

The three suites above do not cover the complete gameworld interaction. Also
manually check each right table -> X -> Play -> hand -> green summary -> Play Again/C.
Confirm bottom/middle/top use 5/10/20, the stake carries over on Play Again, and
the official balance agrees with the summary and pause menu.

## BGM Credit
inherit the Light Trail - watson (MusMus) [Casino theme]  
The City Without Dawn - watson (MusMus) [Menu theme]
