* OSNAP7 reference deck: inverter propagation delay.
* Same circuit as asap7_tests/test_inv.sch: pmos_rvt and nmos_rvt with nfin=2 each, 1 fF
* load, 0.7 V supply, 25 C. Hand-written so scripts/verify.sh can compare it with the
* netlist Xschem generates.
*
*   ngspice -b inv.sp        (after `source OSNAP7/env.sh`)

.lib "$ASAP7_MODELS/asap7.lib" tt
.temp 25

vsup vdd 0 0.7
vin in 0 pulse(0 0.7 10p 5p 5p 50p 120p)
nm1 out in vdd vdd pmos_rvt l=20n nfin=2 nf=1 m=1
nm2 out in 0 0 nmos_rvt l=20n nfin=2 nf=1 m=1
cl out 0 1f

.control
tran 0.1p 240p
meas tran tphl trig v(in) val=0.35 rise=1 targ v(out) val=0.35 fall=1
meas tran tplh trig v(in) val=0.35 fall=1 targ v(out) val=0.35 rise=1
.endc
.end
