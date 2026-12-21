#-
MIT License

Copyright (c) 2026 makethingshappy,
              2026 Arshia Keshvari (@TeslaNeuro)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
-#

#- ==================================================================
 - Tasmota MCP3421 + TMUX4052 analog input driver written in Berry
 - For IoTextra Combo2 (rev 3.11): 4 differential analog inputs.
 -
 - The MCP3421 is a SINGLE-channel differential ADC. The four external
 - inputs AIN0..AIN3 are selected by a TMUX4052 multiplexer, so each logical
 - channel is "multiplexer input + the single ADC channel".
 -
 - Multiplexer address pins (MCU outputs, owned exclusively by this driver):
 -   A0 (LSB) = HOST AP2      A1 (MSB) = HOST AP3
 -   AIN0: A1=0 A0=0   AIN1: A1=0 A0=1   AIN2: A1=1 A0=0   AIN3: A1=1 A0=1
 -
 - Acquisition is a non-blocking, timer-driven state machine (modelled on
 - ISO1211.be). json_append() / web_sensor() only publish the last completed
 - scan snapshot; they never start a conversion or switch the multiplexer.
 -
 - Combo2 relays/digital outputs (CH5-CH8) are NOT handled here - use
 - TCA9534.be with IOEXPANDER_PINCONFIG = "0000zzzz".
 - ================================================================== -#

#- =========================================================
 - Author: Arshia Keshvari
 - Role: Independent Developer, Engineer, and Project Author
 - GitHub: @TeslaNeuro
 - MakeThingsHappy.io
 - Last Updated: 2026-12-21
 - ========================================================= -#

#- ========================================
 - MCP3421 / Combo2 Configuration
 - Change these values to match your board
 - ======================================== -#

var MCP3421_ADDRESS   = 0x68     #- MCP3421 I2C address (fixed) -#

#- Multiplexer address pins - physical GPIO numbers of HOST AP2 / AP3.
 - Must stay "User" in the Tasmota template so this driver owns them.
 - Defaults are for IoTsmart ESP32-S3 v1.02; for other hosts look up AP2/AP3
 - in your carrier's host-map.yaml. -#
var MUX_A0_GPIO       = 10       #- HOST AP2 -> TMUX4052 A0 (LSB) -#
var MUX_A1_GPIO       = 11       #- HOST AP3 -> TMUX4052 A1 (MSB) -#
var MUX_SETTLE_MS     = 30       #- wait after switching the multiplexer (tasmota timers tick at ~50 ms) -#

#- Sampling rate in integer SPS: 240 / 60 / 15 / 4. 4 = the 3.75 SPS mode.
 - The rate selects the resolution (single source of truth):
 -   240 -> 12 bit    60 -> 14 bit    15 -> 16 bit    4 -> 18 bit -#
var ADC_SAMPLING_RATE = 4

var ADC_HARDWARE_GAIN = 0.2048   #- Combo2 analog front-end gain (K) -#
var SHUNT_RESISTOR    = 0.249    #- 249 ohm shunt in kOhm -> mA directly (same convention as the ADS drivers) -#

#- Measurement range per channel: index 0 = CH1 (AIN0) ... index 3 = CH4 (AIN3).
 - Combo2 supports unipolar ranges only:
 -   0x01 = 0-0.5 V    0x02 = 0-5 V     0x03 = 0-10 V
 -   0x21 = 0-20 mA    0x22 = 4-20 mA   0x23 = 0-40 mA
 -   0x00 = channel not configured (not acquired, not published)
 - Bipolar codes (0x81, 0x82, 0x83, 0xA1) are rejected. -#
var CHANNEL_RANGES = [
  0x02,  #- CH1 / AIN0 -#
  0x02,  #- CH2 / AIN1 -#
  0x02,  #- CH3 / AIN2 -#
  0x02   #- CH4 / AIN3 -#
]

#- adc_offset per channel, added AFTER the engineering-unit conversion, in the
 - channel's unit (V or mA). -#
var CHANNEL_OFFSETS = [0.0, 0.0, 0.0, 0.0]

import string
import global
import gpio

class MCP3421 : Driver

  var wire              #- nil if the ADC is not available -#
  var i2c_addr
  var rate_cfg          #- entry of RATE_CONFIGS -#
  var mux_a0
  var mux_a1
  var settle_ms
  var hardware_g
  var shunt
  var ranges            #- CHANNEL_RANGES as given (diagnostic reuses them) -#
  var offsets           #- CHANNEL_OFFSETS as given -#
  var channels          #- configured channel state maps -#
  var scan_list         #- channels of the scan in progress, in scan order -#

  var busy              #- true while a scan is running -#
  var gen               #- scan generation; callbacks of older generations are ignored -#
  var state
  var step_gen          #- generation of the callback currently executing, or nil -#
  var scan_idx          #- index into self.channels -#
  var scan_start
  var scan_deadline
  var quiet_until       #- millis value before which no new scan may start, or nil -#
  var conv_start
  var conv_cfg          #- config byte written for the conversion in progress -#
  var conv_pga
  var poll_count
  var have_snapshot     #- true once a first scan has been committed -#
  var log_errors        #- rate-limited error logging -#
  var dbg               #- set to true by the diagnostic script for verbose output -#
  var hold_input        #- diagnostic only: keep the multiplexer on AIN n -#

  static TIMER_ID = "mcp3421"
  static TICK_MARGIN_MS = 50     #- tasmota.set_timer granularity -#

  #- Sampling rate -> resolution, S1:S0 bits, nominal conversion time (rounded
   - up, first ready poll) and worst-case conversion time (rounded up,
   - MCP3421 datasheet minimum conversion rates). -#
  static RATE_CONFIGS = {
    240: {'bits': 12, 's': 0, 'nominal_ms': 5,   'worst_ms': 6},
    60:  {'bits': 14, 's': 1, 'nominal_ms': 17,  'worst_ms': 23},
    15:  {'bits': 16, 's': 2, 'nominal_ms': 67,  'worst_ms': 91},
    4:   {'bits': 18, 's': 3, 'nominal_ms': 267, 'worst_ms': 364}
  }

  #- Unipolar measurement ranges. Format: 0bPCRR (P=polarity, C=current, RR=range). -#
  static RANGE_CONFIGS = {
    0x01: {'type': 'voltage', 'min': 0.0, 'max': 0.5,  'pga': 8},
    0x02: {'type': 'voltage', 'min': 0.0, 'max': 5.0,  'pga': 1},
    0x03: {'type': 'voltage', 'min': 0.0, 'max': 10.0, 'pga': 1},
    0x21: {'type': 'current', 'min': 0.0, 'max': 20.0, 'pga': 1},
    0x22: {'type': 'current', 'min': 4.0, 'max': 20.0, 'pga': 1},
    0x23: {'type': 'current', 'min': 0.0, 'max': 40.0, 'pga': 1}
  }

  def init(i2c_addr, mux_a0, mux_a1, settle_ms, sampling_rate, hardware_gain, shunt, ranges, offsets)
    self.i2c_addr = i2c_addr
    self.mux_a0 = mux_a0
    self.mux_a1 = mux_a1
    self.settle_ms = settle_ms
    self.hardware_g = hardware_gain
    self.shunt = shunt
    self.ranges = ranges
    self.offsets = offsets
    self.channels = []
    self.busy = false
    self.gen = 0
    self.state = "IDLE"
    self.step_gen = nil
    self.scan_idx = 0
    self.quiet_until = nil
    self.have_snapshot = false
    self.log_errors = true
    self.dbg = false
    self.hold_input = nil

    self.rate_cfg = self.RATE_CONFIGS.find(sampling_rate)
    if self.rate_cfg == nil
      print(string.format("MCP3421: invalid ADC_SAMPLING_RATE %s - use 240, 60, 15 or 4. Driver inactive.", str(sampling_rate)))
      return
    end

    #- Build the list of configured channels. -#
    for i : 0 .. size(ranges) - 1
      var code = ranges[i]
      var name = string.format("CH%i", i + 1)
      if code == 0x00
        print(string.format("MCP3421: %s (AIN%i) not configured", name, i))
        continue
      end
      var cfg = self.RANGE_CONFIGS.find(code)
      if cfg == nil
        if (code & 0x80) != 0
          print(string.format("MCP3421: %s range 0x%02X rejected - Combo2 supports unipolar ranges only", name, code))
        else
          print(string.format("MCP3421: %s invalid range code 0x%02X", name, code))
        end
        continue
      end
      if i > 3
        print(string.format("MCP3421: %s ignored - Combo2 has 4 analog inputs", name))
        continue
      end
      self.channels.push({
        "name":   name,
        "input":  i,
        "cfg":    cfg,
        "offset": (offsets != nil && i < size(offsets)) ? offsets[i] : 0.0,
        "value":  nil,
        "error":  false
      })
      print(string.format("MCP3421: %s (AIN%i) %s, range %.1f to %.1f, PGA x%i",
        name, i, cfg['type'], cfg['min'], cfg['max'], cfg['pga']))
    end

    if size(self.channels) == 0
      print("MCP3421: no analog channel configured. Driver inactive.")
      return
    end

    self.wire = tasmota.wire_scan(self.i2c_addr)
    if !self.wire
      print(string.format("MCP3421: not available at 0x%02X - check wiring, or disable a built-in driver that claims it "
        "(I2CScan shows the owner): I2cDriver26 0 (DS1307/DS3231), I2cDriver25 0 (MPU6050), I2cDriver58 0 (MPU_ACCEL)", self.i2c_addr))
      return
    end

    #- Multiplexer address pins: outputs, AIN0 selected. -#
    gpio.pin_mode(self.mux_a0, gpio.OUTPUT)
    gpio.pin_mode(self.mux_a1, gpio.OUTPUT)
    self._select_input(0)

    print(string.format("MCP3421: found at 0x%02X on bus %i, %i bit, %i channel(s), mux A0=GPIO%i A1=GPIO%i, settle %i ms",
      self.i2c_addr, self.wire.bus, self.rate_cfg['bits'], size(self.channels), self.mux_a0, self.mux_a1, self.settle_ms))
  end

  #- ----------------------------------------------------------------
   - Pure helpers (no hardware access) - also used by the tests.
   - ---------------------------------------------------------------- -#

  #- Configuration byte for a one-shot conversion: RDY=1, O/C=0. -#
  static def config_byte(rate_cfg, pga)
    return 0x80 | (rate_cfg['s'] << 2) | (pga == 8 ? 3 : 0)
  end

  #- Bytes in a conversion frame: data bytes + configuration/status byte. -#
  static def frame_len(bits)
    return bits == 18 ? 4 : 3
  end

  #- Decode a complete frame. Returns {"code": signed, "status": byte} or
   - {"error": reason}. Repeated sign bits are checked and discarded. -#
  static def decode_frame(frame, bits)
    if frame == nil || size(frame) != MCP3421.frame_len(bits)
      return {"error": "short read"}
    end
    var status = frame[size(frame) - 1]
    if (status & 0x80) != 0
      return {"error": "not ready"}
    end

    var raw
    if bits == 18
      #- byte0: D17 D17 D17 D17 D17 D17 D17 D16 (upper 6 bits repeat D17) -#
      var rep = frame[0] & 0xFC
      if rep != 0x00 && rep != 0xFC return {"error": "sign bits"} end
      raw = ((frame[0] & 0x03) << 16) | (frame[1] << 8) | frame[2]
    else
      raw = (frame[0] << 8) | frame[1]
      var sign = (raw >> (bits - 1)) & 0x01
      for b : bits .. 15
        if ((raw >> b) & 0x01) != sign return {"error": "sign bits"} end
      end
      raw = raw & ((1 << bits) - 1)
    end

    if (raw & (1 << (bits - 1))) != 0
      raw = raw - (1 << bits)
    end
    return {"code": raw, "status": status}
  end

  #- Check the status byte of a completed conversion against what was written. -#
  static def status_ok(status, cfg_written)
    return (status & 0x9F) == (cfg_written & 0x1F)
  end

  #- Engineering-unit conversion, NOT clamped: code -> V_adc -> U -> I -> offset. -#
  static def raw_value(code, bits, pga, cfg, hardware_gain, shunt, offset)
    var v_adc = code * 4.096 / (real(1 << bits) * pga)
    var u = v_adc / hardware_gain
    var v = cfg['type'] == 'current' ? u / shunt : u
    return v + offset
  end

  #- Clamp to the range, same rule as the ADS1115/ADS7828 drivers. -#
  static def clamp(v, cfg)
    if v < cfg['min']
      return v == 0.0 ? 0.0 : cfg['min']
    elif v > cfg['max']
      return cfg['max']
    end
    return v
  end

  #- ----------------------------------------------------------------
   - Hardware access (short, non-blocking I2C transactions)
   - ---------------------------------------------------------------- -#

  #- Drive A0/A1 for input n (0..3). Non-inverted: A0 = bit 0, A1 = bit 1. -#
  def _select_input(n)
    if self.hold_input != nil n = self.hold_input end
    gpio.digital_write(self.mux_a0, (n & 0x01) != 0 ? gpio.HIGH : gpio.LOW)
    gpio.digital_write(self.mux_a1, (n & 0x02) != 0 ? gpio.HIGH : gpio.LOW)
  end

  #- Read n bytes (default: one conversion frame). Returns a list of bytes
   - or nil on I2C error. -#
  def _read_frame(n)
    if n == nil n = self.frame_len(self.rate_cfg['bits']) end
    self.wire._request_from(self.i2c_addr, n)
    var frame = []
    while size(frame) < n && self.wire._available()
      frame.push(self.wire._read() & 0xFF)
    end
    if size(frame) != n return nil end
    return frame
  end

  #- Write the one-shot configuration byte. Returns false on I2C error. -#
  def _write_config(cfg)
    self.wire._begin_transmission(self.i2c_addr)
    self.wire._write(cfg)
    var rc = self.wire._end_transmission(true)
    return rc == nil || rc == 0
  end

  #- ----------------------------------------------------------------
   - Non-blocking scan state machine.
   - Every step runs inside a timer callback that carries its generation;
   - at most ONE timer is pending at any time (fixed TIMER_ID).
   - ---------------------------------------------------------------- -#

  def _timeout_ms()
    return self.rate_cfg['worst_ms'] + self.TICK_MARGIN_MS
  end

  def _arm(delay, fn)
    var g = self.gen
    tasmota.set_timer(delay, def () self._run_step(g, fn) end, self.TIMER_ID)
  end

  def _run_step(g, fn)
    if g != self.gen return end        #- stale callback: scan was stopped or aborted -#
    self.step_gen = g
    try
      fn()
    except .. as e, msg
      self._abort(string.format("exception %s: %s", str(e), str(msg)))
    end
    self.step_gen = nil
  end

  #- Start a scan once per second, unless one is running or cooling down. -#
  def every_second()
    if !self.wire return end
    if self.busy
      #- Watchdog: a scan that overran its deadline lost its callback. -#
      if self.scan_deadline != nil && tasmota.time_reached(self.scan_deadline)
        self._abort("watchdog timeout")
      end
      return
    end
    if self.quiet_until != nil
      if !tasmota.time_reached(self.quiet_until) return end
      self.quiet_until = nil
    end
    self._start_scan()
  end

  def _start_scan()
    self.scan_list = []
    for ch : self.channels
      if self.hold_input == nil || ch["input"] == self.hold_input
        self.scan_list.push(ch)
      end
    end
    var n = size(self.scan_list)
    if n == 0 return end
    self.gen += 1
    self.busy = true
    self.scan_idx = 0
    self.scan_start = tasmota.millis()
    var per_channel = self.settle_ms + 2 * self.TICK_MARGIN_MS + self.rate_cfg['nominal_ms'] + self._timeout_ms()
    self.scan_deadline = tasmota.millis(n * per_channel + 1000)
    for ch : self.scan_list
      ch["pending"] = nil
    end
    self._select_mux()
  end

  #- SELECT_MUX + MUX_SETTLING -#
  def _select_mux()
    var ch = self.scan_list[self.scan_idx]
    self.state = "MUX_SETTLING"
    self._select_input(ch["input"])
    self._arm(self.settle_ms, def () self._start_conversion() end)
  end

  #- START_CONVERSION -#
  def _start_conversion()
    var ch = self.scan_list[self.scan_idx]
    self.state = "START_CONVERSION"

    #- Flush a result left over from power-on or an earlier interrupted
     - conversion, so the next RDY=0 can only belong to the conversion started
     - now. Always 4 bytes: the frame length still reflects the PREVIOUS
     - resolution (12 bit after power-on), and the extra byte is ignored
     - because the configuration write below restarts the output sequence. -#
    if self._read_frame(4) == nil
      self._abort("I2C read failed")
      return
    end

    var cfg = self.config_byte(self.rate_cfg, ch["cfg"]['pga'])
    if !self._write_config(cfg)
      self._abort("I2C write failed")
      return
    end

    self.conv_cfg = cfg
    self.conv_pga = ch["cfg"]['pga']
    self.conv_start = tasmota.millis()
    self.poll_count = 0
    self.state = "WAIT_FOR_CONVERSION"
    self._arm(self.rate_cfg['nominal_ms'], def () self._poll() end)
  end

  #- READ_CONVERSION (polled until ready or timeout) -#
  def _poll()
    var frame = self._read_frame()
    self.poll_count += 1
    if frame == nil
      self._abort("I2C read failed")
      return
    end

    var dec = self.decode_frame(frame, self.rate_cfg['bits'])
    if dec.find("error") == "not ready"
      #- Not finished yet: keep waiting unless the worst-case deadline passed. -#
      if tasmota.time_reached(self.conv_start + self._timeout_ms())
        self._hook(frame, nil, "timeout")
        self._abort("conversion timeout")
      else
        self._arm(self.TICK_MARGIN_MS, def () self._poll() end)
      end
      return
    end

    if dec.find("error") != nil
      self._hook(frame, nil, dec.find("error"))
      self._abort(string.format("invalid frame (%s)", dec.find("error")))
      return
    end
    if !self.status_ok(dec["status"], self.conv_cfg)
      self._hook(frame, dec["code"], "status mismatch")
      self._abort(string.format("status 0x%02X does not match config 0x%02X", dec["status"], self.conv_cfg))
      return
    end

    self._hook(frame, dec["code"], nil)
    self._process(dec["code"])
  end

  #- PROCESS_RESULT + NEXT_CHANNEL -#
  def _process(code)
    var ch = self.scan_list[self.scan_idx]
    self.state = "PROCESS_RESULT"
    var v = self.raw_value(code, self.rate_cfg['bits'], self.conv_pga, ch["cfg"], self.hardware_g, self.shunt, ch["offset"])
    ch["pending"] = self.clamp(v, ch["cfg"])

    self.scan_idx += 1
    if self.scan_idx < size(self.scan_list)
      self._select_mux()
    else
      self._finish_scan(true)
    end
  end

  #- Abort the scan. Channels already read keep their new value; the channel
   - in progress and the remaining ones become null. A quiet period lets a
   - conversion that may still be running finish before the next scan. -#
  def _abort(reason)
    if !self.busy return end
    for i : self.scan_idx .. size(self.scan_list) - 1
      self.scan_list[i]["pending"] = nil
    end
    self.quiet_until = tasmota.millis(self._timeout_ms())
    if self.log_errors || self.dbg
      print(string.format("MCP3421: scan aborted at %s - %s", self.scan_list[self.scan_idx]["name"], reason))
      self.log_errors = false
    end
    self._finish_scan(false)
  end

  #- SCAN_COMPLETE: publish the snapshot. -#
  def _finish_scan(ok)
    for ch : self.scan_list
      ch["value"] = ch.find("pending")
      ch["error"] = ch["value"] == nil
    end
    self.have_snapshot = true
    self.busy = false
    self.state = "IDLE"
    self.scan_deadline = nil
    if ok
      self.log_errors = true
      #- A late callback (watchdog path) must not survive into the next scan. -#
      if self.step_gen != nil tasmota.remove_timer(self.TIMER_ID) end
    else
      self.gen += 1
      tasmota.remove_timer(self.TIMER_ID)
    end
    self._scan_done(ok, tasmota.millis() - self.scan_start)
  end

  #- Stop acquisition (used on reload). The next load creates a fresh instance. -#
  def stop()
    self.gen += 1
    self.busy = false
    self.state = "STOPPED"
    tasmota.remove_timer(self.TIMER_ID)
    tasmota.remove_driver(self)
  end

  #- Hooks overridden by MCP3421_diagnostic.be. Empty in production. -#
  def _hook(frame, code, err)
  end

  def _scan_done(ok, elapsed_ms)
  end

  #- ----------------------------------------------------------------
   - Telemetry - serializes the last completed scan only.
   - ---------------------------------------------------------------- -#

  def json_append()
    if !self.wire || !self.have_snapshot return nil end

    var msg = ",\"MCP3421\":{"
    var first = true
    for ch : self.channels
      var cfg = ch["cfg"]
      if !first msg += "," end
      first = false
      var suffix = cfg['type'] == 'voltage' ? 'V' : 'mA'
      if ch["value"] == nil
        msg += string.format("\"%s_%s\":null", ch["name"], suffix)
      else
        msg += string.format("\"%s_%s\":%.3f", ch["name"], suffix, ch["value"])
      end
    end
    msg += "}"
    tasmota.response_append(msg)
  end

  def web_sensor()
    if !self.wire || !self.have_snapshot return nil end

    var msg = ""
    for ch : self.channels
      var cfg = ch["cfg"]
      var unit = cfg['type'] == 'voltage' ? 'V' : 'mA'
      var label = string.format("MCP3421 %s (AIN%i) %s", ch["name"], ch["input"], unit)
      if ch["value"] == nil
        msg += string.format("{s}%s{m}ERROR{e}", label)
      else
        msg += string.format("{s}%s{m}%.3f %s{e}", label, ch["value"], unit)
      end
    end
    tasmota.web_send_decimal(msg)
  end
end

#- A previous instance (br load again) is stopped first so its timer can no
 - longer drive the multiplexer pins or the ADC. -#
if global.contains("mcp3421") && global.mcp3421 != nil
  try
    global.mcp3421.stop()
  except ..
  end
end

global.mcp3421 = MCP3421(
  MCP3421_ADDRESS,
  MUX_A0_GPIO,
  MUX_A1_GPIO,
  MUX_SETTLE_MS,
  ADC_SAMPLING_RATE,
  ADC_HARDWARE_GAIN,
  SHUNT_RESISTOR,
  CHANNEL_RANGES,
  CHANNEL_OFFSETS
)
tasmota.add_driver(global.mcp3421)
