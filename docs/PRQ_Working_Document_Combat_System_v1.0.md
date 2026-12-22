# ⚔️ PRQ Working Document — Combat System v1.0

**Created Date:** 22/12/2026  
**Updated Date:** 22/12/2026  
**Status:** Draft for Review  
**Version:** v1.0  
**Purpose:** บันทึกโครงสร้าง กติกา ค่าพารามิเตอร์ปัจจุบัน และเครื่องมือพัฒนาของระบบต่อสู้ Party Re:Quest (PRQ) เวอร์ชัน 2D Prototype (v1.1 — Test Round 02) เพื่อใช้อ้างอิงร่วมกันระหว่างการออกแบบ การทดสอบ และการปรับสมดุล  
**Working Status:** In Progress  
**Document Standard:** ProTae Document Standard v1.3.3  
**Project:** Party Re:Quest (PRQ)  
**Working Scope:** 2D Real-Time Tactical Semi-Auto Combat Runtime, Competitive AI, และ Core PvE Development Tools (`T02-01` – `T02-12`)  
**Related Source:** Godot 4.7.1 Repository — `develop-2D` (`2522c5a`), `experiment/normal-attack-pattern` (`56419fe`), Legacy 3D Tag `prq-3d-prototype-legacy-v1.0` (`c3ea29c`)

---

## 🎯 1. ขอบเขตและปรัชญาการออกแบบ

> **Easy to Control, Deep to Master.**  
> ผู้เล่นรับบทเป็น **Partner** ผู้วางกลยุทธ์ให้กับปาร์ตี้ผ่านการจัดลำดับสมาชิก การเลือกเป้าหมาย และการบริหาร Shared Cost / EX Skill Card ไม่ใช่การบังคับตัวละครเดินด้วยตนเอง

### 🧭 1.1 ทิศทางระบบปัจจุบัน

ระบบต่อสู้ของ PRQ ได้ย้ายจาก 3D Prototype เดิม (เก็บไว้ใน Tag `prq-3d-prototype-legacy-v1.0`) มาสู่ทิศทาง **2D Character Collection RPG with Real-Time Tactical Semi-Auto Combat** โดยมี Reference ด้านระบบดังนี้

| Reference | แนวทางที่นำมาประยุกต์ |
|---|---|
| Blue Archive | Ordered Party Slots, Shared Cost (10 Blocks), EX Skill Card Rotation, Combat / Off-field Support |
| Princess Connect! Re:Dive | การนำเสนอตัวละคร 2D Chibi หันหน้าทางเดียว (Player หันขวา / Enemy หันซ้าย) และตำแหน่ง Front / Middle / Back |
| Azur Lane | สนามต่อสู้ 2D ที่เคลื่อนที่อิสระในแกน X/Y พร้อมความลึกสนาม (Y-Sort) |

### 🌿 1.2 สถานะ Branch และขอบเขตของเอกสารนี้

| Branch / Tag | Commit ล่าสุด | บทบาทและขอบเขต |
|---|---|---|
| `develop-2D` | `2522c5a` | **Active Core Development:** 2D Combat Runtime, Competitive AI, Enemy Presets (`T02-06`), Playable Character Editor (`T02-08`), Enemy Editor (`T02-10`), Enemy Set Library (`T02-11`), Stage & Wave Editor (`T02-12`) |
| `experiment/normal-attack-pattern` | `56419fe` | **Experimental (On Hold):** ทดลอง Normal Attack Pattern (`Single / Arc / Line / Splash` แบบไม่มี Max Targets) — ยังไม่ถือเป็น Core Mechanic และยังไม่ได้ Merge เข้า `develop-2D` |
| `main` + `prq-3d-prototype-legacy-v1.0` | `c3ea29c` | **Legacy Reference:** ต้นแบบ 3D Combat Prototype เดิมที่เก็บไว้สำหรับอ้างอิงย้อนหลัง |

เนื้อหาหลักในเอกสารนี้สะท้อน **สถานะจริงบน `develop-2D` (`2522c5a`)** และแยกส่วนที่ยังเป็น **Experimental** กับ **Open Points** ออกจากกันชัดเจน

---

## 🔄 2. ภาพรวมลูปการต่อสู้และสนาม 2D

### 🕹️ 2.1 Core Gameplay Loop

1. เลือกโหมดการเล่น (Stage ปกติ, PvP Competitive AI, Enemy Set Test, หรือ PvE Stage หลาย Wave)
2. เลือกสมาชิกปาร์ตี้และจัดลำดับ **Ordered Party Slots** (`Slot 1 → Slot 4`) + Off-field Support (สูงสุด 2) + กำหนด **Skill Order**
3. เริ่ม Battle — ตัวละครเดินเข้าสนามตามลำดับ Slot และต่อสู้อัตโนมัติด้วย **Universal Combat AI**
4. **Shared Cost** ฟื้นฟูตามจำนวน Combat Unit บนสนามที่ยังมีชีวิตอยู่
5. ผู้เล่นเลือก **EX Skill Card** (หน้าจอเข้าสู่ Tactical Slow-Motion `0.15×` พร้อมฉากมืดลงและแสดงรายละเอียดสกิลมุมซ้ายบน)
6. เลือกเป้าหมาย / ทิศทาง / พื้นที่ → ตรวจสอบระยะและเป้าหมาย (หากไม่ถูกต้องจะไม่เสีย Cost)
7. ยืนยัน → หัก Cost → เล่น **Short EX Skill Scene** (0.8s, เปิด/ปิดได้) → เข้าสู่ Casting Pipeline → หมุนการ์ดใบถัดไป
8. จบการต่อสู้ด้วย **Victory** (กำจัดศัตรูครบทุก Wave) หรือ **Defeat** (Combat Unit ฝ่ายผู้เล่นล้มหมด หรือหมดเวลา Battle Timer)

### 🖼️ 2.2 ระบบสนาม 2D และพิกัด 2.5D Floor Perspective

- ใช้ `Battlefield2D` (`Node2D` + `Camera2D` + `y_sort_enabled = true`) แทน 3D Orbit Camera
- พิกัดสนาม: `X ∈ [-540, 540]`, `Y ∈ [260, 540]` (หน่วยพิกเซล), `1 Battle Unit = 95 px`
- ใช้ค่า Perspective พื้นสนาม `ground_y_scale = 0.46` เพื่อคำนวณระยะพื้นที่และวาดวงรี/กรวย EX Skill ให้สอดคล้องกับมุมมองกึ่ง 3D ด้านข้าง
- ตัวละครฝ่ายผู้เล่นหันขวา (`+1`) และฝ่ายศัตรูหันซ้าย (`-1`) โดยใช้ Frame-based Sprite Animation (`AnimatedSprite2D`) แยกออกจาก Combat Logic (`Nazuna` และ `Kanna` ใช้ Sprite จริงขนาด `280×280` ที่ Scale `0.72` ส่วนตัวละครอื่นและศัตรูใช้ Placeholder ที่แยกประเภทชัดเจน)

---

## 👥 3. ระบบจัดปาร์ตี้และตำแหน่งเริ่มต้น

### 📐 3.1 Ordered Party Slots

ยกเลิกระบบ 3×3 Formation Grid ในเวอร์ชัน 2D และเปลี่ยนมาใช้ระบบจัดลำดับแบบซ้ายไปขวา:

- **Combat Members:** สูงสุด `4` ตัว (`Slot 1 → Slot 2 → Slot 3 → Slot 4`)
- **Support Members:** สูงสุด `2` ตัว (อยู่นอกสนาม ไม่ใช้พื้นที่เดิน และไม่มีผลต่อการฟื้นฟู Shared Cost)
- **Staggered Entry:** `Slot 1` เดินนำเข้าสนามก่อน ตามด้วย Slot ถัดไปห่างกัน `0.14` วินาทีต่อ Slot
- **Skill Order:** กำหนดลำดับการ์ดมือแรก (`Starting Hand` 3 ใบ) และ `Card Queue` ก่อนเริ่ม Battle ได้

### 📍 3.2 Combat Position และบทบาท

> **Class defines identity. Position defines placement. Range defines movement.**

ตัวละครแต่ละตัวมีค่า `combat_position` (`FRONT` / `MIDDLE` / `BACK`) เพื่อกำหนดแนวเริ่มต้นเท่านั้น ส่วนตำแหน่งยืนจริงระหว่างต่อสู้เกิดจากค่า `attack_range` และ **Universal Combat AI** ไม่ได้ล็อกตาม Class

---

## 🤖 4. ระบบ Universal Combat AI และการเคลื่อนที่

### 🧠 4.1 หลักการทำงานร่วมกันทุก Class

ยกเลิก AI เฉพาะ Class (ไม่มี Fighter Charge AI, Guardian Intercept AI หรือ Archer Retreat AI แยก) และใช้ State Machine ร่วมกันทุก Combat Unit:

`IDLE` → `ADVANCE` → `ACQUIRE_TARGET` → `MOVE` → `ATTACK` ↔ `CAST_SKILL` → `DEFEATED`

- **Target Acquisition:** เลือกศัตรูที่ยังมีชีวิตและใกล้ที่สุด (หากผู้เล่นกำหนด **Focus Target** ด้วยการคลิกศัตรู ยูนิตฝ่ายผู้เล่นจะให้ความสำคัญกับเป้าหมายนั้นภายใต้ข้อจำกัดด้านระยะโจมตี)
- **Range-based Positioning:** เมื่อศัตรูเข้าสู่ระยะ `attack_range` ยูนิตจะหยุดเดิน (มีค่า `range_stop_hysteresis = 0.08` กันอาการสั่นที่ขอบระยะ) ทำให้ตัวละครระยะประชิดเดินผ่านตัวละครระยะไกลขึ้นไปยืนแนวหน้าเองโดยอัตโนมัติ

### 🏃 4.2 Movement และ Per-Unit Collision Separation

- ยูนิตฝ่ายเดียวกันสามารถหลีกทางด้านแกน Y ให้เดินผ่านกันได้ เพื่อไม่ให้แนวหน้าติดหลังแนวหลัง
- รองรับ **Per-Unit Collision Radius** (`collision_radius_px`) แยกตามตัวละคร/ศัตรู (`min_sep = (r_self + r_other) × 0.98`):
  - ฮีโร่และศัตรูขนาดกลางมาตรฐาน: `38 px`
  - ศัตรูขนาดเล็ก (เช่น Green Slime / Blue Slime): `18 px` (รวมฝูง 15–30 ตัวได้โดยไม่ซ้อนทับผิดปกติ)
  - Boss ขนาดใหญ่ (เช่น Giant Slime): `58 px`

---

## ⚔️ 5. ระบบ Attack / Defense และสูตรคำนวณดาเมจ

### 📊 5.1 Damage Matrix (4×4 + Neutral)

| Attack \ Defense | Light (Red) | Medium (Yellow) | Heavy (Blue) | Arcane (Violet) |
|---|---:|---:|---:|---:|
| **Slash** (Red) | **150%** (`WEAK`) | 100% | **50%** (`RESIST`) | 100% |
| **Pierce** (Yellow) | **50%** (`RESIST`) | **150%** (`WEAK`) | 100% | 100% |
| **Strike** (Blue) | 100% | **50%** (`RESIST`) | 100% | **150%** (`WEAK`) |
| **Magic** (Violet) | 100% | 100% | **150%** (`WEAK`) | **50%** (`RESIST`) |
| **Neutral** (`NONE`) | 100% | 100% | 100% | 100% |

### 🧮 5.2 สูตรคำนวณดาเมจและขอบเขต Stats ปัจจุบัน

```text
Final Damage = ATK × Skill Multiplier × Attack/Defense Type Multiplier × Incoming Damage Modifiers
```

- **Normal Attack:** ใช้ `Skill Multiplier = 100% (1.0)` เป็นค่ามาตรฐานบน `develop-2D`
- **Shield Absorption:** โล่ (เช่น Pink Warden) ดูดซับดาเมจก่อนหัก HP และหมดอายุเมื่อความจุเป็น 0 หรือครบเวลา
- **Active Combat Stats ที่มีผลจริงใน Runtime:** `Max HP`, `ATK`, `Attack Range`, `Attack Speed / Interval`, `Move Speed`, `Ranged Projectile`, `Projectile Speed`, `Windup / Execution / Recovery Time`
- **Stats ที่ยังไม่เปิดสูตรคำนวณในรอบนี้:** `DEF`, `Critical Rate`, `Critical Damage`, `Lifesteal`, `Accuracy / Evasion` (ยังไม่สร้างสูตรเทียมจนกว่าจะมีข้อสรุปด้าน Balance)

---

## 🃏 6. ระบบ Shared Cost, Skill Card และจังหวะการออกท่า

### 💎 6.1 Shared Cost แบบ 10 Blocks และ Dynamic Recovery

| พารามิเตอร์ | ค่าปัจจุบัน (`BattleConfig`) | หมายเหตุ |
|---|---|---|
| Maximum Cost | `10.0` | แสดงเป็นเกจ **10 Blocks** แยกฝั่ง Player และ Enemy |
| Initial Cost | `5.0` | เริ่มต้นที่ 5 ช่อง |
| Cost Regen ต่อ Combat Unit ที่ยังมีชีวิต | `0.14 / วินาที` | 4 ตัว = `0.56/s`, 3 ตัว = `0.42/s`, ลดทันทีเมื่อสมาชิกตาย |
| Off-field Support | ไม่นับรวม | Hitomi และ Support นอกสนามไม่มีผลต่ออัตราฟื้นฟู Cost |
| Card Hand Size | `3` ใบ | พร้อมแสดง `Next Card` และถอดการ์ดออกเมื่อเจ้าของการ์ดเสียชีวิต |

### ⏱️ 6.2 Combat Timing, Casting Pipeline และ Short EX Skill Scene

- **Normal Attack Timing (M03C):** แยก `Wind-up` → `Impact Event` (สร้างดาเมจหรือปล่อย Projectile) → `Execution` → `Recovery` โดยปรับสเกลตาม `attack_speed` และแยกเวลาออกจากไฟล์ Animation
- **EX Skill Casting Pipeline (M03B):** `Preparation / Casting` → `Execution` → `Impact / Effect` → `Recovery` → กลับสู่ Auto Combat ป้องกันการกดสกิลซ้อนบนตัวละครเดียวกัน และรองรับ `Speed ×1 / ×2` กับ `Pause`
- **Short EX Skill Scene (M03D):** ความยาวเริ่มต้น `0.80` วินาที (เปิด/ปิดได้) หยุด Battle Timer, Cost Regen และ Simulation ชั่วคราว; ซูมกล้องเข้าหา Combat Unit (Support ไม่ซูมกล้อง) แสดง Cut-in และเล่นเสียงพากย์ญี่ปุ่น (VOICEVOX) ครบทั้ง 5 ตัวละคร

---

## 🌷 7. ข้อมูลตัวละคร Wildflowers ปัจจุบัน

ค่าด้านล่างเป็น **Canonical Original Character Data** บน `develop-2D` (Read-Only ใน Character Editor สามารถ Duplicate ออกไปปรับทดสอบได้)

| ตัวละคร | Class / Type | Rarity | Position | Attack / Defense | HP | ATK | Range | ASPD | Move | EX Skill (Cost) |
|---|---|---|---|---|---:|---:|---:|---:|---:|---|
| 💚 **Nazuna** | Fighter / Combat | R* | FRONT | Slash / Medium | 1250 | 135 | **1.75*** | 1.05 | 2.05 | **Shepherd's Arc** (2) — Cone 120° 250% ATK |
| 🧡 **Kanna** | Archer / Combat | SR | BACK | Pierce / Light | 920 | 145 | 5.00 | 0.95 | 1.85 | **Thorn Shot** (3) — Single 500% ATK (Cast 8.0) |
| 🩵 **Hitomi** | Priest / Support | R | BACK | Neutral / Light | 800 | 130 | N/A | N/A | N/A | **Dewdrop Balm** (2) — Global Ally Heal 320% ATK |
| 💜 **Sumire** | Mage / Combat | SSR | BACK | Magic / Arcane | 960 | 155 | 4.20 | 0.85 | 1.75 | **Violet Mist** (4) — Circle AoE 300% ATK + Slow 30% (6s) |
| 🩷 **Nadeshiko** | Guardian / Combat | SR | FRONT | Pierce* / Heavy | 2150 | 105 | 1.10 | 0.85 | 1.85 | **Pink Warden** (3) — Self-Shield 30% Max HP (10s) |

> \*หมายเหตุ: `T02-01` ปรับเพิ่ม `attack_range` เฉพาะ Nazuna เป็น `1.75` เพื่อให้ยืนตำแหน่ง Middle ได้ยืดหยุ่นขึ้นโดยคง `FRONT` และไม่กระทบ Fighter ทั้ง Class; Attack Type ของ Nadeshiko (`Pierce`) และ Rarity ของ Nazuna (`R`) ยังอยู่ในสถานะ Candidate

---

## 🏆 8. ระบบ Competitive AI และโหมด PvP

> **Same Character, Same Combat Rules, Different Decision Logic.**

- ฝั่งศัตรูในโหมด PvP / `COMPETITIVE` ใช้ Character Data ชุดเดียวกับ Playable Character (รองรับทั้ง Original และ Custom Character)
- มี **Shared Cost Gauge (10 Blocks)** และ **3-Card EX Hand** แยกจากฝั่งผู้เล่นโดยสิ้นเชิง ใช้กฎ Dynamic Cost Recovery ตาม Combat Unit ที่ยังมีชีวิตเหมือนกัน
- `CompetitiveAIController` สะสม Cost จนเพียงพอ ตรวจสอบเป้าหมายที่ถูกต้อง และรันผ่าน `SkillEngine` เดียวกันกับผู้เล่น (ไม่ใช้ Individual Cooldown และไม่มีเงื่อนไขโกงผู้เล่น)
- จำกัดจำนวน Enemy Squad ปกติ / Competitive AI ไว้ที่สูงสุด `6` ช่อง แยกขาดจากระบบ PvE Enemy Set ที่ไม่จำกัดจำนวนศัตรู

---

## 🛠️ 9. สถาปัตยกรรม PvE Encounter และ Development Tools

### 🔗 9.1 Shared Architecture Data Flow

```text
Enemy Registry (T02-10)
  → Enemy Set Library (T02-11)
    → Stage & Wave Configuration (T02-12)
      → PvE Encounter Controller (T02-12)
        → Shared Combat Runtime (BattleManager / CombatUnit / DamageCalculator)
```

### 🧰 9.2 เครื่องมือที่พร้อมใช้งานบน `develop-2D`

| Task ID | เครื่องมือ | ที่เก็บข้อมูล (JSON v1) | ความสามารถหลัก |
|---|---|---|---|
| `T02-06` | Enemy Party Preset System | `user://enemy_presets/` | บันทึก/โหลด/Overwrite/Duplicate/Rename/Delete ทีมศัตรูแบบอ้างอิง `Character ID` + Override เฉพาะจุด |
| `T02-08` | Playable Character Editor | `user://character_configs/` | Original เป็น Read-Only, Duplicate เป็น Custom, แชร์ Asset จาก Base Character, Import/Export JSON, ใช้ร่วมกับ Player/Enemy/Preset |
| `T02-10` | Enemy Editor & Registry | `user://enemy_configs/` | Enemy Tier (`● Small / ◉ Medium / ♛ Boss`), ปรับ Visual Scale & Collision Radius แยกจาก Tier, Initial Enemies (`Green Slime`, `Blue Slime`, `Orc`, `Giant Slime`) |
| `T02-11` | Enemy Set Library | `user://enemy_sets/` | อ้างอิง `Enemy ID` (อัปเดตตาม Stat ล่าสุดอัตโนมัติ), 6 Spawn Formations (`Clustered / Linear / Spread / Center / Random / Manual`), Live 2D Preview, Built-in 3 ชุด (`Slime Swarm 15`, `Mixed Encounter 10`, `Giant Slime Guard 7`), รองรับ 30+ ศัตรู |
| `T02-12` | Stage & Wave Editor + PvE Runtime | `user://stage_configs/` | Sequential Multi-Wave, Carry Over Rules (`HP / Cost / Dead Revival / Buff-Debuff / Transition Delay`), `Test Selected Wave`, Export Individual Stage & Complete Stage Bundle (พร้อม Conflict Guard), Battle Debug Toggles (`Show Spawns / Show Collision / Enemy Stats`) |

### 🌊 9.3 Initial Test Stage — Slime Invasion (`test_slime_invasion_01`)

| Wave | ชื่อ Wave | Enemy Set | องค์ประกอบศัตรู | รวม |
|---:|---|---|---|---:|
| 1 | Slime Swarm | `set_slime_swarm` | Green Slime ×10 (`●`), Blue Slime ×5 (`●`) | 15 |
| 2 | Mixed Encounter | `set_mixed_encounter` | Green Slime ×8 (`●`), Orc ×2 (`◉`) | 10 |
| 3 | Giant Slime Guard | `set_giant_slime_guard` | Giant Slime ×1 (`♛`), Green Slime ×6 (`●`) | 7 |

**Experimental Carry Over Defaults:** `HP Carry Over = ON`, `Cost Carry Over = ON`, `Dead Character Revival = OFF`, `Buff / Debuff Carry Over = ON` (คงระยะเวลาที่เหลือจริง ไม่ต่ออายุอัตโนมัติ), `Wave Transition Delay = 1.5s`

---

## 🧪 10. ระบบทดลองที่แยก Branch ไว้ (ยังไม่รวมเข้า Core)

- **T02-09 — Normal Attack Pattern Experiment** (`experiment/normal-attack-pattern`, commit `56419fe`):
  - แยกทดลองรูปแบบการโจมตีปกติ 4 แบบ: `Single`, `Arc`, `Line`, `Splash` แบบ Spatial Hit Detection โดยตัด `Max Targets` ออกทั้งหมด (ศัตรูทุกตัวในพื้นที่ได้รับดาเมจ)
  - มี `AttackPatternDebugOverlay` (`Show Attack Pattern`) และแผง Live Metrics (FPS, Clear Time, Avg Targets Hit, Per-Character DPS, Hit Log)
  - **แผนถัดไป (รอการอนุมัติ):** Merge `develop-2D → experiment/normal-attack-pattern` เพื่อนำเครื่องมือ `T02-10` – `T02-12` และด่าน `Slime Invasion` 3 Waves ไปใช้ประเมินผล Normal Attack Pattern ก่อนตัดสินใจว่าจะ Merge กลับเข้า `develop-2D` หรือไม่

---

## ✅ 11. หลักฐานการทดสอบและประเด็นเปิด

### 🧪 11.1 Evidence — ผลการทดสอบอัตโนมัติบน Godot 4.7.1

- ชุดทดสอบรวม [combat_smoke_test.gd](file:///d:/Projects/PRQ_Project/git-prq-project/tests/combat_smoke_test.gd) บน `develop-2D` (`2522c5a`) ผ่านครบ **210 / 210 รายการ (0 Error / 0 Warning)**
- ครอบคลุม 2D Battlefield, Universal AI, EX Skill Pipeline/Scene, Audio/BGM, PvP Competitive AI, Enemy Presets (`T02-06`), Character Editor (`T02-08`), Enemy Editor (`T02-10`), Enemy Set 30 ศัตรู (`T02-11` — จำลอง 20 ticks ใช้เวลา `23.21 ms` หรือ ~`1.16 ms/tick`), และ Stage `Slime Invasion` ครบ 3 Waves + Carry Over + Stage Bundle (`T02-12`)

### ❓ 11.2 Open Points (ประเด็นที่ยังไม่ล็อกเป็น Canon)

- การตัดสินใจอนุมัติหรือปรับจูน **Normal Attack Pattern (`T02-09`)** หลังทดสอบกับ `Slime Invasion` 3 Waves
- ค่า `attack_range` ถาวรของ **Nazuna** (`T02-01`), Attack Type ถาวรของ **Nadeshiko**, และ Rarity ของ **Nazuna**
- การออกแบบและเปิดใช้งาน Stats ที่ยังไม่เข้าสูตรคำนวณ (`DEF`, `Critical`, `Lifesteal`) รวมถึงระบบ Basic / Enhanced / Sub Skill ของแต่ละตัวละคร
- ความสมดุลของ Stage Carry Over Rules และอัตรา Cost Regen (`0.14 / Combat Unit`) ในโหมด PvE หลาย Wave เทียบกับ PvP

---

## 🕘 Version History

- **v1.0 — 22/12/2026:** สร้าง Working Document ของระบบต่อสู้ PRQ (2D v1.1 — Test Round 02) ตาม ProTae Document Standard v1.3.3 ครอบคลุม Combat Runtime, Wildflowers Data, Competitive AI, Core Dev Tools (`T02-06`, `T02-08`, `T02-10`, `T02-11`, `T02-12`) และสถานะของ Experimental Branch (`T02-09`)
