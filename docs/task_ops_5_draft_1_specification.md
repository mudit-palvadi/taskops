# Task Ops 5 — Event Flow & System Architecture (Draft 1)

> **Historical input.** This draft is superseded by `PRD.md` for product behaviour and numbers, and
> by `ARCHITECTURE.md` for system structure. It is kept for provenance only; do not implement from
> this file.

## 1. Overview & Core Concept

**Task Ops 5** transforms the traditional campus treasure hunt into an interactive, app-driven strategy game inspired by *Among Us*. Teams navigate a hexagonally partitioned campus map, solving riddles, completing physical and digital tasks, opening lootboxes, and deploying sabotages.

## 2. Interactive Campus Map & Exploration Mechanics

### 2.1 Hexagonal Zone Grid

* **Hexagonal Partitioning:** The campus map is divided into dynamic hexagonal zones.

* **Proximity Unlocks:** Entering a hex zone uncovers riddles for adjacent zones within a designated radius and reveals local lootbox coordinates.

* **Task Location Concealment:** The map displays riddles and zone targets, but never the precise physical task node until unlocked.

* **Flag Markers:** Upon successful completion of a task, a permanent flag marker is pinned at that coordinate on the team's map.

### 2.2 Digital Mini-Game Gates

* Before accessing certain task riddles or opening lootboxes, teams may encounter random digital gates requiring in-app completion:

  * **Code Debugging:** Fix synthetic syntax errors or logic bugs.

  * **Wire Routing:** Reconnect color-coded circuits under time pressure.

  * **Terminal Commands:** Input appropriate CLI commands to bypass security gates.

### 2.3 Dynamic Hex Rotations

* Every 20 minutes, the app initiates scheduled **"Zone Blackouts."**

* Specific hex zones temporarily lock for system maintenance, forcing continuous tactical movement across campus and preventing camping in high-density task clusters.

## 3. Lootbox System & Augmented Reality (AR) Integrations

### 3.1 Lootbox Interaction

* **Proximity Detection:** Arriving near a lootbox triggers an in-app mini-task to unlock it.

* **State Persistence:** Lootboxes maintain a global state; if a box has already been claimed by another team, newly arriving teams will see an "Already Looted" status.

* **Reward Distribution Probabilities:**

  * **Energy (High Chance):** Currency used in the in-app shop.

  * **Points (Very Low Chance):** Direct addition to the team's overall score.

  * **Imposter Power (Low Chance):** Gated until **20 minutes** into the event.

### 3.2 Augmented Reality (AR) Fallback Mode

* All tasks are strictly located outdoors or on the ground floor of academic buildings.

* If GPS accuracy drops below acceptable thresholds or suffers from drift, teams can switch to an **AR Camera View** to visually detect and scan the virtual 3D lootbox model in real time.

## 4. Imposter Operations & Sabotage Mechanics

### 4.1 Imposter Allocation

* **Lootbox Drop:** Earned via lootbox drops after the initial 20-minute mark.

* **Admin/Volunteer Manual Overrides:** Admins and volunteers can assign Imposter status directly to specific teams via the admin dashboard.

* **Single-Use Reversion:** Once an Imposter team executes a sabotage, they immediately revert to a normal team.

### 4.2 Sabotage Types

#### A. Zone Lockout

* **Effect:** Locks a targeted cluster of hex zones.

* **Impact:** Immediately **cancels any ongoing physical task** inside those zones and blocks new check-ins for the duration of the lockout.

#### B. Reactor Meltdown

* **Trigger:** Initiates an 8-minute emergency countdown across the entire campus network.

* **Resolution Requirement:** At least **two different non-imposter teams** must physically travel to designated fix sites to resolve the meltdown.

* **Escalation Penalty:** Penalty increases by $5\%$ every 2 minutes unresolved:

  * 0–2 minutes: $10\%$ point drop

  * 2–4 minutes: $15\%$ point drop

  * 4–6 minutes: $20\%$ point drop

  * 6–8 minutes: $25\%$ point drop

* **Consequences:**

  * **Failure (Timer Expires):** Every non-imposter team loses the final penalty percentage of their total points. The sum of all deducted points is awarded directly to the Imposter team.

  * **Successful Resolution:** The two teams that clear the meltdown steal $50\%$ of the points the Imposter team would have received upon a successful meltdown.

## 5. Time-Based Dynamics & Scoring System

### 5.1 Decaying Task Multipliers

Each physical task award is split into base points and performance points:

$$
\text{Total Task Score} = (\text{Base Points} \times \text{Decay Multiplier}) + \text{Volunteer Points}
$$

* **Decay Rate:** Base points decay by $10\%$ every 5 minutes after a riddle is revealed/unlocked.

* **Floor Cap:** Multiplier decays down to a minimum cap of $50\%$ ($0.5\times$).

### 5.2 Final Rush Fever (Last 30 Minutes)

* **Leaderboard Masking:** The top 3 leaderboard positions are hidden to maximize suspense.

* **Scoring Boost:** All remaining tasks gain a $1.5\times$ point multiplier.

* **Lootbox Surge:** Energy drop rates from all remaining lootboxes double.

## 6. In-App Economy & Resource Shop

Teams accumulate **Energy** through task completion and lootboxes to purchase items:

| Item | Purchase Limit | Description | 
| ----- | ----- | ----- | 
| **Sabotage Shield** | **1 per team** | Protects the team from targeted individual sabotages or zone lockout impacts. | 
| **Radar Scans** | Multiple | Briefly reveals team density or movement signatures across adjacent hex zones. | 
| **Riddle Hints** | Multiple | Unlocks extra textual clues for difficult task riddles (Very High Energy Cost). | 

## 7. Admin & Volunteer Infrastructure

### 7.1 Team QR Authentication

* Each team possesses a unique, dynamic **Team QR Code** within their app interface used for all physical volunteer interactions.

### 7.2 Scoped Volunteer Dashboard

* **Role-Based Access Control:** Volunteers log in with dedicated credentials tied strictly to their assigned station.

* **Task Confidentiality:** Volunteers cannot view riddles, locations, or data for tasks other than their assigned station.

* **Score Input Interface:** Volunteers scan a team's QR code upon arrival and task completion to record execution time, quality, and award performance points.

## 8. Summary of Game Pacing

```
[00:00] ─── Event Start: Hex grid unlocked. First riddles & lootboxes active.
[00:20] ─── Imposter Power unlocked in lootbox pool. Hex rotations begin every 20m.
[00:XX] ─── Random Sabotages (Zone Lockouts / Escalating Reactor Meltdowns).
[LAST 30M] ─ Final Rush Fever: Top 3 masked, 1.5x Task Points, 2x Energy Drops.
[END] ───── Live calculations complete. Winner announced.

```