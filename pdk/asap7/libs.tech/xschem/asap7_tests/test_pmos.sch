v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {ASAP7 PMOS: all four Vt flavours, one fin each, 25 C} -200 -240 0 0 0.5 0.5 {}
T {Simulate: prints |Idsat| per fin (Vgs = Vds = -0.7 V), then plots |Id| and gm/Id against |Vgs|.} -200 -190 0 0 0.3 0.3 {}
C {devices/vsource.sym} -200 0 0 0 {name=VS value=0.7 savecurrent=false}
C {devices/vdd.sym} -200 -30 0 0 {name=l0 lab=VDD}
C {devices/gnd.sym} -200 30 0 0 {name=l00 lab=GND}
C {devices/vsource.sym} -60 0 0 0 {name=VG value=0 savecurrent=false}
C {devices/lab_pin.sym} -60 -30 0 0 {name=p0 sig_type=std_logic lab=G}
C {devices/gnd.sym} -60 30 0 0 {name=l01 lab=GND}
C {asap7/pmos_slvt.sym} 100 0 0 0 {name=M1 nfin=1 nf=1 mult=1 model=pmos_slvt spiceprefix=N}
C {devices/lab_pin.sym} 80 0 0 0 {name=p1 sig_type=std_logic lab=G}
C {devices/vdd.sym} 120 -30 0 0 {name=l1 lab=VDD}
N 120 -30 120 0 {}
N 120 30 120 60 {}
N 120 60 230 60 {}
C {devices/vsource.sym} 230 90 0 0 {name=VD1 value=0 savecurrent=false}
C {devices/gnd.sym} 230 120 0 0 {name=l2 lab=GND}
C {asap7/pmos_lvt.sym} 360 0 0 0 {name=M2 nfin=1 nf=1 mult=1 model=pmos_lvt spiceprefix=N}
C {devices/lab_pin.sym} 340 0 0 0 {name=p2 sig_type=std_logic lab=G}
C {devices/vdd.sym} 380 -30 0 0 {name=l3 lab=VDD}
N 380 -30 380 0 {}
N 380 30 380 60 {}
N 380 60 490 60 {}
C {devices/vsource.sym} 490 90 0 0 {name=VD2 value=0 savecurrent=false}
C {devices/gnd.sym} 490 120 0 0 {name=l4 lab=GND}
C {asap7/pmos_rvt.sym} 620 0 0 0 {name=M3 nfin=1 nf=1 mult=1 model=pmos_rvt spiceprefix=N}
C {devices/lab_pin.sym} 600 0 0 0 {name=p3 sig_type=std_logic lab=G}
C {devices/vdd.sym} 640 -30 0 0 {name=l5 lab=VDD}
N 640 -30 640 0 {}
N 640 30 640 60 {}
N 640 60 750 60 {}
C {devices/vsource.sym} 750 90 0 0 {name=VD3 value=0 savecurrent=false}
C {devices/gnd.sym} 750 120 0 0 {name=l6 lab=GND}
C {asap7/pmos_sram.sym} 880 0 0 0 {name=M4 nfin=1 nf=1 mult=1 model=pmos_sram spiceprefix=N}
C {devices/lab_pin.sym} 860 0 0 0 {name=p4 sig_type=std_logic lab=G}
C {devices/vdd.sym} 900 -30 0 0 {name=l7 lab=VDD}
N 900 -30 900 0 {}
N 900 30 900 60 {}
N 900 60 1010 60 {}
C {devices/vsource.sym} 1010 90 0 0 {name=VD4 value=0 savecurrent=false}
C {devices/gnd.sym} 1010 120 0 0 {name=l8 lab=GND}
C {asap7/corner.sym} -200 180 0 0 {name=CORNER only_toplevel=true corner=tt}
C {devices/code_shown.sym} 60 190 0 0 {name=SIM only_toplevel=false value=".temp 25
.control
op
let id_slvt = i(VD1)*1e6
let id_lvt = i(VD2)*1e6
let id_rvt = i(VD3)*1e6
let id_sram = i(VD4)*1e6
echo Idsat magnitude per fin in uA at Vgs = Vds = -0.7 V
print id_slvt id_lvt id_rvt id_sram
dc VG 0.7 0 -0.005
let vsg = 0.7 - v(g)
let id1 = i(VD1)
let id2 = i(VD2)
let id3 = i(VD3)
let id4 = i(VD4)
let gmid_slvt = -deriv(id1)/id1
let gmid_lvt = -deriv(id2)/id2
let gmid_rvt = -deriv(id3)/id3
let gmid_sram = -deriv(id4)/id4
write test_pmos.raw
if $?batchmode
  echo batch mode: plots skipped
else
  plot id1 id2 id3 id4 vs vsg ylog
  plot gmid_slvt gmid_lvt gmid_rvt gmid_sram vs vsg
end
.endc"}
