v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {ASAP7 inverter: nfin=2 pmos_rvt / nmos_rvt, 1 fF load} -340 -220 0 0 0.5 0.5 {}
T {0.7 V, 25 C. Simulate: measures tpHL and tpLH, then plots IN and OUT.} -340 -170 0 0 0.3 0.3 {}
C {devices/vsource.sym} -340 30 0 0 {name=VSUP value=0.7 savecurrent=false}
C {devices/vdd.sym} -340 0 0 0 {name=l1 lab=VDD}
C {devices/gnd.sym} -340 60 0 0 {name=l2 lab=GND}
C {devices/vsource.sym} -220 30 0 0 {name=VIN value="pulse(0 0.7 10p 5p 5p 50p 120p)" savecurrent=false}
C {devices/gnd.sym} -220 60 0 0 {name=l3 lab=GND}
N -220 0 -80 0 {}
C {devices/lab_pin.sym} -80 0 0 0 {name=p1 sig_type=std_logic lab=IN}
N -80 0 -20 0 {}
N -20 -60 -20 0 {}
N -20 0 -20 60 {}
C {asap7/pmos_rvt.sym} 0 -60 0 0 {name=M1 nfin=2 nf=1 mult=1 model=pmos_rvt spiceprefix=N}
C {devices/vdd.sym} 20 -90 0 0 {name=l4 lab=VDD}
N 20 -90 20 -60 {}
C {asap7/nmos_rvt.sym} 0 60 0 0 {name=M2 nfin=2 nf=1 mult=1 model=nmos_rvt spiceprefix=N}
C {devices/gnd.sym} 20 90 0 0 {name=l5 lab=GND}
N 20 60 20 90 {}
N 20 -30 20 0 {}
N 20 0 20 30 {}
N 20 0 140 0 {}
C {devices/capa.sym} 140 30 0 0 {name=CL m=1 value=1f}
C {devices/gnd.sym} 140 60 0 0 {name=l6 lab=GND}
C {devices/lab_pin.sym} 140 0 0 1 {name=p2 sig_type=std_logic lab=OUT}
C {asap7/corner.sym} -340 160 0 0 {name=CORNER only_toplevel=true corner=tt}
C {devices/code_shown.sym} -100 170 0 0 {name=SIM only_toplevel=false value=".temp 25
.control
tran 0.1p 240p
meas tran tphl trig v(in) val=0.35 rise=1 targ v(out) val=0.35 fall=1
meas tran tplh trig v(in) val=0.35 fall=1 targ v(out) val=0.35 rise=1
write test_inv.raw
if $?batchmode
  echo batch mode: plots skipped
else
  plot v(in) v(out)
end
.endc"}
