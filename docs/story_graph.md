# Story graph

```mermaid
flowchart LR
  subgraph ch1 ["Chapter 1: Breakout"]
    beat_01_cell["START: The Cell"]
    beat_02_corridor["The Corridor"]
  end
  result_fail_vent(["FAIL: Laser Show"]):::fail
  result_fail_window(["FAIL: Third Floor"]):::fail
  result_ending_placeholder{{"ENDING: To Be Continued"}}:::ending
  beat_01_cell -->|"Use the crowbar on the vent"| result_fail_vent
  beat_01_cell -->|"Use the crowbar on the window"| result_fail_window
  beat_01_cell -->|"Use the crowbar on the door"| beat_02_corridor
  beat_02_corridor -->|"Keep going"| result_ending_placeholder
  classDef fail fill:#f6c6c2,stroke:#b3261e,color:#3b0b08
  classDef ending fill:#c5ecc9,stroke:#1e7b34,color:#0b2e14
```
