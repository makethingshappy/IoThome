# If you wish to test and run any drivers on startup you can simply run 
# an "autoexec.be" which basically runs any drivers even if you turn your
# ESP device on/off or restart

# To run this file you can either do br load("autoexec_example.be") on console
# or rename the file from "autoexec_example.be" to "autoexec.be" and upload it

# It's recommended that you write your own berry application code in "autoexec.be"

# We load both drivers, so that they run in the background / startup:

load("ADS1115Data.be")
#load("ADS7828.be") # uncommment and comment ADS1115Data.be if using IoTextra Analog 3 which uses ADS7828 ADC
load("TCA9534.be")
#load("Relay.be")   # uncomment and comment TCA9534.be if using IoTextra Relay (4 SPST + 4 I2C latching)
#load("Octal3.be")  # uncommment and comment TCA9534.be if using IoTextra Octal3 (I2C latching relays + GPIO inputs)
#load("ISO1211.be")
# IoTextra Combo2: load MCP3421.be (analog CH1-CH4) AND TCA9534.be with
# IOEXPANDER_PINCONFIG = "0000zzzz" (relays/DO CH5-CH8). See README.md.
#load("MCP3421.be")

# Example: restore Relay latching mirror after reboot (caller-owned persist; do not save every pulse)
# import persist
# if persist.has("relay_states")
#   global.relay.load_states(persist.relay_states)
# end
# # after a successful set_latching / set_output(5-8) that returned true (state changed):
# # persist.relay_states = global.relay.states_bitmask()
# # persist.save()

# Example: restore Octal3 latching mirror after reboot (caller-owned persist; do not save every pulse)
# import persist
# if persist.has("octal3_states")
#   global.octal3.load_states(persist.octal3_states)
# end
# # after a successful set_output that returned true (state changed):
# # persist.octal3_states = global.octal3.states_bitmask()
# # persist.save()

