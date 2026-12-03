# Snary (Prince Snary; record label: goblin (2)) — Character Profile

**Role:** The party's small dragon-goblin companion, W1 through W6. He guides, brags, hides, betrays (W4), and returns (W5).
**Pronouns:** he/him in all prose and dialogue. System readouts (W5 field labels) use no pronouns. The Calibrant is always they/them.
**Status:** Canon locked (2026-11-30, lane/story-companion). Nothing is built yet. Engine needs are in [`docs/design/companion-engine-needs.md`](../design/companion-engine-needs.md).
**Canon anchors:** Grut (W1 merchant in `data/cutscenes/world1_chapter2.json`; the W5 deprecated goblin in `data/cutscenes/world5_chapter2.json`; `docs/novellas/alt_the_witness.md`: *"Grut, encounter type: merchant, classification: deprecated, status: running"*), Pyrroth (`data/cutscenes/world1_pyrroth_intro.json`), the Calibrant's mirror rule (story bible: "The Calibrant fights the way you play").


> **2026-11-30 rulings (struktured, relayed by grokbot-cowir-main 29590/29592/29597):**
> - **Name:** Prince Snary. Everyone else, all narration, UI and speaker tags say **Snary**; his own lines always say **Prince Snary**. Stable id `prince_snary`. The name keeps a sound-alike echo of the genre's fairy guide; no line names another game.
> - **No Grut in new work.** His W4 record label is **`goblin (2)`** (cowir-story's proposal, 29591, pending his yes): the second copy of a stock monster. He is still built from the version 0.3 goblin code, but no line names Grut.
> - **The party knows, out loud, from the first scene, and doesn't care.** "You're going to betray us." / "Prince Snary would never." / "World 4, probably. Bring snacks." The joke is total indifference, not hiding. This replaces the slow suspicion ladder in section 7: the W1-W4 jabs below are now said to his face, and W3's blueprint and W4's monitors confirm what everyone already said. The W4 flip and W5 rejoin are unchanged; what changes is that the party's rules for him are written knowing they'll face them.
> - **W5 rejoin (ruled, main 29710):** it keeps Snary walking Grut's patrol beside Grut, as written in section 10. Grut's own W5 canon is not "new Grut text".
> - Drafts: `lane/companion-story-intro` (join scene, two party chats, line pools).

---

## 1. One-paragraph read

A goblin's body with a dragon's head sewn on, about knee height to the Fighter. He calls himself **Prince Snary, Last Ember of the Sky Lords**. His real name, which nobody uses until World 4, is a duplicate file: **goblin (2)**. He has 9 HP and is about 60% wrong about lore. He is always right about where monsters spawn and what they drop. He hides behind the Fighter, takes credit for every win, and cannot be commanded. He runs only on the autobattle rules the player writes for him. In World 4 the Calibrant reverts him to what he always was, an encounter, and he fights the party with those same rules. In World 5 the party rewrites him and he comes back with a faction field nobody in the system set: `unspecified`.

---

## 2. Origin (what is true, and when the player learns it)

- **The goblin half is Grut's code.** He is a copy of the version 0.3 goblin instance, the same two behaviors (patrol, attack) the Calibrant describes in `world5_chapter4.json`. Grut kept the patrol. The copy inherited the attack subroutine and the same unfinished comment: `todo: remove this instance`. He is not Grut, and Grut is not him. In World 1 he denies knowing any goblins.
- **The head, wings and voice come from a scrapped fire-dragon rig.** It is the draft rig the Calibrant cut before Pyrroth shipped. He claims Pyrroth as "a distant cousin who owes me a mountain."
- **Why he exists.** After the Rat King, the Calibrant (as the still-unnamed voice in `world1_mordaine_secondary_unlock.json`: *"I will be taking notes"*) wanted someone walking beside the party to take those notes. There was no budget for a guide, so the Calibrant stitched one out of scrap: an encounter entity with a `faction` override set to `party`. Nobody wrote the bragging. It emerged, the same way Grut's wish to finish his loop emerged.
- **Why he is permanently on autobattle.** He is a monster. A monster has no command menu, so the player can only shape him through his rule grid.
- **When it is revealed:** W3 suspicion (the blueprint sketch), W4 confirmation (the flip), W5 full readout (his fields float in the air).

---

## 3. Look and sprite brief

- **Size:** small. The figure fills about 20x22 px inside a standard 32x32 overworld cell, feet on the party's baseline. In battle he stands half hidden behind the Fighter.
- **Silhouette:** goblin proportions and posture (the shipped `goblin` and `goblin.pre_artist` sheets are the body reference). Fire-dragon head with one stubby horn he is proud of, two undersized wings, and a short tail he trips on. Smoke puffs instead of fire.
- **The seam:** a visible stitched line where the dragon neck meets the goblin collar, with three or four staple pixels. Body pixels use the goblin palette, head pixels use the fire_dragon palette, and the two never blend. The seam gets louder as meta bleed rises:
  - W1: near colors. Reads as a healed battle wound (his claim).
  - W2: the head keeps its medieval palette while the party's gear converts at the portal.
  - W3: the seam lightens and shows clearly against brass.
  - W4: high contrast. In one frame per idle cycle the head lags a pixel behind the body.
  - W5: a magenta missing texture outline flickers along the seam.
  - W6: one flat tone, seam drawn as a single clean line.
- **Mismatched frame rates:** the goblin body walks on two frames (0,1,0,1), like the version 0.3 goblin in `world5_chapter2.json` (*"Two frames. Had always been two frames."*). The dragon head and wings animate on four frames, so the halves are always slightly out of step.
- **Boss form (W4):** the Calibrant restores the full rig. The head finally gets a dragon body to match, at fire_dragon battle scale, with the goblin legs still visible underneath.

---

## 4. Personality and voice

A bragging coward. He talks in grand titles and retreats in small steps. He invents lore without blinking and gives exact spawn data as if it were ancient wisdom. He never admits fear. He calls it strategy, timing, or resting. He is warm underneath and loyal to whoever is standing in front of him, which is the problem.

**Voice rules:**
- Grand nouns, small verbs: "I shall supervise." "I will guard the rear."
- Lore is confident and usually wrong (kings, rivers, history, his own family). Spawns and drops are short, exact and always right.
- Never says "I'm scared." Says "tactically," "for now," "it is a dragon thing."
- No hyphen run over three words (`DialoguePrompts.MAX_HYPHEN_RUN_WORDS`). His bluster comes from titles, not hyphens.
- After the flip, his speaker label is **goblin (2)**. After the rejoin, the party calls him Snary again because he asks them to. In W6 his label is **Exception** (the jobs become Resolve, Faith, Logic, Edge, Voice).

**Sample lines:**
1. (W1 join) "Halt, mortals. You stand before Prince Snary, Last Ember of the Sky Lords. You may carry my bag."
2. (Wrong lore) "Pyrroth? Distant cousin. We do not speak. He owes me a mountain."
3. (Right spawns) "Tall grass ahead. Slimes, three at a time. The left one drops a herb. Do not ask how I know. I am ancient."
4. (Cowardice) "I will guard the rear. From behind the Fighter. Strategically."
5. (After a KO) "I was not defeated. I was resting at zero. It is a dragon thing."
6. (Tiny HP) "Nine dragon hit points. That is like ninety of yours."
7. (W4, the flip) "There is no one to hide behind on this side."
8. (W5 rejoin) "Faction: unspecified. Is that good? It sounds expensive."

---

## 5. Guidance role

- **Spawn and drop scout (always right).** On first entry to an encounter area he names what spawns there and what it drops. These lines are built from the live encounter pool and drop tables, so they are true by construction. That is the hidden tell. In W5 the Mage says it plainly: "It was never advice. He was reading the encounter table."
- **Direction (right) wrapped in lore (wrong).** When he is present, the existing "Where Next?" guidance chats (`world<N>_guidance_*`) gain one line from him. The direction always matches the active QuestLog objective, and the history around it never does: "The castle is north. My grandfather built it in an afternoon."
- **Bestiary heckler.** He comments on drops and rare drops ("That bat is holding out on you. Steal from it.").
- **No combat instructions.** He never tells the player which rules to write. The player's rules are the relationship.

---

## 6. Battle presence

- A non-controllable guest beside the five-person party (the roster stays strict five). He is permanently on autobattle and runs only the rules the player writes for him in the autobattle editor.
- **Kit (small):** Slash and Steal (goblin heritage), Ember Cough (a weak fire puff), Cower (guards behind the Fighter and draws no aggro for a turn). He has 9 HP that never rises on level up. That is a W1 joke and later a clue.
- **KO is not death.** After a battle he "respawns" at full health (encounter respawn behavior). This is played as bravado in W1 and named for what it is in W5.
- **Default rules** if the player never edits him: cower when hurt, otherwise Ember Cough the weakest enemy. That makes a sad, easy boss later, which is intended.

---

## 7. How the betrayal is telegraphed (party jabs by world band)

All jabs are optional party chats or short lines inside existing scenes. Meta bleed stays inside each world's band. The Rogue's lines carry no pronouns.

### W1 (about 1 to 2 percent): genre comedy, nothing more
- Rogue: "Last Ember of the Sky Lords. Where are the other Sky Lords?" / Snary: "Busy."
- Mage: "Your wings and your legs move at different speeds." / Snary: "Ancient breathing technique."
- Fighter: "You have nine hit points." / Snary: "Nine dragon hit points."
- Cleric: "The stitching on your neck. Does it hurt?" / Snary: "A battle wound. The battle was enormous. I won it by leaving."
- Bard: "You were right about the slimes. You were wrong about the king, the river, the moon and your own birthday."

### W2 (about 5 to 10 percent): small oddities, read as suburban weirdness
- Mage: "Our gear changed at the portal. Yours didn't." / Snary: "Dragons are timeless." / Bard: "Or unregistered."
- Rogue: "You knew the mailbox would be there before we turned the corner."
- Cleric: "Did you just apologize to the sprinkler?"
- Fighter: "You hid behind me from a garden gnome."
- Bard: "Your colors don't match the sky here. Ours almost do."

### W3 (about 20 percent): suspicion, unconfirmed
- In the drafting room (`world3_chapter3.json`), among the five worlds in one handwriting, the Mage finds a small sketch: *temp guide. goblin v0.3 body, scrapped ember rig head. faction override. TODO revert.* / Snary: "A portrait commission. Flattering."
- Rogue: "The sentinels logged every one of us as a deviation. You came back nominal."
- Cleric: "Sprocket says everyone in Brasston is on the schedule. You're on it. We aren't."
- Fighter: "You always know where they'll spawn. You never know where we're going."
- Bard: "Are you guiding us, or reporting on us?" / Snary: "Yes." (a callback to the Mage in `event_chat_first_autobattle.json`)

### W4 (about 50 percent): the record says it out loud
- Bard: "The monitors list our battle records. You're on them. In the other column."
- Mage: "The workers here had their names taken away. You have two."
- Rogue: "Every time a monitor turns on, you end up behind the Fighter."
- Cleric: "You haven't bragged in an hour." / Snary: "Conserving grandeur."
- Fighter: "Whatever you are, you're with us." / Snary: "That is what it says. For now."

---

## 8. The betrayal beat (W4, between "The Name" and "The Adjustment")

**Placement:** a new scene right after `world4_chapter4.json` (the Calibrant names themselves) and before `world4_chapter5.json`. Only then can the Calibrant speak as themselves, and the reveal is the 50 percent beat the flip needs.

**Beat:**
1. The Calibrant, newly named, makes a first adjustment. It is not to the party's stats but to one field. "Before we begin, a correction. I have carried an override for four worlds."
2. "goblin (2). Revert." He tries to step behind the Fighter and the floor will not let him.
3. **"You were always an encounter."**
4. His speaker label changes from Snary to goblin (2). The seam splits and the full rig unfolds. The Calibrant adds: "I could always have given you hit points. You never needed them for what you were for."
5. Snary's last line before the fight: "There is no one to hide behind on this side."
6. The Calibrant steps back: "I am not touching this one. These are yours."

---

## 9. The boss fight: goblin (2), Recalibrated

- **His AI is the player's rules for him,** frozen at the moment of the flip. The same conditions now read from the other side: "lowest HP enemy" means the party, and "ally below 30 percent" means the boss himself.
- **The rig is restored:** each move in his kit maps to its full dragon version. Ember Cough becomes Fire Breath, Slash becomes Tail Sweep, Cower becomes Flame Wall, and Steal stays Steal. He steals from the party with the goblin hands the player gave him rules for.
- **Difficulty is the player's own work.** A carefully tuned companion is a hard fight. A neglected one (default rules) is an easy, sad one, and the Bard says so: "You never wrote anything for him." The way to win is to find the gaps in your own logic, such as first match ordering, thresholds, and rules that can never fire.
- **No Calibrant adjustments in this fight.** That is the contrast with the very next scene, where the Calibrant adjusts everything.
- **After victory:** a readout shows which of the player's rules fired against them most. The Mage: "That one. You wrote that one in Harmonia."
- **He does not die.** "Encounter complete." He dissolves and respawns somewhere else. The party goes into "The Adjustment" with an empty space behind the Fighter.

---

## 10. Hostile interlude and rejoin (W5, about 80 percent)

- **Interlude (W5 chapters 1 to 2):** in Node Prime he turns up as a rare hostile encounter, exactly where he once said monsters spawn. He flees on turn one and drops a potion on the way out. He does not look back.
- **Rejoin beat:** a new scene after `world5_chapter2.json` (the deprecated goblin), at the same border. The party finds goblin (2) walking Grut's patrol line beside Grut. Same code, same straight line to the wall. Grut: "He has my patrol. I told him it was a good loop."
- His fields float in the air like everyone's: *goblin (2) / encounter type: companion / classification: encounter / faction: enemy / script: (the party's rules, frozen)*.
- This is the only hostile whose rule grid the party can open, which is plausible at 80 percent bleed. The player edits and commits. The faction does not go back to `party`, since that was the Calibrant's override and is not the party's to write. It reads **`faction: unspecified`**, which echoes the Curator's finding that the party is not in the system.
- Snary: "Faction: unspecified. Is that good? It sounds expensive." / Rogue: "It means nobody gets to revert you."
- From here he guides and fights as before. His speaker label goes back to Snary, and the seam stays.

---

## 11. Ending notes (W6, 100 percent)

- His label is **Exception** (from the Bard's "exception field" in `world4_chapter5.json`).
- **No One** (`world6_chapter2.json`) adds an aside: "One of you is in here too. The encounter completed, the experience was paid out, and then it got up and walked back to you. Nothing has ever left before."
- At the end the Calibrant offers to finish him: a real dragon, or a plain goblin, whichever he likes. He looks at both and declines. **"I'd rather be wrong than generic."** The Calibrant: "I wrote an override. You wrote the rest."
- **Post-game:** with `faction: unspecified` he can be fielded on either side of the offline simulation battles.

---

## 12. Constraints this profile respects

- **Join point:** first entry to a W1 dragon cave after the Rat King aftermath (`world1_rat_king_defeat` complete). That falls after the demo boundary, so the demo is unchanged. If all four dragon caves are already clear, he joins on the first Castle Harmonia entry. No W1 beat depends on chapters 2, 5, 7, 8 or 9: chapter 2 is auto-completed and chapters 5, 7, 8 and 9 are auto-skipped (`src/GameLoop.gd`, the chapter4 skip sweep).
- **Save compatibility:** a save already past W1 without the join flag gets him at the next world prologue ("I have been here the whole time. You never looked down."). A save already past `world4_chapter4` skips the arc entirely.
- **Grut stays Grut.** Grut's W1 stall, his W5 loop and the Calibrant's lines about the version 0.3 goblin are unchanged. Snary is a copy, never a retcon.
- **The Calibrant's arc is unchanged.** The flip is the Calibrant's first adjustment, consistent with "I adjust you" in the next scene.
