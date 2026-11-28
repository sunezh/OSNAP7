* OSNAP7 reference deck: saturation current per fin of all eight ASAP7 devices.
* Hand-written (no Xschem), so scripts/verify.sh can compare it with the netlist Xschem
* generates from asap7_tests/test_nmos.sch and test_pmos.sch. Also an example of a
* hand-written ASAP7 netlist: one .lib line, N-prefix instances.
*
*   ngspice -b idsat.sp        (after `source OSNAP7/env.sh`)

.lib "$ASAP7_MODELS/asap7.lib" tt
.temp 25

* NMOS: Vgs = Vds = 0.7 V, each drain on its own source so its current can be read
vg g 0 0.7
vd1 d1 0 0.7
vd2 d2 0 0.7
vd3 d3 0 0.7
vd4 d4 0 0.7
nn1 d1 g 0 0 nmos_slvt l=20n nfin=1
nn2 d2 g 0 0 nmos_lvt l=20n nfin=1
nn3 d3 g 0 0 nmos_rvt l=20n nfin=1
nn4 d4 g 0 0 nmos_sram l=20n nfin=1

* PMOS: source and body at 0.7 V, gate 0 V, drains on 0 V sources
vs vdd 0 0.7
vp1 p1 0 0
vp2 p2 0 0
vp3 p3 0 0
vp4 p4 0 0
np1 p1 0 vdd vdd pmos_slvt l=20n nfin=1
np2 p2 0 vdd vdd pmos_lvt l=20n nfin=1
np3 p3 0 vdd vdd pmos_rvt l=20n nfin=1
np4 p4 0 vdd vdd pmos_sram l=20n nfin=1

.control
op
let n_slvt = -i(vd1)*1e6
let n_lvt = -i(vd2)*1e6
let n_rvt = -i(vd3)*1e6
let n_sram = -i(vd4)*1e6
let p_slvt = i(vp1)*1e6
let p_lvt = i(vp2)*1e6
let p_rvt = i(vp3)*1e6
let p_sram = i(vp4)*1e6
echo Idsat per fin in uA
print n_slvt n_lvt n_rvt n_sram p_slvt p_lvt p_rvt p_sram
.endc
.end
