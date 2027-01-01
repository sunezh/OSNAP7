* OSNAP7 reference deck: metal resistors, a MOM capacitor and an RC low-pass filter.
* Same circuit as asap7_tests/test_passives.sch, 25 C. Hand-written so scripts/verify.sh can
* compare it with the netlist Xschem generates. Passives are subcircuits, so they take the
* X prefix. They have no corners: tt, ff and ss give the same values.
*
*   ngspice -b passives.sp        (after `source OSNAP7/env.sh`)

.lib "$ASAP7_MODELS/asap7.lib" tt
.temp 25

* Resistors: a minimum-width M1 wire (18 nm) and a wide M8 wire, 0.1 V across each
vr1 r1 0 0.1
vr2 r2 0 0.1
xr1 r1 0 res_m1 w=18n l=1u
xr2 r2 0 res_m8 w=400n l=10u

* MOM capacitor, 2 um x 2 um on M4 to M7. vsub reads the current into the substrate.
vc c 0 dc 0 ac 1
vsub sub 0 0
xc1 c 0 sub cap_mom w=2u l=2u bot=4 top=7

* RC low-pass filter: 1 kohm (15 um of M1) and 5 um x 5 um of MOM
vin in 0 dc 0 ac 1
xr3 in out res_m1 w=18n l=15u
xc2 out 0 0 cap_mom w=5u l=5u bot=4 top=7

.control
op
let r_m1 = -0.1/i(vr1)
let r_m8 = -0.1/i(vr2)
echo Resistance in ohm
print r_m1 r_m8
ac dec 50 10meg 100g
let omega = 2*pi*real(frequency)
let cp = -imag(i(vc) + i(vsub))/omega*1e15
let cs = imag(i(vsub))/omega*1e15
let c_mom = cp[0]
let c_sub = cs[0]
echo Capacitance in fF: between the terminals, and from one terminal to the substrate
print c_mom c_sub
echo Corner frequency of the filter in Hz
meas ac f3db when vdb(out)=-3.0103 fall=1
.endc
.end
