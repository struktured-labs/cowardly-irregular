# Party pops, batch 1

**Status:** DRAFT for Carmelo's ruling (approve, cut or rewrite each line). Nothing is wired. Branch `lane/story-party-pops`. Author: cowir-story.

A party pop is a short in-place moment: the party expands into puppet mode where it stands, one member steps out and says a line (a second member may answer), then they fold back. Always skippable. Once only.

## Format (final, per `docs/cutscenes/party_pop.md`, PR #425)

- One scene per pop: `data/cutscenes/<id>.json`, `presentation:"pop"`, a `party_pop` step then `set_flag` (flag unprefixed). Line text is unchanged from the draft.
- Trigger rows for pops whose hook is wired on main: `data/party_pops.json` (chest_open with delay 2.2, post_battle on an enemy id). **Lane branch only. Not folded until Carmelo rules.**
- Trigger rows for pops that need a hook that is not wired yet: `docs/story/party-pops-batch-1-pending-hooks.json` (not loaded by the game).
- `docs/story/party-pops-batch-1.json` is an index with each pop's status.
- Status below: **trigger-ready** or **pending hooks**.

## Rules these lines follow

- Party speakers only, in place, no backdrop, no NPC entering.
- Always skippable.
- Once only, via flag cutscene_flag_<id>.
- No Snary lines: his chatter lives in data/companion_lines.json.
- Rogue gets no gendered pronouns; none appear.
- Hyphen rule (`MAX_HYPHEN_RUN_WORDS` = 3): no hyphen-joined run over three words. Whole sentences, dry. No em dashes.
- Meta leak stays inside each world's budget (W1 1-2%, W2 5-10%, W3 20%, W4 50%, W5 80%, W6 100%). Only W3 onward notices patterns, and none of it reveals the Calibrant, Mordaine's masks or Snary's betrayal.
- Spots that already have an entry cutscene (village arrivals, boss doors) are avoided. Pops sit in chests, inns, save crystals, a lever, shop counters and ordinary fights.
- If the opening speaker is benched, `speaker_fallback` steps out instead. A reply line marked skip_if_absent is dropped when that member is absent. If the opener has no fallback available the pop is skipped.

## Counts

| World | Pops |
|---|---|
| W1 | 14 |
| W2 | 7 |
| W3 | 3 |
| W4 | 2 |
| W5 | 2 |
| W6 | 1 |
| Total | 29 (plus the approved first chest) |

| Speaker | Opens | Lines in total |
|---|---|---|
| Fighter | 6 | 16 |
| Mage | 6 | 18 |
| Cleric | 5 | 12 |
| Bard | 6 | 14 |
| Rogue | 6 | 14 |

## The approved reference pop

`party_pop_w1_first_chest`: Rogue "The first chest. And it is already better than the shop." / Fighter "The shop charged more for less." / Rogue "That is not a surprise. That is a policy." Approved. cowir-cutscenes is restaging it.

## World 1 (Medieval)

### 1. `party_pop_w1_remedies_counter`

- **Status:** pending hooks
- **Trigger:** interact in `harmonia_village`: Mystic Remedies (Willow), first shop open. item shop, VillageShop ITEM.
- **File:** `src/maps/villages/HarmoniaVillage.gd:290`
- **Flag:** `cutscene_flag_party_pop_w1_remedies_counter`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** Pure tone. Nods at Bram's 'never been used' swords. No plot.

> **Mage:** Red water in a bottle. It smells of mint and it closes wounds.
> **Fighter:** Then it is the most honest thing for sale in this village. *(skipped if absent)*

### 2. `party_pop_w1_inn_first_night`

- **Status:** pending hooks
- **Trigger:** interact in `inn_interior`: first rest in Harmonia (rest complete). Sleepy Slime Inn; village_id harmonia.
- **File:** `src/maps/interiors/InnInterior.gd:1551 _do_rest`
- **Flag:** `cutscene_flag_party_pop_w1_inn_first_night`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** No plot. Plays after the rest fade.

> **Fighter:** A bed. A hot meal. A door that locks. I could get used to this.
> **Cleric:** Do not. We leave in the morning. *(skipped if absent)*

### 3. `party_pop_w1_harmonia_crystal`

- **Status:** pending hooks
- **Trigger:** interact in `harmonia_village`: village save crystal, first use. save crystal by the fountain.
- **File:** `src/maps/villages/BaseVillage.gd:1224 (SavePoint.save_requested), position HarmoniaVillage.gd:54`
- **Flag:** `cutscene_flag_party_pop_w1_harmonia_crystal`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** 'Remembers' is the crystal's job in W1. No wink at the player. Within the 1-2 percent budget.

> **Bard:** The crystal remembers us so we do not have to. I find that moving and a little rude.
> **Mage:** It is a filing system. Please do not write a ballad about the filing. *(skipped if absent)*
> **Bard:** Too late. There is a bridge.

### 4. `party_pop_w1_hedge_nook`

- **Status:** trigger-ready
- **Trigger:** chest_open in `harmonia_village`: harmonia_chest_hedge_nook. elixir in the hedge nook, reached through the gap at (18,2).
- **File:** `src/maps/villages/HarmoniaVillage.gd:410`
- **Flag:** `cutscene_flag_party_pop_w1_hedge_nook`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** No plot. No pronoun for the Rogue.

> **Rogue:** A hedge with a gap in it is a door. The village just does not call it one.
> **Fighter:** It had an elixir behind it. *(skipped if absent)*
> **Rogue:** Then it was a door with a reason.

### 5. `party_pop_w1_cave_whisper_charm`

- **Status:** trigger-ready
- **Trigger:** chest_open in `whispering_cave`: cave_f1_relic. Whisper Charm, floor 1, cell (8,4).
- **File:** `src/exploration/FirstDungeonLoot.gd:30; placed by src/maps/dungeons/WhisperingCave.gd:886`
- **Flag:** `cutscene_flag_party_pop_w1_cave_whisper_charm`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** Echoes the item's own flavor text. Plays only if the first-chest pop is not still on screen (separate chest).

> **Mage:** It hums at the same pitch as the cave air.
> **Cleric:** Is that good? *(skipped if absent)*
> **Mage:** It is consistent. I will decide about good later.

### 6. `party_pop_w1_cave_chain_mail`

- **Status:** trigger-ready
- **Trigger:** chest_open in `whispering_cave`: cave_f2. Chain Mail, floor 2, cell (19,4).
- **File:** `src/exploration/FirstDungeonLoot.gd:37; WhisperingCave.gd:886`
- **Flag:** `cutscene_flag_party_pop_w1_cave_chain_mail`. Requires: `cutscene_flag_chapter3_complete`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** Repeats what the Mage already said on entering (court magic arranged the floors). No new reveal.

> **Fighter:** Second chest, second useful thing. I am starting to trust this cave.
> **Mage:** Do not. Someone arranged this cave, and trust is part of the arrangement. *(skipped if absent)*

### 7. `party_pop_w1_cave_lever`

- **Status:** pending hooks
- **Trigger:** interact in `whispering_cave`: floor 3 lever, first pull. lever beside the floor 3 down-stair.
- **File:** `src/exploration/DungeonPuzzleLayer.gd (lever); sign text WhisperingCave.gd:408 _LORE[3]`
- **Flag:** `cutscene_flag_party_pop_w1_cave_lever`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** Quotes the in-game sign, which already jokes about itself. The wink is the sign's, not new.

> **Bard:** The sign says the lever is the entire tutorial. I will be quoting that at parties.
> **Fighter:** You do not go to parties. *(skipped if absent)*
> **Bard:** I will start. For the quote.

### 8. `party_pop_w1_cave_crystal`

- **Status:** pending hooks
- **Trigger:** interact in `whispering_cave`: floor 3 save crystal, first use. save crystal west of the floor 3 down-stair.
- **File:** `src/maps/dungeons/WhisperingCave.gd:447`
- **Flag:** `cutscene_flag_party_pop_w1_cave_crystal`.
- **Fallback if the opener is absent:** Bard
- **Spoiler safety:** 'Whispering' Cave pun only. No reveal.

> **Cleric:** Crystal light. It is the only warm thing down here that wants nothing from us.
> **Rogue:** Say that quietly. The walls have been listening since the first floor. *(skipped if absent)*

### 9. `party_pop_w1_cave_last_meal`

- **Status:** trigger-ready
- **Trigger:** chest_open in `whispering_cave`: cave_f5. Ether, floor 5, cell (14,8), near the Warden's tally wall.
- **File:** `src/exploration/FirstDungeonLoot.gd:55; WhisperingCave.gd:886`
- **Flag:** `cutscene_flag_party_pop_w1_cave_last_meal`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** Foreshadows the Warden fight the party already knows is coming. Gate on the chest only; the tally wall's own first-approach cutscene stays separate.

> **Fighter:** An ether on the floor before the Warden. Somebody left us a lunch.
> **Cleric:** Or a last meal. Please do not squint at it. *(skipped if absent)*

### 10. `party_pop_w1_first_win`

- **Status:** pending hooks
- **Trigger:** post_battle in `overworld`: slime (pool overworld_plains). first overworld victory of the save.
- **File:** `src/GameLoop.gd:4407 _on_battle_ended`
- **Flag:** `cutscene_flag_party_pop_w1_first_win`.
- **Fallback if the opener is absent:** Bard
- **Spoiler safety:** No plot. Only on a clean win (no KO), so it never contradicts the wipe chat.

> **Cleric:** Everyone is standing. I am counting that as a good first day.
> **Fighter:** It was a slime. *(skipped if absent)*
> **Cleric:** A good first day for a slime, then.

### 11. `party_pop_w1_eldertree_herbs`

- **Status:** trigger-ready
- **Trigger:** chest_open in `eldertree_village`: eldertree_chest_1. 3 Ether in the herb garden.
- **File:** `src/maps/villages/EldertreeVillage.gd:232`
- **Flag:** `cutscene_flag_party_pop_w1_eldertree_herbs`.
- **Fallback if the opener is absent:** Bard
- **Spoiler safety:** No plot. Eldertree's corruption story is untouched.

> **Cleric:** Three ethers, tucked in among the herbs. Somebody planted them on purpose.
> **Mage:** Or the herbs grew in sympathy. *(skipped if absent)*
> **Cleric:** Do not make me argue botany.

### 12. `party_pop_w1_frosthold_lodge`

- **Status:** trigger-ready
- **Trigger:** chest_open in `frosthold_village`: frosthold_chest_1. 2 Hi-Potion behind the lodge.
- **File:** `src/maps/villages/FrostholdVillage.gd:226`
- **Flag:** `cutscene_flag_party_pop_w1_frosthold_lodge`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** No plot.

> **Fighter:** Two hi-potions behind the lodge. They are colder than the lodge.
> **Bard:** My trumpet has frozen to my lip. Nobody write that down. *(skipped if absent)*
> **Fighter:** Nobody can hold a pen.

### 13. `party_pop_w1_scriptura_book_bin`

- **Status:** trigger-ready
- **Trigger:** chest_open in `scriptura_plaza`: scriptura_overdue_book_bin. Overdue Guild Book in the plaza bin.
- **File:** `src/maps/villages/ScripturaPlaza.gd:246`
- **Flag:** `cutscene_flag_party_pop_w1_scriptura_book_bin`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** Stays inside the Guild's existing 'books, functions, variables' register. No design-maker talk.

> **Rogue:** A bin for the overdue means they planned for you to fail. I respect the planning.
> **Mage:** Overdue, and still catalogued. The Guild is at least consistent. *(skipped if absent)*

### 14. `party_pop_w1_desert_sand`

- **Status:** pending hooks
- **Trigger:** tile_step in `overworld`: desert terrain, first step. first entry to desert terrain on the W1 overworld.
- **File:** `src/GameLoop.gd:5617 _current_terrain (pool overworld_desert)`
- **Flag:** `cutscene_flag_party_pop_w1_desert_sand`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** No plot. Needs a terrain-region hook (see hooks list).

> **Rogue:** Sand keeps every footprint. I will be walking carefully.
> **Fighter:** I will be walking tired. *(skipped if absent)*

## World 2 (Suburban)

### 15. `party_pop_w2_lunchbox`

- **Status:** trigger-ready
- **Trigger:** chest_open in `maple_heights_village`: maple_heights_chest_1. forgotten lunchbox, 2 Potion, behind the house.
- **File:** `src/maps/villages/MapleHeightsVillage.gd:266`
- **Flag:** `cutscene_flag_party_pop_w2_lunchbox`. Requires: `cutscene_flag_world2_chapter2_complete`.
- **Fallback if the opener is absent:** Bard
- **Spoiler safety:** Rides on the 'relocated' children the Mail Carrier already mentions. No answer given. W2 oddity level only.

> **Cleric:** Someone packed this lunchbox with care. Nobody came back for it.
> **Rogue:** Nobody comes back for things here. *(skipped if absent)*

### 16. `party_pop_w2_mall_vacancy`

- **Status:** trigger-ready
- **Trigger:** chest_open in `maple_heights_strip_mall`: maple_strip_mall_vacancy. yogurt shop's last delivery, 2 Ether.
- **File:** `src/maps/villages/MapleStripMall.gd:137`
- **Flag:** `cutscene_flag_party_pop_w2_mall_vacancy`. Requires: `cutscene_flag_world2_chapter1_complete`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** Uses the mall's own rearranging joke. No reveal.

> **Mage:** The yogurt shop moved and left its last delivery behind.
> **Fighter:** Do we ask where it went? *(skipped if absent)*
> **Mage:** We ask. Politely. Then we take the ether.

### 17. `party_pop_w2_armory_half_off`

- **Status:** pending hooks
- **Trigger:** interact in `maple_heights_strip_mall`: Armory Owner (npc_id armory_owner_w2), first talk. Ye Olde Medieval Surplus counter.
- **File:** `src/maps/villages/MapleStripMall.gd:194`
- **Flag:** `cutscene_flag_party_pop_w2_armory_half_off`. Requires: `cutscene_flag_world2_chapter1_complete`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** Pricing joke only. Gate on world2_chapter1 so it never talks over the Surplus shopkeeper's intro.

> **Rogue:** Everything here is half off. Half of what, nobody says.
> **Fighter:** Of the price. *(skipped if absent)*
> **Rogue:** Which price.

### 18. `party_pop_w2_inn_moms_room`

- **Status:** pending hooks
- **Trigger:** interact in `inn_interior`: first rest in Maple Heights (rest complete). Mom's Guest Room; inn name from MapleHeightsVillage.gd:188.
- **File:** `src/maps/interiors/InnInterior.gd:1551 _do_rest`
- **Flag:** `cutscene_flag_party_pop_w2_inn_moms_room`. Requires: `cutscene_flag_world2_chapter1_complete`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** Suburban weirdness, nothing more.

> **Bard:** 'Mom's Guest Room.' Whose mom?
> **Mage:** It was not offered. Do not ask. *(skipped if absent)*
> **Bard:** I am asking in the margin.

### 19. `party_pop_w2_dog_win`

- **Status:** trigger-ready
- **Trigger:** post_battle in `suburban_overworld`: unassuming_dog. first win over an unassuming dog.
- **File:** `data/enemy_pools.json suburban_overworld; src/GameLoop.gd:4407`
- **Flag:** `cutscene_flag_party_pop_w2_dog_win`. Requires: `cutscene_flag_world2_chapter2_complete`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** No plot.

> **Fighter:** We fought a dog.
> **Cleric:** It started it. *(skipped if absent)*
> **Fighter:** It was holding a stick.

### 20. `party_pop_w2_cranky_lady_win`

- **Status:** trigger-ready
- **Trigger:** post_battle in `suburban_overworld`: cranky_lady. first win over a cranky lady.
- **File:** `data/enemy_pools.json suburban_overworld; src/GameLoop.gd:4407`
- **Flag:** `cutscene_flag_party_pop_w2_cranky_lady_win`. Requires: `cutscene_flag_world2_chapter2_complete`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** 'Review' is HOA flavor. Mild. Do not expand toward ratings or the player.

> **Bard:** I apologized mid battle. It did not help the review.
> **Mage:** There is a review? *(skipped if absent)*
> **Bard:** There is always a review.

### 21. `party_pop_w2_skate_punk_win`

- **Status:** trigger-ready
- **Trigger:** post_battle in `suburban_overworld`: skate_punk. first win over a skate punk.
- **File:** `data/enemy_pools.json suburban_overworld; src/GameLoop.gd:4407`
- **Flag:** `cutscene_flag_party_pop_w2_skate_punk_win`. Requires: `cutscene_flag_world2_chapter2_complete`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** No plot. Rogue pronoun-free.

> **Rogue:** That kid had the better board and the worse manners. I respect one of those.
> **Mage:** Which one? *(skipped if absent)*
> **Rogue:** The board.

## World 3 (Steampunk)

### 22. `party_pop_w3_brasston_gearbox`

- **Status:** trigger-ready
- **Trigger:** chest_open in `brasston_village`: brasston_chest_1. locked gear-box behind the inn, 2 Ether.
- **File:** `src/maps/villages/BrasstonVillage.gd:266`
- **Flag:** `cutscene_flag_party_pop_w3_brasston_gearbox`. Requires: `cutscene_flag_world3_chapter1_complete`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** Calls back the 4:07 tea chat's civic appendix. Pattern-noticing only, W3 budget (20 percent).

> **Mage:** Ether, in a locked gearbox behind the inn. The Schedule has a slot for everything.
> **Bard:** I assume this one is in the appendix. *(skipped if absent)*
> **Mage:** Page 145.

### 23. `party_pop_w3_cog_and_pillow`

- **Status:** pending hooks
- **Trigger:** interact in `inn_interior`: first rest in Brasston (rest complete). The Cog & Pillow; BrasstonVillage.gd:188.
- **File:** `src/maps/interiors/InnInterior.gd:1551 _do_rest`
- **Flag:** `cutscene_flag_party_pop_w3_cog_and_pillow`. Requires: `cutscene_flag_world3_chapter1_complete`.
- **Fallback if the opener is absent:** Bard
- **Spoiler safety:** Suspicion without proof, as W3 allows. No Regulator reveal.

> **Cleric:** The bed was made before we asked for it.
> **Rogue:** Then someone knew we were coming. Or knew that everyone does. *(skipped if absent)*

### 24. `party_pop_w3_upper_walkway`

- **Status:** trigger-ready
- **Trigger:** chest_open in `brasston_village`: brasston_chest_4. Elixir at the end of the upper walkway.
- **File:** `src/maps/villages/BrasstonVillage.gd:292`
- **Flag:** `cutscene_flag_party_pop_w3_upper_walkway`. Requires: `cutscene_flag_world3_chapter1_complete`.
- **Fallback if the opener is absent:** Rogue
- **Spoiler safety:** No plot.

> **Fighter:** Nobody told us about this stair. We found it anyway.
> **Rogue:** That is the only way anything gets found. *(skipped if absent)*

## World 4 (Industrial)

### 25. `party_pop_w4_workers_barracks`

- **Status:** pending hooks
- **Trigger:** interact in `inn_interior`: first rest in Rivet Row (rest complete). Workers' Barracks; RivetRowVillage.gd:163.
- **File:** `src/maps/interiors/InnInterior.gd:1551 _do_rest`
- **Flag:** `cutscene_flag_party_pop_w4_workers_barracks`. Requires: `cutscene_flag_world4_chapter1_complete`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** No Calibrant content. Plays on the PA Announcer label.

> **Bard:** A bunk, a locker, and a schedule. I will say the rest period out loud so it feels announced.
> **Fighter:** It is not announced. *(skipped if absent)*
> **Bard:** I am announcing it.

### 26. `party_pop_w4_contraband`

- **Status:** trigger-ready
- **Trigger:** chest_open in `rivet_row_village`: rivet_row_chest_1. contraband stash behind the barracks, 2 Potion.
- **File:** `src/maps/villages/RivetRowVillage.gd:219`
- **Flag:** `cutscene_flag_party_pop_w4_contraband`. Requires: `cutscene_flag_world4_chapter1_complete`.
- **Fallback if the opener is absent:** Fighter
- **Spoiler safety:** Industrial paperwork joke. No reveal beyond what W4 has shown.

> **Rogue:** A stash behind the barracks. Someone here is keeping two potions off the record.
> **Mage:** Then taking them is a filing error. *(skipped if absent)*
> **Rogue:** Correct. I will file it later.

## World 5 (Digital)

### 27. `party_pop_w5_unclaimed_memory`

- **Status:** trigger-ready
- **Trigger:** chest_open in `node_prime_village`: node_prime_chest_1. corrupted data packet, 2 Ether.
- **File:** `src/maps/villages/NodePrimeVillage.gd:237`
- **Flag:** `cutscene_flag_party_pop_w5_unclaimed_memory`. Requires: `cutscene_flag_world5_chapter1_complete`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** W5 system-visible tone. No Snary, no Calibrant.

> **Mage:** An unclaimed block of memory, marked corrupted. Nobody has asked for it back.
> **Cleric:** Then it is ours until someone does. *(skipped if absent)*

### 28. `party_pop_w5_sleep_exe`

- **Status:** pending hooks
- **Trigger:** interact in `inn_interior`: first rest in Node Prime (rest complete). Sleep.exe; NodePrimeVillage.gd:179.
- **File:** `src/maps/interiors/InnInterior.gd:1551 _do_rest`
- **Flag:** `cutscene_flag_party_pop_w5_sleep_exe`. Requires: `cutscene_flag_world5_chapter1_complete`.
- **Fallback if the opener is absent:** Cleric
- **Spoiler safety:** No plot.

> **Mage:** It is called Sleep.exe. I am choosing not to open it.
> **Bard:** I opened it. It is a bed. *(skipped if absent)*

## World 6 (Abstract)

### 29. `party_pop_w6_left_behind`

- **Status:** trigger-ready
- **Trigger:** chest_open in `vertex_village`: vertex_chest_1. elixir 'left behind', no explanation.
- **File:** `src/maps/villages/VertexVillage.gd:180`
- **Flag:** `cutscene_flag_party_pop_w6_left_behind`. Requires: `cutscene_flag_world6_chapter1_complete`.
- **Fallback if the opener is absent:** Mage
- **Spoiler safety:** Gentle. Says nothing about the ending or the Calibrant's question.

> **Bard:** Someone left us an elixir and no explanation.
> **Mage:** An explanation would only make it smaller. *(skipped if absent)*

## Hook status

**Trigger-ready (17):** 14 chest_open pops and 3 W2 post_battle pops (dog, cranky lady, skate punk).

**Pending hooks (12), scenes written, triggers in the pending file:**
- **interact, no call site wired yet (5):** `w1_remedies_counter`, `w1_harmonia_crystal`, `w1_cave_crystal`, `w1_cave_lever`, `w2_armory_half_off`.
- **inn rest (5):** `w1_inn_first_night`, `w2_inn_moms_room`, `w3_cog_and_pillow`, `w4_workers_barracks`, `w5_sleep_exe`. The live path is `InnInterior._do_rest`, and `inn_interior` is shared by every village, so the row must know the village.
- **post_battle with a no-KO check (1):** `w1_first_win`.
- **first terrain step (1):** `w1_desert_sand`.

## Ideas dropped because the staging is not supported

Fleeing a battle, the first status effect, game over and retry, autobattle toggling, starting a grind and a boss-door approach are all good spots, but they are not map enter, chest open, interact, region step or post-battle. Autobattle already has `event_chat_first_autobattle`, and the wipe has `event_chat_first_party_wipe`. I can write lines for the rest as soon as there is a hook.
