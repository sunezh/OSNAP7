v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {ASAP7 passives: metal resistors, MOM capacitor, RC low-pass filter} -340 -260 0 0 0.5 0.5 {}
T {25 C. Simulate: prints the resistances, the capacitances and the filter's corner frequency, then plots its response.} -340 -210 0 0 0.3 0.3 {}
T {Resistance: 0.1 V across each wire} -340 -150 0 0 0.3 0.3 {}
C {devices/vsource.sym} -340 0 0 0 {name=VR1 value=0.1 savecurrent=false}
C {devices/gnd.sym} -340 30 0 0 {name=l1 lab=GND}
N -340 -30 -240 -30 {}
C {asap7/res_metal.sym} -240 0 0 0 {name=R1 model=res_m1 w=18n l=1u mult=1 spiceprefix=X}
C {devices/gnd.sym} -240 30 0 0 {name=l2 lab=GND}
C {devices/vsource.sym} -80 0 0 0 {name=VR2 value=0.1 savecurrent=false}
C {devices/gnd.sym} -80 30 0 0 {name=l3 lab=GND}
N -80 -30 20 -30 {}
C {asap7/res_metal.sym} 20 0 0 0 {name=R2 model=res_m8 w=400n l=10u mult=1 spiceprefix=X}
C {devices/gnd.sym} 20 30 0 0 {name=l4 lab=GND}
T {Capacitance: VSUB reads the substrate current} 220 -150 0 0 0.3 0.3 {}
C {devices/vsource.sym} 220 0 0 0 {name=VC value="dc 0 ac 1" savecurrent=false}
C {devices/gnd.sym} 220 30 0 0 {name=l5 lab=GND}
N 220 -30 440 -30 {}
C {asap7/cap_mom.sym} 440 0 0 0 {name=C1 model=cap_mom w=2u l=2u bot=4 top=7 mult=1 spiceprefix=X}
C {devices/gnd.sym} 440 30 0 0 {name=l6 lab=GND}
N 340 0 410 0 {}
C {devices/vsource.sym} 340 30 0 0 {name=VSUB value=0 savecurrent=false}
C {devices/gnd.sym} 340 60 0 0 {name=l7 lab=GND}
T {RC low-pass filter} 680 -150 0 0 0.3 0.3 {}
C {devices/vsource.sym} 680 -50 0 0 {name=VIN value="dc 0 ac 1" savecurrent=false}
C {devices/gnd.sym} 680 -20 0 0 {name=l8 lab=GND}
N 680 -80 800 -80 {}
C {devices/lab_pin.sym} 680 -80 0 0 {name=p1 sig_type=std_logic lab=IN}
C {asap7/res_metal.sym} 800 -50 0 0 {name=R3 model=res_m1 w=18n l=15u mult=1 spiceprefix=X}
N 800 -20 800 20 {}
C {devices/lab_pin.sym} 800 0 0 1 {name=p2 sig_type=std_logic lab=OUT}
C {asap7/cap_mom.sym} 800 50 0 0 {name=C2 model=cap_mom w=5u l=5u bot=4 top=7 mult=1 spiceprefix=X}
N 770 50 770 80 {}
N 770 80 800 80 {}
C {devices/gnd.sym} 800 80 0 0 {name=l9 lab=GND}
C {asap7/corner.sym} -340 160 0 0 {name=CORNER only_toplevel=true corner=tt}
C {devices/code_shown.sym} -60 150 0 0 {name=SIM only_toplevel=false value=".temp 25
.control
op
let r_m1 = -0.1/i(VR1)
let r_m8 = -0.1/i(VR2)
echo Resistance in ohm
print r_m1 r_m8
ac dec 50 10meg 100g
let omega = 2*pi*real(frequency)
let cp = -imag(i(VC) + i(VSUB))/omega*1e15
let cs = imag(i(VSUB))/omega*1e15
let c_mom = cp[0]
let c_sub = cs[0]
echo Capacitance in fF: between the terminals, and from one terminal to the substrate
print c_mom c_sub
echo Corner frequency of the filter in Hz
meas ac f3db when vdb(out)=-3.0103 fall=1
write test_passives.raw
if $?batchmode
  echo batch mode: plots skipped
else
  plot vdb(out)
end
.endc"}
