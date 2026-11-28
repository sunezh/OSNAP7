v {xschem version=3.4.5 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {Example cell: CMOS inverter (pmos_rvt / nmos_rvt, nfin=2)} -120 -200 0 0 0.4 0.4 {}
C {asap7/pmos_rvt.sym} 0 -60 0 0 {name=M1 nfin=2 nf=1 mult=1 model=pmos_rvt spiceprefix=N}
C {asap7/nmos_rvt.sym} 0 60 0 0 {name=M2 nfin=2 nf=1 mult=1 model=nmos_rvt spiceprefix=N}
N -20 -60 -20 0 {}
N -20 0 -20 60 {}
N -80 0 -20 0 {}
C {devices/ipin.sym} -80 0 0 0 {name=p1 lab=A}
N 20 -30 20 0 {}
N 20 0 20 30 {}
N 20 0 80 0 {}
C {devices/opin.sym} 80 0 0 0 {name=p2 lab=Y}
N 20 -90 20 -60 {}
N 20 -90 20 -120 {}
C {devices/iopin.sym} 20 -120 0 0 {name=p3 lab=VDD}
N 20 60 20 90 {}
N 20 90 20 120 {}
C {devices/iopin.sym} 20 120 0 0 {name=p4 lab=VSS}
