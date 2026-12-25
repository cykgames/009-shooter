#!/usr/bin/env python3
"""Balance simulation for the 009-shooter 100-level campaign.

Pure Python (no Godot). Re-implements scripts/campaign/LevelConfig.gd
formulas and Monte-Carlo simulates levels 1..100: time-to-clear, player HP
remaining, death probability, star outcome.

Run:  python tools/balance_sim.py            # baseline + recommended
      python tools/balance_sim.py baseline   # only current LevelConfig.gd constants
      python tools/balance_sim.py recommended# only recommended constants

DATA SOURCES
------------
LevelConfig.gd (formulas, re-implemented 1:1 below):
  wave_count  = clamp(3 + (lv-1)//8, 3, 8)
  hp_scale    = 1 + (lv-1)*HP_SLOPE
  speed_scale = 1 + (lv-1)*SPEED_SLOPE
  damage_scale= 1 + (lv-1)*DAMAGE_SLOPE
  drop_chance = clamp(0.30 + lv*0.002, 0.30, 0.50)
  waves: boss levels get wave_count-1 normal waves + 1 boss wave;
         normal wave w count = clamp(clamp(4+lv*0.5,4,14)+w, 4, 16)
  enemy pool unlocks: L1 zombie,slime | L5 +crawler | L11 +runner |
         L21 +spitter | L31 +brute | L41 +exploder
  boss schedule: L10-20 big_jelly, L30-40 jelly_king, L50-60 toxic_jelly,
         L70-80 void_jelly, L90 toxic_jelly, L100 void_jelly

Enemy baselines (parsed from scenes/actors/*.tscn + CAMPAIGN_DESIGN.md sec.3):
  zombie hp30 spd40 dmg5* | slime hp30 spd30 dmg3 | crawler hp30 spd44 dmg5*
  slime_small hp20 spd40 dmg2 | runner hp18 spd64 dmg5* | spitter hp24 spd36
  dmg8 ranged | brute hp90 spd28 dmg10* | exploder hp15 spd56 dmg3 + death
  blast 15 | boss_big_jelly hp120 dmg10+3 | jelly_king hp300(+slime adds)
  toxic_jelly hp200 proj6 | void_jelly hp260 dmg12+8
  (* = assumed; not present in scene files)

Player (player_health.tres hp=80, player_stats.tres spd=60):
  weapon_database.tres carries no numeric damage -> contract assumptions:
  assault 30 dps, shotgun 45, sword 40, bomb 60 aoe.
  Modeled loadout progression (assumption): linear 30 dps at L1 (assault)
  -> 55 dps at L100 (shotgun/sword/bomb mix), no power spikes.
  Medkit heals 25 (cap 80). Out-of-combat regen 2 hp/s after 5 s -> +10 hp
  per inter-wave gap. Dash i-frames + kiting -> evasion model below.
  Lives: 3, +1 per 5 levels cleared, cap 8. Death -> lose a life, respawn
  full HP with 3 s invulnerability, current wave restarts. Lives exhausted
  -> level failed.

COMBAT MODEL (per wave)
  ttk        = total_wave_hp / player_dps * OVERHEAD(1.25 movement/aim)
  contact    = min(wave_size, 3 + wave_index//4)  (player kites; only a few
               enemies engage at once, grows sub-linearly with level)
  incoming   = contact * avg_enemy_dmg * damage_scale * (1 - evasion)
               + spitter ranged term + exploder death-blast bursts
  evasion    = clip(0.45 - 0.001*(wave_size-4), 0.20, 0.45)  (dash i-frames,
               degrades with density)
  damage noise: lognormal(sigma=0.30); medkit drops: binomial per kill.
"""

import math
import random
import statistics
import sys

# ----------------------------------------------------------------------------
# Tunable constants. BASELINE mirrors LevelConfig.gd as written today.
# RECOMMENDED is the tuned set (see docs/BALANCE_REPORT.md).
# ----------------------------------------------------------------------------
BASELINE = dict(
    hp_slope=0.06,
    speed_slope=0.008,
    damage_slope=0.03,
    drop_base=0.30,
    drop_per_level=0.002,
    drop_cap=0.50,
    regen_hp_per_gap=10.0,   # 2 hp/s * 5 s downtime between waves
    medkit_heal=25.0,
    lives_base=3,
    lives_per_5=1,
    lives_cap=8,
)

RECOMMENDED = dict(
    hp_slope=0.008,
    speed_slope=0.004,
    damage_slope=0.007,
    drop_base=0.32,
    drop_per_level=0.002,
    drop_cap=0.45,
    regen_hp_per_gap=10.0,   # 2 hp/s after 5 s out of combat (keep as planned)
    medkit_heal=25.0,
    lives_base=3,
    lives_per_5=1,
    lives_cap=8,
)

# Fixed model constants (not part of the recommendation)
PLAYER_MAX_HP = 80.0
PLAYER_SPEED = 60.0
OVERHEAD = 1.15          # ttk multiplier: movement/aim/repositioning
CONTACT_BASE = 2         # enemies engaging at once, wave 0
CONTACT_GROWTH = 0.15    # +1 contact per ~7 waves (kiting scales)
EVASION_BASE = 0.50
EVASION_DENSITY = 0.001
EVASION_MIN = 0.25
DAMAGE_NOISE_SIGMA = 0.30
RESPAWN_INVULN_S = 3.0
TRIALS = 1500
SEED = 20261225

# Enemy baselines: name -> (hp, speed, contact_dps, ranged_dps, death_blast)
ENEMIES = {
    "zombie":       (30.0, 40.0, 5.0, 0.0, 0.0),
    "slime":        (30.0, 30.0, 3.0, 0.0, 0.0),
    "crawler":      (30.0, 44.0, 5.0, 0.0, 0.0),
    "slime_small":  (20.0, 40.0, 2.0, 0.0, 0.0),
    "runner":       (18.0, 64.0, 5.0, 0.0, 0.0),
    "spitter":      (24.0, 36.0, 0.0, 4.0, 0.0),   # 8 dmg / ~2 s ranged
    "brute":        (90.0, 28.0, 10.0, 0.0, 0.0),
    "exploder":     (15.0, 56.0, 3.0, 0.0, 15.0),  # death blast radius 28
    "boss_big_jelly":   (120.0, 25.0, 10.0, 3.0, 0.0),
    "boss_jelly_king":  (300.0, 28.0, 12.0, 3.0, 0.0),  # + slime adds
    "boss_toxic_jelly": (200.0, 30.0, 8.0, 6.0, 0.0),
    "boss_void_jelly":  (260.0, 30.0, 12.0, 8.0, 0.0),
}
JELLY_KING_ADD_HP_MULT = 1.30   # spawns slimes -> +30% effective hp


# ----------------------------------------------------------------------------
# LevelConfig.gd re-implementation
# ----------------------------------------------------------------------------
def clampi(v, lo, hi):
    return max(lo, min(hi, int(v)))


def clampf(v, lo, hi):
    return max(lo, min(hi, v))


def enemy_pool(lv):
    pool = ["zombie", "slime"]
    if lv >= 5:
        pool.append("crawler")
    if lv >= 11:
        pool.append("runner")
    if lv >= 21:
        pool.append("spitter")
    if lv >= 31:
        pool.append("brute")
    if lv >= 41:
        pool.append("exploder")
    return pool


def boss_type(lv):
    if lv <= 20:
        return "boss_big_jelly"
    if lv <= 40:
        return "boss_jelly_king"
    if lv <= 60:
        return "boss_toxic_jelly"
    if lv <= 80:
        return "boss_void_jelly"
    if lv <= 90:
        return "boss_toxic_jelly"
    return "boss_void_jelly"


def build_level(lv, c):
    """Return dict mirroring LevelConfig.build(lv) with constants from c."""
    lv = clampi(lv, 1, 100)
    is_boss = (lv % 10 == 0)
    wave_count = clampi(3 + int((lv - 1) / 8.0), 3, 8)
    hp_scale = 1.0 + (lv - 1) * c["hp_slope"]
    speed_scale = 1.0 + (lv - 1) * c["speed_slope"]
    damage_scale = 1.0 + (lv - 1) * c["damage_slope"]
    drop_chance = clampf(c["drop_base"] + lv * c["drop_per_level"],
                         c["drop_base"], c["drop_cap"])
    pool = enemy_pool(lv)
    waves = []
    n = wave_count - 1 if is_boss else wave_count
    for w in range(n):
        base = clampi(4 + int(lv * 0.5), 4, 14)
        count = clampi(base + w, 4, 16)
        waves.append({"enemies": list(pool), "count": count, "boss": False})
    if is_boss:
        waves.append({"enemies": [boss_type(lv)], "count": 1, "boss": True})
    return {
        "level": lv, "is_boss": is_boss, "wave_count": wave_count,
        "hp_scale": hp_scale, "speed_scale": speed_scale,
        "damage_scale": damage_scale, "drop_chance": drop_chance,
        "pool": pool, "waves": waves,
    }


def player_dps(lv):
    """Assumed smooth weapon/skill progression (weapon_database.tres has no
    numeric damage): 30 dps at L1 (assault) rising linearly to 55 dps at L100
    (shotgun/sword/bomb mix). Linear avoids power-spike difficulty dips."""
    return 30.0 + 25.0 * (lv - 1) / 99.0


# ----------------------------------------------------------------------------
# Monte-Carlo level attempt
# ----------------------------------------------------------------------------
def simulate_attempt(cfg, c, rng):
    """One level attempt. Returns (cleared, deaths, time_s, hp_remaining).

    Dying mid-wave restarts that wave (fresh damage roll, medkits drop
    again); each restart costs one life. Lives exhausted -> level failed.
    """
    lv = cfg["level"]
    hp = PLAYER_MAX_HP
    lives = min(c["lives_base"] + (lv - 1) // 5, c["lives_cap"])
    deaths = 0
    t_total = 0.0
    dps = player_dps(lv)
    invuln_until = 0.0  # absolute sim-time of respawn invulnerability

    for w_idx, wave in enumerate(cfg["waves"]):
        # --- build wave roster (fixed for the whole wave, re-fights reuse) ---
        roster = []
        for _ in range(wave["count"]):
            roster.append(rng.choice(wave["enemies"]))
        if wave["boss"] and roster[0] == "boss_jelly_king":
            add_hp = JELLY_KING_ADD_HP_MULT
        else:
            add_hp = 1.0

        # --- wave stats ---
        total_hp = 0.0
        contact_dmg = 0.0
        ranged_dps = 0.0
        blast_total = 0.0
        for name in roster:
            ehp, _spd, edmg, eranged, eblast = ENEMIES[name]
            total_hp += ehp * cfg["hp_scale"] * add_hp
            contact_dmg += edmg
            ranged_dps += eranged
            blast_total += eblast
        n = len(roster)
        ttk = total_hp / dps * OVERHEAD
        contact = min(n, CONTACT_BASE + int(w_idx * CONTACT_GROWTH))
        evasion = clampf(EVASION_BASE - EVASION_DENSITY * (n - 4),
                         EVASION_MIN, EVASION_BASE)
        # faster enemies (speed_scale) are harder to kite -> evasion penalty
        evasion *= max(0.60, 1.0 - 0.15 * (cfg["speed_scale"] - 1.0))
        # contact_dmg is the roster sum; only `contact` enemies engage at a
        # time, so use the per-enemy average for the contact term.
        avg_contact_dmg = contact_dmg / n if n else 0.0
        incoming = (contact * avg_contact_dmg * cfg["damage_scale"] * (1 - evasion)
                    + 0.6 * ranged_dps * cfg["damage_scale"] * (1 - evasion))
        # exploder death blasts: one burst per exploder killed
        blasts = blast_total * cfg["damage_scale"] * (1 - evasion) * 0.6

        # --- fight the wave; die -> respawn and re-fight it ---
        cleared_wave = False
        passes = 0
        while not cleared_wave:
            passes += 1
            if passes > 16:  # safety valve (should not be reachable)
                return False, deaths, t_total, 0.0
            dmg = (incoming * ttk + blasts) * rng.lognormvariate(0.0, DAMAGE_NOISE_SIGMA)
            # respawn invulnerability trims the first seconds of a re-fight
            if t_total < invuln_until:
                frac = (invuln_until - t_total) / max(ttk, 0.1)
                dmg *= max(0.0, 1.0 - frac)
            hp -= dmg
            t_total += ttk

            # --- medkit drops (per kill, every pass) ---
            for _ in range(n):
                if rng.random() < cfg["drop_chance"] and hp < PLAYER_MAX_HP:
                    hp = min(PLAYER_MAX_HP, hp + c["medkit_heal"])

            if hp > 0.0:
                cleared_wave = True
            else:
                lives -= 1
                deaths += 1
                if lives < 0:
                    return False, deaths, t_total, 0.0
                hp = PLAYER_MAX_HP
                t_total += 5.0  # respawn + re-approach
                invuln_until = t_total + RESPAWN_INVULN_S

        # --- out-of-combat regen between waves ---
        if w_idx < len(cfg["waves"]) - 1:
            hp = min(PLAYER_MAX_HP, hp + c["regen_hp_per_gap"])

    return True, deaths, t_total, hp


def simulate_level(lv, c, rng):
    cfg = build_level(lv, c)
    cleared = 0
    star3 = star2 = star1 = 0
    times = []
    hps = []
    for _ in range(TRIALS):
        ok, deaths, t, hp = simulate_attempt(cfg, c, rng)
        if ok:
            cleared += 1
            times.append(t)
            hps.append(hp)
            if deaths == 0:
                star3 += 1
            elif deaths == 1:
                star2 += 1
            else:
                star1 += 1
    n = TRIALS
    return {
        "level": lv,
        "clear_prob": cleared / n,
        "avg_time": statistics.mean(times) if times else 0.0,
        "avg_hp": statistics.mean(hps) if hps else 0.0,
        "star3": star3 / n, "star2": star2 / n, "star1": star1 / n,
    }


# ----------------------------------------------------------------------------
# Reporting
# ----------------------------------------------------------------------------
def block_table(results, label):
    print(f"\n=== {label} — per 10-level block ===")
    hdr = (f"{'block':>8} {'clear%':>7} {'avgT(s)':>8} {'avgHP':>6} "
           f"{'3star%':>7} {'2star%':>7} {'1star%':>7}  verdict")
    print(hdr)
    print("-" * len(hdr))
    for b0 in range(1, 101, 10):
        block = results[b0 - 1:b0 + 9]
        cp = statistics.mean(r["clear_prob"] for r in block)
        at = statistics.mean(r["avg_time"] for r in block)
        ah = statistics.mean(r["avg_hp"] for r in block)
        s3 = statistics.mean(r["star3"] for r in block)
        s2 = statistics.mean(r["star2"] for r in block)
        s1 = statistics.mean(r["star1"] for r in block)
        if cp >= 0.95:
            verdict = "EASY"
        elif cp >= 0.70:
            verdict = "MODERATE"
        elif cp >= 0.40:
            verdict = "HARD"
        else:
            verdict = "VERY HARD"
        print(f"{b0:>3}-{b0+9:<4} {cp*100:>6.1f}% {at:>8.1f} {ah:>6.1f} "
              f"{s3*100:>6.1f}% {s2*100:>6.1f}% {s1*100:>6.1f}%  {verdict}")


def per_level_table(results, label, levels):
    print(f"\n=== {label} — selected levels ===")
    print(f"{'lv':>4} {'clear%':>7} {'avgT(s)':>8} {'avgHP':>6} "
          f"{'3s%':>6} {'2s%':>6} {'1s%':>6}")
    for lv in levels:
        r = results[lv - 1]
        print(f"{lv:>4} {r['clear_prob']*100:>6.1f}% {r['avg_time']:>8.1f} "
              f"{r['avg_hp']:>6.1f} {r['star3']*100:>5.1f}% "
              f"{r['star2']*100:>5.1f}% {r['star1']*100:>5.1f}%")


def run_mode(name, c):
    rng = random.Random(SEED)  # fresh stream per mode -> reproducible
    results = [simulate_level(lv, c, rng) for lv in range(1, 101)]
    block_table(results, name)
    per_level_table(results, name,
                    [1, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 100])
    return results


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else "both"
    print(f"009-shooter balance sim | trials/level={TRIALS} seed={SEED}")
    if arg in ("both", "baseline"):
        print("\n### BASELINE (LevelConfig.gd as written today) ###")
        print({k: BASELINE[k] for k in
               ("hp_slope", "damage_slope", "drop_base", "drop_cap")})
        run_mode("BASELINE", BASELINE)
    if arg in ("both", "recommended"):
        print("\n### RECOMMENDED (tuned constants) ###")
        print({k: RECOMMENDED[k] for k in
               ("hp_slope", "damage_slope", "drop_base", "drop_cap",
                "regen_hp_per_gap")})
        run_mode("RECOMMENDED", RECOMMENDED)


if __name__ == "__main__":
    main()