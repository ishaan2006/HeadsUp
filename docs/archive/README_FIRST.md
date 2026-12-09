# HeadsUp Orca Swarm Kit — setup in five steps

This kit contains a 4,400+ word **coordinator prompt** plus six tightly scoped worker prompts and the actual HeadsUp v2 research-validated plan. It is designed to run agents in **parallel isolated Orca worktrees** and ask the human for physical hardware steps as needed.

1. **Pick the actual HeadsUp Git repo.** If it already contains source, back up/commit your own work first. Place the contents of this kit into that repository **without replacing existing code**. When files conflict, inspect/merge instead of overwriting. The kit includes the latest plan at `docs/HEADSUP_V2_PLAN.md` and a proposed frozen API at `docs/api.md`.
2. **Open the repository in Orca** (Add Repo / choose local checkout). Start a coordinator agent in its workspace. Configure the Orca CLI from Settings → General and enable **Orchestration** under Settings → Experimental if your installed version offers those switches. `orca status --json` must work in the agent's terminal; the current official docs say to read `orca skills get orchestration --full`.
3. **Paste all of `MASTER_ORCA_COORDINATOR_PROMPT.md`** into the coordinator chat. It instructs Orca to inspect/commit the contract, start tracked parallel agents, review and merge results, and prompt you for hands-on tests.
4. **Answer the coordinator's physical-action requests** when they arise: real iPhone/ARKit proof; ultrasonic wiring and 60-second logs; trusted LAN Safari health; safe padded mock demo. We already know you possess the USB-C cable and power bank, so no need to repeat that information.
5. **Insist on truthful evidence:** code compiled, flashed, real hardware tested and demo validated are different stages. The agent must give a working commit plus a PASS/FAIL/BLOCKED matrix, not just code and a celebratory summary.

## Directory layout

```
MASTER_ORCA_COORDINATOR_PROMPT.md       # paste the ENTIRE file into Orca
README_FIRST.md                         # this document
docs/
  HEADSUP_V2_PLAN.md                   # authoritative design, 501-line source
  api.md                               # starting contract for coordinator to freeze
  agents/W_IOS_CORE.md                 # iOS LiDAR + alerts
  agents/W_BACKEND.md                  # Flask + YOLO
  agents/W_BELT.md                     # Uno + sonar/buzzer/button
  agents/W_QA.md                       # independent test and claim audit
  agents/W_IOS_QUERY.md                # snapshot→backend integration, second wave
  agents/W_BLE_OPTIONAL.md             # only optional stretch if MVP passes
```

Orca docs verified when kit was written (Nov 14, 2026):
- https://github.com/stablyai/orca
- https://github.com/stablyai/orca/blob/main/docs/site/content/docs/cli/orchestration.mdx
- https://github.com/stablyai/orca/blob/main/skill-guides/orchestration.md

## Safety and expectations

Agents can't attach sensors or make real iPhone LiDAR data appear without a device. The coordinator must ask you for exact hardware actions and keep building independent pieces while waiting. Only ONE ultrasonic sensor is needed; **no electronics purchase required for the planned proof-of-concept**. It is an assistive-research prototype, not validated mobility navigation or stair safety equipment.
