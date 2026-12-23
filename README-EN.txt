SALTFRONT 0.1.0  /  GTA VI 1.0.2.1  /  VISE Luau
Experimental single-player weather mod

Copy only Saltfront.luau to the scripts folder of your active VISE installation.
Keep one copy. The mod starts idle. It adds no HUD and does not change the clock.
The game and VISE are not included. This is an independent fan project.

Controls
F6    Squall, 3 minutes. Peak water offset +1.65.
F7    Cyclone, 5 minutes. Two storm fronts with a quiet eye. Peak offset +3.8.
F8    One-minute preview of the cyclone.
F9    Cancel the event and reset effects. Use before switching presets or removing.

Try F8 on a raised spot overlooking a low waterfront at night. The first surge
arrives around 20 seconds. Expect a lull around 28 to 31 seconds and a second
peak around 43 seconds. The sequence ends after a minute.

The script changes global water height. Visible flooding depends on terrain
and the game's water coverage. The values above are offsets, not measured
street depths. Avoid combining with other water and weather mods. The script
skips a start if it detects locked or overridden weather. Reset restores the
captured weather blend, sets water offset to zero and releases wind, waves
and puddles to the game. Press F9 before removing Saltfront.luau.

Lightning warning
For fewer flashes set FLASHES = false at the top of the script before use.
This only disables additional flashes. The game may still show lightning.
LAMPS = false disables the experimental lamp logic. HEIGHT_SCALE adjusts the
surge from 0 to 1.

Test status
VISE logged the weather phases and reset in a game session. The lamp logic
checks 30 models and tracks up to 40 nearby lamps, but the test recorded
zero confirmed outages. Static lighting may remain visible. Actual flood
depth has not been measured. Look for [Saltfront] in vise.log for diagnostics.
