# HUD Plus F15 6WB diagnostic

This parked test records which MOST HUDTerminal instances respond and the sizes of their display surfaces. It uses ImageGetSize queries. It does not draw on the HUD or install an iDrive menu, and the head-unit probe file is removed when the run ends.

1. Extract the ZIP. Use a parked BMW F15 with 6WB, factory HUD, and NBT Evo ID6 with SSH already available.
2. Turn the factory HUD on, cancel BMW and phone navigation, and connect the Windows PC by ENET.
3. Run `Run-F15-6WBProbe.cmd`. The default head-unit address is `169.254.199.99`. Pass `-HeadUnit` with the address you use if it differs.
4. Send the probe log from the `logs` folder with the model year, NBT Evo firmware version, and whether 6WB was factory-fitted or retrofitted. If the probe exits with an error, include the SSH log and remove any identifying information from it before posting publicly.

The related Bosch firmware displayed the HUD Plus artwork in HMIEmu using terminal 82/00. The bench's separate 82/02 query did not receive a reply. The F15's HUD terminal and surfaces need to be identified before the layout can be tested on a car.
