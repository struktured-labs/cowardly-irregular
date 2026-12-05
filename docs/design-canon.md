# Cowardly Irregular: Master Design Canon (v0.3)

## 1. Project Identity

**Genre:** Retro-inspired JRPG with CRPG-level mechanical depth
**Visual Target:** 8-16-bit evolution aesthetic
**Core Influence Set:** Bravely Default, Chrono Trigger, EarthBound
**Engine:** Godot 4.4 (`project.godot` config/features)
**Design Goal:** "Build the JRPG that understands optimization culture without sacrificing narrative weight"

---

## 2. Core Vision

Cowardly Irregular targets system-aware gameplay centered on:
- Mastery
- Optimization
- Agency
- Automation versus engagement
- Cowardice (risk avoidance, system gaming)
- Irregularity (breaking intended constraints)

**Target Player Profile:**
- Min-maxers
- Intelligent autobattle users
- One-shot build engineers
- Mechanic exploiters
- Players seeking story cohesion

**Core Promise:** "The game never punishes intelligence. It responds to it."

---

## 3. Emotional & Meta Core

### Emotional Center

The narrative explores:
- Challenge preservation
- Player mastery exceeding system limits
- Tension between fun and dominance

**Gradual Revelations:**
- Difficulty is deliberately curated
- The antagonist maintains balance
- Systems adapt dynamically

### Final Confrontation Arc

- The villain acknowledges player superiority
- They concede inability to maintain challenge
- Post-game systems unlock upon completion

**Ending Variation Factors:**
- Job affinities
- Build philosophy
- Automation usage
- Risk behavior

---

## 4. The Final Antagonist

**Nature:** Not purely evil; a meta-aware curator

**Role Definition:**
- Designer of systems
- Keeper of difficulty
- Meta-aware curator
- Defender of challenge integrity

**Dynamic Response Triggers:**
- Volatility of player builds
- Risk appetite
- System manipulation patterns

**Final Outcome:** "The antagonist recognizes the player as the true master of the system and steps aside"

---

## 5. World Structure

The game progresses through six shipped worlds (medieval, suburban, steampunk, industrial, futuristic, abstract) grouped into phases below. Names and locations live in `data/job_world_names.json` and `data/locations.json`. Each world can affect job evolution, sprite design, dialogue tone, mechanical framing, and narrative abstraction.

### Phase 1 — Medieval World
- **Tone:** Classic fantasy
- **Purpose:** Establish foundational jobs
- **Visual:** Traditional armor, robes, grounded pixel art
- **Zones:** Overworld, Whispering Cave, Corrupted Forest, Harmonia Village

### Phase 2 — 90s Suburban / EarthBound-Inspired World
- **Tone:** Surreal modern nostalgia
- **Purpose:** Introduce economic and speculative systems
- **Visual:** Casual wear, early tech motifs

### Phase 3 — Steampunk / Industrial World
- **Tone:** Mechanical systems exposed
- **Purpose:** Automation becomes explicit
- **Visual:** Gears, steam, techno-arcane blending
- **Zones:** Steampunk Overworld (Cogsworth Junction), Industrial Overworld (The Efficiency District)

### Phase 4 — Abstract / Meta World
- **Tone:** Structural and philosophical
- **Purpose:** Reality and game logic destabilize
- **Visual:** Geometry distortion, symbolic motifs
- **Zones:** Futuristic Overworld (The Network), Abstract Overworld (The Remainder)

---

## 6. Job System Philosophy

Jobs function as:
- Personality engines
- Narrative filters
- Visual identities
- System interaction lenses

**Primary Job Impact:**
- Strongest personality influence
- Dialogue tone driver
- Moral framing foundation

**Secondary/Tertiary Job Impact:**
- Ability blending
- Possible sprite fusion
- Subtone dialogue shifts
- Tactical influence

**Additional Modifier:** Playstyle also shapes personality expression

---

## 7. Personality Drivers

Personality emerges from:
- Primary job
- Secondary job
- Optional tertiary job
- Combat style
- Automation frequency
- Risk tolerance
- Grinding behavior

### Example Personality Outcomes

| Playstyle Pattern | Personality Type |
|---|---|
| Heavy autobattle | Detached strategist |
| One-shot builds | Arrogant tactician |
| Grind-focused | Pragmatic optimizer |
| Manual control heavy | Disciplined duelist |
| Economic manipulation | Calculated opportunist |

**Adaptation:** Dialogue and final confrontation adapt accordingly

---

## 8. Core Base Jobs

The shipped roster is `data/jobs.json` (also listed in the README and in `CLAUDE.md` under Job System). The evolution paths below are design explorations, not the unlock tree.

### Mage (Base Caster)

**Identity:** Flexible magic user, neutral moral foundation, system experimenter
**Weapons:** Staves, Tomes

**Evolution Paths:**
- Wizard (Scholarly)
- Dark Mage (Morally ambiguous)
- Necromancer (Chaotic final evolution)
- Calculatory Archmage (Cold scholarly endgame branch)

#### Necromancer
- Highly destructive magic
- Can damage self and party
- May interact with save-state metaphysics
- Embodies chaotic system corruption

#### Calculatory Archmage Branch
- Precise casting, efficiency-driven, resource-optimized, emotionally cold

### Cleric (Starter Job)

**Canon Archetype:** Pious woman, pure but serious, quiet strength, deep faith, strong-willed
**Core Abilities:** White magic, healing, buffs, faith-scaling mechanics

**Evolution Concepts:**
- Devout Ascetic (Sacrifice equals power)
- Zealot (Power through suffering)
- Balanced Saint archetype

### Skiptrotter (Rogue/Ninja Hybrid)

**Identity:** Tactical coward, system exploiter, evasion-heavy, crit-focused, one-shot potential
**Personality Tilt:** Clever, slightly irreverent, risk-aware but indirect

### Speculator (90s World Job)

**Core Identity:** Risk interpreter, economic manipulator, volatility reader
**Speculator Inverter Variant:** Profits from collapse, reversal specialist

---

## 9. Automation as Core Pillar

**Supported Systems:**
- Autobattle
- Autogrind
- Tactical presets
- Risk loops

**Narrative Integration:** Automation usage influences both personality expression and ending tone

### 9a. The Automation Isn't the Audience

*Carmelo, 2026-12-04 (lightly cleaned up from a voice conversation):*

> The automation isn't the audience. The humans are. Autobattle is a tool players use to get through the grind, but the moments they choose to watch (boss intros, big spells, near-death music swells) are the ones that sell the game emotionally. We're not making art for a script to appreciate. We're making art for the player who steps back in and goes "whoa, when did that get so good." This is also why ability animations should be over-the-top even in an automation-forward game: the spectacle is for the human, not the AI. The tension is intentional. Players should feel tempted to autobattle but sad about missing the show.

**In practice:** don't tone down spectacle (ability VFX, boss intros, music swells) just because a moment is often autobattled. Fast autobattle speeds can skip past it, but at normal speed it should still pay off for a player who chooses to watch.

---

## 10. Core Themes

- Mastery versus Challenge
- Optimization versus Humanity
- Faith versus System
- Risk versus Control
- Cowardice versus Irregularity
- Structure versus Freedom

---

## 11. Post-Game Systems

**Unlocked After Final Confrontation:**

- Offline multiplayer simulation battles
- Build leaderboards tracking:
  - Largest hit
  - Cleanest one-shot
  - Fastest clear
  - Most novel build

**Purpose:** Encourages theorycrafting and meta experimentation

---

## 12. Open Design Questions

- Ability inheritance rules
- Sprite fusion implementation
- Tertiary job allowance scope
- Phase lock mechanics
- Save-state metaphysics integration
- Multiplayer validation architecture
- Depth of macro volatility systems

---

## 13. Design North Star

"A JRPG that understands how you play — and adapts to it without losing its soul. It rewards intelligence, discipline, creativity, and system literacy. In the end, it bows to the player."
