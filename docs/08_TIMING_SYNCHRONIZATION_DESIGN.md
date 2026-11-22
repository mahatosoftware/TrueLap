# TrueLap — Timing Synchronization Design & Mathematical Formulation

Precise sports timing requires synchronization between spatially separated devices (Starter at the 100m line, Camera and Timekeepers at the finish line). This document defines the mathematical models, synchronization protocols, outlier filtering, drift tracking, and confidence interval overlapping criteria used across all TrueLap devices.

---

## 1. Monotonic vs Wall-Clock References

TrueLap strictly differentiates between **monotonic elapsed time** and **wall-clock timestamp**:

1. **System Monotonic Clock (`CLOCK_MONOTONIC_RAW` / `Stopwatch.elapsedMicroseconds`):**
   * Monotonically non-decreasing counter driven by hardware CPU oscillator.
   * Completely immune to NTP jumps, leap seconds, manual daylight savings adjustments, or user time changes.
   * Used for all elapsed race durations, delta measurements, and frame intervals.
2. **Wall-Clock UTC (`DateTime.now().toUtc()`):**
   * Used solely for human auditability, chronological logging, and database indexing.
   * Never used directly to subtract start time from finish time.

---

## 2. Synchronization Protocol (Enhanced PTP / Cristian's Algorithm)

When devices join a race session, the Controller (or designated hardware master) acts as the **Timing Master**. The client device acts as the **Timing Slave**.

```
Master (Controller)                    Slave (Camera / Starter)
        |                                       |
        |          Sync Request (T1)            |
        |<--------------------------------------|   Slave records monotonic T1
        |                                       |
        |--- Sync Response (T1, T2, T3) ------->|   Master records receipt T2
        |                                       |   Master sends reply at T3
        |                                       |   Slave records receipt T4
```

### Mathematical Formulations

1. **Round-Trip Time (RTT):**
   $$\text{RTT} = (T_4 - T_1) - (T_3 - T_2)$$

2. **Estimated Clock Offset ($\theta$):**
   The time offset of the slave relative to the master clock:
   $$\theta = \frac{(T_2 - T_1) + (T_3 - T_4)}{2}$$

3. **Maximum Synchronization Uncertainty ($\epsilon$):**
   Assuming symmetric network transit delays:
   $$\epsilon = \frac{\text{RTT}}{2}$$

4. **Drift Estimation ($\rho$):**
   Over periodic synchronization probes at intervals $\Delta T$:
   $$\rho = \frac{\theta_{k} - \theta_{k-1}}{\Delta T}$$

---

## 3. Outlier Filtering & Statistical Convergence

Wi-Fi jitter and packet retransmissions introduce non-deterministic asymmetric delays. TrueLap applies a **Sliding Window Robust Filter**:

1. Run an initial burst of $N = 12$ synchronization round-trips.
2. Compute $\text{RTT}_i$ for each sample $i \in \{1, \dots, N\}$.
3. Calculate the median RTT: $\text{RTT}_{\text{med}} = \text{median}(\{\text{RTT}_i\})$.
4. Discard any sample where $\text{RTT}_i > 1.5 \times \text{RTT}_{\text{med}}$ (filtering out channel congestion).
5. From the remaining subset $K \subseteq \{1, \dots, N\}$, compute the weighted average offset:
   $$\theta^* = \frac{\sum_{i \in K} \frac{\theta_i}{\text{RTT}_i}}{\sum_{i \in K} \frac{1}{\text{RTT}_i}}$$
6. The guaranteed bounded uncertainty for the session:
   $$\epsilon^* = \min_{i \in K} \left( \frac{\text{RTT}_i}{2} \right) + |\rho| \cdot t_{\text{elapsed}}$$

---

## 4. Close-Finish Overlap Detection

Let Runner $A$ and Runner $B$ have recorded elapsed finish times $t_A$ and $t_B$ with combined timing uncertainty intervals:
$$I_A = [t_A - \epsilon_A, \, t_A + \epsilon_A]$$
$$I_B = [t_B - \epsilon_B, \, t_B + \epsilon_B]$$

### Decision Rules:

1. **Unambiguous Separation:**
   $$|t_A - t_B| > (\epsilon_A + \epsilon_B) \implies \text{Results validated automatically. Provisional rankings declared.}$$

2. **Ambiguous Close Finish (Uncertainty Overlap):**
   $$|t_A - t_B| \le (\epsilon_A + \epsilon_B) \implies I_A \cap I_B \neq \emptyset$$
   * System flags **"CLOSE FINISH — CONFIDENCE OVERLAP DETECTED"**.
   * Automatic rank assignment between $A$ and $B$ is **strictly locked**.
   * The race status is routed to `EVIDENCE_REVIEW`.
   * Photo-finish frames and high-speed video are presented to the Finish Judge for manual torso hairline alignment.
