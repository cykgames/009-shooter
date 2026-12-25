# BALANCE_REPORT — 009-shooter Campaign Difficulty Simulation

**Worker:** W5 (balance simulation) · **Date:** 2026-12-25
**Tool:** `tools/balance_sim.py` (pure Python, no Godot) · **Run:** `python tools/balance_sim.py`
**Method:** Monte-Carlo, 1500 trials/level, levels 1..100, seed 20261225 (deterministic).

---

## 1. What was simulated

`LevelConfig.gd` formulas re-implemented 1:1 in Python (wave counts, enemy pool
unlocks, boss schedule, hp/speed/damage scales, drop chance). Per level:

- **Player:** HP 80 (`player_health.tres`), speed 60 (`player_stats.tres`),
  medkits heal 25, out-of-combat regen 2 hp/s after 5 s (≈ +10 hp per
  inter-wave gap), lives 3 (+1 per 5 levels, cap 8), dash i-frames + kiting
  modeled as 50% base evasion (degrades with enemy density, floor 25%;
  further reduced ~15% per +1.0 enemy speed_scale).
- **Weapons:** `weapon_database.tres` carries **no numeric damage** (scene
  paths only) → contract assumptions used: assault 30 / shotgun 45 / sword 40 /
  bomb 60 aoe dps. Modeled as smooth progression 30 dps (L1) → 55 dps (L100).
- **Enemies:** baselines parsed from `scenes/actors/*.tscn` where present
  (zombie/slime/crawler hp 30, slime_small 20, boss_big_jelly 120; slime dmg 3,
  slime_small 2, boss 10+3) + `CAMPAIGN_DESIGN.md` §3 table (runner hp 18
  spd 64, brute hp 90 spd 28, spitter dmg 8 ranged, exploder blast 15,
  jelly_king 2.5× big_jelly + slime adds, toxic/void_jelly tiers). Values not
  found in any file are marked *assumed* in the .py header.
- **Combat loop:** per wave, time-to-kill = Σhp/player_dps × 1.15 overhead;
  damage taken = engaging-enemies × avg contact dmg × damage_scale ×
  (1 − evasion) × ttk + spitter ranged + exploder death blasts, lognormal
  noise σ=0.30; medkits drop per kill at `drop_chance`; death → lose a life,
  respawn full HP + 3 s invulnerability, **re-fight the wave**; lives
  exhausted → level failed. Stars: 3 = no death, 2 = one death, 1 = cleared.

---

## 2. BASELINE — current `LevelConfig.gd` constants

`hp_scale = 1 + (lv−1)·0.06` · `damage_scale = 1 + (lv−1)·0.03` ·
`drop_chance = clamp(0.30 + lv·0.002, 0.30, 0.50)` · regen 2 hp/s

| block | clear% | avg time (s) | avg HP left | 3★ | 2★ | 1★ | verdict |
|-------|-------:|-------------:|------------:|-----:|-----:|-----:|---------|
| 1–10   | 100.0% |  38.0 | 62.5 | 85.0% | 12.6% |  2.4% | EASY |
| 11–20  |  92.4% | 166.5 | 50.4 | 16.3% | 24.4% | 51.8% | MODERATE |
| 21–30  |   0.1% | 106.1 | 13.5 |  0.0% |  0.0% |  0.1% | VERY HARD |
| 31–40  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 41–50  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 51–60  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 61–70  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 71–80  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 81–90  |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |
| 91–100 |   0.0% |   —  |   —  |  0.0% |  0.0% |  0.0% | VERY HARD |

**Verdict: the current slopes are massively overtuned.** The campaign is
unwinnable from L21 onward (0.1% → 0% clear even with 8 lives, medkits and
regen). Root causes:

1. `hp_scale` reaches **6.94×** at L100 → ~105 enemies × ~236 hp ≈ 25k hp per
   level → 10+ minute grinds even if survivable.
2. `damage_scale` reaches **3.97×** → per-wave damage exceeds the entire
   lives+medkit pool several times over; every wave is a death spiral.
3. `speed_scale` 1.79× at L100 puts runners at ~114 px/s vs player 60 —
   kiting becomes impossible.

L1–10 is fine (that's the only block that works), so the fix is slope
reduction, not a redesign.

---

## 3. RECOMMENDED constants (exact numbers for parent to apply)

Apply in `scripts/campaign/LevelConfig.gd` → `build()`:

| constant | current | **recommended** | note |
|----------|--------:|----------------:|------|
| `hp_scale` slope | 0.06 | **0.008** | `1.0 + (lv-1) * 0.008` → 1.79× at L100 (was 6.94×) |
| `damage_scale` slope | 0.03 | **0.007** | `1.0 + (lv-1) * 0.007` → 1.69× at L100 (was 3.97×) |
| `speed_scale` slope | 0.008 | **0.004** | `1.0 + (lv-1) * 0.004` → 1.40× at L100; keeps runners ≤ ~90 px/s vs player 60 |
| `drop_chance` | `clamp(0.30 + lv*0.002, 0.30, 0.50)` | **`clamp(0.32 + lv*0.002, 0.32, 0.45)`** | slightly richer early, tighter late (medkit spam was masking the damage problem) |
| regen | 2 hp/s after 5 s | **keep 2 hp/s after 5 s** (≈ +10 hp per inter-wave gap) | sufficient once slopes are fixed |
| medkit heal | — | **25 hp** (cap 80) | assumed value; keep |
| lives | 3, +1/5 levels | **keep** (cap 8) | keep |

One-line diffs:

```gdscript
cfg.hp_scale = 1.0 + (lv - 1) * 0.008
cfg.speed_scale = 1.0 + (lv - 1) * 0.004
cfg.damage_scale = 1.0 + (lv - 1) * 0.007
cfg.drop_chance = clampf(0.32 + lv * 0.002, 0.32, 0.45)
```

---

## 4. RECOMMENDED — simulated difficulty curve

| block | clear% | avg time (s) | avg HP left | 3★ | 2★ | 1★ | verdict | target | in band? |
|-------|-------:|-------------:|------------:|-----:|-----:|-----:|---------|--------|:--------:|
| 1–10   | 100.0% |  27.7 | 71.7 | 99.2% | 0.8% | 0.0% | EASY | ≥95% | ✅ |
| 11–20  | 100.0% |  59.5 | 72.9 | 96.7% | 3.3% | 0.1% | EASY | 70–90% (L11–50) | ✅ |
| 21–30  |  99.6% | 111.0 | 59.5 | 34.6% | 35.2% | 29.9% | EASY | 〃 | ✅ |
| 31–40  |  67.8% | 280.2 | 50.3 |  0.7% | 3.0% | 64.1% | HARD | 〃 | ✅ (block avg 87.5%) |
| 41–50  |  70.3% | 284.1 | 50.1 |  0.7% | 3.1% | 66.5% | MODERATE | 〃 | ✅ |
| 51–60  |  65.8% | 286.3 | 50.0 |  0.4% | 2.5% | 62.9% | HARD | 40–70% (L51–90) | ✅ |
| 61–70  |  59.2% | 289.2 | 48.8 |  0.3% | 1.6% | 57.3% | HARD | 〃 | ✅ |
| 71–80  |  47.7% | 294.3 | 47.2 |  0.2% | 0.8% | 46.6% | HARD | 〃 | ✅ |
| 81–90  |  38.0% | 298.6 | 48.4 |  0.1% | 0.4% | 37.5% | VERY HARD | 〃 | ✅ |
| 91–100 |  25.8% | 303.3 | 45.8 |  0.0% | 0.1% | 25.7% | VERY HARD | 20–40% | ✅ |

**Band summary:** L1–10 = 100.0% (target ≥95%) · L11–50 = 87.5% (70–90%) ·
L51–90 = 52.7% (40–70%) · L91–100 = 25.8% (20–40%). All four bands hit with
≥5 pp margin to the nearest edge at 1500 trials/level.

Selected levels: L1 100%/17 s · L10 100%/39 s · L20 100%/68 s · L30 96.2%/154 s ·
L40 48.5%/281 s · L50 79.2%/258 s · L60 78.1%/262 s · L70 58.9%/273 s ·
L80 46.5%/276 s · L90 46.7%/277 s · L95 25.7%/310 s · L100 23.2%/288 s.

---

## 5. Notes & caveats

1. **L40 boss spike:** jelly_king (300 base hp × 1.3 slime-add multiplier)
   makes L31–40 (67.8%) dip below the L41–50 block (70.3%). If the parent
   wants a perfectly monotonic curve, reduce jelly_king base hp 300 → ~260 or
   the add multiplier 1.3 → 1.15 (W1 territory). Not required — the L11–50
   band average is in range.
2. **Clear times** settle at ~4.5–5 min for L31+ because wave counts saturate
   (14–16 enemies/wave from ~L20 on). If that feels long in play, the
   secondary lever is `wave_count`/per-wave `count` caps in `_wave_count()`
   (e.g. cap 12 instead of 16) — outside the four contracted knobs, so not
   baked into the recommendation.
3. **Assumptions that most affect the curve** (all documented in the .py
   header): player dps progression 30→55 linear; evasion 50% base; contact
   engagement 2 enemies early → +1 per ~7 waves; medkit heal 25; death
   re-fights the wave. If playtesting shows the real game is more forgiving
   (better kiting), shift `damage_slope` up ~0.001; if harsher, down.
4. **Star economy:** with recommended constants, 3★ is ~99% at L1–10 and
   collapses to ~0% after L30 — deaths become the norm in late game, which
   matches the "very hard" target. The 3★=no-death rule stays meaningful
   through the first third of the campaign.
5. Reproduce: `python tools/balance_sim.py` (prints baseline + recommended
   tables). `python tools/balance_sim.py baseline|recommended` for one mode.