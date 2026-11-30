# Story graph

```mermaid
flowchart LR
  subgraph ch1 ["Chapter 1: Breakout"]
    beat_01_cell["START: The Cell"]
    beat_02_open_door["The Open Door"]
    beat_03_corridor["The Corridor"]
    beat_04_yard["The Yard"]
  end
  result_fail_vent(["FAIL: Laser Show"]):::fail
  result_fail_window(["FAIL: Third Floor"]):::fail
  result_fail_laundry(["FAIL: Laundry Day"]):::fail
  result_fail_warden(["FAIL: The Warden"]):::fail
  result_ending_motorcycle{{"ENDING: Through the Fence"}}:::ending
  result_ending_climb{{"ENDING: Over the Wire"}}:::ending
  result_fail_climb(["FAIL: Stuck"]):::fail
  result_fail_slam(["FAIL: Brute Force"]):::fail
  beat_01_cell -->|"Use the crowbar on the vent"| result_fail_vent
  beat_01_cell -->|"Use the crowbar on the window"| result_fail_window
  beat_01_cell -->|"Use the crowbar on the door"| beat_02_open_door
  beat_02_open_door -->|"Take them with you · sets cellmate=with"| beat_03_corridor
  beat_02_open_door -->|"Leave them behind · sets cellmate=left"| beat_03_corridor
  beat_03_corridor -->|"Door 1 (left)"| result_fail_laundry
  beat_03_corridor -->|"Door 2 (middle)"| result_fail_warden
  beat_03_corridor -->|"Door 3 (right)"| beat_04_yard
  beat_04_yard -.->|"Take the motorcycle · if flag('cellmate') == 'with'"| result_ending_motorcycle
  beat_04_yard -->|"Take the motorcycle · otherwise"| result_ending_motorcycle
  beat_04_yard -.->|"Climb the fence · if flag('cellmate') == 'with'"| result_ending_climb
  beat_04_yard -->|"Climb the fence · otherwise"| result_fail_climb
  beat_04_yard -.->|"Slam into the fence as hard as you can · if flag('cellmate') == 'with'"| result_fail_slam
  beat_04_yard -->|"Slam into the fence as hard as you can · otherwise"| result_fail_slam
  classDef fail fill:#f6c6c2,stroke:#b3261e,color:#3b0b08
  classDef ending fill:#c5ecc9,stroke:#1e7b34,color:#0b2e14
```
