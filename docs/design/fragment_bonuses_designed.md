# Fragment bonuses: designed, not implemented

Every Masterite fragment is a key item (`category` 4) whose `effects` are empty, and no code reads a fragment to grant anything. Until 2026-12-16, 19 fragment reveals promised a bonus anyway; the reveal popup showed it and nothing delivered it. cowir-story removed the promises from the reveal text (`test_a_reveal_promises_only_what_its_item_does` keeps them out) and keeps them here, so the design survives for whoever implements fragment bonuses.

**To implement one:** give the item real effects (or a passive that reads it), then put its promise back in the reveal. The guard exempts an item once its `effects` are non-empty, so a kept promise is allowed and an unkept one is not.

| Scene | Item id | Reveal name | Promised |
|---|---|---|---|
| `world1_fragment_arbiter` | `arbiters_recognition` | Arbiter's Recognition | Grants +10% critical hit rate on attacks made during the first round of combat. |
| `world1_fragment_tempo` | `tempos_quarry` | Tempo's Quarry | Grants a small SPD bonus. |
| `world1_fragment_warden` | `old_guard_tally` | Old Guard Tally | Grants +20 to party defense when outnumbered. |
| `world2_fragment_arbiter` | `arbiter_grade_fragment` | Arbiter's Final Paper | Grants +30 ATK. The bearer's first strike in each battle is evaluated honestly. |
| `world2_fragment_curator` | `curator_budget_fragment` | Curator's Final Ledger | Restores 30% MP and SP to all party members. |
| `world2_fragment_tempo` | `tempo_rush_fragment` | Tempo's Last Receipt | Grants +3 SPD. |
| `world2_fragment_warden` | `warden_routine_fragment` | Warden's Crossing Paddle | Grants +30 DEF. The bearer is harder to rush. |
| `world3_fragment_arbiter` | `world3_fragment_arbiter_steampunk` | Arbiter's Calibration Log | Grants +8 MP. The bearer's magic spells sometimes produce an unexplained secondary effect — the unresolved deviation, still running. |
| `world3_fragment_curator` | `world3_fragment_curator_steampunk` | Curator's Warm Zero | Grants +6 MP and restores 10 MP at the start of each battle. |
| `world3_fragment_tempo` | `world3_fragment_tempo_steampunk` | Tempo's Impossible Timecard | Grants +4 SPD and reduces cooldown on all timed abilities by 1. |
| `world3_fragment_warden` | `world3_fragment_warden_steampunk` | Threshold Gauge | Grants +50 max HP. The bearer takes 15% less damage from the first hit in each battle — the tolerance that held past the manual's prediction. |
| `world5_fragment_arbiter` | `world4_fragment_arbiter_digital` | Arbiter's Performance Report | Grants +5% to all stats — the Arbiter's post-hoc update to the model. |
| `world5_fragment_curator` | `world4_fragment_curator_digital` | Curator's Warm Address | Grants +10 max MP. The bearer retains the effects of one expired buff per battle — something the memory pool forgot to reclaim. |
| `world5_fragment_tempo` | `world4_fragment_tempo_digital` | Tempo's Paused Cycle | Grants the Pause ability: once per battle, delay the next enemy action by 1 full turn. |
| `world5_fragment_warden` | `world4_fragment_warden_digital` | Warden's Unfinished Rule | Grants passive: the bearer cannot be blocked by status effects on the first attempt — the rule that was being written when the wall came down. |
| `world6_fragment_arbiter` | `world5_fragment_arbiter_abstract` | Arbiter's Stopped Question | Grants +12 MP and the passive Sufficient: the bearer's spells always meet their minimum damage threshold regardless of resistance. |
| `world6_fragment_curator` | `world5_fragment_curator_abstract` | Curator's Kept Thing | Status effects expire in half their normal time (good and bad alike). Found by cowir-adhoc after the first pass; the original regex could not see prose promises. |
| `world6_fragment_tempo` | `world5_fragment_tempo_abstract` | Tempo's Gap | Grants the passive Interval: the bearer acts once before the sequence of each round resolves, outside of turn order. |
| `world6_fragment_warden` | `world5_fragment_warden_abstract` | Warden's Former Form | Grants the passive Passage: once per dungeon, the party may bypass one locked door or barrier without a key. |

The other 5 fragments never promised a bonus: `world1_fragment_curator`, `world3_fragment_grand_schedule`, `world3_fragment_requisition`, `world3_fragment_standing_order`, `world3_fragment_tolerance_limit`.
