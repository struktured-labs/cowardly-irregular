# Reference voices

These clips are the cast's voices for the free local TTS engine (Chatterbox, cloned zero-shot).
Most are derived from **LibriTTS-R** (Koizumi et al., 2023), licensed **CC BY 4.0**:
https://www.openslr.org/141/ — itself derived from LibriSpeech / LibriVox public-domain audiobooks.
The British voices are derived from **CSTR VCTK Corpus 0.92** (Yamagishi, Veaux & MacDonald, University
of Edinburgh, 2019), licensed **CC BY 4.0**: https://doi.org/10.7488/ds/2645

| file | character | source speaker(s) | processing |
|---|---|---|---|
| rogue.wav | Rogue | 8224 | pitch +1.5 st, formants shifted (rubberband) |
| rogue_alt_F.wav | Rogue (runner-up) | 8224 (9 s) + 8463 (3 s) | concatenated blend |
| bard.wav | Bard | 3575 (+2.5 st) + 4507 | concatenated blend |
| bard_alt_I.wav | Bard (runner-up) | 3575 | pitch +2.5 st, formants shifted |
| bard_alt_K.wav | Bard (runner-up) | 3575 (+2.5 st) + 1580 | concatenated blend |
| mage.wav | Mage | VCTK p254 (Surrey) | 3 sentences concatenated, 24 kHz mono, loudness -20 LUFS |
| cleric.wav | Cleric | VCTK p240 (Southern England) | 4 sentences concatenated, 24 kHz mono, loudness -20 LUFS |
| cave_rat_king.wav | Cave Rat King (boss) | VCTK p227 (Cumbria) | 12 s trimmed, pitch +7 st, formants shifted (rubberband) |
| pyrroth.wav | Pyrroth (boss) | VCTK p226 (Surrey) | 12 s of sentences 10-24 concatenated, pitch -4 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| glacius.wav | Glacius (boss) | VCTK p231 (Southern England) | 12 s of sentences 10-24 concatenated, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| voltharion.wav | Voltharion (boss) | VCTK p243 (London) | 12 s of sentences 10-24 concatenated, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| umbraxis.wav | Umbraxis (boss) | VCTK p232 (Southern England) | 12 s of sentences 10-24 concatenated, pitch -4 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| mordaine.wav | Chancellor Mordaine (boss) | VCTK p225 (Southern England) | 12 s of sentences 10-24 concatenated, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS. Re-cast 2026-11-04: she was voiced from p258, a male speaker |
| cartographer_wraith.wav | The Lost Cartographer (boss) | VCTK p274 (Essex) | 12 s of sentences 10-24 concatenated, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| castle_warden.wav | The Chancellor's Warden (boss) | VCTK p273 (Suffolk) | 12 s of sentences 10-24 concatenated, pitch -3 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| ember_warden.wav | The Ember Warden (Fire cave miniboss) | VCTK p273 (Suffolk) | castle_warden.wav pitched a further -2 st (rubberband, formants shifted with it), 24 kHz mono, -20 LUFS. The same doorkeeper's voice, lower and hotter |
| skeleton_knight.wav | The Skeleton Knight (duel miniboss) | VCTK p252 (Edinburgh) | 12 s of sentences 10-24 concatenated, pitch -3 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| grinding_wound.wav | The Grinding Wound (duel miniboss) | VCTK p237 (Fife) | 12 s of sentences 10-24 concatenated, pitch -5 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| lockward.wav | The Lockward (duel miniboss) | VCTK p276 (Oxford) | 12 s of sentences 10-24 concatenated, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| prismatic_construct.wav | The Prismatic Construct (duel miniboss) | VCTK p257 (Southern England) | 12 s of sentences 10-24 concatenated, no pitch shift, 24 kHz mono, -20 LUFS |
| courtier.wav | The Sneering Courtier (duel miniboss) | VCTK p258 (Southern England) | 12 s of sentences 10-24 concatenated, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_warden_medieval.wav | Warden of the Old Guard (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| masterite_tempo_medieval.wav | Tempo of the Hunt (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| masterite_arbiter_medieval.wav | Arbiter of Steel (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| masterite_curator_medieval.wav | Curator of the Flame (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| masterite_warden_suburban.wav | Warden of Routine (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_tempo_suburban.wav | Tempo of the Rush Hour (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_arbiter_suburban.wav | Arbiter of the Grade (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_curator_suburban.wav | Curator of the Budget (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_warden_steampunk.wav | The Standing Order (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_tempo_steampunk.wav | The Grand Schedule (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_arbiter_steampunk.wav | The Tolerance Limit (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_curator_steampunk.wav | The Requisition (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_warden_industrial.wav | Warden of the Assembly Line (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_tempo_industrial.wav | Tempo of the Shift (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_arbiter_industrial.wav | Arbiter of Efficiency (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_curator_industrial.wav | Curator of the Pipeline (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_warden_futuristic.wav | Warden of the Firewall (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_tempo_futuristic.wav | Tempo of the Clock Cycle (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_arbiter_futuristic.wav | Arbiter of the Benchmark (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_curator_futuristic.wav | Curator of the Memory Pool (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, pitch +2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_warden_abstract.wav | Warden of Form (Masterite) | LibriTTS-R 7729 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_tempo_abstract.wav | Tempo of Sequence (Masterite) | LibriTTS-R 5683 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_arbiter_abstract.wav | Arbiter of Function (Masterite) | LibriTTS-R 1089 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| masterite_curator_abstract.wav | Curator of Entropy (Masterite) | LibriTTS-R 2961 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| king_aldric.wav | King Aldric (World 1, chapter 9) | LibriTTS-R 908 | the shared 10-17 s LibriTTS-R reference, pitch -3 st with formants -1.5 st (rubberband: -1.5 st with formants shifted, then -1.5 st with formants preserved), 24 kHz mono. struktured chose him 2026-12-23. Seeds 1234, 5 and 8 matched best at about 88-100 Hz and 11-14 characters a second; other seeds wander from 60 to 127 Hz, so measure a new take. Lines: exaggeration 0.3 cfg 0.4; the quiet "I am still here" 0.35/0.3 |
| the_calibrant.wav | Calibrant | LibriTTS-R 4992 | the shared 10-17 s LibriTTS-R reference, pitch -3 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| optimization_itself.wav | Optimization Itself | LibriTTS-R 7176 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| meta_knight.wav | Meta Knight | LibriTTS-R 8230 | the shared 10-17 s LibriTTS-R reference, pitch -1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| the_operator.wav | The Operator | LibriTTS-R 8555 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| the_examiner.wav | The Examiner | LibriTTS-R 5639 | the shared 10-17 s LibriTTS-R reference, no pitch shift, 24 kHz mono, -20 LUFS |
| the_margin.wav | The Margin | LibriTTS-R 672 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| forgotten_variable.wav | Forgotten Variable | LibriTTS-R 4446 | the shared 10-17 s LibriTTS-R reference, pitch +1 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| empty_set.wav | Empty Set | LibriTTS-R 1188 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| shadow_knight.wav | Shadow Knight | LibriTTS-R 7021 | the shared 10-17 s LibriTTS-R reference, pitch -2 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |
| cursed_armor.wav | Cursed Armor | LibriTTS-R 4077 | the shared 10-17 s LibriTTS-R reference, pitch -3 st, formants shifted (rubberband), 24 kHz mono, -20 LUFS |

No ElevenLabs output is used as a reference anywhere: its Prohibited Use Policy bars using Output
"as input for any machine learning". The ElevenLabs-rendered clips are kept as audio only.
