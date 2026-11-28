v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {ASAP7 NMOS: all four Vt flavours, one fin each, 25 C} -200 -240 0 0 0.5 0.5 {}
T {Simulate: prints Idsat per fin (Vgs = Vds = 0.7 V), then plots Id and gm/Id against Vgs.} -200 -190 0 0 0.3 0.3 {}
C {devices/vsource.sym} -60 0 0 0 {name=VG value=0.7 savecurrent=false}
C {devices/lab_pin.sym} -60 -30 0 0 {name=p0 sig_type=std_logic lab=G}
C {devices/gnd.sym} -60 30 0 0 {name=l0 lab=GND}
C {asap7/nmos_slvt.sym} 100 0 0 0 {name=M1 nfin=1 nf=1 mult=1 model=nmos_slvt spiceprefix=N}
C {devices/lab_pin.sym} 80 0 0 0 {name=p1 sig_type=std_logic lab=G}
N 120 0 120 30 {}
C {devices/gnd.sym} 120 30 0 0 {name=l1 lab=GND}
N 120 -60 120 -30 {}
N 120 -60 230 -60 {}
C {devices/vsource.sym} 230 -30 0 0 {name=VD1 value=0.7 savecurrent=false}
C {devices/gnd.sym} 230 0 0 0 {name=l2 lab=GND}
C {asap7/nmos_lvt.sym} 360 0 0 0 {name=M2 nfin=1 nf=1 mult=1 model=nmos_lvt spiceprefix=N}
C {devices/lab_pin.sym} 340 0 0 0 {name=p2 sig_type=std_logic lab=G}
N 380 0 380 30 {}
C {devices/gnd.sym} 380 30 0 0 {name=l3 lab=GND}
N 380 -60 380 -30 {}
N 380 -60 490 -60 {}
C {devices/vsource.sym} 490 -30 0 0 {name=VD2 value=0.7 savecurrent=false}
C {devices/gnd.sym} 490 0 0 0 {name=l4 lab=GND}
C {asap7/nmos_rvt.sym} 620 0 0 0 {name=M3 nfin=1 nf=1 mult=1 model=nmos_rvt spiceprefix=N}
C {devices/lab_pin.sym} 600 0 0 0 {name=p3 sig_type=std_logic lab=G}
N 640 0 640 30 {}
C {devices/gnd.sym} 640 30 0 0 {name=l5 lab=GND}
N 640 -60 640 -30 {}
N 640 -60 750 -60 {}
C {devices/vsource.sym} 750 -30 0 0 {name=VD3 value=0.7 savecurrent=false}
C {devices/gnd.sym} 750 0 0 0 {name=l6 lab=GND}
C {asap7/nmos_sram.sym} 880 0 0 0 {name=M4 nfin=1 nf=1 mult=1 model=nmos_sram spiceprefix=N}
C {devices/lab_pin.sym} 860 0 0 0 {name=p4 sig_type=std_logic lab=G}
N 900 0 900 30 {}
C {devices/gnd.sym} 900 30 0 0 {name=l7 lab=GND}
N 900 -60 900 -30 {}
N 900 -60 1010 -60 {}
C {devices/vsource.sym} 1010 -30 0 0 {name=VD4 value=0.7 savecurrent=false}
C {devices/gnd.sym} 1010 0 0 0 {name=l8 lab=GND}
C {asap7/corner.sym} -200 120 0 0 {name=CORNER only_toplevel=true corner=tt}
C {devices/code_shown.sym} 60 130 0 0 {name=SIM only_toplevel=false value=".temp 25
.control
op
let id_slvt = -i(VD1)*1e6
let id_lvt = -i(VD2)*1e6
let id_rvt = -i(VD3)*1e6
let id_sram = -i(VD4)*1e6
echo Idsat per fin in uA at Vgs = Vds = 0.7 V
print id_slvt id_lvt id_rvt id_sram
dc VG 0 0.7 0.005
let id1 = -i(VD1)
let id2 = -i(VD2)
let id3 = -i(VD3)
let id4 = -i(VD4)
let gmid_slvt = deriv(id1)/id1
let gmid_lvt = deriv(id2)/id2
let gmid_rvt = deriv(id3)/id3
let gmid_sram = deriv(id4)/id4
write test_nmos.raw
if $?batchmode
  echo batch mode: plots skipped
else
  plot id1 id2 id3 id4 ylog
  plot gmid_slvt gmid_lvt gmid_rvt gmid_sram
end
.endc"}
