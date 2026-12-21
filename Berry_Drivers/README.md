# 🍇 Berry Drivers

All drivers are under active development and may change frequently.

---

## Included Drivers

### ADS1115Data.be
- 16-bit ADC driver for `ADS1115`
- Allows customisable voltage and current measurements
- Uses Tasmota's built in APIs / Drivers
- Intended for IoTextra Analog

---

### ADS7828.be
- 8-channel ADC driver for `ADS7828`
- Intended for IoTextra Analog 3

---

### TCA9534.be
- I/O expander driver for `TCA9534 / TCA9534A`
- Customisable Input or Output Channels
- User selectable communication method: `I2C` or `GPIO`
- Intended for IoTextra Digital I/O modules

---

### Relay.be
- Hybrid driver for IoTextra Relay (not Relay2)
- 4 SPST relays on HOST AP0–AP3 via Tasmota Relays (`set_power`)
- 4 latching relays via `TCA9534A` I2C H-bridge pin-pairs (CONFIG always all-output)
- nSLEEP on HOST AP5 via direct Berry `gpio.digital_write` (default GPIO5 is for IoTsmart ESP32-S3 only; set `NSLEEP_GPIO` for your platform — see `Documentation/Setup.md`)
- Software state mirror for latching outputs (no I2C readback)
- Do **not** use `TCA9534.be` on this board

---

### Octal3.be
- Hybrid driver for IoTextra Octal3
- 4 latching relay outputs via `TCA9534` I2C H-bridge pin-pairs (CONFIG always all-output)
- 4 host MCU GPIO inputs via Tasmota template Switches (not on the TCA)
- Optional nSLEEP via direct Berry `gpio.digital_write` (default GPIO5 is for IoTsmart ESP32-S3 only; set `NSLEEP_GPIO` for your platform — see `Documentation/Setup.md`); software state mirror (no I2C readback)
- Configurable logical channel map (default CH1–4 out / CH5–8 in)

---

### ISO1211.be
- Sampled-mode digital input driver for `ISO1211` channels
- Pulses FGND (TLP188) per measurement with `t_settle = 25 ms`, non-blocking
- FGND switching is **GPIO only** (Tasmota relay via `set_power`)
- De-asserts all FGND relays at startup as a safety requirement
- OUT reading selectable via `OUT_SOURCE`: `i2c` (TCA9534) or `gpio` (Tasmota switch)
- Intended for IoTextra Quadro sampled-mode channels (90V DC, 110V AC, 220V AC)
- Direct-mode channels (12–60V DC) keep using the standard DI driver

---

### MCP3421.be
- Analog driver for `MCP3421` + `TMUX4052` (IoTextra Combo2 rev 3.11)
- CH1–CH4 = AIN0–AIN3, non-blocking timer-driven scan (no `tasmota.delay`)
- Relays and digital outputs CH5–CH8 are **not** handled here — use `TCA9534.be`