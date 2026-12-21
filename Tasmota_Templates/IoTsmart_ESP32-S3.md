# Tasmota Templates — IoTsmart ESP32-S3
Tasmota templates for IoTextra mezzanine modules used with the **IoTsmart ESP32-S3** platform.
## Available Templates
| IoTextra Module  | Status          |
|------------------|-----------------|
| Input            | ✅ Available    |
| Relay            | ✅ Available    |
| Relay2           | ✅ Available    |
| SSR Small        | ✅ Available    |
| MOSFET2          | ✅ Available    |
| Octal            | ✅ Available    |
| Octal2           | ✅ Available    |
| Octal3           | ✅ Available    |
| Octal4           | ✅ Available    |
| Quadro           | ✅ Available    |
| Analog           | ✅ Available    |
| Analog2          | 🔲 Planned      |
| Analog3          | ✅ Available    |
| Combo            | ✅ Available    |
| Combo2           | ✅ Available    |
## Templates
### IoTextra Input
```json
{"NAME":"IoTextra Input","GPIO":[1,1,1,1,164,165,166,167,160,161,162,163,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Relay
```json
{"NAME":"IoTextra Relay","GPIO":[1,1,1,1,1,1,1,1,256,257,258,259,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Relay2
```json
{"NAME":"IoTextra Relay2","GPIO":[1,1,1,1,1,1,1,1,256,257,258,259,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra SSR Small
```json
{"NAME":"IoTextra SSR Small","GPIO":[1,1,1,1,260,261,262,263,256,257,258,259,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra MOSFET2
```json
{"NAME":"IoTextra MOSFET2","GPIO":[1,1,1,1,260,261,262,263,256,257,258,259,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Octal
```json
{"NAME":"IoTextra Octal","GPIO":[1,1,1,1,256,257,258,259,160,161,162,163,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Octal2
```json
{"NAME":"IoTextra Octal2","GPIO":[1,1,1,1,256,257,258,259,160,161,162,163,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Octal3
```json
{"NAME":"IoTextra Octal3","GPIO":[1,1,1,1,1,1,1,1,160,161,162,163,1,1,1,608,640,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"FLAG":0,"BASE":1}
```
### IoTextra Octal4
```json
{"NAME":"IoTextra Octal4","GPIO":[1,1,1,1,256,257,258,259,160,161,162,163,1,1,1,608,640,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"FLAG":0,"BASE":1}
```
### IoTextra Quadro
```json
{"NAME":"IoTextra Quadro","GPIO":[1,1,1,1,256,257,1,1,160,161,258,259,1,1,1,608,640,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"FLAG":0,"BASE":1}
```
### IoTextra Analog
```json
{"NAME":"IoTextra Analog","GPIO":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Analog3
```json
{"NAME":"IoTextra Analog3","GPIO":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Combo
```json
{"NAME":"IoTextra Combo","GPIO":[1,1,1,1,1,1,1,1,256,257,1,1,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
### IoTextra Combo2

I²C outputs (`HARDWARE_MODE = "i2c"`):
```json
{"NAME":"IoTextra Combo2","GPIO":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
GPIO outputs (`HARDWARE_MODE = "gpio"`). RL1, RL2, DO1 and DO2 are active low, so the template uses inverted relays. CH5→Relay1 … CH8→Relay4:
```json
{"NAME":"IoTextra Combo2 GPIO","GPIO":[1,1,1,1,256,257,258,259,1,1,1,1,1,1,1,608,640,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"FLAG":0,"BASE":1}
```
These templates are for **IoTsmart ESP32-S3 v1.02** (AP2 = GPIO10, AP3 = GPIO11). Do not reuse GPIO17/GPIO18 for the multiplexer on this host revision.
