# PRQ — Combat Prototype 001 (M01–M03)

Playable Semi-auto Formation RPG Combat Prototype for **Party Re:Quest (PRQ)** built in **Godot 4.7**.

## How to Run
1. Open `project.godot` in **Godot 4.7**.
2. Press **F5** (Play Project) to launch `res://scenes/Main.tscn`.

## Controls
- **Pre-Battle Screen**:
  - Select Stage (`Stage 01` – `Stage 04`) and toggle **Sandbox Mode** (all 5 Wildflowers + visible Enemy Formation) or **Story Mode** (Enemy Formation hidden until battle starts).
  - Click a character in the **Wildflowers Roster**, then click any 3×3 slot (`B1–F3`) to place or swap. Right-click a slot to remove.
  - Click **Hitomi** (Support) to toggle her in/out of the off-field Support slot.
- **Battle Screen**:
  - Click a **Skill Card** (or press `1`, `2`, `3`) to enter EX Skill Targeting mode.
  - **Left-Click** on the battlefield / unit to cast. If the target is invalid or out of range, **Cost is not consumed**.
  - **Right-Click** or **ESC** to cancel targeting.
  - **Left-Click an enemy** (when not aiming a skill) to toggle **Focus Target**.
  - **Space** to Pause/Resume; use the top bar to toggle **Speed ×1 / ×2** or return to **Formation**.

## Implemented Scope (M01 – M03)
- **M01 — Combat Foundation**: 3D Battlefield, Dual 3×3 Formation, Auto Movement + Separation, Normal Attacks, 4×4 Attack/Defense Matrix, HP, Unified Battle Timer, Victory/Defeat & Retry.
- **M02 — Skill Card Foundation**: Shared Cost (10 Max, 5 Initial, 1/3s Regen), 3-Card Hand + Next Card Rotation, All 5 Targeting Types + Visual Range/AoE Indicators, Nazuna (`Shepherd's Arc`), Kanna (`Thorn Shot`), Hitomi (`Dewdrop Balm` off-field Support).
- **M03 — Wildflowers Full Party**: Sumire (`Violet Mist` Circular Magic AoE + 30% Movement Slow), Nadeshiko (`Pink Warden` 30% Max HP Self-Shield + Protective Tank Intercept AI, placeholder Attack Type: `Pierce`), Status Effect & Shield Managers, Stages 01–04.
