-- SPDX-FileCopyrightText: 2026 is2baad
-- Place names: GTADB (https://gtadb.org), changed; see THIRD-PARTY-NOTICES.md
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL sites: buildings found by the offline survey of the map (written by tools/build_sites.py; do not edit).
-- Source: the offline survey of 24 December 2026. Sites: 167.
-- A site is a corridor wall with at least one door and an empty volume behind it, like The Borough.
-- NONE of them has been seen in the game: each one is `verified = false` and has no
-- apartment until the player chooses a layout for it in VCL Studio.
-- places: 240 buildings with a true entrance, one entry each: the doors of its lobby (or its front doors on the
-- street) where a home behind a door can be made. x, y, z: middle of the leaf, on the floor; ux, uy: into the building;
-- road: metres to the nearest lamp, hydrant, meter or road sign standing at that height; gps: the way in from the street.
-- NONE was seen in game. of: the building each site above is in. roofs: 2067 doors that open on a roof or a high deck,
-- "x y z;" from the corner of a cell of 64 m, in tenths of a metre.
-- The lists are texts, one line per building: the module gives tables that read their line when they are asked. Numbers
-- are in thousandths (axis and size: ten thousandths), four digits of base 89 each (see tools/build_sites.py).

-- id|name|district|access|confidence|axis ux uy, floor depth hall door height|gps x y z|checks|doors x y lo hi
local SITES = [[

bldg_m1112_m1478_z2|190 m S of Grand Majestic Gym, ground floor|Peacock Bay, Vice City|lift portal linked|A|N{7UNzKRO#3KO+2bN},(N~3bO$ZS|MFArLs6mN{u4||MFGSLs$^NzOMO#Tx
tower_m765_m1254_z93|90 m SE of Fircroft Capital, 93 m up|Tequesta, Vice City|lift portal linked|A|NzL%N}*&P<YeO3c-N{nAN~3bO#wg|Mt9(M4@OO,AZ|1 map object(s) have their origin inside the volume: look at what stands there|Mt-#M4DvN{&KO#;+
tower_m446_m877_z43|SW of Tequesta Tides Hotel & Spa, 43 m up|Tequesta, Vice City|lift portal linked|A|N}YaNzoEOVBEO(onN{nAN~3bO$ZS|NA=,Mf#4O&$W||NAFrMeuwNzzXN~Sx
heath_tower_z3|NE of Heath Tower, ground floor|Downtown, Vice City|lift portal linked|A|N{I,NzFzO$E4O0'FN}P$N~3bO$ZS|Ms0^NFCuN}$r||Ms-GNF1@N{N#O#%q
bldg_1357_270_z12|190 m SW of Vice Beach Police Department, ground floor|Ocean Beach, Vice Beach|lift portal linked|A|Nzh1N}S(O/UcO6bGN{nAN~3bO$ZS|Pu)LOBZ?N~/H||PtsLOB[CNy[ZN{qN
bldg_m1009_m1326_z2|SE of Grand Majestic Gym, ground floor|Tequesta, Vice City|lift portal linked|A|N}o4N{63O#cQO@/}O#)AN~3bO$ZS|MS4LM+;IN{yl||MSS4M+05NyxCN}+o
tech_point_z33|By Tech Point, 33 m up|Tequesta, Vice City|lift portal linked|A|NzQON{)XOJmHO9e)N{nAN~3bO$ZS|N#9ZMmaaO$qt|2 map object(s) have their origin inside the volume: look at what stands there|N#LmMlxoNz~{N}wsN#.5MmYuNz8TN}2L
bldg_2019_1135_z12|SE of Larry's Lagoon, ground floor|Ocean Beach, Vice Beach|lift portal linked|A|NzE9N{^YO/NzO7)-N{xKN~3bO$ZS|Qo`lPVtnN~.g||QoPsPVtoNzs3N}bh
bldg_m467_m243_z138|60 m N of Megamundo, 138 m up|Downtown, Vice City|lift portal linked|A|N{^YNzE9PwA&O/jlN{nAN~3bO$ZS|N>[9N[*OO2$K||N>[7NZxfN{LSN~,;
bldg_1447_1982_z4|N of Glazin' Glory, ground floor|Vice Beach|lift portal linked|A|N{r-NzFzO%?AO'#uN}BRN~3bO$ZS|Q%CGQk&TN}-3||Q%FMQjp=NzA?N{yB
tower_m762_m1253_z26|90 m SE of Fircroft Capital 2, 26 m up|Tequesta, Vice City|lift portal linked|A|N}*&N}o4OB%FO+4xN{nAN~3bO$ZS|MtCPM4BgO#}b||MtGtM4NnN{JGN}rn
heath_tower_z3_2|NE of Heath Tower, ground floor 2|Downtown, Vice City|lift portal linked|A|N}t:N{I,O$E4O+kgN{u*N~3bO$ZS|MsDhNGPCN}$r||MsR)NGM}N{?pN}fL
tequesta_tides_z43_2|W of Tequesta Tides Hotel & Spa, 43 m up|Tequesta, Vice City|lift portal linked|A|NzL%N}*&OVH#O2^qN}seN~3bO$ZS|N8oQMnd%O&%0||N8X_MnkWN{*ON}?O
bldg_1941_1782_z28|S of La Vilette, 28 m up|Washington Beach, Vice Beach|lift portal linked|A|N}u{N{^YOD+`O,r9N{nAN~3bO$6W|QeTVQO^@O$4-||QecEQO^ANzuiN{~P
vice_seven_condominiums_|Vice Seven Condominiums, 116 m up|Tequesta, Vice City|lift portal linked|A|N}o4N{63PYV9O9_KN}P$N~3bO$ZS|MO0lMNVUO/8D||MOBVMNP)Nzh<N{fC
tech_point_z125_2|By Tech Point, 125 m up|Tequesta, Vice City|lift portal linked|A|N}ieN}6ZPgH3O)znN{pWN~3bO$ZS|N#>-MmZzO0Hi||N#IcMmboN{J3N}FL
bldg_1936_1781_z28|S of La Vilette, 28 m up 2|Washington Beach, Vice Beach|lift portal linked|A|N{^YNzE9OD+`O(^{N~f#N~3bO$$Y|Qe&PQOZ*O$4-||Qe&SQO<?N{#RN{xU
tech_point_z125|By Tech Point, 125 m up 2|Tequesta, Vice City|lift portal linked|A|NzQON{)XPgH3O)eMN{pWN~3bO$ZS|M~~%MmLVO0Hi||M~qJMmFZNzu~N{oL
tower_m765_m1254_z26|90 m SE of Fircroft Capital 3, 26 m up|Tequesta, Vice City|lift portal linked|A|NzL%N}*&OB%FO4*yN{nAN~3bO$ZS|Mt9(M4@;O#}b|1 map object(s) have their origin inside the volume: look at what stands there|Mt-'M4DdN{.?N{p%
bldg_m685_799_z16|W of Arts Center Metro, 16 m up|Downtown, Vice City|lift portal linked|A|Nzh1N}S(O4~pO'WWN{xKN~3bO$QT|N#6CP,K{N~af|1 map object(s) have their origin inside the volume: look at what stands there|N#,UP,UbN{:aN{{0
bldg_m1918_m366_z2|210 m NW of X Hotel, ground floor|Vice City|unknown|B|N{^YNzE9O#ftO@/}N}C_N~3bO$ZS|L9SrNKRAN{z/||L9SuNK@jNwr_N}^N
bldg_m1795_m1078_z10|550 m SW of 7th Avenue Garage, ground floor|Salton, Vice City|stairs only|B|N}u{N{^YO-HbO%RJN{pWN~3bO$ZS|LHsCMJX{N}w?||LI%BMJXxNze/O$HU
bldg_1882_1059_z4|NE of Black Spot Tattoo, ground floor|Ocean Beach, Vice Beach|unknown|B|N{^YN}u{O%X(O-xhN{qdN~3bO$ZS|Q^3<PM3@N}/_||Q^3;PM@ONwr_N}KQ
gemini_tower_z43|By Gemini Tower, 43 m up|Bayside, Vice City|unknown|B|N{r-NzFzOVvyO)M#N~z7N~3bO$ZS|NOlKP=RqO&)^||NR@.P=Z0NzpXO$$1NOqxP=3ONxB$N}PV
gemini_tower_z43_2|By Gemini Tower, 43 m up 2|Bayside, Vice City|unknown|B|N{r-NzFzOVvyO)M#N~4mN~3bO$ZS|NQ#^P=`sO&)^||NQ(#P=F5NyTiN~e@
bldg_1885_1059_z4|NE of Black Spot Tattoo, ground floor 2|Ocean Beach, Vice Beach|unknown|B|N{^YN}u{O%X(O-ysN{pWN~3bO$ZS|Q^ZePM3JN}/_||Q^ZdPM@ONwr_N}$*
bldg_m1100_m1448_z2|190 m S of Grand Majestic Gym, ground floor 2|Peacock Bay, Vice City|lift portal linked|B|N}(_N}obO#2@O*{dN~(KN~3bO$ZS|MGd6LvfzN{u*|an occlusion mesh crosses the volume: check that the room is not hidden|MGaBLw&1NytsN~{v
venture_apartments_z23_2|Venture Apartments, 23 m up|Rockridge, Vice City|lift portal linked|B|NzlIN}W,O><mO(M8N}U[N~3bO$.e|M*:IOrH'O#YI|1 other door(s) of this floor told a different wall and were left out.|M*-COrVSNyG(N~C^M+8UOsWiNwt7N{pc
bldg_m1914_m335_z2|230 m NW of X Hotel, ground floor|Vice City|unknown|B|N{^YN}u{O#ftO@/}O$IbN~3bO$ZS|L9zeNO7,N{z/||L9zhNOf)Nz7sO#(J
bldg_m1903_m332_z2|230 m NW of X Hotel 2, ground floor|Vice City|unknown|B|N{^YN}u{O#eiO@/}N}#)N~3bO$ZS|L;B+NOU`N{z%||L;6hNOf(Nx{qN}lH
bldg_m788_m277_z6|150 m N of Heath Tower, ground floor|Downtown, Vice City|stairs only|B|NzFzN{r-O(D9O&zGO#FTN~3bO$ZS|Mq?YNVcEN}HD||MpwPNViZNyUtN~C*
venture_apartments_z2|Venture Apartments, ground floor|Rockridge, Vice City|lift portal linked|B|NzlIN}W,O#j:O%P4N}'UN~3bO$ZS|M)/5OqFnN{zM|2 other door(s) of this floor told a different wall and were left out.|M)%:OqQsN{&7O#eS
tower_m1830_m1071_z4|580 m SW of 7th Avenue Garage, ground floor|Salton, Vice City|stairs only|B|N{^YN}u{O%+-O+tfN{pWN~3bO$ZS|LDV,MK>jN}+1||LDV/MKKmNyNWN}`F
bldg_m2157_m994_z4|640 m SW of X Hotel, ground floor|Vice City|unknown|B|NzE9N{^YO%m1O(}3N}<vN~3bO$ZS|KvK,MU+aN}1U||Kv:)MU+`NxZfN{he
national_coast_guard_z4_|30 m S of National Coast Guard, ground floor|Vice-Dale County|stairs only|B|N}7NNzQyO%fHO,h/N}[9N~3bO$PI|PQONNu<SN}0t|an occlusion mesh crosses the volume: check that the room is not hidden|PQXcNu*dNxs+N{kR
bldg_m1921_437_z3|280 m W of Worn Out Warehouse, ground floor|Balsero, Vice City|stairs only|B|N{RmN}uSO$IbO.O4N{nAN~3bO$ZS|L9*[OWfHN}%?|an occlusion mesh crosses the volume: check that the room is not hidden|L9)TOWs2NzxlN~pA
bldg_m2001_336_z3|250 m E of Lowballers Customs, ground floor|Balsero, Vice City|unknown|B|N}uSN{hGO#nhO&3rN{nAN~3bO$ZS|L.u7OK*$N{zw||L/&}OK+*N{<9O#+/
megamundo_z2|60 m N of Megamundo, ground floor|Downtown, Vice City|lift portal linked|B|N{^YNzE9O#-oO0lmO#U1N~3bO$ZS|N>Y-NZE9N{t[|an occlusion mesh crosses the volume: check that the room is not hidden^2 map object(s) have their origin inside the volume: look at what stands there|N?D$NY{-N{#*N~i0N>Y+NY{-Nz8,N~#2
bldg_m2569_m3721_z7|S of Hamlet Thrift, ground floor|Hamlet|unknown|B|N}uSN{RmO)v@O6lQN{nAN~3bO$ZS|K@7VIbqNN}V*|1 map object(s) have their origin inside the volume: look at what stands there|K@KbIck>NzEWN~+XK@DAIbpBNyJ?N}0@
bldg_m2143_446_z4|190 m NE of Lowballers Customs, ground floor|Balsero, Vice City|unknown|B|N}uSN{hGO%>6O@/}N{nAN~3bO$ZS|KwyMOXtkN}-)|an occlusion mesh crosses the volume: check that the room is not hidden|Kx+;OXuxN{OVO#5/Kx/NOXClNzz:N~_n
bldg_m2087_319_z8|160 m E of Lowballers Customs, ground floor|Balsero, Vice City|stairs only|B|N{RmN}uSO*{dO@/}N}I;N~3bO$ZS|L$1YOHkrN}aQ||L$/}OI#&Nzi=N~IX
bldg_1208_2175_z2|NW of Glazin' Glory, ground floor|Vice Beach|stairs only|B|N{yZNzHSN~chO'#uN{v5N~3bO$ZS|Pb,xR(BdN{pw|an occlusion mesh crosses the volume: check that the room is not hidden|P`r:R't<Nz@^N}zv
hamlet_medical_center_z9|By Hamlet Medical Center, ground floor|Hamlet|unknown|B|NzEaN{hGO+rNO2})N{oLN~3bO$Jm|KDm,J1R/N}iO|3 map object(s) have their origin inside the volume: look at what stands there|KD_7J1H(N{HoN~zu
bldg_m1796_m1077_z4|550 m SW of 7th Avenue Garage 2, ground floor|Salton, Vice City|stairs only|B|N{^YNzE9O%+-O*DuN{nAN~3bO$ZS|LHwqMJloN}+1||LHwpMJ`(N{FWN~w^
aichi_z126|NW of Crimson Palms Condos, 126 m up|Washington Beach, Vice Beach|lift portal linked|B|N}KoN}YaPh^2O0vwN{nAN~3bO$ZS|Q-$^Rd(`O0S`|an occlusion mesh crosses the volume: check that the room is not hidden|Q,)iRe&lNzaSN~+:Q-,rRd2QNy@?N{g&
wave_surgeon_seashark_se|By Wave Surgeon - Seashark Service & Repairs, ground floor|Gloriana Key|unknown|B|N}r/N{{bO#9)O.AdN{nAN~3bO$ZS|P,l^LIx{N{uh||P,v,LJ,2Nz#sN}H:
bldg_m2300_3930_z23|430 m SE of Xero Gas Station, 23 m up|Ambrosia|unknown|B|N}pON{9zO=4(O2*=N{nAN~3bO$ZS|Kd.~TStKO#O_||Kd;0TSpPN{L_N~pu
bldg_m780_m275_z6|160 m N of Heath Tower, ground floor|Downtown, Vice City|stairs only|B|N}t:N{I,O(D9O,#pN},(N~3bO$ZS|Mr&+NVzRN}HD||Mr5-NVwuNz>pN}aq
bldg_m783_m277_z6|150 m N of Heath Tower 2, ground floor|Downtown, Vice City|stairs only|B|N}t:N{I,O(D9O,#pO$.eN~3bO$ZS|Mq`ZNV[~N}HD||Mr/:NVTcNyx/N}>0
bldg_m389_1932_z2|90 m N of Electric Fang Tattoo, ground floor|Stockyard, Vice City|unknown|B|N{^YN}u{O#eiO*2wN}-3N~3bO$ZS|NHRNQdLyN{z%|an occlusion mesh crosses the volume: check that the room is not hidden|NHROQd^ENzV`N}sENIG+Qd^ENyd%N}#q
buck_jewelry_pawn_shop_z|NW of Buck'$ Jewelry & Pawn Shop, ground floor|Port Gellhorn|unknown|B|N{?RNzI*O%%OO-vPN{{nN~3bO$ZS|ElD3SD61N}*X||El~+SCsmN{BsN~[vEl@NSD(QNza5N}z8
bldg_329_4464_z7|NE of Evergreen Mall, ground floor|Waning Sands|unknown|B|N}.YN}mHO)znO,diN~q8N~3bO$ZS|OJ2AU>+bN}VR||OJ>3U>H;Ny^)N{mJ
bldg_m2587_1369_z8|600 m N of Tisha-Wocka Flea Market, ground floor|Tisha-Wocka, Vice City|unknown|B|Nzh1Nzh1O*52O@/}N};kN~3bO$ZS|K>0[PvQ-N}X`||K>,_Pv=2NzH(N}RN
bldg_m2590_1372_z8|600 m N of Tisha-Wocka Flea Market 2, ground floor|Tisha-Wocka, Vice City|unknown|B|Nzh1Nzh1O*52O@/}N{roN~3bO$ZS|K=d^PvtxN}X`||K=Y=PvkSNydCN{nk
bldg_m2626_972_z4|220 m N of Tisha-Wocka Flea Market, ground floor|Tisha-Wocka, Vice City|unknown|B|N}t:N{r-O%UmO*d-N{nAN~3bO$ZS|K8})PBAEN}/I||K9-_PBCVN{1vN~8[
bldg_m7566_1973_z2|1.3 km SW of Whisler Motorsport, ground floor|Gellhorn|stairs only|B|NzaSN}KoN~vqO,PkN{xKN~3bO$ZS|D8P4Qi`}N{ro||D8EUQiisNyf;N{k4
big_shots_wholesale_weap|30 m S of Big Shots Wholesale Weapons and Ammo, ground floor|Hamlet|stairs only|B|N{^YNzE9O*xAO%VxN}#)N~3bO$ZS|K_@8J,iIN}a3||K_@;J,Y%Nzx.N}w+
bldg_m2499_m3624_z7|SE of Kurt's Barber Shop, ground floor|Hamlet|unknown|B|N{WdNzECO)=;O>n#N{nAN~3bO$ZS|KI+kIo8<N}PV||KI+<Io+MN{HYN~Et
righto_cash_carry_z4_2|10 m NW of Righto Cash & Carry, ground floor|Hamlet|unknown|B|NzEaN{hGO%(rO+-)N}jfN~3bO$ZS|K()$J54_N}*x||K'nfJ56LNz3oN}/i
bldg_m1040_1112_z5|NE of Zeke's Gadgets, ground floor|Rockridge, Vice City|unknown|B|NzKDN{8%O&w&O2#TN{{nN~3bO$ZS|MOOWPT+yN};K||MOB3PT'CNzk?N}a3
bldg_m1011_1361_z4|S of Aline's Thrift Store, ground floor|La Perle, Vice City|unknown|B|N{^YN}u{O%8XO'y'N{nAN~3bO$ZS|MRz-Pu>WN},P|1 map object(s) have their origin inside the volume: look at what stands there|MRz/PuKBNzznN}ou
bldg_m1317_2907_z10|80 m W of A Better You, ground floor|Belville|unknown|B|N{^YN}u{O-lFO&.9N~`EN~3bO$ZS|M,C(S+QgN}zb|2 map object(s) have their origin inside the volume: look at what stands there|M,C+S+pvN{JqN~>w
tower_1984_1135_z27|SE of Larry's Lagoon, 27 m up|Ocean Beach, Vice Beach|lift portal linked|B|NzE9N{^YOBIBO6U2N}/IN~3bO$ZS|Qk8HPVtnO$%<||Qk(dPVtoNzs3N}cI
bldg_248_m261_z10|NE of Clarissa Hotel, ground floor|Shoreline, Vice City|lift portal linked|B|NzI*N{{bO,aFO,#pN{v5N~3bO$/p|O@(kNXY1N}pb||O?e4NWvQN{@gN~0IO?sfNXQhNzcaN}Q9
national_coast_guard__2|10 m S of National Coast Guard, ground floor|Vice-Dale County|stairs only|B|N}i;N}7NO%fHO.k&N{nAN~3bO$ZS|PQ~^Nv}@N}0t|an occlusion mesh crosses the volume: check that the room is not hidden|PR-}Nw'4Nz6HN}%~
bldg_m1581_650_z3|N of Worn Out Warehouse, ground floor|Balsero, Vice City|unknown|B|Nzh1N}S(O$j%O-n^N{pWN~3bO$ZS|Lf+yOt_xN}(B|1 map object(s) have their origin inside the volume: look at what stands there|Le~cOti+NzEmN}5'
bldg_m1554_587_z3|NE of Worn Out Warehouse, ground floor|Balsero, Vice City|stairs only|B|N};kNzT>O$j%O+%5N{nAN~3bO$ZS|LiJwOlw2N}(B||Li[1OlqhNzLTN}:@
bldg_m1238_m2600_z2|SE of Peewees, ground floor|Southside, Vice City|unknown|B|NzoEN}YaO#U1O,GlN{nAN~3bO$ZS|M6I8K<CHN{xU||M6@zK<M3NzL@N}8h
bldg_551_2214_z4|770 m E of Vice Noveltease, ground floor|Ocean Beach, Vice Beach|unknown|B|N}uuN{bRO%)~O'*^O$#NN~3bO$ZS|Oh-*R-18N}+'||OhUtR-;yNz'cN{o$
bldg_m6487_3508_z6|130 m SW of Delights, ground floor|Port Gellhorn|unknown|B|N{<cN}qAO(5^O16tN{nAN~3bO$ZS|EieuSyCGN}Fv||Eib8SyO_N{%,N}j2
bldg_2019_1135_z15|SE of Larry's Lagoon, 15 m up|Ocean Beach, Vice Beach|lift portal linked|B|NzE9N{^YO3<&O7)-N{xKN~3bO$ZS|Qo`lPVtnN~PK||QoPsPVtoNzs3N}ZB
bldg_m1908_420_z3|270 m W of Worn Out Warehouse, ground floor|Balsero, Vice City|stairs only|B|N{hGNzEaO$IbO.b'N{nAN~3bO$ZS|L:fdOUmGN}%?||L:gjOU`aNzuSN}^:
bldg_m2149_m1026_z4|660 m SW of X Hotel, ground floor|Vice City|unknown|B|N{^YN}u{O%h`O(-jN~T;N~3bO$ZS|Kw<NMP~PN}1-||Kw<SMQ>gNz[;N}C?
bldg_531_2216_z4|750 m E of Vice Noveltease, ground floor|Ocean Beach, Vice Beach|unknown|B|NzE?N{XbO%+-O*e8O#M=N~3bO$ZS|OenDR-HyN}+1|an occlusion mesh crosses the volume: check that the room is not hidden|OeH#R-GdN{85N}z$
bldg_m2152_m1025_z4|660 m SW of X Hotel 2, ground floor|Vice City|unknown|B|N{^YN}u{O%h`O(-jN}seN~3bO$ZS|KvujMQ(VN}1-||KvuoMQ>gN{#}N}cS
righto_cash_carry_z4|10 m SW of Righto Cash & Carry, ground floor|Hamlet|unknown|B|N{RmNzEaO%(rO'0:N~+nN~3bO$ZS|K(FuJ3zsN}*x||K(DhJ3blNz31N{rO
bldg_m2718_978_z3|190 m N of Tisha-Wocka Flea Market, ground floor|Tisha-Wocka, Vice City|unknown|B|NzFzN{I,O$5LO,A(N{nAN~3bO$ZS|K-`JPC*uN}#=||K-QjPC(bNz<:N{z%
venture_apartments_z23|Venture Apartments, 23 m up 2|Rockridge, Vice City|lift portal linked|B|N}NkNzd-O><mO)%aN{nAN~3bO$8o|M)&jOpy&O#YI||M)/?OpoLNz@*N{~f
bldg_m7551_1956_z2|1.3 km SW of Whisler Motorsport, ground floor 2|Gellhorn|stairs only|B|N}KoN}YaN~vqO%z^N}}dN~3bO$ZS|D:==QgLBN{ro|2 map object(s) have their origin inside the volume: look at what stands there|D:L4Qg`)Nz1CN{nU
bldg_m2766_m3519_z5|S of Righto Cash & Carry, ground floor|Hamlet|unknown|B|N{RmNzEaO&n'O&tkN{nAN~3bO$ZS|K'JpI}MXN}:T||K'U&I}?rNzJ*N}(B
bldg_m2900_3731_z17|SE of Biff's Gun Supply, 17 m up|Ambrosia|unknown|B|N}?}N}dDO66oO-&}N{nAN~3bO$ZS|JqHkT:YuN~l[||JqOdT:f`N{DUN}~e
bldg_m4584_m3228_z8|300 m NE of Randy's Big Gas Mart, ground floor|Watson Bay|stairs only|B|NzECN{WdO*IFO%pRN}Z.N~3bO$-X|HM(uJF,XN}Zb||HLp*JF+fN{QxN~-f
bldg_m1637_1406_z3|520 m W of Zenon's Pawn Shop, ground floor|Rockridge, Vice City|unknown|B|N}D(NzYUO$9zO+BHN~B=N~3bO$ZS|L^w[P{;XN}#g||L_+dP{%yNzbTN}<$
venture_apartments_z23_3|Venture Apartments, 23 m up 3|Rockridge, Vice City|lift portal linked|B|N}NkNzd-O><mO&Q*O#?mN~3bO$8o|M+=-Or{DO#YI||M+TYOraCNzz0N}S1
bldg_m7240_164_z5|W of Gibson Brothers Bank, ground floor|Capri|unknown|B|Nzs~N}_AO&BMO/tvN{oLN~3bO$ZS|Dc_JO5<bN}6F||DcLWO5@7N{QNN~+X
bldg_m7232_168_z6|W of Gibson Brothers Bank, ground floor 2|Capri|unknown|B|Nzs~N}_AO'z2O/tvO#ZjN~3bO$2+|Dd`6O5c?N}D`||DdGLO6&INzAIN{vS
bldg_m2060_m480_z4|310 m W of X Hotel, ground floor|Vice City|unknown|B|N{^YN}u{O%gSO&78N{nAN~3bO$ZS|L'X-N<wkN}1#|an occlusion mesh crosses the volume: check that the room is not hidden|L'X/N=)XNzPdN}*N
big_shots_wholesale_w_2|10 m E of Big Shots Wholesale Weapons and Ammo, ground floor|Hamlet|unknown|B|NzE9N{^YO+1UO@/}N})mN~3bO$ZS|K`A.J161N}c5||K`20J1*qNzasN}9_
bldg_m2953_m6524_z3|270 m SW of Leonida Key Lento Mini-Mart, ground floor|Key Lento|unknown|B|NzYUNzw1O$~.O*ARN})mN~3bO$ZS|JjyOEe){N}*:||Jjm5Ed}?N{DuN}xJ
bldg_m1200_m1707_z3|370 m E of Wholesale Furniture Outlet, ground floor|Peacock Bay, Vice City|unknown|B|N{8%N}opO$ByO'Q{N{nAN~3bO$ZS|M;/-LT*TN}$^|an occlusion mesh crosses the volume: check that the room is not hidden|M;*wLT6^Nz@rN{ol
bldg_m2155_m566_z4|410 m W of X Hotel, ground floor|Vice City|unknown|B|N}u{N{^YO%h`O-~9N}%?N~3bO$ZS|KvP1N23oN}1-||Kv`gN23jN{*1N}Vr
bldg_m1304_2905_z10|70 m W of A Better You, ground floor|Belville|unknown|B|N}u{N{^YO-lFO15iN{nAN~3bO$ZS|M-u9S+EEN}zb||M.'%S+EGN{4;N}b*
bldg_m1271_m807_z3|SE of 7th Avenue Garage, ground floor|Salton, Vice City|unknown|B|N}kIN}3.O#wgO+a[N{nAN~3bO$ZS|M2$5Mn^{N{{n||M2/jMndINzYmN},<
bldg_m5147_m3191_z3|NW of The Good Place, ground floor|Watson Bay|unknown|B|N}HyNz_4O#nhO'FfO$HUN~3bO$ZS|G`jGJJo1N{zw||Ga+*JJItNz<dN{h'
bldg_m1748_340_z2|170 m SW of Worn Out Warehouse, ground floor|Balsero, Vice City|unknown|B|N{RmN}uSO#Y_O@/}O#4VN~3bO$ZS|LN}ZOKF@N{y$||LNy[OKj5N{8~N}b>
bldg_m1745_342_z2|170 m SW of Worn Out Warehouse 2, ground floor|Balsero, Vice City|unknown|B|N{RmN}uSN~q8O@/}N{w@N~3bO$ZS|LODkOK_cN{r;||LOCUOKmJNzo%N};7
bldg_m2056_1155_z6|NE of Tisha-Wocka Flea Market, ground floor|Rockridge, Vice City|unknown|B|N}u{N{^YO'g)O(}3N{v5N~3bO$ZS|L'{:PYQ^N}Bh||L(-qPYQcN{OLN}ws
bldg_m1381_m1092_z2|W of Vice Seven Condos 2, ground floor|Salton, Vice City|unknown|B|N}t:N{I,O#ftO1oyN{nAN~3bO$E4|M$2=MHj1N{z/||M$>xMHgwN{PmN}y7
bldg_m2767_928_z3|NW of Tisha-Wocka Flea Market, ground floor|Tisha-Wocka, Vice City|unknown|B|N{L{N}tsO$dGO(cLN}2lN~3bO$ZS|K'<BP<akN}'k|3 map object(s) have their origin inside the volume: look at what stands there|K':3P<qZN{OlN}tF
bldg_m2954_m3439_z8|W of Righto Cash & Carry, ground floor|Hamlet|unknown|B|N{hGN}uSO*hYO.8eN};kN~3bO$ZS|Jj^rJ+@UN}_Y||Jj`>J+Q=NzcAN}*x
euroform_automotive_z1|By Euroform Automotive, ground floor|Little Cuba, Vice City|unknown|B|N}u{N{^YN}pBO%SUN}(bN~3bO$ZS|MB(QNk&qN{i<||MB7MNk&pNzX$N{zc
national_coast_guard_z4|20 m SE of National Coast Guard, ground floor|Vice-Dale County|stairs only|B|N{(fN}i;O%fHO3m7N{nAN~3bO$ZS|PSJGNw.%N}0t|an occlusion mesh crosses the volume: check that the room is not hidden|PSDONw9CNzN$N{p%
national_coast_guard__3|20 m SE of National Coast Guard 2, ground floor|Vice-Dale County|stairs only|B|N}7NNzQyO%fHO,i:N{roN~3bO$ZS|PR{yNu{@N}0t||PS'(NuoVNzOmN{pM
shiloh_apartments_z4_3|170 m E of Sixth & Harper, ground floor|Ocean Beach, Vice Beach|lift portal linked|B|N{^YNzE9O&0OO8SVN{nAN~3bO#~C|QMp`O:#.N}4X||QMpcO9q>N{2MN}Ms
bldg_m6700_m114_z7|E of Woodhatch Gunsmith, ground floor|Capri|unknown|B|N}$ON}q'O)31O*spN}P$N~3bO$ZS|ELm(Nm1fN}OU|1 map object(s) have their origin inside the volume: look at what stands there|ELrVNmCmNzRpN{lI
bldg_m812_m1114_z2|N of Fircroft Capital, ground floor|Tequesta, Vice City|lift portal linked|B|NzJ~N}')O#lPO3.TN}&JN~3bO$ZS|Mn:MME~=N{zc|an occlusion mesh crosses the volume: check that the room is not hidden|Mn(}MEw6N{SZN}lr
grassrivers_visitor_cent|50 m SW of Grassrivers Visitor Center, ground floor|Mariana County|unknown|B|NzECN{WTN~ufO.0qN{u*N~3bO$ZS|K/{OH1`/N{re|an occlusion mesh crosses the volume: check that the room is not hidden|K/n,H1_NN{FCN}_1
grassrivers_visitor_c_2|50 m SW of Grassrivers Visitor Center 2, ground floor|Mariana County|unknown|B|NzECN{WTN~ufO.0qN~.)N~3bO$ZS|K0(cH2C'N{re|an occlusion mesh crosses the volume: check that the room is not hidden|K/kAH2A{NzcuN{zW
bldg_m2159_m566_z4|410 m W of X Hotel 2, ground floor|Vice City|unknown|B|NzE9N{^YO%h`O%UmN{nAN~3bO$ZS|Kv0cN23eN}1-||Kv#sN23cN{/,N}Ea
bldg_m1642_1405_z3|530 m W of Zenon's Pawn Shop, ground floor|Rockridge, Vice City|unknown|B|NzYUNzw1O$9zO@/}N{nAN~3bO$ZS|L^FtP{-jN}#g|an occlusion mesh crosses the volume: check that the room is not hidden^1 map object(s) have their origin inside the volume: look at what stands there|L^<IP{&JN{3nN}J(
vape_smoke_shop_z0_2|40 m W of Vape & Smoke Shop, ground floor|Little Cuba, Vice City|stairs only|B|N{^YNzE9N{j{O+Z$N}#)N~3bO$ZS|M4%>O)m-N{_p||M4%?O)^lNzdLN{z9
tequesta_tides_z43|W of Tequesta Tides Hotel & Spa, 43 m up 2|Tequesta, Vice City|lift portal linked|B|NzL%N}*&OVH#O2^qO#$pN~3bO$ZS|N9)RMo%7O&%0||N8f2Mo0:NzckN{xk
bldg_m2147_m998_z4|640 m SW of X Hotel 2, ground floor|Vice City|unknown|B|N}u{N{^YO%gSO%[IN{nAN~3bO$ZS|KwMkMTd=N}1#|2 map object(s) have their origin inside the volume: look at what stands there|KwZ_MTd;N{->N}?Y
bldg_m2_2359_z37|SE of Flash FM, 37 m up|Decor District, Vice City|lift portal linked|B|N{$IN}fvOO2(O'r>N{oLN~3bO$By|N{L+R?BAO%=_||N{EUR?M[NzsGN}*D
bldg_m6486_3099_z3|E of Oyster Point Gas Stop, ground floor|Port Gellhorn|unknown|B|NzI*N{{bO$M(O.RUN{nAN~3bO$ZS|Eix@SClhN}%_|5 map object(s) have their origin inside the volume: look at what stands there|EikySCp)N{;VN}J2
bldg_m1272_1195_z3|SW of Zenon's Pawn Shop, ground floor|La Perle, Vice City|unknown|B|N{Y{NzE<O$yhO6D?N~;TN~3bO$ZS|M2(/P`ZVN})w||M2'WP`@pN{PCN}_E
tower_1503_m64_z73|S of Luxx Artemis Heights, 73 m up|Ocean Beach, Vice Beach|lift portal linked|B|N{?RNzI*P$(@O5@(N}EuN~3bO$ZS|Q,D7NsfAO)t*|an occlusion mesh crosses the volume: check that the room is not hidden|Q,?TNsS-N{TqN}bH
bldg_m828_m965_z2|W of Vice Tower, ground floor|Tequesta, Vice City|unknown|B|NzQ(N}5gN~w}O:Z{N}#)N~3bO$ZS|Ml<=MXihN{ry|an occlusion mesh crosses the volume: check that the room is not hidden|Ml/EMXp/NzXvN{fM
bldg_m4566_m3289_z2|E of Randy's Big Gas Mart, ground floor|Watson Bay|stairs only|B|N{cPNzECN~q8O6j;N{xKN~3bO$ZS|HO4uJ>X(N{r;|17 map object(s) have their origin inside the volume: look at what stands there|HO5QJ>J@N{EbN}Ou
bldg_m2015_439_z4|270 m NE of Lowballers Customs, ground floor|Balsero, Vice City|unknown|B|NzEaN{RmO%LnO/~uN{pWN~3bO$ZS|L-@#OX([N}.R||L-2xOX'QN{EbN}Kg
bldg_m2013_442_z4|280 m NE of Lowballers Customs, ground floor|Balsero, Vice City|unknown|B|NzEaN{RmO%LnO/~uO#s9N~3bO$ZS|L-WnOXLWN}.R||L-/~OXI,N{#}N}*&
salon_p_rez_z2|By Salon Perez, ground floor|Little Cuba, Vice City|unknown|B|N}u{N{^YO#M=O,ZuO#~CN~3bO$ZS|MN/vO3[oN{wj||MNXrO3[oN{MJN}Rx
kurt_s_barber_shop_z8|By Kurt's Barber Shop, ground floor|Hamlet|unknown|B|N{RmNzEaO+)cO8.OO#uON~3bO$ZS|K@LwIxETN}bH||K@IDIwxIN{K}N}Q%
bldg_m1626_1405_z3|510 m W of Zenon's Pawn Shop, ground floor|Rockridge, Vice City|unknown|B|NzYUNzw1O$9zO0iJN{nAN~3bO$ZS|L`IKP{(eN}#g||L`>vPz}EN{@3N}D@
bldg_m4562_m3272_z2|300 m NE of Randy's Big Gas Mart 2, ground floor|Watson Bay|stairs only|B|N{WdN}uqN~q8O@/}N{}yN~3bO$ZS|HOi8J@G{N{r;||HOhWJ@V4N{HEN}Kg
bldg_m4559_m3243_z2|310 m NE of Randy's Big Gas Mart, ground floor|Watson Bay|stairs only|B|N{cPNzECN~q8O@/}N}%?N~3bO$ZS|HP$xJDF.N{r;||HP0wJD8$N{F%N}IE
roval_z2_2|40 m W of Roval, ground floor|Decor District, Vice City|unknown|B|N}uSN{hGO#@xO'lbN}1aN~3bO$Ra|NHugR1ohN{vS||NI)RR1}GNzthN{t[
eager_beaver_express_z12|By Eager Beaver Express, ground floor|Port Gellhorn|unknown|B|N{^YNzE9O/7CO%DzN{oLN~3bO$ZS|EzJ?Rqm&N~,E||EzJ@Rq`)N{0#N}.h
bldg_551_2214_z8|770 m E of Vice Noveltease 2, ground floor|Ocean Beach, Vice Beach|unknown|B|N}uuN{bRO*zWO.5BN{yVN~3bO$ZS|Oh,gR-07N}aG||Oh:bR-0`N{S2N}QC
bldg_529_2210_z8|750 m E of Vice Noveltease 2, ground floor|Ocean Beach, Vice Beach|unknown|B|NzE?N{XbO*zWO.hkN{qdN~3bO$ZS|OeW9R,dBN}aG||OeJ5R,ctN{-hN}+y
hamlet_thrift_z8|By Hamlet Thrift, ground floor|Hamlet|unknown|B|NzEaN{hGO+'KO(2;N{nAN~3bO$ZS|K9~QIsRHN}b4||K9pgIsSQNzwaN{u*
bldg_m1981_749_z2|NW of Worn Out Warehouse, ground floor|Balsero, Vice City|unknown|B|NzoEN}YaO#D>O%h`N};kN~3bO$ZS|L1ZWP&(RN{vs||L1OkP&5HN{KHN}G%
bldg_m5120_4265_z15|700 m N of Alpha Gas Station, 15 m up|Kelly County|unknown|B|N{8%N}opO3qeO&Z)N~,yN~3bO$ZS|GdBEU%$`N~UZ|an occlusion mesh crosses the volume: check that the room is not hidden|Gd:QU%;WN{?<N}:`
bldg_m5116_4268_z15|700 m N of Alpha Gas Station 2, 15 m up|Kelly County|unknown|B|N{8%N}opO3qeO&Z)N{u*N~3bO$ZS|GdlEU%=eN~UZ|an occlusion mesh crosses the volume: check that the room is not hidden|Gd[7U%FqNzwaN{ry
vape_smoke_shop_z4|40 m W of Vape & Smoke Shop 2, ground floor|Little Cuba, Vice City|stairs only|B|N}u{N{^YO%oGO?NTN}&JN~3bO$ZS|M3TPO*(WN}1k||M3e7O*(^Nzt}N{ol
bldg_m1992_441_z4|300 m NE of Lowballers Customs, ground floor|Balsero, Vice City|unknown|B|N}uSN{hGO%LnO3?GN{}yN~3bO$ZS|L0+3OX>?N}.R||L09EOX?QNz{1N{u^
bldg_m398_1937_z3|100 m N of Electric Fang Tattoo, ground floor|Stockyard, Vice City|unknown|B|N}u{N{^YO$N3O7u;N{nAN~3bO$ZS|NG>OQe5-N}%i|an occlusion mesh crosses the volume: check that the room is not hidden|NGKFQe51N{:UN}4:
uncle_jack_s_liquor_z17|By Uncle Jack's Liquor, 17 m up|Port Gellhorn|unknown|B|N{^YNzE9O5aQO%H@N}&JN~3bO$ZS|EtkpTJvlN~gl||EtkoTJh#Nzt>N{k}
bldg_m2707_977_z3|190 m N of Tisha-Wocka Flea Market, ground floor 2|Tisha-Wocka, Vice City|unknown|B|N}t:N{r-O$5LO.k&N}&JN~3bO$ZS|K.fYPB}BN}#=||K.s/PC/)N{1VN}(8
randy_s_big_gas_mart_z2|W of Randy's Big Gas Mart, ground floor|Watson Bay|unknown|B|NzaSN}KoO#h$O'WWN{oLN~3bO$V'|H(IkJ.m7N{z9||H(?qJ.uRNzx$N{n#
randy_s_big_gas_mart_z2_|W of Randy's Big Gas Mart, ground floor 2|Watson Bay|unknown|B|NzaSN}KoO#h$O'WWN{oLN~3bO$V'|H(+aJ.GEN{z9||H'}gJ.O^N{KrN}Aq
bldg_m2688_m3172_z9|W of Excelsior Plaza, ground floor|Hamlet|unknown|B|N}uSN{RmO+V^O(IrO#;?N~3bO$/p|K1.}JM9TN}fv||K1QHJM6ON{J3N}@2
nola_z13|By Nola, 13 m up|Capri|unknown|B|N}/PN}m&O1L8O*@GN{nAN~3bO$ZS|E5.hODV%N~@;||E53fODckN{9,N}.h
bldg_m7313_256_z2|380 m W of Gibson Brothers Bank, ground floor|Capri|unknown|B|NzY(NzwuN~w}O&6-N}7=N~3bO$ZS|DXO1OA$(N{ry||DXA_O@ueN{6[N},(
parlor_apartments_z4_2|Parlor Apartments Rockridge, ground floor|Vice City|unknown|B|N{{bN}r/O%CoO&[4N{nAN~3bO$ZS|M,$'P&+UN}-[|an occlusion mesh crosses the volume: check that the room is not hidden|M,'@P&7wN{M6N}AG
vice_noveltease_z2|W of Vice Noveltease, ground floor|Decor District, Vice City|unknown|B|NzE9N{^YO#,dO.IVN{szN~3bO$ZS|N[mTQq77N{tQ||N[`5Qq74NzymN{n#
delights_z8|NW of Delights, ground floor|Port Gellhorn|unknown|B|N}r/N{{bO*2wO89fN{nAN~3bO#}8|Eu)UT-s4N}XJ|3 map object(s) have their origin inside the volume: look at what stands there|Eu5{T-vMN{#>N{rO
bldg_m6486_3471_z5|160 m SW of Delights, ground floor|Port Gellhorn|unknown|B|NzIfN{=5O'3[O+8>N{szN~3bO$ZS|EixJStncN}=m||EikWStjxN{>1N}1K
bldg_m7556_1961_z2|1.3 km SW of Whisler Motorsport, ground floor 3|Gellhorn|stairs only|B|N}KoN}YaN~vqO%z^N{pWN~3bO$ZS|D9cDQh,sN{ro|2 map object(s) have their origin inside the volume: look at what stands there|D9kjQh6tN{%tN{qd
bldg_m489_4469_z5|560 m NW of Evergreen Mall, ground floor|Waning Sands|unknown|B|NzI@N{>ZO'?~O(PYN}(bN~3bO$ZS|N<%7U>r#N}?'||N;qlU>m{N{@qN}17
bldg_m7437_605_z2|NW of Gibson Brothers Bank, ground floor|Capri|unknown|B|NzFtN{ILN~T;O&I6N}7=N~3bO$ZS|DHnjOn~JN{oV||DH^bOnzcN{7*N}'#
la_vilette_z107|La Vilette, 107 m up|Washington Beach, Vice Beach|lift portal linked|B|N}uwN{Y>PN=sO+iOO#d^N~3bO$ZS|Q[N:Qfe(O.-&|3 map object(s) have their origin inside the volume: look at what stands there|Q[vfQfcwN{D7N}3C
parlor_apartments_rockri|Parlor Apartments Rockridge, 43 m up|Vice City|lift portal linked|B|N}r1N{?WOVXqO%AWN~h9N~3bO$QT|M+3#P#+xO&&o|an occlusion mesh crosses the volume: check that the room is not hidden|M+P&P#$/N{7^N}$}
hamlet_town_hall_z9_2|By Hamlet Town Hall, ground floor|Hamlet|unknown|B|N{hHN}uSO+H&O/gIN~OjN~3bO$ZS|KB%vJ+ghN}eK||KB(AJ,(JN{,[N{ry
bldg_m2243_m577_z23|500 m W of X Hotel, 23 m up|Vice City|unknown|B|NzE9N{^YO=fDO&bmO#7yN~3bO$ZS|Kk[)N0nXO#TN|an occlusion mesh crosses the volume: check that the room is not hidden|Kk8lN0nXN{PcN};u
bldg_438_m1372_z4|SE of Pegassi Residences South Tower, ground floor|Gloriana Key|unknown|B|N}uSN{hGO&9NO./fN{nAN~3bO$5L|OWnPM%H}N}5O|1 map object(s) have their origin inside the volume: look at what stands there|OWz<M%UAN{@gN}+O
bldg_m1194_m1745_z3|380 m E of Wholesale Furniture Outlet, ground floor|Peacock Bay, Vice City|unknown|B|N}opN}(4O$E4O.LyN{nAN~3bO$ZS|M;k?LO;VN}$r|an occlusion mesh crosses the volume: check that the room is not hidden|M;wJLO?lN{ELN}/i
juliet_terrance_apartmen|400 m W of Grand Majestic Gym, ground floor|Salton, Vice City|unknown|B|NzFzN{r-O#eiO-OIN}'UN~3bO$ZS|L}=AM7-mN{z%||L}.fM70BN{DuN}.^
bldg_m1042_2934_z11|E of A Better You, ground floor|Belville|unknown|B|NzFAN{L{O.ZIO1OYN{pWN~3bO$ZS|MO;mS/(lN~&~||MO.uS/&xNz~3N{fW
bldg_m2191_m3389_z6|E of Big Shots Wholesale Weapons and Ammo, ground floor|Hamlet|unknown|B|N}u{N{^YO(cLO&3rN{nAN~3bO$;*|Kq{AJ1kFN}K=||Kr-4J1kCN{C`N},f
heathcliff_heights_z3|Heathcliff Heights, ground floor|Vice Beach|lift portal linked|B|NzI*N{?RO$ByO&lwN{yVN~3bO$ZS|OE4hPTzvN}$^||OE'@PTw?N{1bN{u>
tower_m617_76_z2|280 m S of Downtown Metro, ground floor|Downtown, Vice City|lift portal linked|B|N}u{N{^YO#2@O0iJN~.)N~3bO$ZS|N+VgO*5fN{u*||N+q,O*5fN{#}N{fM
bldg_m5243_m3029_z2|N of Bitehouse, ground floor|Watson Bay|unknown|B|N}UjN}P8O#P`O@/}N{nAN~3bO$ZS|GR[FJa2;N{x-||GRfeJa;%N{4eN{v_
bldg_m1733_340_z2|170 m SW of Worn Out Warehouse 3, ground floor|Balsero, Vice City|unknown|B|N{RmN}uSO#Y_O@/}N}9SN~3bO$ZS|LPvHOKN^N{y$|1 map object(s) have their origin inside the volume: look at what stands there|LPt}OKa5N{/@N{q&
vape_smoke_shop_z0|By Vape & Smoke Shop, ground floor|Little Cuba, Vice City|unknown|B|N}u{N{^YN{j{O-C)N{yVN~3bO$ZS|M6^kO*<wN{_p||M6ljO*<rN{-}N{oB
bldg_m1287_2688_z10|S of A Better You, ground floor|Belville|unknown|B|N}u{N{^YO--eO',tN{u*N~3bO$ZS|M0,5Rjz0N}tZ||M09eRjz0N{C@N})W
roval_z2|40 m W of Roval 2, ground floor|Decor District, Vice City|unknown|B|N{RmN}uSO#@xO*t{N{yVN~3bO$Ra|NIFAR1WZN{vS||NIE.R1gUN{D-N}(V
]]
-- id|name|area|street|kind|confidence|road|gps x y z|doors x y z ux uy model
local PLACES = [[

at_m2777_4562|NE of Biff's Gun Supply|Ambrosia||lobby|A|19.5|K$F'UK5+O#Qk|K&%JUJUbO#QkN}r/N{?R#K%fNUK8.O#QkN}r/N{?R#
at_m1629_449|By Worn Out Warehouse|Balsero, Vice City||lobby|A|13.9|L`c1OXk8N}(b|L`$:OYEoN})%NzOjN{-.#L`nfOYiSN})%N}kJN}3+#
at_m435_1061|S of Archipelago Apartments (S)|Bayside, Vice City||lobby|A|4.8|NBB:PLrvN{w@|NBe[PMWfN{wJN{B4N}rn#NCEPPMX)N{wJN}rnN{y%#NDY'PJx`N{zWN}r/N{{b#
at_m6836_m8|120 m NW of Woodhatch Gunsmith|Capri||lobby|A|15.6|E<@SNzu?N}c~|E;ZFNzZDN}dtN{kTNzF#$
at_m506_1532|By Nirvana Spa|Crosstown, Vice City||lobby|A|15.1|N:}*Q,c6N{xK|N9epQ0'*N{uhNzoEN}Ya#
at_m687_m134|260 m NW of Diangelo|Downtown, Vice City||lobby|A|7.4|N#AdNjMQN{xK|M~ztNjg7N{y.N{^YN}u{#M~ZTNj,&N{y.N}u{N{^Y#
at_m714_m159|260 m NW of Diangelo 2|Downtown, Vice City||lobby|A|10.6|Mz}oNeFoN{yV|MzR'NgS(N{z9N{^YN}u{%
at_m617_76|280 m S of Downtown Metro|Downtown, Vice City||lobby|A|8.1|N+IxO)eMN{u*|N+c}O*5fN{u*N}u{N{^Y&N+`EO+VhN{u*N}u{N{^Y&N*k{O,ApN{u*N{^YN}u{&N)JGO*5fN{u*NzE9N{^Y&N)OVO+VrN{u*NzE9N{^Y&
at_m872_m134|290 m E of Euroform Automotive|Downtown, Vice City||lobby|A|15.3|Mc&DNiP#N{v5|MfZ/Nja'N{v+N}u{N{^Y&MfN-NipUN{v+N{^YNzE9'MfN-Nk[JN{v+N{^YN}u{'
at_m508_42|50 m N of Metro|Downtown, Vice City||lobby|A|5.7|N8h@O&x1N{u*|N9L9O%z}N{u*N}u{N{^Y(
at_m462_m249|60 m N of Megamundo|Downtown, Vice City|Catalan Blvd|lobby|A|13.7|N?c>NZ97N{u*|N?C}NZ:$N{t[N{^YNzE9&N>Y-NZ:$N{t[N{^YNzE9'N<[YN[?(N{t[NzE9N{^Y&N>?'N[_fN{t[N{^YN}u{#N=2cN[#rN{t[N{^YN}u{&
at_m503_m463|By Piker Financial Center|Downtown, Vice City|Catalan Blvd|lobby|A|14.6|N9=^N?glN},(|N:1oN?3.N},(N{I,NzFz#N:JtN@ZTN},(N{r-N}t:#
at_m760_m136|N of Heath Tower|Downtown, Vice City||lobby|A|12.5|MtD)Nk2?N{sz|Mtd=NjN^N{t3N}u{N{^Y$MtQjNif-N{t3N{^YNzE9$
at_m492_410|NE of Downtown Metro|Downtown, Vice City||lobby|A|18.1|N=T=OTO6N}%?|N;PoOTHcN}%?N{$IN}fv#N;tiOT05N}%?NzT>N{$I#
at_m769_m397|NE of Heath Tower|Downtown, Vice City||lobby|A|15.8|Ms=UNGr;N}$4|MsOsNGNAN}$rN}t:N{I,#Ms.fNF8jN}$rN{I,NzFz#MpkHND>rN{t)N}a^N}D()
at_m559_23|NW of Metro|Downtown, Vice City||lobby|A|15.8|N1ZOO$[`N{u*|N3(MO#W)N{uRN{^YNzE9(
at_m529_698|S of Arts Center Metro|Downtown, Vice City||lobby|A|18.1|N8=sOx6AN{v5|N6rlOzd9N})/N{$jN}g-&
at_m534_206|SE of Downtown Metro|Downtown, Vice City||lobby|A|4.3|N4QwO8P5N{oL|N6:RO:b/N{p/N}r=N{{+*N6/)O;22N{p/N}r=N{{+*
at_m884_65|SE of Salon Perez|Downtown, Vice City||lobby|A|18.5|Md_4O')QN{u*|Md~}O(oDN{u*N}u{N{^Y+Mbi@O(:9N{u*NzE9N{^Y,Mh5xO.G6N{u*N{^YN}u{#MchHO.QtN{u*N{^YN}u{#
at_m682_761|W of Arts Center Metro|Downtown, Vice City||lobby|A|18.9|N#p_P'G*N{w@|N#WPP'cdN{x-NzE9N{^Y#M~^8P'{>N{x-N{^YNzE9,M{{mP(vVN}#qN{^YN}u{,M}iXP(eeN{x-NzE9N{^Y,
at_m702_m585|W of bam1 Condos|Downtown, Vice City||lobby|A|3.1|M{^:N/Z{N{xK|M{{CN/h_N{xkN{r-N}t:#M}B[N/&EN{xkN{I,NzFz-M~BzN/B/N{xkN}t:N{I,-
at_m2771_m2904|NW of LTD Gas Station|Hamlet||lobby|A|16.2|K&:AJq69N~)V|K&r'Jq#nN~*/N}u{N{^Y$K%A5JopuN~*/N{^YNzE9$
at_m5351_3511|Starlet Motel|Kelly County|Historic Route 628|lobby|A|17.4|GFNYSyVzO(yx|GE.XSyt&O(z'NzSAN{&/#
at_m3171_m6669|SW of Leonida Key Lento Mini-Mart|Key Lento||lobby|A|7.3|JLOCEQb`N{xK|JMD-EPbKN{xUN}E_NzZd.
at_m1081_m357|250 m S of Euroform Automotive|Little Cuba, Vice City||lobby|A|13.1|MIaeNLC;N}/I|MJ5lNLP}N}/iN{^YNzE9$MJ6CNMP{N}/iN}kJN}3+$MI9qNN7uN}/iNzOjN{-.$MJc(NNcCN}$RN}3+NzOj/MLR5NOyxN{t=N}3+NzOj$MKxPNQ6{N}$RN{-.N}kJ$
at_1762_272|150 m E of Sixth & Harper|Ocean Beach, Vice Beach||lobby|A|12.4|QLuPOCiKN}&J|QM-yOC%eN}&@N{^YNzE9#
at_1912_825|180 m N of Ocean View Hotel|Ocean Beach, Vice Beach||lobby|A|12.3|Qa<LP.L2N}(b|Qa{wP/qtN}%5N}+sN}nP0Qcv(P.D^N}%5NzFzN{r-0QdN3P/+.N}+ON}nPN{4A0Qb9}P.d4N}%5N{4ANzLd0QbM4P/;HN}%5N}+sN}nP0QcNrP.nhN}+EN}+sN}nP0QciMP0X<N}+ONzEaN{hG.Qd&3P/jMN}+ONzEaN{hG.
at_1691_66|By Fleeca|Ocean Beach, Vice Beach||lobby|A|9.9|QB~NO'y'N{xK|QD.;O)#_N{y.N{^YN}u{#
at_1988_1362|E of The Fitz-Gerald|Ocean Beach, Vice Beach||lobby|A|18.2|Qj96Pt?ON}(b|QkU=PuSDN})/N}t:N{I,#
at_1886_1059|NE of Black Spot Tattoo|Ocean Beach, Vice Beach||lobby|A|18.8|Q_%APLk'N}/I|Q^gzPM>aN}/_N{^YN}u{1Q^3<PM>UN}/_N{^YN}u{#Q^D9PL,dN}/_N{^YNzE9#
at_1712_1061|NW of Black Spot Tattoo|Ocean Beach, Vice Beach||lobby|A|11.9|QHW8PM?8N}/I|QFmNPM^AN}/?NzE9N{^Y.
at_1757_m220|S of Adelphila Jewelry|Ocean Beach, Vice Beach||lobby|A|8.6|QJR;N[s2N})m|QLKPN_pUN{ylN}*&NzL%$QKZ.NarKN{ylNzFzN{I,$QKplNb=IN{ylN}t:N{r-$
at_1480_m40|S of Luxx Artemis Heights|Ocean Beach, Vice Beach||lobby|A|5.1|Q)8BNwqRN}R:|Q)R>Nv[SN}R:N}W,N}Nk$Q(VMNuq`N}R:N}W,N}Nk/Q'LdNtf,N}R:N}/PNzN3'
at_1680_1132|SW of City Picnic Market|Ocean Beach, Vice Beach|Thompson Ave|lobby|A|16|QC3APUpkN}>&|QBf7PVSwN}<$N}tWN{p3#QBQ8PWR7N}:TN{p3NzF[#
at_m1105_m1450|190 m S of Grand Majestic Gym|Peacock Bay, Vice City||lobby|A|14.8|MDjiLvi5N{u*|MG4&LvS_N{u*NzKRN}(_&MG[/Lvu7N{u*N}(_N}ob&MH{$LuHIN{u*N}obN{7U'MF5(LsdqN{u*NzKRN}(_&MF>1Ls,/N{u4N{7UNzKR&MHAFLs[6N{u*N}obN{7U'MH@YLumNN{u*N}(_N}ob'MH=.Lu6AN{u*N}obN{7U'
at_m1439_m1349|NE of Wholesale Furniture Outlet|Peacock Bay, Vice City||lobby|A|18.3|Lx3'M(S<N}%?|LwzOM(DAN}%INzL%N}*&$
at_m1261_m1773|SE of Wholesale Furniture Outlet|Peacock Bay, Vice City||lobby|A|7.8|M24oLL9WN}%?|M3JPLKi`N}%+N}jTN{+;#
at_m1040_1112|NE of Zeke's Gadgets|Rockridge, Vice City||lobby|A|8.6|MO~QPSA4N}:`|MODvPT(BN};KNzKJN{7o#MOq'PTjfN};aN{8%N}op#
at_m1324_630|Venture Apartments|Rockridge, Vice City||lobby|A|17|M,WzOsKgN{yV|M+OIOr-^N{zMNzd-NzlI.M+s9Or`=N{zMN}NkNzd-.M)'aOqO9N{zMNzlIN}W,(M+1SOsFBN{zMNzlIN}W,2M-IaOtO@N{zMNzd-NzlI#M-ygOt0?N{zMN}NkNzd-(M,O^OuRLN{zMNzd-NzlI#M-N(Otu(N{zMN}NkNzd-(
at_m1303_m404|250 m NE of Pawn City|Salton, Vice City||lobby|A|4.4|M.i6NG)NN{xK|M.,UNFasN{xuNzOjN{-.#
at_m1436_m1241|400 m W of Grand Majestic Gym|Salton, Vice City||lobby|A|9.8|Lx*(M6H-N}/I|Lx@rM6#DN}/?N}t:N{I,#LwH{M5qUN}/?NzFzN{r-#
at_m1437_m1195|410 m W of Grand Majestic Gym|Salton, Vice City||lobby|A|7.8|Lx7SM:~}N}/I|Lx3oM;hfN}/?N{r-N}t:#LvoYM;f&N}/?N{r-N}t:#LvZfM:j?N}/?N{I,NzFz#
at_m1374_m2103|290 m E of Payday Loans Store|Southside, Vice City||lobby|A|16.2|M%K#K}`cN}.>|M%-kK~-CN}.^N{=^NzIX'M%8LK~}JN}.^NzIXN{~V'M&tIL&*zN}.^N}u{N{^Y$M&9.L&I3N}.^N{^YN}u{$M&,_K~f4N}.^NzIXN{~V'
at_m1369_m2032|290 m E of Payday Loans Store 2|Southside, Vice City||lobby|A|18.5|M&$UL*Y5N}.>|M%o1L+/ZN}.^NzzHNzWD'M&z1L+JCN}.^N}cpNzzH'M&4qL+x)N}.^NzWDN}@l'
at_m1369_m2157|310 m E of Payday Loans Store|Southside, Vice City||lobby|A|17.4|M%=QKvW.N}.>|M%lvKvB#N}.^N{C@N}s+'M%8bKu@JN}.^NzH.N{C@'M&-tKuRRN}.^N}s+N{wt'
at_m1165_m1999|SE of Sunrise Premium Autos|Southside, Vice City||lobby|A|9.4|M@&=L.c9N}I;|M?PJL/<EN}EANzggNzhV3M@pSL/LAN}EAN}ewN}=M)M?gUL/k,N}EANzM#N},Z3
at_m627_m936|By Fenestra Plaza|Tequesta, Vice City||lobby|A|19.7|N*A3M[ZBN}1a|N*JZM^JON}2BNzL%N}*&3N*m~M`C(N}2BNzL%N}*&3N,)aM[pVN}2BN}o4N{633N,zJM_VZN}2BN}o4N{633
at_m744_m964|By Vice Tower|Tequesta, Vice City||lobby|A|13.5|Mta&MXT?N}&J|MvcnMX~^N}%~N}*&N}o4&Mux<MVsJN}%~N{63NzL%&Muo=MWR^N}%~N{63NzL%'
at_m465_m869|SW of Tequesta Tides Hotel & Spa|Tequesta, Vice City||lobby|A|7.4|N@4.MgpLN}8H|N>soMfryN}8^NzaSN}Ko4N@YIMeI)N}8^N}YaNzoE4
at_m1045_m1049|Vice Seven Condominiums|Tequesta, Vice City||lobby|A|16.8|MLu8MN3pN{qd|MNhQMN2;N{r1N}o4N{63'MMJ`MO.tN{r1NzL%N}*&'MNh=MP=XN{r1N}o4N{63'
at_m506_m806|W of Tequesta Tides Hotel & Spa|Tequesta, Vice City||lobby|A|19.7|N8EgMoeWN}'U|N9mdMnynN}'KN{?RNzI*4N:FZMq.RN}'KN{{bN}r/4
at_m1322_717|Parlor Apartments Rockridge|Vice City||lobby|A|16.5|M,&QP#:SN}-3|M+kYO~5YN}-[N}r/N{?R.M+i%O}PWN}-[N{?RNzI*.M+A;O~iON}-[N}rBN{@@#M*snP$$fN}-[N{ztN}rB#M+=aP$,0N}-[NzHrN{zt#M)}dOzp'N}#QN{{bN}r/$M*m4O{WaN}-[N}r/N{?R5M+#eO}?zN}-[N}r/N{?R(
at_1634_2549|Crimson Palms Condominiums|Washington Beach, Vice Beach||lobby|A|15.4|Q=FfRW(7N}se|Q<w:RWIdN}t(N{$IN}fv&Q<L9RVu[N}t(N{$IN}fv&Q?c-RR[3N}t(N};kNzT>&Q=8.RRcmN}t(NzT>N{$I'Q<EpRV(LN}t(NzE=N{Y;&Q<H?RU4'N}t(N{*?NzQ/&Q<yfRT<XN}t(NzT>N{$I&
at_1498_2641|NW of Crimson Palms Condos|Washington Beach, Vice Beach||lobby|A|15.8|Q,v?RfI-N{u*|Q+dBRe+LN{uhN}Y?Nznz&Q+1WReM(N{uhNzauN}L:&Q)5~Rc=lN{uhNzauN}L:'Q()4RcBqN{uhN}L:N}Y?'
at_1856_1681|NW of Y Vice City|Washington Beach, Vice Beach||lobby|A|10.3|QXyHQBU<N}Vh|QXzSQBpkN}V}N{-.N}kJ)QZ?`QAA[N}V}NzOjN{-.3Q[$.QAU)N}VrN}n0N{3I)QZ+JQCe?N}VrN{~kN}qT)QYWeQCSMN}V}NzOjN{-.3
at_m4048_m3136|SW of Paradise Garage|Watson Bay||lobby|A|6.8|I77sJS)hN}KQ|I7ZnJQf_N}KqN}dONz{I6
at_m3213_4052|210 m SE of Biff's Gun Supply|Ambrosia||street|B|14.7||JG}aTe7fO$*UN}u{N{^Y7JHIUTdW_O$*aN{^YN}u{7JH+KTb`4O$#xN}u{N{^Y8JI0eTe'`O$*UNzE9N{^Y7JI:yTbMuO$#xNzE9N{^Y8
at_m3080_4125|250 m SE of Biff's Gun Supply|Ambrosia||street|B|15.8||JXpVTnLrO#cqNzh[N}SR7JX~OTo8gO#c{Nzg<Nzi&7JX1UToJ1O#d*N}Q>NzfJ9
at_m3242_4015|S of Biff's Gun Supply|Ambrosia||street|B|16.4||JDC+T`PZO$$;NzE9N{_`7JCdUT`(ZO$$;N{^}N}u{7JCuRTa7`O$$;N{^YNzE97
at_m2597_4033|SE of Xero Gas Station|Ambrosia||street|B|8.3||K<o6TbnVO#WQN}3lNzP-:
at_m1560_598|NE of Worn Out Warehouse|Balsero, Vice City|Westbrook Dr|lobby|B|26.1|LhWGOmN<N}'U|Lhh8On23N}(BN{$IN}fv,Li7xOn7LN}(BN{$IN}fv,LiPSOlmFN}(BN};kNzT>+
at_m346_852|S of Gemini Tower|Bayside, Vice City||lobby|B|36|NKz?P2Q{N{}y|NM{4P3:%N{~PN}t:N{r-'NM<QP0S7N{~PN{r-NzFz,NNEyP1()N{~PN}t:N{r-&NM5JP5NAN{~PN}t:N{r-&NMozP1xyN{~PN}t:N{r-&
at_m392_1051|SE of Archipelago Apartments (S)|Bayside, Vice City||lobby|B|29.9|NH#[PKcHN{v5|NH-3PL>lN{v~N}uZN{gI#NHGCPLvPN{v~N}rEN{zg#
at_m1081_2668|270 m SE of A Better You|Belville||street|B|22.4||MJ6cRhPfN}xTN}*&NzL%8
at_m1051_2679|280 m SE of A Better You|Belville||street|B|22||MMxNRir[N}zBN}*&NzL%8
at_m1681_2867|450 m W of A Better You|Belville||street|B|19.6||LWJIS&T;N~P-Nzw1N}a_7LVh>S'W{N~OtN}D(NzYU8LW>[S(K&N~P#NzYVNzw17LVmwS(,9N~P#N}a_N}D(7
at_m1302_2995|NW of A Better You|Belville||street|B|20.5||M.6aS6h=N~G8N{^YN}u{8M.P)S84'N~G8N{^YNzE9;
at_m1458_2659|SW of A Better You|Belville||street|B|20.3||LuQhRgABN}yANzmyNzbi8Lt%YReerN}yAN}XKNzmy8
at_m6822_163|140 m SE of Nola|Capri||street|B|14.8||E=G1O58HN~'`NzN3N}/P7E=1WO4arN~'`NzN3N}/P7E<vuO4.?N~'`NzN3N}/P7
at_m6792_148|160 m SE of Nola|Capri||street|B|17.8||EA/{O3CKN~',N}m&N{0d7E@u<O2luN~',N}m&N{0d7E@_XO298N~',N}m&N{0d7
at_m6817_134|160 m SE of Nola 2|Capri||street|B|38||E=~QO1Z2N~'@N{0dNzN37E>T3O1DNN~'@N{0dNzN37
at_m6787_m46|60 m NW of Woodhatch Gunsmith|Capri||street|B|6.6||EAlZNukNN}m_N}qRN{=A<
at_m6548_m15|NE of Capri Classic|Capri||street|B|37||Eb'*NydWN}RDN}ueN{U09
at_m6688_57|NE of Woodhatch Gunsmith|Capri||street|B|31.3||EN:oO'qqN}hXN{;`NzJ3=
at_m7232_168|W of Gibson Brothers Bank|Capri||lobby|B|23.7|DcRIO4}eN}7=|DdWMO5l4N}D`Nzs~N}_A>
at_m6847_m130|W of Woodhatch Gunsmith|Capri||street|B|16.6||E:7VNk47N}C+NzL<N}*g?
at_m324_2283|By Roval|Decor District, Vice City||lobby|B|32|NQuRR5jIN{yV|NPjhR5r3N{viN{hGNzEa#NPSGR6I3N{viN{RmN}uS#
at_m612_m180|180 m NW of Diangelo|Downtown, Vice City||street|B|7||N,BpNdwmN{zcN{^YN}u{@
at_m539_m116|200 m N of Megamundo|Downtown, Vice City||street|B|12.1||N5X?Nm&YN{u}NzE9N{^YA
at_298_m461|570 m E of Clarissa Hotel|Downtown, Vice City||lobby|B|24.9|OEC%N>+YN}?1|OF5>N?M>N}?1N{E9N}sP/OFvkN?1JN}?1N{u{NzGd$OH)nN?2aN}?1N}sPN{u{$
at_m506_546|E of NINE1NINE|Downtown, Vice City||lobby|B|22.9|N9C:OgK5N}&J|N9iJOgSgN}&JN}uSN{Rm3N9^iOhtgN}&JN{hGN}uS3
at_m577_m573|Rico Huxley Hotels|Downtown, Vice City||lobby|B|38.3|N1GFN09%N{v5|N0q3N1>[N{v5N{r-N}t:,
at_m949_m658|SW of Moon|Downtown, Vice City||lobby|B|22.8|M[+1N'})N{sz|MZp%N&X&N{tqN{I,NzFz#
at_m7548_1960|1.3 km SW of Whisler Motorsport|Gellhorn||street|B|15.1||D:i5Qh.#N{roNzoENzaSB
at_m6783_2331|440 m SW of Whisler Motorsport|Gellhorn||lobby|B|27.5|EAw=R;z~N~rC|EBCFR;u&N~s0N}YaNzoE$EA5%R<r`N~s0NzaSN}Ko$
at_m3178_m3391|420 m W of Righto Cash & Carry|Hamlet||street|B|9||JLKSJ1RCN}msN{h@NzE`C
at_m2801_m3385|50 m W of Righto Cash & Carry|Hamlet||street|B|16.4||J~}iJ2=aN}.RNzERN{fY8
at_m2056_m5625|310 m E of Jason's House|Key Lento||lobby|B|26|L'b_F~+<N})m|L(,zF~P%N}*dN}fvN{$I#
at_m2007_m5527|340 m E of Jason's House|Key Lento||street|B|24.2||L.>>G.o`N}GmN}fvN{$I7L/h[G.chN}GwN{$INzT>7
at_m1983_m5345|By Marbles|Key Lento||lobby|B|27.9|L1YlGEhJN}>&|L19JGEuWN}>DN{TiN}uc#L0WKGEJBN}>DN{fKNzEQ-
at_m1995_m5186|E of The Rusty Anchor|Key Lento||street|B|16.8||L/j?GYvDN}-{N{$ENzT@D
at_m2313_m5724|S of Jason's House|Key Lento||lobby|B|28.6|KblKFqbaN}%?|KbXcFq(YN}%IN}'fNzK6E
at_m630_1772|N of Pawn Stash|La Perle, Vice City||street|B|39.1||N**dQN@%N}#qN}LwNzbL=
at_m721_1782|NW of Pawn Stash|La Perle, Vice City||street|B|30.7||Mya?QOUmN}(vNzd-N}Nk=
at_m1102_m311|200 m S of Euroform Automotive|Little Cuba, Vice City||lobby|B|34|MGx`NQ};N{xK|MGTfNRBrN}%+N}u.N{l>#MFxaNQd-N}%+N{l>NzF+-MF8_NR4:N}%+NzF+N{Nv#MFjgNRK=N}%+N{l>NzF+#
at_m1099_42|E of El Rincon Notorio|Little Cuba, Vice City||street|B|19.1||MGqCO%}JN{uRN{^YNzE9=MG[/O%:FN{uRN{^YN}u{=
at_m1122_m190|SE of Euroform Automotive|Little Cuba, Vice City||lobby|B|27.4|MEB@NcCxN}#)|ME#_Nc[rN}#GN{{bNzI*#
at_m1513_214|W of Perfecto Boatyard & Marina|Little Cuba, Vice City||lobby|B|38.1|LnqoO;NDN{xK|LnZ&O;^^N{xkN{^YN}u{$LnZ&O>ARN{xkN{^YN}u{$
at_m1126_6488|By Trotman's Super Market|Millport||lobby|B|21.8|MD[<X2wAO$N3|MDR{X2c7O$OhNzI*N{?R#
at_1631_m205|100 m SW of Alpha|Ocean Beach, Vice Beach||street|B|6.1||Q<R5NajmN}($N{TBN}u`AQ<K.NbnpN}($N{U@N}ufA
at_1815_444|120 m SW of The Banana Hole|Ocean Beach, Vice Beach||street|B|11.6||QSfXOXg*N}+'NzF+N{l>F
at_1593_m205|140 m SW of Alpha|Ocean Beach, Vice Beach||street|B|4.1||Q7g9NajcN}($N{gIN}uZGQ7nTNbnZN}($N{fdN}uaG
at_1863_359|150 m SW of The Banana Hole|Ocean Beach, Vice Beach||lobby|B|11.2|QXLeOLn)N}'U|QYkCOMweN{~PN{I,NzFzHQZ[^OO#uN{~PN}t:N{I,$
at_1828_226|220 m E of Sixth & Harper|Ocean Beach, Vice Beach||street|B|11.3||QUE#O=0bN}17N}u.N{NvI
at_1249_593|230 m NW of Pharmacy|Ocean Beach, Vice Beach||lobby|B|21.1|PhrFOmcEN{}y|PgExOmUMN{~fNzEDN{W@&PgG<On[rN{~fNzZfNzuR&Pg0wOl(SN{~fN{WdN}uq'Ph1cOp8uN{~fN{WGN}up&Pi(9OjzUN{~fN{cmNzED&Phb@OpO&N{~fN{WGN}up&Pg_4OoGqN{~fNzPZN}4q&
at_1307_819|360 m NW of Pharmacy|Ocean Beach, Vice Beach||lobby|B|28.6|PmB;P0jvN}Ws|Pn[SP/$eN}WsN}a_N}D(JPmyRP.RbN}WsN}a_N}D(JPnhtP-c>N}WsN}l9N{.vJ
at_1965_726|80 m N of Ocean View Hotel|Ocean Beach, Vice Beach|Shore Dr|street|B|19.3||QheNP#<#N}3%N{vwN}s>:Qh?^O}HyN}3%N{D=NzGvD
at_1765_m147|By Adelphila Jewelry|Ocean Beach, Vice Beach||street|B|7.4||QMJXNi*9N}#=N{^eNzE9:
at_1478_86|By Luxx Artemis Heights|Ocean Beach, Vice Beach||lobby|B|6.5|Q)0NO)geN}R:|Q)44O+S;N}R:N}YaNzoE'Q('PO,,oN}R:N}KoN}Ya'
at_1606_395|E of Vice Beach Police Department|Ocean Beach, Vice Beach||lobby|B|36.1|Q:>KOS.rN{}y|Q9KyORT)N}-qNzKqN})V#Q9F`OTOjN{~ZNzKqN})V#
at_1659_873|N of Hobbs Milford|Ocean Beach, Vice Beach|Shorefront Ave & Fig St|street|B|15.4||Q@&#P5t[N}1KN{^YN}u{K
at_2006_117|NE of Adelphila Jewelry|Ocean Beach, Vice Beach||lobby|B|29|Qlu2O/@BN{v5|QmxhO/IKN{w,N}u#N{m;#
at_1533_527|NE of Pharmacy|Ocean Beach, Vice Beach||street|B|9.2||Q0.oOe1eN{zmN}uuN{XbL
at_1599_208|S of Sixth & Harper|Ocean Beach, Vice Beach||lobby|B|21|Q8w}O:A.N{ro|Q8UZO:sJN{s<NzI*N{{b#Q9HbO:nEN{sZNzI*N{{b#Q9yiO@1@N{tgN}r3N{?a#
at_1241_948|SW of Lickety Split|Ocean Beach, Vice Beach||lobby|B|31|PgBUP=JsN}Ws|Pf=)P?BsN}WsN}fvN};kJPeUBP>xLN}WsN}fvN};kJPe;fP@%SN}W~N{`VN}uyJ
at_m1098_m1608|340 m S of Grand Majestic Gym|Peacock Bay, Vice City||street|B|5.1||MH*mLb[GN}*NN{9WN}pDD
at_m1206_m1432|NE of Metro|Peacock Bay, Vice City||lobby|B|34.3|M<+fLxiqN}#)|M:JILxowN}#3N{-.NzOj'M8ePLyyvN}#3NzOjN}3+&M:_4Lwg(N}#3N}kJN{-.'
at_m6382_3866|By Uncle Jack's Liquor|Port Gellhorn|I-404|lobby|B|20.4|EyA7TK`?N~iD|EvyrTKj5N~glN{^YN}u{#Ex*iTMA*N~h/NzE9N{^Y#Ev4UTK2;N~glN{^YNzE9#
at_m7658_4690|NW of Gellhorn Outfitters|Port Gellhorn||lobby|B|35.8|D,/gUZo,N};k|D,nHUZc}N}<BN}u{N{_W#
at_m6507_2952|SW of Buck'$ Jewelry & Pawn Shop|Port Gellhorn||street|B|32.8||Eg0VS1CqN}9_N{hGNzEaK
at_m1306_822|10 m N of Salon Belle|Rockridge, Vice City||street|B|39.1||M-f}P/LoN}B>NzhEN}S<=
at_m1301_646|20 m NE of Venture Apartments|Rockridge, Vice City||street|B|14.6||M.GrOt6yN{zMNzc}NzlVK
at_m1274_807|30 m E of Salon Belle|Rockridge, Vice City||street|B|15.6||M1oMP-V=N}BHN}TFNziQ=
at_m1285_839|30 m NE of Salon Belle|Rockridge, Vice City||street|B|19.7||M0H)P1Y<N}BHN{^YN}u{=
at_m1349_632|30 m W of Venture Apartments|Rockridge, Vice City||street|B|6.9||M(BiOrNUN{zMNzc}NzlVKM'pDOr%`N{zMN}W8N}N^=
at_m1188_831|E of Salon Belle|Rockridge, Vice City||street|B|18.6||M<Y8P0XfN}:tN}u{N{^Y7M=@<P0DZN}:tNzE9N{^YK
at_m1168_694|NE of Ammu-Nation|Rockridge, Vice City||street|B|26.1||M?7EOz:CN}*nNzaSNzoE=
at_m1373_m1161|350 m W of Grand Majestic Gym|Salton, Vice City||lobby|B|12.6|M%#aM@&=N}/I|M%;1M@-xN}/?N{r-N}t:E
at_412_m301|710 m E of Clarissa Hotel|Shoreline, Vice City||lobby|B|22|OU7ENTUYO%;{|OTYJNS[lO%<^NzI*N{{b&OUZ,NSChO%<^N}r/N{?R&OT2UNR#GO%<^NzI*N{{b&OU3-NQfCO%<^N}r/N{?R&
at_m223_459|80 m E of Sahara Arena|Shoreline, Vice City||lobby|B|34.9|N_w4OX=HN}I;|N_PaOZU@N}IoNzE9N{^Y-
at_m216_424|90 m E of Sahara Arena|Shoreline, Vice City||lobby|B|34|N`1SOVTCN}I;|N`E~OV36N}IoN}u{N{^Y$N_cROXabN}IoNzE9N{^Y#N_PaOYG{N}IoNzE9N{^Y-N_PaOZI}N}IoNzE9N{^Y-N_xSOV36N}IoNzE9N{^Y$N`0}OXabN}IoN}u{N{^Y#N`AoOYG[N}IoN}u{N{^Y-N`O?OZ;:N}IoN{^YN}u{#
at_m1031_m2675|690 m SE of Peewees|Southside, Vice City||lobby|B|33.6|MPlIK2rmN{zc|MPQ:K2vqN{{dNzaSNzoE6MQ'uK3=-N{{dN}YaN}KoMMPoLK3_9N{{dN}YaN}KoM
at_m633_m1355|250 m SE of Fircroft Capital|Tequesta, Vice City||lobby|B|21.2|N)MjM(urN{pW|N)b~M'VJN{t{N}urN{Wv#N)1.M'GON{t{NzEBN{c>#
at_m1117_m1278|80 m W of Grand Majestic Gym|Tequesta, Vice City||street|B|11.5||ME[eM1='N}#=NzKzN})pN
at_m812_m1114|N of Fircroft Capital|Tequesta, Vice City||lobby|B|38.3|Mo=EMEy/N{zc|Mn/lMF%tN{zcNzJ~N}')&MqykMDi*N{zcN}p7N{90&Mq4&MI.fN{}YN}')N}p7JMnL7MEMkN{zcN}')N}p7&Mp2cMDd/N}#GN}p7N{90'Mq>DMDRgN{zcN}')N}p7&
at_m866_m818|Neo Paloma Apartments|Tequesta, Vice City||lobby|B|24.3|MhFuMmrHN}(b|MgBrMmH*N})%N{WdNzEC'Meg'Mmw/N})%NzOjN{-.&
at_m735_m1489|S of Fircroft Capital|Tequesta, Vice City||lobby|B|31|Mwr>Lqz-N{pW|MwuaLqbGN{pCN}OWNzdo#Mw/CLrgkN{pCN}VEN}OW-MvHSLsC(N{pCNzk[N}VE#
at_m419_m786|Tequesta Tides Hotel & Spa|Tequesta, Vice City||lobby|B|25.7|NDHRMqu{N{ro|NDc%MqCSN{sPN};kNzT>#ND&&Mq)9N{sPN};kNzT>#NC@uMpolN{sPNzT>N{$I#
at_m2707_978|190 m N of Tisha-Wocka Flea Market|Tisha-Wocka, Vice City||lobby|B|24.8|K.Y&PCX)N}#)|K.odPC.ON}#=N}t:N{r-/K.mLPBF`N}#=N{r-NzFz$
at_m2637_993|220 m N of Tisha-Wocka Flea Market|Tisha-Wocka, Vice City||lobby|B|33.3|K7oEPD5#N}$4|K7blPD~-N}$^N{I,N}t:#
at_1447_1982|N of Glazin' Glory|Vice Beach||lobby|B|23.1|Q#rnQix.N}*x|Q%EIQjvSN}-3N{r-NzFz#
at_1657_1855|NE of Diamond Dawgs|Vice Beach||lobby|B|20.6|Q@K^QZ01N{ro|Q?p0QXk:N{ryN}:*N}gs3
at_562_1420|NE of Heathcliff Heights|Vice Beach||street|B|32.8||Oi_'P}{1N{w@N}r,N{{nO
at_1198_2185|NW of Glazin' Glory|Vice Beach||lobby|B|22.9|P_:AR(k9N{pW|P`rDR)NEN{pwN{yZNzHS,Pb/[R(7mN{pwN{yZNzHS,ParmR(XFN{pwN{AXN}ra,PaC>R)gHN{pwN}raN{yZ,P`qcR'vYN{pwN{yZNzHS,
at_471_4051|N of Coral Wharf Hotel & Marina|Waning Sands||street|B|11.7||O^29Te$3N}MiN}i;N}7NDO^DUTdZ$N}MiN}i;N}7N:
at_166_4892|N of Evergreen Mall|Waning Sands||street|B|20.5||O5TpUv3zN}(vNzGdN{E9P
at_1698_2281|190 m NW of The Azure|Washington Beach, Vice Beach||lobby|B|21.6|QC}.R52ON}_O|QD~LR5Y0N}`FN{RmN}uS'QF/&R5i*N}`FN{RmN}uS&QF()R4?+N}`FN{hGNzEa'
at_1890_1960|La Vilette|Washington Beach, Vice Beach||lobby|B|21.3|Q^ZEQhF'N}Eu|Q_;wQh/lN}EuN}u{N{^Y4Q[eYQfFqN}?oN}u{N{^Y4Q[>rQef>N}?oN{^YNzE9*
at_1933_1778|S of La Vilette|Washington Beach, Vice Beach||lobby|B|17.4|QcswQNMzN}>&|QddGQO.xN}>XN}u{N{^YQ
at_1974_1873|SE of La Vilette|Washington Beach, Vice Beach||street|B|38.2||QipNQ[++N}<VNzE9N{^YD
at_1956_1590|Y Vice City|Washington Beach, Vice Beach||lobby|B|31.3|Qga#Q5-_N},(|Qg^RQ7DtN},(N{^YN}u{RQfkLQ7d,N},(N}u{N{^YRQh^3Q7DtN},(N{^YN}u{RQle,Q6d#N},(N}u{N{^YSQi&BQ6L~N},(N{^YN}u{RQjA>Q6L~N},(N{^YN}u{RQl$=Q7^NN},(N}u{N{^YRQk;aQ7^NN},(N}u{N{^YR
at_m4793_m3082|NE of The Good Place|Watson Bay||street|B|35||H2XzJXP.N}*XN}V^NzkvT
at_m5161_m3483|SE of Captain's Pier|Watson Bay|Longship Dr|street|B|31.4||G_&LJ%tqN},<Nzh1Nzh18
at_m4901_m3396|W of Randy's Big Gas Mart|Watson Bay||lobby|B|24.8|H$syJ14%N{v5|H$plJ0vrN{v5NzlXNzcz.H(#%J.NVN{z9NzaSN}Ko#
at_m3025_3879|450 m SE of Biff's Gun Supply|Ambrosia||street|C|22.6||JadwTMELO#=UNzE9N{[tCJb6>TN#=O#>bN}u{N{_7C
at_m2639_4178|NE of Xero Gas Station|Ambrosia|US-35|street|C|22.7||K7LvTu&mO#KYN}8cNzRW9K7hHTtP<O#KYN}8cNzRW9K9D$Tty'O#KYNzRWN{'Q8K89BTtEOO#KYN}h[N}8c8
at_m443_1158|Archipelago Apartments (N)|Bayside, Vice City||lobby|C|47.6|N?9}PZPFN}-3|NAg6PYrsN}2lN{RmN}uSUNB6BPYvWN}2lN{RmN}uSU
at_m309_963|By Gemini Tower|Bayside, Vice City|Delphino Cir|lobby|C|40.3|NRGMPBa'N}'U|NRb^PA9}N}'kN{r-NzFz,
at_m387_1340|NE of Vice City Heights Apartments|Bayside, Vice City||lobby|C|18.9|NI6OPs*EN{u*|NHf8PrmuN{t{NzI*N{{b$NK.EPr/-N{t{N}r/N{?R$
at_m1375_2943|150 m W of A Better You|Belville||street|C|18||M%*rS06YN~?nN{^YNzE98M$gHS.k4N~?nN{^YN}u{T
at_m1472_2944|240 m W of A Better You|Belville||street|C|20.3||LsloS0?&N~M>N{I,N}t:7LsmfS.pWN~N+N{G2N}suVLt_US.PWN~M}NzG?N{G2VLt(^S.FCN~N+N}suN{t'V
at_m1212_2978|N of A Better You|Belville||street|C|12.9||M9[QS4VMN~9*N}D(N}a_8M:ENS5V.N~8qNzuUNzZd8M:t+S5b8N~8qN}`QNzuV9M;DLS5AKN~8[Nz[sN}G79
at_m6778_204|130 m SE of Nola|Capri||street|C|13.6||EBy>O:IJN}u[N}mTN{1xW
at_m6679_177|230 m SE of Nola|Capri||street|C|33.2||EOMcO7&4N}s'N};kN}fv9
at_m7089_498|270 m NW of Gibson Brothers Bank|Capri||street|C|36.8||DvacOaMqN}8rN{RnN}uS8
at_m7173_447|290 m NW of Gibson Brothers Bank|Capri||street|C|31.5||Dl'{OY)gN}.RNz^PN}H)8
at_m7005_m68|By Chariot Capri|Capri||street|C|19.9||E&=4Ns*cN}=MNzaSNzoEKE%4JNrPBN}=MN}KoNzaSKE''1Np>2N}=MNzoEN}YaK
at_m6935_289|By Gibson Brothers Bank|Capri|North Cunningham Dr|upstairs|C|8|E/LXOE*>N~@'|E/2*OE)QN~oJN}u/N{l=>E.lYOEGGN~oJNzF*N{Nw>
at_m6880_294|By Nola|Capri|Beacon Cir|street|C|21||E6.3OEddN~9HNzM}N}/'=
at_m638_1393|SW of Status Auto Imports|Crosstown, Vice City||street|C|17.8||N)&aPyOZN{y$N}S(Nzh1=
at_m769_1078|SW of Vice City Pawn|Crosstown, Vice City||street|C|24.4||MsPjPOiJN{uHNzs5Nz^L8
at_m10_2352|SE of Flash FM|Decor District, Vice City||lobby|C|20.2|Nz%kR>WcN{sz|NzGeR>SsN{spN};kNzT>-NzPdR?.kN{spN{$IN}fv-N}msR?xWN{spN};kNzT>-N}:JR@/aN{spN{$IN}fv-
at_m468_m156|150 m N of Megamundo|Downtown, Vice City||upstairs|C|11.9|N?38NhRNN{oL|N>VhNgtQO+bhN}u{N{^Y,N>;kNgPcO+bhN}u{N{^Y,N>KQNiJYO+bhN{^YN}u{+N<h(NgCJN};#N{^YN}u{,N=8~NfKSN};#N{^YNzE9,N=9jNi(uO+bhNzE9N{^Y,N<s)Nh^nO+bhNzE9N{^Y,N=N7Nid5O,4cN{^YNzE9,
at_m565_129|230 m S of Downtown Metro|Downtown, Vice City||upstairs|C|13.9|N3V_O3O/N{u*|N2@HO0~`O#lPN{^YN}u{'N2N$O0NyO#lPN}u{N{^Y&N2@HO/q~O#lPN{^YNzE9'N2(0O1i_O638N}u{N{^Y$N2FNO0PQO638N}u{N{^Y$
at_m857_m98|310 m E of Euroform Automotive|Downtown, Vice City||upstairs|C|9.6|Mh_DNoPoN{zc|MhGvNo<oO'7#N{^YNzE9#
at_m805_m431|By Heath Tower|Downtown, Vice City||upstairs|C|20|MnQpNBg+N{sz|Mo'9NC;PO3gYNzYUNzw1#Mo=ENCitO3gYNzw1N}a_#Mo}(NC#8O3gYN}a_N}D(#MpL5ND7#O3gYN}a_N}D(#MoS=NCZQO4.?N}a_N}D(#
at_m410_m506|By ShoreFront|Downtown, Vice City||upstairs|C|20.5|NC}5N9{4N{{n|NEs^N9k$O39#N{I,NzFz'NF>(N:s5O39#N}t:N{I,&
at_m792_459|By The Vault|Downtown, Vice City||lobby|C|50.7|MqkqO_-[N}-3|Mp[nOZ[fN}*&N}u{N{^Y$Mp~(O`'JN{tqNzE9N{^Y$
at_m485_327|E of Downtown Metro|Downtown, Vice City||lobby|C|24.5|N8q?OI~EN{}y|N<GeOIugN{~fN}u{N{^Y/N:%COHbsN}'7N}u{N{^Y/N9hiOCx<N{~fN{^YNzE9$N<K+OD7.N{~fN}u{N{^Y/N<uSOEK#N{~fN{^YNzE9$N=ZWOE^4N{~fN}u{N{^Y$N:9WOFPEN{~fN{^YN}u{$N=c@OF>QN{~fN}u{N{^Y/
at_m866_321|SW of The Vault|Downtown, Vice City||upstairs|C|23.7|Me`*OH}ON{u*|MgAgOI5OO&56Nzh1N}S($MgqwOI=CO&56N}S(Nzh1/Mh,OOI[mO&56N}u{N{^Y#MbNeOE@6O&78N{^YNzE9/Max<OE[3O&78N{^YN}u{$Me/kOG[oN}RdN{^YNzE9*Mh7POIdjO%nPNzh1Nzh1$Mc6tOECWO%pRN}u{N{^Y$
at_m2958_m4076|SW of Hamlet Thrift|Hamlet||street|C|34.7||Jj77I4#vN{n-Nz[mN}G/X
at_m2294_m5518|Jason's House|Key Lento||street|C|20.4||Ke+EG0*-N{vSN{^YNzE9CKe+EG.x5N{vSN{^YN}u{Y
at_m2222_m5467|NE of Jason's House|Key Lento||street|C|26.4||Kn18G6PcN},2N};WN}g%8Kni2G61lN},(N};WN}g%8
at_m2748_m6202|NE of Leonida Key Lento Mini-Mart|Key Lento||street|C|21.8||K)d}F2a#N}%+NzanN}L3T
at_m898_1272|SE of Aline's Thrift Store|La Perle, Vice City||street|C|15.4||Mc7#Pj51N}*xN}u.N{Nv8
at_m1297_452|N of Rosita's Cuban Cafe|Little Cuba, Vice City||upstairs|C|13.9|M.kLOYyYN{m6|M.uvOY^}N}?oN{r-NzFz#M0CvOZ.AN}?oN}t:N{r--
at_m1047_6384|SE of Reynold's Pharmacy|Millport||street|C|38.4||MNH{X%TAO$SlN}t:N{r-9
at_1777_212|170 m E of Sixth & Harper|Ocean Beach, Vice Beach||lobby|C|23|QO6.O;s5N}3w|QO%1O;I+N}4XN{^YNzE90QO%1O<@~N}4XN{^YN}u{0
at_1362_263|190 m SW of Vice Beach Police Department|Ocean Beach, Vice Beach||upstairs|C|3.1|Pv&>OAv<N}%?|PuWROAueN~/HN}S(Nzh1*Pt}XOBd=N~/HNzh1N}S(4PuVGOASMO({<N}S(N}S(*Pv(JO@pAO({<N}S(N}S(*PtU3O@[.O({<Nzh1Nzh1*Pu=lO@ZKO)}2N}S(N}S(#PuE,OAN4N~/HN}S(N}S(*
at_1310_305|200 m SW of Vice Beach Police Department|Ocean Beach, Vice Beach||upstairs|C|17.4|PoyfOHo$N{}y|Po)hOG19O)THNzh1Nzh1*
at_1885_m109|E of Adelphila Jewelry|Ocean Beach, Vice Beach||lobby|C|4.8|Q_:bNlhtN{ro|Q^W8NmnoN{rYN}u{N{^Y#QY@BNm@kN{rYN{^YNzE9ZQZp3Nm@kN{rYN{^YNzE9ZQZ*iNm@kN{rYN{^YNzE9ZQ[XXNm@kN{rYN{^YNzE9ZQ[6tNm[hN{rYN{^YNzE9Z
at_2067_966|E of Black Spot Tattoo|Ocean Beach, Vice Beach||upstairs|C|4.9|Qub4P?NuN}'U|QuS1PA_DN~Z7N}u{N{^Y3Qt/JPB15N~Z7NzE9N{^Y)Qt/JPB}VN~Z7NzE9N{^Y3Qu#{PB}VN~Z7N}u{N{^Y3Qsl`PBM=O'(<N{^YNzE93Qs-~PC>aO'(<NzE9N{^Y3Qs~QPC>aO'(<N}u{N{^Y3QrtiPBM=O'U7N{^YNzE93
at_880_1276|E of Heathcliff Heights|Ocean Beach, Vice Beach||street|C|31.9||P6fvPjb^N{~ZN{zgNzHo[
at_1818_70|N of Adelphila Jewelry|Ocean Beach, Vice Beach||upstairs|C|5.9|QQ~?O)u5N})m|QT1lO)O/N}xJN{r-N}t:^QSy%O(7jN}xJN{I,NzFz^QT-*O*4oO#vpN{r-N}t:#
at_1582_583|NW of U.S. National Mail Service|Ocean Beach, Vice Beach||street|C|25||Q6EBOl47N}&TN{hGN}uS=
at_1955_1190|SE of Larry's Lagoon|Ocean Beach, Vice Beach||lobby|C|50.8|QgnNP`<BN}R:|QgMwP_qdN}RnNzE9N{^Y#QgX&P_$SN}RnNzE9N{^Y-Qj&#P^z:N}8RN}u{N{^Y#Qf3*PXhtN}2LN{^YNzE9#Qjx7P_V_N}1kNzE9N{^Y#
at_1361_1260|SW of Effluvia|Ocean Beach, Vice Beach||upstairs|C|18.2|PuP-Phb`N{xK|PuOjPhb6N}K)N{^YN}u{#
at_1620_m172|W of Alpha|Ocean Beach, Vice Beach||upstairs|C|27.6|Q<WnNf'/N}%?|Q;,BNe}3O+K3N{^YN}u{#
at_m1063_m1726|460 m S of Grand Majestic Gym|Peacock Bay, Vice City||street|C|28.3||MLKvLQjYN}%_NzL%N}*&P
at_m1243_m1418|90 m N of Metro|Peacock Bay, Vice City||lobby|C|45.5|M49}LzugN}8H|M5b2LzaGN}8}N};kN}fv,M5F6LyXAN}8}N{$INzT>,
at_m6493_2859|NW of Dirt Merchant|Port Gellhorn||street|C|36.4||EhvIS%^&N}=9N}H5N}^X9
at_m1486_895|NW of Bump & Grind|Rockridge, Vice City||upstairs|C|17.7|Lr,XP8{#N{}y|Lr+WP8`0O#:>NzFzN{I,$Lr*lP7ZkO$$eN{r-NzFz$
at_m1372_m481|150 m NE of Pawn City|Salton, Vice City||lobby|C|13.6|M%2<N<x8N}&J|M%MWN<uiN}&jN}3+NzOj#
at_m1498_m301|E of VCIA Metro Mover Station|Salton, Vice City||street|C|12.5||LpT(NSXsN{~fNz^:NzsMKLqq.NQtqN{~ZNz^:NzsMK
at_m1391_m446|N of Pawn City|Salton, Vice City||upstairs|C|14.9|M#BNNAtmN},(|M#(hNA<?O%_#N}kJN}3+#
at_m1354_m1045|W of Vice Seven Condos|Salton, Vice City|SW 8th Ave|street|C|5.9||M'cKMNcBN}1KN}*6N}o.K
at_m1129_m2040|530 m E of Payday Loans Store|Southside, Vice City||lobby|C|56.1|MDCbL*X*N}Dj|MD,?L*(TN}EANzPcN{+4)MEK?L*.<N}EAN}YyN}KQ3ME2NL)^MN}EAN}j?N{*k3
at_m1173_m2670|560 m SE of Peewees|Southside, Vice City||street|C|28.7||M>QbK3VpN{{DNzaSNzoE_
at_m1663_m2052|By Payday Loans Store|Southside, Vice City|El Joven Blvd|street|C|16.9||LYhEL(X@N}0tNzE;N{Z:=
at_m1394_m2256|NE of Peewees|Southside, Vice City||street|C|13.7||L~ZSKip4N}1uN}u{N{^Y8
at_m655_m1302|210 m SE of Fircroft Capital|Tequesta, Vice City||upstairs|C|7.7|N#<+M-:PN{oL|N&uaM.6KO(1:N{?RN}r//N%H?M-=_O'FpNzYUNzw1$N(asM.HIO'FpN{{bNzI*$
at_m1058_m1330|60 m S of Grand Majestic Gym|Tequesta, Vice City||lobby|C|46.6|MNXwM*M4N}&J|MM/MM*l=N{~fN{63NzL%-MMiSM+'sN{~fN{63NzL%#MLtUM+qAN{~fNzL%N}*&#
at_m617_m788|By Aurum Condos|Tequesta, Vice City|Catalan Blvd|upstairs|C|12.9|N-}uMpSZN{u*|N+d5Mq0tO0'(N}6ZNzQO$N,SwMrm^O0'2N{)XN}ie/N+}mMrR/O0'(N{)XN}ie*N+8qMr(uO0'(N{)XN}ie$
at_m679_m826|By Tech Point|Tequesta, Vice City|Catalan Blvd|upstairs|C|20.8|N$d(Mm+sN{v5|N#sLMlI6O$qtN}6ZNzQO*N$2>Mld1O0'(N}6ZNzQO*N#N3MlyPO$qtNzQON{)X*N$')MmCmO0'(N}ieN}6Y*M~}BMnB7O$qtN{)XN}ie*N#ErMnF1O0'(N{)XN}ie*N#/ZMmZZO$qtNzQON{)X*M~RvMmG3O0'(N{)XN}ie*
at_m470_m797|By Tequesta Tides Hotel & Spa|Tequesta, Vice City||lobby|C|46.2|N>cSMq1aN{ro|N><bMp%@N{sPN{65NzL$E
at_m1104_m1187|NW of Grand Majestic Gym|Tequesta, Vice City||upstairs|C|31.9|MG7gM:K`N}/I|MG>NM<pMO,?XN}o4N{63$MFViM<}yO,?XN{63NzL%/MG=cM=DJO,?XN}o4N{63$MFPWM?LFO$ziNzL%N}*&$
at_m1009_m1326|SE of Grand Majestic Gym|Tequesta, Vice City||lobby|C|58.7|MRgLM+IWN{yV|MS?%M+7YN{ylN}o4N{63,
at_323_1128|Heathcliff Heights|Vice Beach|Rialto Cswy|lobby|C|13.5|OHFmPV@NN}$4|OILRPV,dN}$^N}r/N{{b3OE){PTw~N}$^NzI*N{?R3OI?EPUdSN}$^N{{bNzI*3OEJ,PTa)N}$^N{{bNzI*3
at_m2348_m734|W of X Hotel|Vice City||lobby|C|19.4|KbB#MwH}N{u*|K^6wMwzpN{k^N{^YNzE9#K^rUM{Q9N}m~N{^YNzE9#KWp&Mue[N}ugN}u{N{^Y#KVPOMv4iN}u[NzE9N{^Y/KWxLMtMfN}ugN}u{N{^Y/
at_m53_3262|170 m N of Vice City Casino|Vice-Dale County||street|C|19.5||NtxRSXFkN}$rN}P+N}UvVNvEQSY?mN}$}NzecN}PQ7
at_m96_3302|200 m N of Vice City Casino|Vice-Dale County||street|C|21.6||NoMVS_PpN}$rN}P+N}UvVNpwAS`J+N}$}NzecN}PQ7
at_22_3191|NE of Vice City Casino|Vice-Dale County||street|C|19.5||O#G-SOS9N}$rN}P+N}UvVO$q6SPL1N}$}NzecN}PQ7
at_149_3487|200 m W of Coral Wharf Hotel & Marina|Waning Sands||street|C|18.9||O3FdSvv_N{}eN}umN{VfVO5&@SvF9N{}eN{dsN}uk7
at_140_3435|210 m W of Coral Wharf Hotel & Marina|Waning Sands||street|C|19.8||O2>qSp9ZN{}eN}srN{F}VO3qESoOiN{}eN{u$N}sd7
at_m315_3793|240 m SW of Evergreen Mall|Waning Sands||street|C|35.8||NQuHTBNVN}IEN{Y-NzE>`
at_96_3461|250 m W of Coral Wharf Hotel & Marina|Waning Sands||street|C|17.7||O,g$SsYEN{}eNzG5N{sMVO+3mStAjN{}oN{GCNzG;7
at_m344_3755|280 m SW of Evergreen Mall|Waning Sands||street|C|24.1||NN:&T=^kN}W?N}cDNzyc`
at_m495_4263|400 m NW of Evergreen Mall|Waning Sands||street|C|19.2||N;2oU$peN}.*NzHjN{@`VN9KvU$s4N}.4N{ykNzHW7
at_m472_4478|560 m NW of Evergreen Mall|Waning Sands||street|C|21.7||N>%~U@%NN}8HN{}[NzIAVN>'kU>>aN}8HN}r&N{})7
at_344_4417|NE of Evergreen Mall|Waning Sands||lobby|C|42.7|OL(_U9rFN})m|OL'RU8?hN}*XN}.YNzMlaOKkeU7P(N}*XN}.YNzMl0OKW{U94pN}*XN}.YNzMl0OJJ1U;z.N})WN{1YNzMl0OK(6U=J&N})WN}.YN}mHa
at_144_3578|NW of Coral Wharf Hotel & Marina|Waning Sands||street|C|27.4||O2ktT'>MN{}eN}sMN{v1V
at_m370_4391|NW of Gas Station|Waning Sands||street|C|19.7||NJy?U4}KN}-QNzHjN{@`VNI7PU4~VN}-[N{ykNzHW7
at_m283_3735|S of Evergreen Mall|Waning Sands||street|C|20.5||NUq@T;/4N}ZBN}fvN{$I=NS4CT;x?N}TzN{=4NzIf`
at_25_3715|SE of Evergreen Mall|Waning Sands||street|C|23.4||O#mGT8[ON{}eN{E(N}sMVO#tdT:B*N{}eNzGZN{E[7
at_m439_4281|W of Gas Station|Waning Sands||street|C|21.6||NB3?U''-N}-gN}rJN{zTVNCu.U'%~N}-qN{AIN}r[V
at_1745_2170|80 m NW of The Azure|Washington Beach, Vice Beach||lobby|C|19.2|QL`1R'sBN}.>|QJu^R'Z?N}.4NzYUNzw1#QNk&R)cnN}.4Nzw1N}a_#QOPHR*5sN}.4Nzw1N}a_-QPwXR*g)N}.4Nzw1N}a_#QPUVR)x;N}.4N}D(NzYU#QL%HR'`cN}.4NzYUNzw1#QK5;R(9EN}.4NzYUNzw1#
at_1654_2413|S of Crimson Palms Condos|Washington Beach, Vice Beach||lobby|C|11.2|Q>cLRE?VN}&J|Q?MkRF?KN}+;NzlGN}W+6Q@+(RF;QN}'AN}dDN}?}bQB#PRBQcN}+;N}$NNzJ26QB5dRC%hN}'7N}dDN}?}M
at_1840_1855|SW of La Vilette|Washington Beach, Vice Beach||lobby|C|12.7|QVSxQXZ5N}1a|QV~DQXr#N}28N}qyN{>mZ
at_m4987_m3318|By The Good Place|Watson Bay||street|C|18||Gu,pJ:hdN{wJN}XpN}LmX
at_m4999_m3378|SW of The Good Place|Watson Bay||street|C|30.3||GsThJ32IN}%+N}YaN}Ko;
]]
local MODELS = {
    "mint_door_36x_1m1_xx_b", "mint_door_40x_1m1_xx_b", "mint_door_17x_1m1_xx_b", "mint_door_41x_1m_xx_b",
    "mint_door_41x_1m1_xx_b", "mint_door_07x_1m1_xx_b", "mint_door_15x_1m_xx_b", "mint_door_37x_1m1_xx_b",
    "mint_door_30x_1m_xx_b", "mint_door_30x_1m1_xx_b", "mint_door_36x_1m_xx_b", "mint_door_26x_1m1_xx_b",
    "mint_door_40x_1m_xx_b", "mint_door_28x_1m1_xx_b", "mint_door_20x_1m_xx_b", "mint_door_44x_1m1_xx_b",
    "mint_door_15x_1m1_xx_b", "mint_door_37x_1m_xx_b", "mint_door_26x_1m1_fr_b", "mint_door_16x_1m1_xx_b",
    "prop_am_door_res_01a_r", "prop_am_door_res_01a_l", "prop_am_door_res_02a_l", "prop_am_door_com_01a_r",
    "prop_am_door_res_03a_r", "prop_am_door_com_03e_l", "prop_am_door_res_07a_l", "mint_door_39x_1m1_xx_b",
    "prop_am_door_com_06d_r", "prop_am_door_com_06c_l", "prop_am_door_com_06a_l", "prop_am_door_res_08a_r",
    "prop_am_door_res_04a_l", "prop_am_door_com_01a_l", "mint_door_36x_1m1_ut_b", "prop_am_door_com_03b_l",
    "prop_am_door_com_06a_r", "mint_door_28x_1m1_fo_b", "prop_am_door_com_06d_l", "mint_door_27x_1m_xx_b",
    "prop_am_door_res_07a_r", "prop_am_door_res_02a_r", "mint_door_16x_m825_xx_b", "prop_am_door_com_23a_l",
    "prop_am_door_com_17b_l", "prop_am_door_res_12a_r", "mint_door_40x_1m1_st_b", "mint_door_53x_1m_xx_b",
    "mint_door_27x_1m1_xx_b", "prop_am_door_res_03a_l", "mint_door_39x_1m1_fr_b", "prop_am_door_res_03b_r",
    "prop_am_door_res_06a_l", "prop_am_door_res_16a_l", "prop_am_door_res_04a_r", "mint_door_20x_1m1_fr_b",
    "prop_am_door_res_10a_r", "mint_door_20x_m825_xx_b", "prop_am_door_res_13a_r", "prop_am_door_res_17a_l",
    "mint_door_28x_1m_xx_b", "mint_door_16x_1m_xx_b",
}
local OF = "aichi_z126=at_1498_2641 bldg_1208_2175_z2=at_1198_2185 bldg_1357_270_z12=at_1362_263 bldg_1447_1982_z4=at_1447_1982 bldg_1882_1059_z4=at_1886_1059 bldg_1885_1059_z4=at_1886_1059 bldg_1936_1781_z28=at_1933_1778 bldg_1941_1782_z28=at_1933_1778 bldg_2019_1135_z12=at_1955_1190 bldg_2019_1135_z15=at_1955_1190 bldg_329_4464_z7=at_344_4417 bldg_m1009_m1326_z2=at_m1009_m1326 bldg_m1040_1112_z5=at_m1040_1112 bldg_m1100_m1448_z2=at_m1105_m1450 bldg_m1112_m1478_z2=at_m1105_m1450 bldg_m1554_587_z3=at_m1560_598 bldg_m2626_972_z4=at_m2637_993 bldg_m2707_977_z3=at_m2707_978 bldg_m2718_978_z3=at_m2707_978 bldg_m2_2359_z37=at_m10_2352 bldg_m467_m243_z138=at_m462_m249 bldg_m489_4469_z5=at_m472_4478 bldg_m685_799_z16=at_m682_761 bldg_m7232_168_z6=at_m7232_168 bldg_m7240_164_z5=at_m7232_168 bldg_m7551_1956_z2=at_m7548_1960 bldg_m7556_1961_z2=at_m7548_1960 bldg_m7566_1973_z2=at_m7548_1960 bldg_m812_m1114_z2=at_m812_m1114 gemini_tower_z43=at_m309_963 gemini_tower_z43_2=at_m309_963 heath_tower_z3=at_m769_m397 heath_tower_z3_2=at_m769_m397 heathcliff_heights_z3=at_323_1128 juliet_terrance_apartmen=at_m1436_m1241 la_vilette_z107=at_1890_1960 megamundo_z2=at_m462_m249 nola_z13=at_m6880_294 parlor_apartments_rockri=at_m1322_717 parlor_apartments_z4_2=at_m1322_717 randy_s_big_gas_mart_z2=at_m4901_m3396 randy_s_big_gas_mart_z2_=at_m4901_m3396 shiloh_apartments_z4_3=at_1777_212 tech_point_z125=at_m679_m826 tech_point_z125_2=at_m679_m826 tech_point_z33=at_m679_m826 tequesta_tides_z43=at_m506_m806 tequesta_tides_z43_2=at_m506_m806 tower_1503_m64_z73=at_1480_m40 tower_1984_1135_z27=at_1955_1190 tower_m446_m877_z43=at_m465_m869 tower_m617_76_z2=at_m617_76 uncle_jack_s_liquor_z17=at_m6382_3866 venture_apartments_z2=at_m1324_630 venture_apartments_z23=at_m1324_630 venture_apartments_z23_2=at_m1324_630 venture_apartments_z23_3=at_m1324_630 vice_seven_condominiums_=at_m1045_m1049"
local CELL = 64
local ROOFS = [[

-119:30=452 443 98
-117:6=551 477 107;557 475 107;572 575 107;603 594 112;615 565 112
-117:10=484 292 107;486 298 106
-116:4=606 343 107;612 374 107
-116:8=94 397 107;98 392 107
-115:4=3 341 102;71 416 102;75 411 102
-111:3=576 64 220
-111:72=435 423 296;498 361 296;504 289 303
-110:-2=533 273 111;533 273 141;533 273 171;533 273 201;533 273 231;533 273 261;533 273 291;533 273 321;533 273 351;533 273 381
-110:-1=177 58 111;177 58 141;177 58 171;177 58 201;177 58 231;177 58 261;177 58 291;177 58 321;177 58 351;177 58 381
-110:3=493 238 180
-109:4=341 371 182;348 400 168;352 277 182;356 245 182;360 209 182;363 171 182;367 401 182;418 408 182;435 392 182;447 289 182;451 257 182;456 221 182;462 184 182
-108:2=531 434 187;544 424 187;558 412 187;573 400 187;614 604 191
-108:61=129 107 131;238 396 131;293 468 101;293 468 131;305 483 101;305 483 131;348 539 101;348 540 131;401 483 101;402 487 131;404 611 131;445 519 101;460 539 101;500 591 101;500 591 131;500 592 161;513 611 101;515 610 131;515 610 161
-108:62=514 115 101;514 115 131;525 131 101;526 130 131;570 43 101;570 43 131;570 187 101;581 202 131;611 95 101;617 163 161;625 114 131
-107:2=10 484 181;12 588 191;44 574 191
-107:5=172 113 193;346 65 154;465 244 167
-107:11=215 90 156
-107:62=40 331 131;40 331 161;64 239 131;81 239 131;96 258 101;96 258 131
-106:-4=327 424 121;333 422 121;345 522 121;376 542 126;389 513 126
-106:4=514 209 159;517 205 159;520 200 159
-104:3=225 619 360
-104:7=331 384 170;357 382 170;383 379 170
-103:67=489 388 113
-89:105=383 339 182;525 462 162;525 462 163;579 436 162
-85:-18=207 598 477;207 598 478
-84:-19=502 465 607
-84:23=354 611 319;394 639 385
-84:25=261 481 319;304 458 385
-83:22=638 330 319
-83:26=460 576 331;485 535 397
-82:-20=119 97 443
-82:22=9 377 385
-82:25=331 427 308;359 387 374
-82:87=40 51 2042
-81:27=2 383 411
-81:29=216 100 365;264 96 431
-80:24=617 141 403
-79:24=5 102 337
-79:26=130 127 411;169 99 345
-79:29=539 32 444;579 59 378
-61:134=117 231 109
-59:37=610 192 246
-58:37=2 292 246
-56:-19=33 79 133;40 120 128;40 120 129;71 44 133;85 122 133;119 64 133;126 105 128;126 105 129
-50:-18=162 464 153;198 212 108;220 216 153;247 197 108
-49:-19=49 331 153;49 346 108;49 347 107
-48:53=301 343 456
-47:52=319 616 333;319 616 417;319 616 501;319 616 585;319 616 669
-47:53=228 5 735;234 444 601;243 549 601;347 55 611;355 150 611;364 246 611
-47:54=252 16 601
-42:-95=386 511 169;414 478 299;415 478 299;418 478 379;418 479 379
-42:-56=243 502 137;243 507 137;244 512 137;347 469 137;347 474 137;348 479 137;431 639 144;504 505 144;534 630 144;570 626 144;600 494 144;607 622 144;637 490 148
-42:-55=183 30 144;219 26 144;255 22 144;292 18 144;344 14 132;366 16 146;384 24 142
-41:-56=3 618 144;25 503 144;27 520 144;32 551 144;33 581 144;35 598 144
-40:11=511 635 83
-39:-13=29 599 173;94 599 173;159 599 173;177 426 88;426 426 88;445 599 173;510 599 173;575 599 173;615 105 89;615 105 90
-39:-12=178 132 88;426 132 88;444 324 89;444 325 90
-38:-13=11 90 90
-37:-12=228 37 371;298 37 382;299 37 382
-37:-10=505 72 221;505 72 222
-35:-15=437 122 161
-35:-13=292 594 337;292 599 336;292 604 337
-35:-10=4 632 230
-32:-34=157 324 118;165 318 118
-32:109=612 113 597;613 136 597
-32:110=250 28 439;254 51 439;404 12 439
-31:109=70 187 589;102 185 589;127 118 597;549 207 592;556 184 592;572 226 556;577 228 555;581 229 556;609 283 555;623 287 555;623 287 584
-30:-16=536 382 86;571 406 156;571 406 157
-30:16=406 122 182;407 142 182;419 107 173;423 155 182;439 105 182;443 154 182;454 118 182;456 138 182
-30:109=14 297 555;14 297 584;28 301 555;28 301 556;61 242 592;378 417 569;393 399 569;415 519 561;440 540 561;504 507 569
-29:-39=270 601 116
-29:-38=136 68 115
-28:-38=243 131 152;246 122 152
-28:6=75 517 95;218 530 95
-27:-9=637 197 112;637 197 113
-26:-10=173 583 113;174 583 112
-26:-9=8 260 112;8 260 113;184 6 113;185 6 112
-26:-5=562 552 253
-25:-6=349 636 253
-25:-5=78 597 264;106 619 264;176 470 264;203 492 264;245 524 264;273 343 264;287 556 264;301 365 264;315 577 264;342 397 264;384 429 264;412 450 264
-25:-4=147 11 264;189 43 264;217 64 264;288 463 188;426 475 148;451 443 108;451 443 188;473 52 191;475 512 147;499 480 108;499 480 188;561 300 108;597 551 188;609 337 108;627 637 188;635 618 188;638 582 188
-25:-3=618 34 188;621 17 188
-25:9=354 240 86;362 212 86;434 165 109
-25:17=441 547 180;488 552 180
-25:18=467 240 180;533 268 179;533 440 179
-24:-4=6 602 188;81 473 188;102 476 188;115 462 188;132 449 188;150 438 188;165 431 188;190 544 188;194 447 188;198 563 188;200 527 188;208 508 188;214 488 188;217 471 188
-24:-3=1 59 188;30 74 188;46 67 188;64 56 188;80 43 188;93 29 188;115 32 188;241 327 188
-24:13=495 597 267
-24:18=347 268 179;347 440 179
-23:-20=434 420 509
-23:-19=289 135 522
-23:1=634 306 169;634 318 169;638 295 169
-22:-35=439 597 898
-22:-34=414 20 898
-22:-33=478 170 888;501 104 898
-22:-32=436 293 898;478 302 898
-22:-25=484 43 165;484 44 167
-22:-19=383 482 522
-22:-17=539 428 131;539 428 311;539 428 341
-22:-16=617 204 371
-22:-8=169 578 426;315 402 427;315 402 428;339 218 428;343 220 427;348 222 428
-22:1=0 329 169;6 286 169;9 339 169;17 281 169;30 280 169;41 285 169;56 340 169;62 302 169;65 331 169;73 322 169
-22:9=215 463 8196;261 463 8196;288 391 8198;288 445 8198;297 418 8198;545 487 272;572 358 92;572 358 152;572 358 182;572 358 212;572 358 242;572 358 272;589 527 272;619 426 305;622 423 304;625 420 305;634 566 93;634 567 272
-21:-25=169 180 173;170 180 172
-21:9=38 607 272;39 606 93;69 394 93;158 475 93;202 515 93;247 554 93
-21:10=83 7 272;84 7 93;127 48 272;213 96 93;213 96 242;213 96 272;287 0 93;287 0 242;287 0 272;331 229 91;380 166 305;383 163 304;386 159 305;444 197 205;444 198 84;444 198 114;444 198 144;444 198 174;444 198 204;444 198 234;444 198 264;445 197 85;445 197 115;445 197 145;445 197 175;445 197 235;445 197 265
-21:11=165 175 427;166 175 427;206 302 427;213 247 426;222 281 426
-21:12=378 544 121
-21:13=590 73 121
-21:16=433 401 196
-20:-27=129 454 110;133 464 110
-20:-23=264 473 222;587 302 1478;587 302 1479
-20:-7=376 394 113;376 395 113
-20:-5=604 630 185
-20:-4=614 29 185
-20:12=62 394 121
-19:-31=504 16 877;628 37 877;629 41 877;630 45 877
-19:-23=118 362 1639;118 362 1719;119 365 1638;119 365 1718;121 369 1639;121 369 1719;191 321 318;191 321 319
-19:-5=8 613 185
-19:-4=1 40 176;1 41 176;11 44 185;27 16 185
-19:18=483 241 109
-19:19=340 259 122
-18:-33=204 625 888;205 629 887;206 633 888
-18:-32=129 5 887;129 6 888
-18:-23=400 67 885;411 161 885;416 160 885;421 158 885
-18:-19=374 337 924;374 337 925;465 401 988;465 401 989;493 480 924;493 480 925;522 554 342
-18:-15=527 252 402
-18:-6=354 450 239;493 522 1310
-18:-3=294 25 227
-18:-2=329 223 95
-18:14=600 459 146;618 311 104
-18:101=437 170 348;445 141 348;461 136 348;483 141 348;504 147 348;527 153 348;530 195 348
-17:-21=367 296 1403
-17:-20=273 226 405;330 257 405;380 246 414;443 213 412;485 199 405;489 197 405;494 196 405;558 181 414;604 157 405
-17:-17=466 437 1202
-17:3=620 574 471;621 569 471;623 564 471
-17:13=148 569 174;148 569 175;213 459 175;218 462 174;222 464 175
-17:14=15 342 104;333 630 116;434 235 175;436 238 174;438 242 175;548 171 175;550 175 174;553 180 175
-17:15=108 40 206;113 41 206;117 42 206;159 50 206;163 51 206;167 52 206;430 87 206;435 88 205;439 89 206
-17:17=511 339 220;511 340 219;533 392 231;533 392 232
-16:-21=21 614 371
-16:-20=22 136 405;49 126 405;69 119 405;73 117 405;78 116 405;104 106 405;451 368 446
-16:-13=443 504 342;447 503 342;451 502 342;607 579 1295;607 579 1296
-16:15=65 178 205;70 179 205;75 180 205;88 82 116
-16:16=235 158 110;235 313 110;235 468 110;310 170 110;310 170 111;310 324 110;310 324 111;310 480 110;310 480 111
-16:23=407 134 95;410 197 95
-15:-29=550 498 85
-15:-20=131 429 126
-15:-16=101 369 218;103 374 218;105 379 218
-15:-11=96 379 100;119 424 100;121 434 100
-15:4=496 353 442;496 357 442;496 362 442;560 475 442;565 474 442;570 475 442
-14:-25=286 330 1205;289 326 1205;292 322 1205
-14:-22=341 528 310;343 533 310;345 537 310
-14:-13=238 235 1054
-14:-9=173 235 294;173 235 295;296 58 294;296 58 295
-14:-3=95 489 964;99 489 964;103 489 964
-14:-2=95 33 964;99 33 964;103 33 964;399 358 521;430 289 521;435 289 521;439 264 400;440 289 521;495 196 521
-14:1=160 71 1520;160 76 1519;160 81 1520;279 507 126;413 84 200;438 68 200;447 604 214;463 52 200;488 36 200;557 19 110;561 149 110
-14:4=112 492 140;117 488 140;120 484 140;153 451 140;295 634 440;298 632 440;301 629 440
-14:5=71 96 140;75 93 140;79 88 140;260 120 440;264 123 440;268 127 440
-14:12=442 470 82;442 470 162;470 33 63;522 470 63;522 470 103;522 470 143;523 470 63;523 470 103;523 470 143
-14:21=427 449 153;518 533 91;518 533 184;610 616 122;610 616 123;610 616 215
-14:22=622 354 215
-13:-22=407 141 121;407 141 171;407 141 221
-13:-21=377 458 271;377 464 270;381 468 271
-13:-18=125 301 1550;130 299 1550;135 297 1550
-13:-17=469 68 434;473 66 434;478 65 434
-13:-7=307 124 1543;587 549 305;587 553 304;588 557 305
-13:-5=469 514 101
-13:-4=585 239 101
-13:5=386 563 269
-13:6=356 454 269;568 251 268
-13:12=292 103 60;292 181 60;301 103 60;301 181 60;487 253 224;491 254 223;495 255 224;544 246 229;573 78 240;575 69 240;584 212 240;627 335 229
-13:22=23 309 153;23 309 154;145 176 122;145 176 123;191 125 184;191 125 185
-12:-24=359 608 564;384 607 534
-12:-23=284 103 534
-12:-21=90 390 221;90 391 121;91 390 171
-12:-20=239 221 957;240 221 956
-12:-16=249 610 1615;253 609 1615;257 607 1615
-12:-7=10 3 183;223 313 214;225 317 214;225 322 214;262 354 455;267 354 455;272 353 455
-12:-4=445 200 245
-12:-3=97 164 494;101 525 504;481 386 562;481 386 563;546 483 443;547 482 522;547 482 523
-12:1=639 175 480
-12:2=639 188 480
-12:4=271 514 536
-12:5=501 601 268;516 571 268
-12:6=300 363 268;414 444 267;414 444 268
-12:15=393 313 119
-12:19=44 307 81;44 307 82
-11:-21=285 349 535;446 433 535;526 401 595;526 402 595;618 463 535
-11:-13=77 94 1219;77 94 1220;187 170 1279;187 170 1280
-11:-10=160 467 1396
-11:-3=121 556 443
-11:-2=184 38 987
-11:10=516 194 83;517 255 108;517 255 109;533 149 82;563 149 82
-11:11=31 629 482
-11:12=14 186 482;14 187 482;149 70 482;203 292 101
-11:19=111 140 146
-10:-22=47 595 589;47 595 590;171 560 560;172 560 559
-10:-15=105 250 1398;133 339 1398;137 337 1398;141 336 1398
-10:-13=168 554 1279;168 554 1280;361 578 1219;361 578 1220
-10:-10=408 606 1829;578 471 541;583 471 541;588 470 541
-10:-9=440 9 1829;441 9 1829;513 28 1822;523 27 1822
-10:1=1 268 1735;1 268 1736;97 346 250;102 345 250;107 346 250;167 346 250;172 345 250;177 346 250;625 572 250;625 577 250;625 582 250
-10:2=625 2 250;625 7 250;625 12 250
-10:11=167 359 261;195 67 301
-10:17=16 452 81;231 364 81;446 41 76;491 86 76
-9:-13=585 426 1579;587 425 1579
-9:-9=99 146 1822;110 106 1822;112 102 1822;114 99 1822;136 94 1822;143 342 541;146 344 541;150 346 541;310 256 1823;316 265 1823;376 309 1829;377 309 1829;431 308 1829
-9:-8=296 61 701
-9:0=298 296 1039;298 301 1039;298 306 1039;535 353 1040;535 358 1040;535 363 1040
-9:1=62 475 1736;62 476 1736
-9:2=54 251 80;99 251 80;143 251 80;302 609 104;372 609 104
-9:8=544 507 354
-9:10=599 360 108;605 349 188;607 346 208;608 344 227;609 341 247;611 339 267
-9:11=314 177 207;322 217 207;324 175 207;331 215 207;344 187 207;346 192 207;346 197 207
-9:23=617 564 410
-8:-14=471 354 1788;474 357 1788;477 360 1788;565 229 430
-8:-13=2 510 1579;39 368 431;78 212 426;481 357 1634
-8:-8=106 470 2437;107 475 2437;108 480 2437;236 447 2437;237 452 2437;238 457 2437
-8:-5=237 377 813;237 377 886;238 376 846;245 331 845;245 332 813;248 312 886;248 411 806;248 411 846;250 308 844;262 238 806;273 416 886;274 164 886;274 168 844;279 145 805;279 145 845;285 418 806;286 99 886;286 100 806;286 100 846;301 421 845;308 71 806;308 71 846;318 424 806;333 75 886;345 77 805;354 430 806;361 80 845;371 433 846;378 83 806;385 336 1102;387 436 806;414 89 806;423 442 806;431 92 846;440 445 845;447 95 806;456 448 805;468 451 886;483 102 806;493 455 806;493 455 846;500 105 845;515 426 806;515 426 846;515 426 886;516 107 806;524 374 805;524 374 844;527 356 885;528 109 886;539 287 885;551 218 885;553 114 806;553 114 846;555 200 805;555 200 844;564 148 846;564 148 886;564 149 806
-8:-4=310 141 1376;328 150 1375;328 150 1376;457 154 251;457 180 251;457 180 274;457 206 251;458 175 251;458 185 251;462 7 1376;472 7 1376
-8:-3=381 513 915;381 517 915;381 521 915
-8:4=347 348 474;377 511 479;377 516 478;377 521 479;397 416 474;401 404 474;401 408 474
-8:6=122 122 450;124 118 450;127 114 450;171 119 1694;174 121 1693;178 123 1694
-8:8=51 472 1754;113 172 1715
-8:10=163 637 137;167 631 185;168 589 267;170 584 267;171 625 234;173 580 267;190 632 201;198 618 87;198 618 147;198 618 207;203 609 87;205 566 233;205 606 147;205 606 185;206 605 87;206 605 208;208 560 185;208 600 87;212 553 137;213 591 87;213 591 147;213 591 207;216 546 87;220 579 201;226 570 88
-8:11=159 4 87;186 0 88
-8:18=511 68 1715
-8:19=357 182 270
-8:24=129 54 211;129 54 212
-7:-29=621 87 134;621 95 134
-7:-14=51 241 425
-7:-13=157 370 1814;157 370 1815;351 340 425;355 341 425;359 342 425
-7:-8=398 193 1473;403 192 1473;407 191 1473
-7:16=218 153 1318;219 149 1317;220 144 1318;574 219 1521
-7:21=523 471 678;534 417 678;579 502 679;582 511 679
-6:-31=521 540 134;529 540 134
-6:-30=217 51 134;223 45 134;355 113 136;497 46 136
-6:-29=125 394 134;126 120 136;132 399 134;280 533 134;287 539 134
-6:-28=600 7 134;608 7 134
-6:12=407 597 1408;408 588 1408;408 592 1407
-6:14=438 586 670;438 586 1150;468 414 670;468 414 1150;495 617 1635;527 403 1635
-6:16=26 435 1547
-6:20=95 540 392
-6:23=466 283 226
-5:-31=89 530 134;97 529 134;411 637 134
-5:-30=291 83 136;417 3 134;511 99 92;565 137 134;571 416 136;572 142 134
-5:-29=168 636 134;176 636 134;200 490 136;342 423 136;474 491 134;480 485 134;533 210 136;586 62 136;614 336 134;619 330 134
-5:10=446 427 128;479 331 128;522 591 200;525 601 200;598 428 200;608 426 200
-5:11=561 95 200;563 105 200
-5:14=130 494 1635;134 495 1635;138 496 1635
-5:15=91 18 1635;96 19 1635;101 20 1635
-4:-30=76 440 134;77 449 134;82 492 92
-4:-29=73 190 92;87 9 134;88 17 134
-4:-4=148 576 2500;148 577 2500
-4:7=470 132 135;582 103 101;582 107 101;583 98 101;605 137 100
-4:10=31 408 200;48 368 200;58 366 200;151 341 200;161 338 200;294 338 200;304 335 200;405 380 200;432 478 200;434 487 200;456 438 200;459 448 200;495 582 200;498 591 200
-4:11=36 218 200;46 216 200;143 168 128;179 180 200;195 149 257;204 147 257;219 205 200;228 202 200;363 166 200;372 164 200;410 118 200
-3:33=622 78 220
-1:-16=451 636 1882;451 636 1932;451 637 1824;452 633 1633;453 620 1633;454 611 1824;454 611 1882;455 608 1633;458 595 1633;460 587 1824;460 587 1882;461 583 1633;466 572 1633;470 563 1882;470 564 1824;471 560 1633;478 550 1633;480 617 1933;484 543 1824;484 543 1882;486 540 1633;492 615 1933;495 531 1633;502 526 1824;502 526 1882;505 523 1633;505 614 1933;516 517 1633;517 612 1933;524 513 1824;524 513 1882;528 511 1633;529 611 1933;540 507 1633;542 609 1933;545 582 1935;547 505 1824;547 529 1935;548 505 1882;548 505 1932;552 504 1633;552 504 1673;554 632 1883;559 527 1935;564 502 1633;564 502 1673;566 501 1824;566 501 1882;571 526 1935;573 500 1932;577 500 1633;577 500 1673;584 524 1935;584 539 1883;585 500 1824;585 500 1882;590 500 1633;590 500 1673;593 538 1883;596 523 1935;598 501 1932;603 501 1633;603 501 1673;604 501 1824;604 501 1882;609 521 1935;615 503 1633;615 503 1673;620 520 1935;623 505 1824;623 505 1882;623 505 1932;627 507 1633;639 511 1633
-1:-15=335 294 109;360 207 109;368 184 109;368 432 300;372 481 1633;372 494 1633;373 469 1633;374 456 1633;374 506 1633;376 519 1633;379 420 140;379 420 180;379 420 220;379 420 260;379 438 1633;380 531 1633;385 542 1633;388 414 1633;392 553 1633;396 397 1633;400 563 1633;406 381 1633;408 573 1633;415 29 109;417 582 1633;422 354 1633;427 590 1633;430 339 342;434 332 1633;436 327 343;437 597 1633;439 321 1633;441 316 343;442 377 137;442 377 177;442 377 216;442 377 256;446 304 343;446 304 1633;448 321 1824;448 604 1633;449 346 1824;451 5 1633;451 18 1633;451 21 1882;451 22 1824;451 292 343;451 296 1824;452 31 1633;452 40 1824;452 40 1882;452 43 1633;454 56 1633;455 280 343;455 280 1633;455 370 1824;456 72 1633;458 268 343;458 272 1824;459 609 1633;460 262 1633;461 255 343;463 242 343;463 250 1633;464 254 1824;465 232 343;465 237 343;465 238 1633;465 393 1824;466 242 1824;467 159 1633;467 219 343;467 219 1633;468 168 343;468 174 1882;468 180 343;468 180 1824;468 181 1633;468 193 343;468 200 1633;468 206 343;468 211 1824;468 230 1824;468 236 1882;468 261 1882;469 198 1882;469 217 1882;469 286 1882;470 186 1932;471 115 342;471 614 1633;473 114 1633;473 114 1833;473 114 1881;473 114 1933;474 221 1932;474 311 1882;474 410 1824;481 18 184;481 18 224;481 18 264;481 243 1932;483 334 1882;483 617 1633;485 24 1933;487 424 1824;492 66 177;492 66 216;492 66 217;492 66 256;492 66 257;492 266 1932;496 356 1882;496 619 1633;504 19 1633;504 19 1673;504 19 1833;504 19 1883;506 441 1824;507 287 1932;508 620 1633;509 65 1833;509 65 1883;509 65 1933;509 66 1633;509 66 1673;509 66 1983;511 371 136;511 371 176;511 371 216;511 371 256;513 374 1882;521 619 1633;525 304 1932;526 338 136;526 338 176;526 338 216;526 338 256;527 454 1824;533 390 1882;534 618 1633;545 319 1932;546 615 1633;550 463 1824;556 401 1882;558 612 1633;568 329 1932;570 607 1633;571 154 1833;575 468 1824;580 340 159;580 340 199;580 340 239;580 340 279;580 408 1882;581 601 1633;592 595 1633;593 335 1932;594 2 1883;594 470 1824;602 587 1633;605 411 1882;611 171 1883;612 579 1633;613 467 1824;618 337 1932;619 207 1833;621 570 1633;624 200 157;624 200 197;624 200 237;624 200 277;629 561 1633;630 409 1882;631 464 1824;636 550 1633;637 114 1935
-1:36=572 508 368;572 508 369
0:-26=505 398 97;591 250 98
0:-17=483 250 206;535 274 206;547 278 206;558 281 206;569 286 206;581 292 206;586 293 206;590 296 206;602 303 206;607 305 206;611 308 206;622 315 206;632 322 206
0:-16=3 632 1935;6 514 1882;6 515 1824;10 517 1633;21 523 1633;27 528 1824;27 528 1882;31 531 1633;40 540 1633;45 545 1824;46 545 1882;48 549 1633;56 560 1633;60 566 1824;60 566 1882;62 570 1633;67 582 1633;70 589 1824;70 589 1882;72 594 1633;79 613 1824;80 618 1633;80 618 1882;81 619 1932;84 630 1824
0:-15=3 334 1932;4 540 1633;9 33 1833;9 457 1824;14 524 1633;15 77 1883;15 403 1882;16 135 1833;27 326 1932;27 503 1633;30 42 1833;31 133 1833;31 445 1824;35 14 1935;37 26 1935;37 393 1882;38 38 1935;39 481 1633;40 50 1935;41 62 1935;43 75 1935;44 86 1935;45 98 1935;46 131 1833;49 314 1932;50 429 1824;52 234 1833;52 459 1633;54 258 1833;55 258 1833;58 379 1882;59 48 1883;60 156 1883;61 63 1883;62 313 1833;63 81 1883;64 37 1838;65 97 1883;65 431 1633;67 113 1883;67 410 1824;69 128 1883;69 299 1932;71 144 1883;74 196 1883;76 361 1882;78 402 1633;79 217 1833;80 389 1824;81 9 1833;83 44 1837;83 44 1863;85 56 1863;85 57 1837;86 69 1863;86 280 1932;87 378 1633;88 81 1837;88 81 1863;89 93 1863;90 8 1633;90 8 1824;90 8 1882;90 9 1932;90 10 1672;90 340 1882;90 366 1824;91 105 1837;91 106 1863;92 117 1837;92 117 1863;93 361 1633;95 182 1833;96 27 1823;96 27 1882;97 264 1932;98 38 1633;98 342 1633;98 342 1824;101 317 1882;102 324 1633;104 250 1932;104 318 1824;105 68 1633;106 69 1824;106 69 1882;106 306 1633;108 293 1882;108 299 1824;109 87 1882;110 93 1633;110 231 1932;110 281 1633;110 281 1824;111 100 1824;111 100 1932;112 112 1633;112 268 1882;113 112 1882;113 256 1633;114 125 1932;114 130 1633;114 249 1824;115 131 1824;115 137 1882;115 206 1932;115 237 1633;115 237 1882;116 155 1633;116 156 1882;116 218 1633;117 156 1824;117 157 1932;117 174 1633;117 181 1824;117 181 1882;117 181 1932;117 193 1633;117 199 1824;117 206 1882;117 218 1824;127 278 109;132 254 109
0:62=309 512 137;462 383 137
1:-26=364 265 98;374 265 98;423 486 98;431 481 98
1:-17=1 330 206;10 338 206;19 346 206;28 355 206;36 363 206
1:78=558 194 131;575 220 131;591 178 126
2:78=43 221 126;44 215 126
3:-5=459 108 107;488 100 107;493 99 107;493 99 130;498 97 107
4:-8=536 534 292;541 535 292;546 536 292;608 467 292
4:17=284 317 635;353 351 610;354 347 610;355 343 610;629 425 610;631 421 610;632 417 610
5:-12=471 157 121;473 167 121;513 185 121;513 186 120;534 261 181;534 261 182
5:17=67 430 635;546 414 136
5:19=366 410 99;368 404 99;457 452 99;475 411 104;491 438 104
5:54=427 146 570;428 203 570;432 146 570;433 203 570;437 146 570;438 203 570
5:55=198 172 116;198 172 117
6:-12=335 17 121;337 27 121
6:22=434 46 112;457 68 112;463 24 107;562 38 107;562 44 107
7:18=317 584 104;333 612 104;351 570 99;440 622 99;441 617 99
9:5=170 583 78;175 574 78
9:17=622 538 108;623 532 107
10:17=72 579 108;73 579 108;91 538 112;107 566 112
12:19=319 425 107;325 318 112;325 427 108;353 302 112;366 336 108
12:21=385 623 108;427 532 108;433 534 107
12:22=399 17 112;426 1 112
16:-1=601 338 100
16:32=140 617 390;140 617 391
16:33=101 224 391;107 225 390;112 226 391
19:7=3 426 128;3 426 129;520 449 138;520 449 139
19:8=246 611 762;250 611 761;255 611 762
19:9=356 31 1031;356 35 1030;356 40 1031
19:14=17 534 97;18 555 97;81 395 513;81 395 514;166 589 514;169 591 513;173 593 514;383 569 513;383 569 514
19:16=425 97 315
20:4=358 547 746;361 544 745;364 541 746
20:12=83 410 514;294 405 514;298 408 514;301 410 514;369 611 514
20:18=349 604 98
20:19=288 377 361;306 377 361;324 377 361;339 398 361
20:20=439 473 151
20:38=394 1 207
21:3=134 590 739
21:19=173 438 263;173 438 264
21:21=203 406 113;204 396 113;204 401 113
21:27=595 285 137
21:37=12 579 207
22:-2=601 292 180;614 310 180
22:-1=309 208 180;349 221 180;437 404 1188;437 404 1189;486 523 1188;486 523 1189;492 260 180;499 245 180;502 241 180;504 237 180;510 227 180;512 222 180;515 218 180;524 205 180;615 243 972;638 62 189
22:1=508 369 1351;508 369 1352;555 397 1352;558 401 1351;562 405 1352;611 490 219
22:9=617 600 111;617 600 143
22:21=622 85 422;627 86 422;632 87 422
22:30=284 622 267;352 634 267
22:31=340 45 267;341 40 267;342 36 267
23:-1=26 410 101;34 390 101;43 371 101;92 211 972;237 72 772;328 16 772
23:1=160 247 1087;160 247 1088;169 329 219;173 326 219;177 323 219
23:6=247 136 195;247 138 194
23:9=43 623 111;43 623 143;152 623 111;152 623 143;223 610 111;223 610 143
23:18=37 186 151;52 103 121;109 211 151;124 127 121;157 296 90;157 296 120;157 296 149;190 128 90;190 128 120;190 128 150;191 120 90;191 120 120;191 120 150;191 124 90;191 124 120;191 124 150;237 136 90;237 136 120;237 136 150;238 132 90;238 132 120;238 132 150;239 128 90;239 128 120;239 128 150;280 266 91;281 266 91;295 182 151;352 290 91;367 207 151
23:19=116 432 285
23:20=264 494 422;265 484 422;265 489 422;273 537 422;279 538 422;284 538 422
23:22=8 243 136;37 142 136;37 142 206;181 306 136;222 238 136;222 238 206
23:27=610 409 126
23:40=77 561 1259;129 594 1340;129 595 1339
23:41=248 305 1300;248 305 1301
24:-3=548 210 859;548 210 860
24:25=314 137 238;341 183 238;375 204 238;403 19 238;487 248 244;551 303 259
24:27=12 400 126;34 317 117;34 317 118;79 218 127;79 218 128
24:39=522 446 128;522 447 127
25:-3=90 201 855;90 201 856;163 192 856;207 192 856;240 67 856
25:1=388 161 274;398 162 274
25:9=383 82 91;383 82 121;383 82 151;383 82 181;383 82 211;472 273 91;472 273 121;472 273 151;472 273 181;472 273 211;500 55 91;500 55 121;500 55 151;500 55 181;500 55 211
25:25=55 200 239;76 414 259;112 405 259
25:28=453 429 613;455 433 613;458 438 613;494 391 613;581 466 617;586 464 617;590 462 617
25:37=590 342 597;590 342 598;637 393 598
25:38=353 411 127;354 411 128
25:39=308 106 1904;476 171 156;479 167 156;484 164 156;490 133 156
25:40=391 105 156
26:3=486 373 190;604 111 81
26:16=305 351 249;307 119 234;308 119 235;312 18 160;317 146 235;317 147 234
26:35=334 448 731;335 439 731;335 443 731;394 449 731;394 453 731;395 445 731;435 263 730
26:36=306 7 731
26:37=1 396 597;5 399 598;21 234 598;24 237 597;28 239 598;51 354 598;52 355 597
27:-4=237 434 1383
27:-3=104 39 1383;376 36 1383
27:3=325 54 463;325 54 464;343 438 423;343 438 424
27:4=385 192 181
27:5=364 32 181
27:16=6 262 225;6 262 226
27:20=525 63 117
27:33=217 498 753;217 498 754;296 469 753
28:-26=244 630 228
28:-1=69 157 83;69 157 180;288 157 116;288 157 148
28:0=185 76 132;206 638 102
28:1=207 3 102;208 8 102;326 98 299;381 50 299;382 55 299;383 60 299
28:3=393 274 101;396 421 431;397 429 431
28:6=185 512 425;186 521 425
28:7=189 27 95
28:8=82 366 151
28:10=107 503 249;108 504 288;108 504 289;490 457 249
28:13=59 91 89
28:14=279 34 107;279 34 136;348 35 148
28:15=495 315 107;585 316 106
28:28=516 243 156;516 243 166;523 156 114
28:29=524 183 207
28:34=90 139 196;92 136 196;94 132 196
29:-2=140 167 137;140 167 138
29:1=633 633 100;633 633 130;633 633 160;633 633 190;633 633 220;633 633 250;633 633 280;633 633 310;633 633 340;633 633 372
29:3=36 79 195;36 79 196;94 530 176;94 531 176
29:4=229 163 131
29:6=51 550 82;51 550 120;51 550 157;51 550 195;52 549 82;52 549 120;52 549 158;52 549 195
29:8=203 534 272;203 534 273
29:9=508 290 272;508 290 273
29:10=400 460 147;402 468 147;577 567 171;577 567 172
29:11=557 317 134;558 322 134;559 327 134
29:12=558 556 145
29:24=342 594 99;347 560 97;370 560 98;375 560 97;380 560 98;403 560 97
29:25=361 6 100;380 58 99;398 109 100
29:26=114 247 500;114 247 501;147 199 471;147 199 472
29:29=446 533 209
29:30=82 150 213;86 150 212;86 407 213;90 150 213;156 136 243;163 129 243;180 198 1067;182 202 1066;185 205 1067;234 109 208;244 109 208;314 129 243;322 136 243;341 243 1066;341 243 1067;341 313 1066;341 313 1067;391 407 213;399 215 1026;399 215 1028;399 341 1026;399 341 1028
30:-22=82 356 402;186 555 402
30:-6=504 559 1310;504 561 1310;506 551 1310;512 511 1310;519 467 1310;519 472 1310;521 462 1310;526 426 1310;639 446 1310
30:-5=380 69 1270;396 76 1270;401 78 1270;405 79 1270;431 90 1270;519 82 1310;523 83 1310;527 85 1310;586 110 1310;590 111 1310;594 113 1310
30:1=12 619 369
30:7=150 442 90
30:10=344 249 198
30:11=219 215 96;220 215 136;253 162 192;283 353 334;445 192 159;447 201 159
30:12=14 515 145;15 519 145;17 523 145;184 633 145;473 521 173;481 556 173;493 535 121;494 535 83
30:13=193 492 166;202 462 107;202 462 137;618 430 84;618 434 84;620 438 84
30:21=551 77 472
30:24=154 441 720;187 429 720
30:26=270 444 163;535 386 163
30:27=184 554 311;188 554 311;192 554 311;194 47 163;408 98 163;627 100 163
30:28=482 203 160;545 203 160;545 370 160;608 203 160;608 370 160
30:29=212 172 271;212 176 270;212 180 271;638 270 498
31:-6=26 480 1310;39 488 1310;51 497 1310;61 507 1310;70 519 1310;78 532 1310;78 632 1310;84 546 1310;84 619 1310;87 560 1310;87 604 1310;89 575 1310;89 590 1310
31:-5=33 29 1310;56 22 1310;70 5 1310
31:-3=389 403 79
31:0=182 257 374
31:1=237 500 370
31:13=9 572 84;26 441 84;63 532 449
31:15=592 96 548;592 216 548
31:17=594 427 120;594 427 161;594 427 268;594 470 120;594 470 161;594 470 268;594 508 121;594 513 120;594 513 161;594 513 268;594 518 121;603 445 208;603 445 238;603 445 268;603 496 208;603 496 238;603 496 268
31:19=66 177 316
31:24=292 528 248;300 563 248;300 606 248
31:25=330 333 118;346 380 97
31:26=186 346 163;280 589 163
31:27=295 90 163
31:28=31 203 160;31 370 160;93 203 160;93 370 160;155 371 160;156 202 160;171 259 160
31:29=68 237 461;78 237 461;168 469 159
32:15=163 22 156;168 22 156;173 23 156
32:16=197 129 131;202 129 131;207 129 131
]]

local find, cut, byte = string.find, string.sub, string.byte
-- (string.split tries no pattern: VISE counts every try. The other Luas the tools run have none.)
local split = string.split or function(text, sep)
    local out = {}
    for part in string.gmatch(text .. sep, "(.-)" .. sep) do out[#out + 1] = part end
    return out
end
local V = {}                -- [character code] = digit
for c = 35, 126 do
    if c ~= 92 and c ~= 93 and c ~= 124 then V[c] = c - (c > 124 and 38 or c > 93 and 37 or 35) end
end
-- Four digits of base 89 are a whole number, HALF added; the caller divides it (by 1000, or 10000 for an axis and a size).
-- VISE counts the calls: one byte() for a door, and the sums written out.
local HALF = 31000000
local function point(text)
    if text == "" then return nil end
    local a, b, c, d, e, f, g, h, i, j, k, l = byte(text, 1, 12)
    return { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
        z = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000 }
end

local function line_of(text, id)
    local at = find(text, "\n" .. id .. "|", 1, true)
    return split(cut(text, at + 1, find(text, "\n", at + 1, true) - 1), "|")
end

local function site(id)
    local s = line_of(SITES, id)
    local size, doors, text = {}, {}, s[9]
    for k = 1, 7 do
        local a, b, c, d = byte(s[6], k * 4 - 3, k * 4)
        size[k] = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 10000
    end
    for n = 1, #text / 16 do
        local a, b, c, d, e, f, g, h, i, j, k, l, m, o, p, q = byte(text, n * 16 - 15, n * 16)
        doors[n] = { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
            lo = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000, hi = (((V[m] * 89 + V[o]) * 89 + V[p]) * 89 + V[q] - HALF) / 1000,
            unit = id .. ".apt" .. n }
    end
    return { name = s[2], district = s[3] ~= "" and s[3] or nil, kind = "apartment", access = s[4], confidence = s[5],
        axis = { ux = size[1], uy = size[2] }, floor = size[3], depth = size[4], hall = size[5], door = size[6], height = size[7],
        gps = point(s[7]), checks = s[8] ~= "" and split(s[8], "^") or nil, doors = doors }
end

local function place(id)
    local s = line_of(PLACES, id)
    local doors, text = {}, s[9]
    for n = 1, #text / 21 do
        local a, b, c, d, e, f, g, h, i, j, k, l, m, o, p, q, r, t, u, v, w = byte(text, n * 21 - 20, n * 21)
        doors[n] = { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
            z = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000, ux = (((V[m] * 89 + V[o]) * 89 + V[p]) * 89 + V[q] - HALF) / 10000,
            uy = (((V[r] * 89 + V[t]) * 89 + V[u]) * 89 + V[v] - HALF) / 10000, model = MODELS[V[w] + 1] }
    end
    return { name = s[2], area = s[3], street = s[4] ~= "" and s[4] or nil, kind = s[5], confidence = s[6], road = tonumber(s[7]), gps = point(s[8]),
        doors = doors }
end

-- A building: a table with its id, that reads the rest when a field is asked. What is written in it stays in it.
-- (weak: what was read serves until the next collection, so that a loop over all of them reads each once.)
local kept = setmetatable({}, { __mode = "v" })
local function list(text, read, fixed)
    local out = {}
    local mt = { __index = function(b, key)
        local v = fixed[key]
        if v ~= nil then return v end
        local id = b.id
        local all = kept[id]
        if not all then
            all = read(id)
            kept[id] = all
        end
        return all[key]
    end }
    local at = 1
    while at < #text do
        out[#out + 1] = setmetatable({ id = cut(text, at + 1, find(text, "|", at, true) - 1) }, mt)
        at = find(text, "\n", at + 1, true)
    end
    return out
end

-- (verified: nobody has stood there; place: an address, see above. Both are answered without reading the building.)
local sites = list(SITES, site, { verified = false })
sites.places = list(PLACES, place, { verified = false, place = true })
sites.of = {}
for _, pair in ipairs(split(OF, " ")) do
    local bar = find(pair, "=", 1, true)
    sites.of[cut(pair, 1, bar - 1)] = cut(pair, bar + 1)
end
-- roofs.cells["31:29"] -> "68 237 461;78 237 461", or nil
sites.roofs = { cell = CELL, cells = setmetatable({}, { __index = function(_, key)
    local _, from = find(ROOFS, "\n" .. key .. "=", 1, true)
    if not from then return nil end
    return cut(ROOFS, from + 1, find(ROOFS, "\n", from, true) - 1)
end }) }
return sites
