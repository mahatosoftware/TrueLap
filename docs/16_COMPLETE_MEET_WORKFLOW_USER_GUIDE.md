# TrueLap – Complete Meet Workflow & User Guide

## 1. Overview: How TrueLap Works

TrueLap is a trackside athletics meet management and precision timing platform. It connects **Meet Organizers**, **Starters**, **Photo-Finish Operators**, **Field Judges**, **Chief Judges (Reviewers)**, and **Public Scoreboards** into a single guided workflow—eliminating manual race-by-race setup and preventing unapproved results from being published.

### Core Competition Hierarchy

```
Athlete Meet (Tournament)
 └── Track & Venue Configuration (400m / 200m / Custom, Lanes, Field Areas)
      └── Race Categories (e.g., Boys Under 16, Girls Under 18, Men Open)
           └── Events (100m Sprint, 4×100m Relay, Long Jump, etc.)
                └── Rounds (Preliminary Heats → Semi-Finals → Final)
                     └── Heats (Auto-seeded with Lane Assignments)
                          └── Timing & Results (Starter + Photo Finish / Manual / Field Attempts)
                               └── Chief Judge Review & Audit Trail
                                    └── Winner Announcement, Scoreboard, Certificates & Medal Tally
```

### End-to-End Workflow Diagram

```mermaid
flowchart LR
    A["1. Meet Setup Wizard"] --> B["2. Auto-Generate Heats & Lanes"]
    B --> C["3. Conduct Race (Call, Lock Lanes, Start)"]
    C --> D["4. Capture Results (Photo Finish / Manual / Field)"]
    D --> E["5. Submit for Review (Awaiting Review)"]
    E --> F{"Chief Judge Decision"}
    F -- "Request Correction" --> D
    F -- "Approve Results" --> G{"More Heats in Round?"}
    G -- "Yes" --> C
    G -- "All Heats Approved" --> H["6. Auto-Qualify Finalists (Q + q)"]
    H --> C
    F -- "Final Approved" --> I["7. Announce Winners & Medal Tally"]
```

---

## 2. How to Use TrueLap: Step-by-Step Guide

### Step 1: Create a Meet (Guided Setup Wizard)

Open the **Tournaments / Meets** tab and tap **New Tournament** (`+` in the top bar) to launch the **Meet Setup Wizard** (`TournamentSetupWizardScreen`):

1. **Details**: Enter the Meet Name (e.g., *Annual Sports Meet 2027*), Venue, Competition Type (*School Meet*, *District*, *State*, *Club*, *Open*), Date Range, Organizer Name, Description, 6-digit Session PIN, and optionally link or create an **Organization**.
2. **Track & Venue**: Choose the track standard (`400m`, `200m`, or `Custom`), number of lanes (`4`, `6`, `8`, or `10`), **Max Athletes per Heat**, **Staggered Start** support, and available **Field Event Areas** (*Long Jump Pit A*, *High Jump Mat*, *Throwing Circle*, *Javelin Runway*).
3. **Categories**: Tap quick presets (e.g., *Boys Under 16*, *Girls Under 16*, *Men Open*) or type custom categories and tap **Add**.
4. **Events**: Select a category, browse the **Athletics Event Catalogue** grouped by *Sprint*, *Middle Distance*, *Long Distance*, *Relay*, and *Field Events*, and tap chips to add events—or enter a custom event and distance.
5. **Athletes**: Add athletes individually (Name, Bib, Team, Seed Time, Category) or tap **CSV Template / Import** to bulk-import athletes with `Bib,Name,Team,Gender,Category,SeedTime`.
6. **Format & Qualification**: Choose how finalists qualify:
   - **Top N per heat + Fastest N overall (`Q + q`)**
   - **Top N from each heat (`Q`)**
   - **Fastest N overall across heats (`q`)**
   - **Direct Final** (no heats)
   - **Organizer-Selected Finalists**
   - Choose **Serpentine Seeding** (balances fast/slow seeds across heats) or **Team Separated** (avoids teammates in the same heat).
7. **Schedule & Heats Preview**: Inspect the auto-generated heats and lane assignments, then tap **Create & Open Race Control**.

> **Automatic Heat Balancing Example**: 22 athletes on an 8-lane track are automatically split into 3 balanced heats (7, 7, and 8 athletes) with World Athletics preferred center lanes (`4, 5, 3, 6, 2, 7, 1, 8`) and zero duplicate athlete assignments.

---

### Step 2: Pair Trackside Devices (Optional for Multi-Device Timing)

1. Open **Device Hub** from the navigation drawer (or tablet rail).
2. On the **Starter** and **Photo Finish** phones/tablets, scan the Meet QR code or enter the **Tournament ID + 6-digit Session PIN**.
3. Assign each device its role (*Starter*, *Finish Line Camera*, *Chief Judge*, *Scoreboard*).

---

### Step 3: Conduct a Race (Race Conducting Dashboard)

In **Race Control**, tap the **Simplified Race Conducting** icon (checkered flag in the top bar) to open `RaceConductingDashboard`.

For the active race/heat, officials see the Event, Category, Heat number, Status badge, **Pre-Start Readiness Checks**, **Ordered Race Programme Queue (`R001`, `R002`...)**, **Athlete Rest Warnings**, Assigned Lanes, Next Scheduled Race, and Registered Devices:

1. **Pre-Start Readiness Validation**: Automatically verifies Athletes Assigned, Lane Assignments, Concurrency Lock, Previous Round Approval, and Connected Devices before enabling **Start Race**.
2. **Call Athletes**: Marks the heat as `Called` for marshalling.
3. **Confirm Lanes**: Opens the **Lane & Heat Editor**:
   - Reassign an athlete's lane (automatically swaps if occupied—no duplicate lanes allowed).
   - Move an athlete to another heat in the same round or withdraw/replace before lock.
   - **Lock Heat** to prevent accidental changes once confirmed.
4. **Start Race**: Opens the **Starter Console** (`StarterScreen`):
   - Tap **Set Race** in the Starter screen to choose any race/heat; Starter immediately broadcasts the selection to **Photo Finish** so the Finish Line device switches to that exact race & heat automatically.
   - Run *On Your Marks → Set → Start Gun* (broadcasts `T0` across devices) or *False Start / Recall*.
5. **Capture / Record Results**:
   - **Photo Finish**: Opens `FinishLineWorkspaceScreen` to review live/recorded video, mark torso crossings, and adjudicate.
   - **Track & Relay Events**: Enter finish times in seconds, mark `DNS`, `DNF`, or `DQ`, add remarks, and tap **Submit for Review**.
   - **Distance Field Events** (*Long Jump, Triple Jump, Shot Put, Discus, Javelin*): Enter attempt marks in meters (`X` for foul, `-` for pass); ranked by best mark and second-best tie-break.
   - **Vertical Field Events** (*High Jump, Pole Vault*): Dedicated **Height Progression Console** with bar heights (`O` cleared, `X` miss, `-` pass), automatic elimination after 3 consecutive misses, and countback ranking.
6. **Proceed to Next Race**: Tap **Proceed to Next Race** or tap any item in the **Race Programme Queue** to jump to the next scheduled race.

---

### Step 4: Chief Judge / Reviewer Approval

Once results are submitted, the heat enters **Awaiting Review**. Unapproved results **cannot** be announced as official winners.

1. Open the **Chief Judge Review Queue** (clipboard-check icon in Race Control's top bar).
2. Filter by **Awaiting Review**, **Correction Requested**, or **Approved**.
3. Inspect the athlete list, lanes, recorded times/marks, and the **Audit Trail** (every submission, lane edit, correction, and DQ is logged with actor, timestamp, and reason).
4. Choose an action:
   - **Disqualify (DQ)**: Tap the gavel icon on an athlete and enter the rule/reason.
   - **Request Correction**: Enter a reason (plus optional original and expected/revised value) to send the heat back to the official for resubmission.
   - **Approve Results**: Confirms the official ranking, marks the heat `Approved`, and—if all heats in a preliminary round are approved—automatically generates the **Final** heat with qualified athletes (`Q` and `q`).

---

### Step 5: Announce Winners, Scoreboard & Certificates

1. Open **Results & Winners** (trophy icon in the Results tab's top bar).
2. View the **Meet Progress** bar (Total Events, Athletes, Races, Completed, Awaiting Review, Approved, Announced).
3. On any **Approved** event/final, tap **ANNOUNCE WINNERS** to publish the official Gold, Silver, and Bronze podium.
4. From the announced result card, organizers can:
   - Open **Scoreboard TV** for live venue display.
   - Generate **PDF Certificates**.
   - **Share** formatted podium results.
   - View the live **Organization / Team Medal Tally** (Gold, Silver, Bronze, and Meet Points).

---

## 3. Roles & Permissions

| Role | Create Meet / Events / Heats | Conduct Races / Lanes | Record Results | Review / Request Correction / Approve / DQ | Announce Winners & Publish |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Owner / Administrator** | Yes | Yes | Yes | Yes | Yes |
| **Race Manager / Official** | Yes (assigned) | Yes | Yes | Submit only | No |
| **Starter Operator** | No | Start Race & Set Race | Start events (`T0`) | No | No |
| **Finish-Line Operator** | No | No | Photo Finish & Times | No | No |
| **Chief Judge (Reviewer)** | No | Inspect | No | Yes | No |
| **Viewer** | No | No | No | No | View published only |

---

## 4. Race Status Lifecycle

| Status | Meaning |
| :--- | :--- |
| **Draft** | Event/heat created, not yet ready for trackside call |
| **Ready** | Scheduled with lanes/competitors assigned |
| **Called** | Athletes marshalled to the start / field area |
| **In Progress** | Start gun fired (`T0` locked) or field attempts underway |
| **Completed** | Race finished on track/field |
| **Awaiting Review** | Official submitted results; waiting for Chief Judge |
| **Correction Requested** | Reviewer returned results with reason for official fix |
| **Approved** | Chief Judge signed off official rankings |
| **Announced** | Organizer published official winners & podium |
