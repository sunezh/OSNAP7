* OSNAP7 reference deck: 5-stage ring oscillator frequency.
* Same circuit as asap7_tests/test_ringosc.sch: five inverters (pmos_rvt and nmos_rvt,
* nfin=2 each), no extra load, 0.7 V supply, 25 C. Hand-written so scripts/verify.sh can
* compare it with the netlist Xschem generates. The corner is set on the .lib line.
*
*   ngspice -b ringosc.sp        (after `source OSNAP7/env.sh`)

.lib "$ASAP7_MODELS/asap7.lib" tt
.temp 25

.subckt inv a y vdd vss
nm1 y a vdd vdd pmos_rvt l=20n nfin=2 nf=1 m=1
nm2 y a vss vss nmos_rvt l=20n nfin=2 nf=1 m=1
.ends inv

vsup vdd 0 0.7
x1 n5 n1 vdd 0 inv
x2 n1 n2 vdd 0 inv
x3 n2 n3 vdd 0 inv
x4 n3 n4 vdd 0 inv
x5 n4 n5 vdd 0 inv

* Start from a state with one inconsistent stage so the ring oscillates at once.
.ic v(n1)=0 v(n2)=0.7 v(n3)=0 v(n4)=0.7 v(n5)=0

.control
tran 0.1p 200p uic
meas tran tper trig v(n1) val=0.35 rise=3 targ v(n1) val=0.35 rise=4
let f_ghz = 1e-9/tper
print f_ghz
.endc
.end
