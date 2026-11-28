v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {ASAP7 5-stage ring oscillator (inverter cell: inv.sch), 0.7 V, 25 C} -220 -180 0 0 0.5 0.5 {}
T {Simulate: measures the oscillation frequency, then plots two stages. Change the corner block to compare tt / ff / ss.} -220 -130 0 0 0.3 0.3 {}
C {devices/vsource.sym} -200 30 0 0 {name=VSUP value=0.7 savecurrent=false}
C {devices/vdd.sym} -200 0 0 0 {name=l0 lab=VDD}
C {devices/gnd.sym} -200 60 0 0 {name=l00 lab=GND}
C {asap7_tests/inv.sym} 0 0 0 0 {name=x1}
C {devices/vdd.sym} 0 -30 0 0 {name=l1 lab=VDD}
C {devices/gnd.sym} 0 30 0 0 {name=l2 lab=GND}
N 40 0 100 0 {}
C {devices/lab_pin.sym} 100 0 0 0 {name=p1 sig_type=std_logic lab=n1}
N 100 0 160 0 {}
C {asap7_tests/inv.sym} 200 0 0 0 {name=x2}
C {devices/vdd.sym} 200 -30 0 0 {name=l3 lab=VDD}
C {devices/gnd.sym} 200 30 0 0 {name=l4 lab=GND}
N 240 0 300 0 {}
C {devices/lab_pin.sym} 300 0 0 0 {name=p2 sig_type=std_logic lab=n2}
N 300 0 360 0 {}
C {asap7_tests/inv.sym} 400 0 0 0 {name=x3}
C {devices/vdd.sym} 400 -30 0 0 {name=l5 lab=VDD}
C {devices/gnd.sym} 400 30 0 0 {name=l6 lab=GND}
N 440 0 500 0 {}
C {devices/lab_pin.sym} 500 0 0 0 {name=p3 sig_type=std_logic lab=n3}
N 500 0 560 0 {}
C {asap7_tests/inv.sym} 600 0 0 0 {name=x4}
C {devices/vdd.sym} 600 -30 0 0 {name=l7 lab=VDD}
C {devices/gnd.sym} 600 30 0 0 {name=l8 lab=GND}
N 640 0 700 0 {}
C {devices/lab_pin.sym} 700 0 0 0 {name=p4 sig_type=std_logic lab=n4}
N 700 0 760 0 {}
C {asap7_tests/inv.sym} 800 0 0 0 {name=x5}
C {devices/vdd.sym} 800 -30 0 0 {name=l9 lab=VDD}
C {devices/gnd.sym} 800 30 0 0 {name=l10 lab=GND}
N 840 0 880 0 {}
C {devices/lab_pin.sym} 880 0 0 1 {name=p5 sig_type=std_logic lab=n5}
N 880 0 880 80 {}
N -80 80 880 80 {}
N -80 0 -80 80 {}
N -80 0 -40 0 {}
C {asap7/corner.sym} -220 140 0 0 {name=CORNER only_toplevel=true corner=tt}
C {devices/code_shown.sym} 40 150 0 0 {name=SIM only_toplevel=false value=".temp 25
* start from a state with one inconsistent stage so the ring oscillates at once
.ic v(n1)=0 v(n2)=0.7 v(n3)=0 v(n4)=0.7 v(n5)=0
.control
tran 0.1p 200p uic
meas tran tper trig v(n1) val=0.35 rise=3 targ v(n1) val=0.35 rise=4
let f_ghz = 1e-9/tper
print f_ghz
write test_ringosc.raw
if $?batchmode
  echo batch mode: plots skipped
else
  plot v(n1) v(n3)
end
.endc"}
