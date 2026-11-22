# TrueLap — Hardware Integration Contracts & Protocols

TrueLap interfaces with external timing hardware via a modular Hardware Abstraction Layer (HAL). This document specifies the communication protocols, packet structures, BLE GATT services, and hardware simulator modes.

---

## 1. Hardware Abstraction Layer (HAL) Architecture

```mermaid
flowchart TD
    subgraph Flutter Application Layer
        TE[Timing Engine]
        SC[Starter Console]
    end

    subgraph Hardware Abstraction Layer (HAL)
        HAL_START[StartTrigger HAL Interface]
        HAL_FINISH[FinishSensor HAL Interface]
        HAL_DISP[DisplayBoard HAL Interface]
    end

    subgraph Physical & Simulated Adapters
        AD_SIM[Software Hardware Simulator]
        AD_BLE[BLE 5.0 GATT Adapter]
        AD_ESP[ESP32 Serial / TCP Gateway]
        AD_IR[Infrared Photocell Gate Adapter]
        AD_RFID[RFID Mat Antenna Adapter]
    end

    SC --> HAL_START
    TE --> HAL_FINISH
    TE --> HAL_DISP

    HAL_START --> AD_SIM
    HAL_START --> AD_BLE
    HAL_START --> AD_ESP

    HAL_FINISH --> AD_SIM
    HAL_FINISH --> AD_IR
    HAL_FINISH --> AD_RFID
    HAL_FINISH --> AD_ESP
```

---

## 2. BLE 5.0 GATT Service Specification

TrueLap devices advertise and scan for a standard TrueLap Timing Service:

* **Service UUID:** `0000TL01-0000-1000-8000-00805F9B34FB`

### Characteristics:

| Characteristic | UUID | Properties | Format / Payload | Description |
|---|---|---|---|---|
| `DEVICE_INFO` | `0000TL02-...` | Read | UTF-8 JSON | Model, firmware version, calibration date, battery % |
| `TIME_SYNC_PORT` | `0000TL03-...` | Write, Notify | 16-byte binary | High-precision microsecond ping-pong exchange |
| `START_TRIGGER` | `0000TL04-...` | Write, Notify | 8-byte uint64 | Emits monotonic start timestamp $T_0$ when gun fires |
| `GATE_BREAK` | `0000TL05-...` | Notify | 12-byte binary | Lane # (uint8) + Break Timestamp (uint64) + Beam ID |
| `STROBE_BUZZER_CMD` | `0000TL06-...` | Write | 4-byte uint32 | Commands ESP32 to sound buzzer (tone, duration_ms) |

---

## 3. ESP32 Timing Controller Serial/UDP Protocol

The ESP32 microcontroller communicates over USB-Serial (`115200 baud, 8N1`) or local Wi-Fi UDP port `8888`.

### Packet Structure:
```
[0xAA 0x55] [MSG_TYPE: 1B] [LEN: 1B] [PAYLOAD: N Bytes] [CRC16: 2B]
```

### Message Types:
* `0x01: CMD_PING` / `0x81: ACK_PONG` (Clock synchronization probe)
* `0x02: CMD_ARM_START` (Arms optical strobe and acoustic horn)
* `0x03: EVT_START_FIRED` (Payload: 64-bit microsecond counter of physical trigger)
* `0x04: EVT_FALSE_START` (Payload: Lane # and millisecond delta before tone)
* `0x05: EVT_IR_BEAM_BROKEN` (Payload: Sensor Channel 1-8, 64-bit timestamp)
* `0x06: CMD_TRIGGER_RECALL` (Payload: 1000Hz dual blast acoustic pattern)

---

## 4. Software Hardware Simulator (`MockHardwareAdapter`)

To enable continuous integration, local testing, and developer demonstrations without physical track equipment, TrueLap provides a verified software simulator:

1. **Configurable Noise & Latency:**
   * Simulated network transit jitter ($\mathcal{N}(4\text{ms}, 1.5\text{ms})$).
   * Simulated sensor trigger noise ($\pm 500\,\mu\text{s}$).
2. **Preset Race Scenarios:**
   * `SCENARIO_CLEAN_SPRINT`: Clean start, staggered lane finishes separated by 0.3s.
   * `SCENARIO_DEAD_HEAT_TIE`: Lane 3 and Lane 4 crossing within $2\text{ms}$, triggering close-finish escalation.
   * `SCENARIO_FALSE_START`: Runner in Lane 2 moves $80\text{ms}$ before gun tone, firing abort alarm.
   * `SCENARIO_DEVICE_OFFLINE`: Drops packets mid-race to test local SQLite outbox buffering.
