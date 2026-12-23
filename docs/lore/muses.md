# The Muses: lore, voice rules, roster (Phase 0)

**Status: Phase 0, adopted by the story lane under the 2026-12-10 rule** (lanes decide and log; this call is on cowir-decisions). Where this doc and `data/muses.json` disagree, the data wins. This seeds issue #502 (battle cameo musician). Spoiler-light on purpose because the repo is public: "later worlds" means W4 and beyond.

## 1. Cosmology

The Calibrant tunes everything: numbers, encounters, difficulty curves. The one thing it never tuned is the **mood**. That belongs to the **Muses**: small, vain, easily bored gods of *accompaniment*. Every place has a bed of music, and a Muse is sitting under it with opinions.

- **Scale:** not elemental and not cosmic. Each Muse owns one small, silly corner of feeling (Naps, Grudges, Entrances). Think of a spirit who runs a corner shop rather than a mountain. Personality decides the instrument, the look and the status the Muse causes.
- **What they are not:**
  - Not combatants. They have no HP, can't be targeted, and are never defeated.
  - Not summons. The Summoner's recursion has nothing to do with them.
  - Not under the Calibrant's control.
- **Origin:** deliberately open. They were either here before the Calibrant or below its notice. A later reveal can pick one. Until then, no line may settle it.
- **How they act:** only through mood. A Muse never hits anything. It makes a moment sleepy, brave, slippery or sulky, and statuses follow from that.
- **The solo:** when a track has a standout moment, that is a Muse stepping forward for a solo. The instrument leading at that moment is the Muse who is present.

## 2. How much the world knows (meta leak per world)

The leak follows the game's per-world meta scale. **This list is a voice rule: a line may not leak more than its world allows.**

| World | Leak | What people believe | What Muses may say |
|---|---|---|---|
| W1 medieval | 1-2% | Folk superstition. Villagers leave crumbs on windowsills for "the Little Choir". | Theatre, weather and feelings only. **Never** "soundtrack", "track", "BGM", "loop" or "cue". |
| W2 suburban | 5-10% | The Muses live in jingles, radio static and ice-cream trucks, and are mildly embarrassed about it. | Jingles, radio, being stuck in your head. |
| W3 steampunk | ~20% | They start noticing loops, bars and cues ("47/38 is *mine*"). | Bars, time signatures, "from the top". |
| Later worlds | open | They stop pretending the world isn't scored. | Not written yet: the story lane sets it when a later-world line needs it. |

## 3. The Bard's pull

The Bard (she) is the one who listens. She narrates, scores the disaster, and remembers everyone's name. Muses are vain, and they answer to someone who gets their name right and plays them a request.

- **She asks; the song decides who answers** (struktured, 2026-12-23). Any of her four battle songs (Lullaby, Battle Hymn, Discord, Riff) can call a Muse. The one who comes is the one whose instrument is in the music playing at that moment, and she brings her own effect, not the spell's. If no Muse fits the music, nobody comes. The spell does its normal work either way.
- **They only play for someone who is listening.** Fight fast or let the machine grind, and mostly no Muse comes. That is on purpose (struktured, 2026-12-23: "its a classic vs automated gaming tension"). It is never a punishment and nobody scolds: automation has its own rewards, and this is the one thing it misses. The Bard may notice, once, and never explain it.
- **Patronage, not power.** The Bard cannot order a Muse by name. She plays well, and whoever is already under the music looks up. That is also why Muses like her: she listens to what is playing before she joins in.
- No ability is renamed, and no ability's description promises a Muse.
- **Everyone else** runs on their own engine: the Mage on formula, the Cleric on faith, the Fighter on steel, the Rogue on shortcuts. To them a Muse is weather. To the Bard it is a relationship. The Mage insists the small thing on his shoulder is "a thermal artifact".
- **Growth rides her per-world rename** (`data/job_world_names.json`):

  | World | Name | Her relationship to the Muses |
  |---|---|---|
  | W1 | Bard | *hears* them |
  | W2 | Band Kid | *names* them |
  | W3 | Busker | *asks* them (the hat is an offering plate) |
  | Later worlds | PA Announcer, Broadcaster, Voice | held |

## 4. Voice rules

1. **Short.** A cameo line fits a speech bubble: about 8 words, never more than 12.
2. **Vain, not cute.** Each Muse thinks the battle is about them. The comedy is a god of something tiny taking it very seriously.
3. **One register per Muse.** Lines for one Muse must never be reusable by another.
4. **They talk to the Bard and about everyone else.** In W1 and W2 a Muse never addresses a non-Bard party member directly.
5. **The leak cap applies** (section 2).
6. **No exposition.** A Muse never explains what a Muse is. The Bard may, once per world, and badly.
7. **They never beg and never lose.** When they leave, it is their decision.

## 5. Roster (8)

All drafts. Each status uses an effect that already exists in `data/abilities.json`.
**Candidate statuses** are this doc's phase-0 brainstorm. **In game** is what `data/muses.json` applies on main @ 32739df15 (v3.33.875): one status per Muse. The music lane chose it. Read `data/muses.json`, not this column, when they disagree.

| Muse | Personality | Domain | Look | Instrument | Candidate statuses | In game | Typical beds |
|---|---|---|---|---|---|---|---|
| **Dolce** | Drowsy, hospitable, guilt-trips you into seconds | Naps & Second Helpings | Plump moon-bun in a nightcap | Celesta / music box | `sleep` (foes), `regen` | `regen` (party) | Inns, villages, mellow beds |
| **Stacc** | Caffeinated, jumpy, finishes your sentences | Hiccups & Last-Second Dodges | Cricket-sprite, permanently mid-startle | Pizzicato strings, snare | `stun`, `fear` | `speed_down` (foes) | Fast battles, clockwork W3 |
| **Brava** | Pompous diva, upstages everyone | Entrances & Curtain Calls | Tiny plumed bird in a ruff | Brass fanfare | `taunt`, `attack_up` | `attack_up` (party) | Boss intros, victory, castles |
| **Basso** | Grumpy, holds grudges for centuries | Rumbles & Long Grievances | Waistcoated mossy toad | Tuba / contrabassoon | `defense_down`, `speed_down` | `defense_down` (foes) | Dungeons, drone-heavy beds |
| **Glissy** | Prankster, cannot resist a banana peel | Wrong Notes & Slippery Things | Ribbon-eel with a monocle | Slide whistle / trombone | `blind`, `silence`, `random_debuff` | `blind` (foes) | Comic battles, funk bosses, suburbs |
| **Rubato** | Wistful, never quite ready to leave | Goodbyes & Porch Lights | Moth in a shawl | Solo piano / cello | `pacify`, `attack_down`, gentle `regen` | `heal` (party) | Dusk, credits, quiet beds |
| **Tutti** | Peppy, bossy, "everybody now!" | Sing-alongs & Peer Pressure | Three identical choristers, one always off-model | Choir, claps, tambourine | `attack_up` (party), `charm` | `magic_up` (party) | Festivals, market beds, victory |
| **Caesura** | Smug minimalist, proud of exactly four seconds | Rests & Awkward Pauses | Owl librarian, finger to lips | One triangle, struck once | `silence`, a free "pause" | `silence` (foes) | Sparse beds, later worlds |

One cast across all worlds. Each world re-costumes them the way it renames the jobs: Brava wears a ruff in W1, sequins in W2 and brass goggles in W3.

### Stage business (2026-12-23, for the cameo art and staging)

A Muse arrives because it was asked, plays to be admired, and leaves because it has decided to. Nobody shoos one off. The three beats below should read without the caption.

| Muse | Comes on | Plays | Leaves |
|---|---|---|---|
| **Dolce** | Drifts down slowly and settles, as if onto a cushion | Eyes half shut, one key at a time, a yawn on the last note | Tips her cap, already asleep, and floats up |
| **Stacc** | Is suddenly there, startled to be there | Short bursts, looking over his shoulder between them | Gone a beat too early, mid-bow |
| **Brava** | A pause first, so everyone looks; then a grand hop | Chest out, plume up, beak to the rafters | A deep bow, a second bow nobody asked for |
| **Basso** | Trudges on, unimpressed | Plants his feet, cheeks out, never blinks | One slow nod, turns his back, trudges off |
| **Glissy** | Slides in from the side and overshoots | One long swoop up, one long swoop down, a wink | Slips on nothing, on purpose, and slides out |
| **Rubato** | Flutters in late | Leans into the keys, lingers on the last one | Turns to go, turns back, then goes |
| **Tutti** | Three abreast, in step; the off-model one a step behind | All together, claps between phrases, the odd one half a beat out | Join hands and bow; the odd one bows last |
| **Caesura** | Simply present | One strike. Then nothing, wing to beak, until it has rung out | Closes an invisible book, and is not there |

- **She plays the song that is playing** (struktured, 2026-12-23: "the muse ABSOLUTELY must correlate with the song"). She lands on a beat, moves on the beat, and her phrase is on her own instrument in the track's key. A Muse does not bring her own tune; she has opinions about yours.
  - The battle's music chooses her, whether she drops in or the Bard calls.
  - Off-beat jokes stay jokes against the beat: Stacc leaves a beat early, Rubato holds one beat too long, Tutti's odd one lands on the half beat, Caesura strikes once on the beat and lets the rest go by.
  - With no beat to follow, she plays to herself.
- **The joke in each is timing, not size.** At 4x and above, keep the arrival and the play beat and drop the leaving business.
- **A Muse is never hit, hurt or pushed.** Its targets react to the mood (they droop, sit up, slip); nothing travels from the Muse to them like a projectile.
- **Until a costume is drawn, the W1 look serves that world too.** The wardrobe is below.

### The song decides (2026-12-23)

struktured: "i didnt literally ask for a guitar UNLESS the song has a guitar its all about the song influencing the muses". What is really in the song decides who comes, what she holds, what she plays and when. The cast follows the songs; nobody is invented first and given songs afterwards.

- The source of truth is the music lane's per-track table, measured from the audio. Until it exists, the table below is a proposal.
- **Proposed** rows and Muses appear only if the measured songs call for them. Their sheets may be drawn meanwhile (struktured, 2026-12-23: "keep spending on art").
- **Settled:** the song also decides who answers the Bard, not the spell (section 3).

| Lead in the song | Who comes | Note |
|---|---|---|
| Bells, celesta | Dolce | |
| Drums | Stacc | |
| Brass | Brava | |
| Bass | Basso | |
| Piano | Rubato, at the piano | |
| Bowed strings | *Proposed:* Rubato, with a cello | Second instrument, second sheet: the same moth, hugging a cello taller than they are |
| Choir | Tutti | |
| Guitar | *Proposed:* Sforza (new) | First test: the guitar solo struktured picked in `battle_slime` |
| Synth | *Proposed:* Ostina (new) | |
| A rest | *Proposed:* Caesura | She stays home until a song is found that really falls silent for a bar or more. She strikes as it goes quiet |
| Slide whistle, trombone | Glissy | |
| Reeds (clarinet, sax, oboe) | nobody yet | Better nobody than the wrong Muse |
| Flute and other whistles | Glissy | A slide whistle is the flute's disreputable cousin (cowir-main, for .933). `battle_slime` was measured as flute-led, but struktured hears a "guitar solo" in it (2026-12-23), so which Muse that song calls is open again |

| Proposed Muse | Personality | Domain | Look | Instrument | Candidate statuses |
|---|---|---|---|---|---|
| **Sforza** | Short fuse, huge heart, cannot do anything quietly | Slammed Doors & Last Words | Small shaggy goat on two legs, fringe over the eyes, one boot up on a rock | Battered steel-strung guitar, too big for her | `attack_down` (foes), chosen by battle |
| **Ostina** | Obsessive, serene, sure you'll agree if she says it again | Same Thing Again & Lost Afternoons | Snail whose spiral shell lights up coil by coil, a row of keys along its rim | Her own shell. In W1 people call it an organ, for want of a word | `magic_down` (foes), chosen by battle |

| | Comes on | Plays | Leaves |
|---|---|---|---|
| **Sforza** | Kicks in from the edge, lands boot-first | Head down, whole body in the strum, looks up only for the last chord | Drops the last chord, turns, is gone before it fades |
| **Ostina** | Already gliding when you notice her | Barely moves; the light runs round her shell, one coil a beat | Glides on, still playing, as if she never stopped |

Draft captions, W1-safe. Sforza: "Sforza kicks the door in. The foes lose their nerve." Ostina: "Ostina says it again. And again. The foes lose their thread."

### Wardrobe, by world

Clothes and materials change. The body, the pose, the silhouette and the kind of instrument do not: covered in shadow, each should still be the same Muse. The sound stays hers too, so a new instrument body must be one that could make it.

| Muse | W2 suburban | W3 steampunk |
|---|---|---|
| **Dolce** | Quilted dressing gown, nightcap with a pom-pom; a pastel toy piano with chiming keys | Nightcap of buttoned leather, a pressure gauge for a brooch, steam rising off the bun; a brass music box with a crank |
| **Stacc** | Sweatbands and a tracksuit top, a fizzy drink within reach; a marching-band snare on a strap | Waistcoat, a pocket watch swinging loose; a riveted snare struck by two little pistons |
| **Brava** | Sequins, feather boa in place of the ruff; a shiny school-band trumpet | Brass goggles pushed up into the plume, high riveted collar; a horn with far too many valves |
| **Basso** | Cardigan over the waistcoat, slippers; a dented school-band tuba | Boiler-man's apron and flat cap, moss gone sooty; a tuba plumbed from boiler pipe |
| **Glissy** | Loud holiday shirt collar, the monocle now one lens of novelty glasses; a plastic slide whistle | Bow tie and a monocle with three swing-out lenses; a slide whistle made from a piston |
| **Rubato** | Crocheted porch shawl; an upright piano with family photos on top | Travelling shawl, a railway ticket tucked in it; an upright player piano, its paper roll trailing |
| **Tutti** | Matching school-choir jumpers, the odd one's inside out | Matching factory caps and neckerchiefs, the odd one's cap on backwards |
| **Caesura** | Cardigan, reading glasses on a chain; a triangle hung from a library lamp | High collar, half-moon lenses; a triangle bent from polished pipe |

| Muse | W4 industrial | W5 digital | W6 abstract |
|---|---|---|---|
| **Dolce** | Nightcap made from a hard-hat liner; keys salvaged from a time clock | Dimmed to a soft glow, as if in sleep mode; keys of light | A round shape, a drooping cap, one lit key |
| **Stacc** | High-visibility vest, ear defenders askew; a snare made from an oil drum lid | Flickers between two poses; a drum pad that lights when struck | A few sharp angles, never quite still |
| **Brava** | Ruff cut from hazard tape, and worn as if it were silk; a factory horn | Plume and ruff of bright scan lines; a horn with a glowing bell | One tall plume, one curve of gold |
| **Basso** | Overalls, a union badge, moss in the seams; a tuba of ducting | Blocky, low-resolution, refuses to be updated; a tuba with a speaker for a bell | A wide low shape and a wide low circle |
| **Glissy** | Boiler suit with one sleeve too long; a slide whistle of copper pipe | Leaves a trail of herself one step behind; a slider of light | One ribbon line and one ring for the monocle |
| **Rubato** | Work coat round the shoulders like a shawl; a canteen piano missing its front | Shawl of fading light; a piano whose keys linger after they are played | Two wings, and a line of keys with the last one missing |
| **Tutti** | Matching overalls, the odd one's a size too big | Three copies of one figure, the odd one the wrong colour | Three upright strokes, one leaning |
| **Caesura** | Grey dust coat, pencil behind the ear; a triangle of rebar | A still figure in a flickering world; a triangle of thin light | An empty outline of an owl, and the triangle |

- **W5 and W6 stay readable:** keep a dark outline round every figure, and no strobing. Stacc's flicker is a change of pose, not of brightness.
- **Tutti sings; the odd one out is the joke.** Whatever the world, exactly one of the three is wrong, and it is always the same one.
- Dolce wears the same nightcap shape everywhere, and Caesura's wing goes to the beak everywhere.

## 6. Story hooks (Phase 1, low scope, nothing built yet)

- **W1:** Elder Theron gets a one-liner about the Little Choir. The Bard sees something small on the inn roof, and everyone else sees a pigeon.
- **Optional W1 chore, *A Crumb for the Choir*:** it ends with Dolce humming the inn's rest ditty.
- **"Chain D":** one cross-world side-quest chain in the A/B/C format of `docs/side_quests.md`. One small favor per world unlocks one Muse and one line of Bard flavor.
- **Party pops:**
  - Use `skip_if_absent` Bard lines. With the Bard present she gets the joke; without her, the others get a bemused line.
  - `world3_chat_clockwork_bard` ("Tea at Unreasonable", 47/38) becomes a Muse beat with one added line.
- **Snary:** he has a theme now and is insufferable about it. Brava is outraged ("an *understudy*"). One line, no new plot.
