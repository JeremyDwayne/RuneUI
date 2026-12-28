local fakeStore = require("spec/support/fake_store")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local settings = require("src/settings/settings")

-- A profile exported by 1.1.0 with a change in each part of the settings. Players keep exports as backups, so this text
-- stays as it is and every later version imports it. When a setting moves, only how the specs read it changes.
local BACKUP = [=[
RuneUI:3:kUKqy]}B&3E@;M}.Gk^yRwJD!'XEW-DqnfJ?J-.[L([g0wv0T=d,"JuzW(=qxgd@23yEUE(,H$$%&q[^C"4hrr+#-=++C&$0LYT'BX%
6'VnFp"S3o$uqD+'xGx=^O;M('5nBmUOkPSk5)qQ!kP6!,UQbI?Pg;te1Wugc1],Bbnko!I6lymKOdB?a$FHw#/3b!n)N"NR;7d%7@O{A;mf2lhJ
FYjj(tpJ{yhVufCz9."#ZK5Fz?y991/G7izd;oHC[bP0X(yQqhWk%hdqqFsC,rgb9f.s&+$T-j+I6wCj27YJ1Gs-oii^+m[4/VN#]qqVZ@}pF,Wo
vFivF5$)Rqe+"bd+&ELwz(RlgPD3g@#cM&K$c=sBx3Z5pCGfW@.SI]bUg0IF0Pwl/9N39R#B{H"G!+Vi=sD(mi4h&t[Ni=YKu]ag3TFW#v3I1V[d
6n{HGEy$^BFB;wLye5X9pUde7w-zdn/B"YBq&tChy]lXY&/yRJBc0"!YcF.hN8BV/1nbu,R'g+(;L3SmECMvfH+dhxhgjk}nuXH!#kiYFd7aUliu
b.^D5((6kVmU6m?Ewd-73e1([#7ZIj=siX&mlg)%9s=ZWwM-g7/tl@?)@X9I;YhzV}fCt1Xt8,.EAxPS!#jam&guoAPt[DrW.#yL+1O6NR)jG8@R
$w1WIcID(yggeqAatc'iFwwjs]?o-Kk6!7M1SMC,6Vee5nz[!j=;,G9{=RxL3nfDX%Ou/0OI)oCh1sBPMJgJx]M]90$cm=?RxNe=qiqy&uU&yjYo
8?0/xwLv1nk8(WWiswBCvK2MkrkzX8r]?)o=,mnUM-{&v0@#g^sunRMIFW-hb5&5NS@dwwXw14-vQqGx8koFobO05/Euc=n7yq33fT[TGc4zui/4
1](///GcUr18+5RvZ#bsyEyc^f$@&{G/U;qw-R%$r9u/c[DrT)(YEt%%y7"p+yMrm?o;-xHfbg[5+opYn/ADLcdxzZ.!JB$iL!BX2WwN-@%'cv^z
h2P}IJ?19GRA%rOA0/bJ"JOhWZKgl,4zPWd#+gQ3Bthym1d4C7Km}5j=SFJBhAlf%bpb.KX+kIF^6{wWVTb0q?R&0{3UPAD)j2%aSk.m-J.dyVKH
xMxn4+)bRUAKeXbPi!gV,aW3OBHalz#?pge'&0Ah#!2H;Z7VtD4@6WwhzbT?1NBT/W6u)a.0Y#M?P{%;$[!N7PtzUJ]no&s84w49ZI[wPxCz=y2[
xQx3/'{(T+1a.p}D0[Pn2W,##'=r.H/+qdTwh-H[M.0%pg[zTa5G;wXxui6sn5fK{Xw-j.f'd8+ub-tRL$u!]9M/JP!?yzL4#lRc4TduqAT?qt1q
nrluDGnNlKjCS89;SMcEUSu8=pd9kBLUVx0z@@SIYzq!qy2}QpBSY)&c+9kgk8;-0Jm0.F6d@M=!5,6@Q6oX?CFJ5)YZ7C"1-EM680ItOV@GkBZR
GYGMYS8Vrig#tw4nm3'pYn5]l["-gn+0YZed'R'CG(5c,EV^'GnS6#z{g+Zv6KaYB1HDaIzRq,HCEl7Dl!Y)N,4@@1.5NmhY^cx8vkCM;=6QHt+t
h)vmMKkz2o[2iSJ!fU.aRRl)Qg=w7?!L(VvFY91}HIA^eIr2ce5Y-.S,ug[u1m[Ml}GYVa6"%,0IHkb%d-JrFyT#LI;](AXPQfjT&jQb5;B"oEk7
[Q]UXOnIKIK6+IM1oTXv2mW,.m%U+/C{Tgvc1]HRHD^^2&ll}IkLpn?s%k)kb[Yj6b)Cnb4(O6]{{;r])6zJFc2B&iDlX^!92L7$B18QgLQrb=ug
!XWC(g^FYWl}I4SSSvcFXIDc%%MLuy0B94sxSA.0MD)r4Cxg4+[e39Rj#QEHvqzZc+PE@@YHf+QFbxs8&GA]P[.@$A8]XK,n(iv5P1IzRS[@DRoA
])+StV?kBwSjM=nV%uF5xr'YI4FM6F"M'JfGyNzlUW3oxrlB-FSy-SHS!/Z-ULJ6%?K96q&$s'hro7H0QBc-be6PCK#n2jxGt!hV5f4Ff0L7?jn@
i!t).u"+$lSCUwKBeLzbC#ahu+L.y#4HrCCqubEoxJI)@$}G[cbZ((XsO,6z,hfMgXqs7m%7h?AR$AI?{9q))W5{/%$&aImn/2AY$b7ckg.#r?r2
'/#fg+6PS.z]QpJL[l&vk(&}X+oS;'6X"3HRn"0@9=k]PV+!rLm$rWwmwYCRcl.d8Bw!Z@'igGgSq&a2HIeHrcIGH5'gXp8$i$0h=s(QO)tejFfr
hurND!^gWxFo]?1CS@ujEbF}U'u/Q@QD8@;A.'98ss)whmkY+QO2w(N&Tn#f!CU;@[%E8wj-dOUpa67Cx2pUI/n@Zc?iKEVd#,k!O67RrZhoBibz
d$l4j)1;UuXw.ho#C-&7v?T?geRAJ"zs9H#GG?G,zaj8A?.[=6YoT1TUVg,s4ty^{lo0w-'JmMKZ!a51#k$CCY=/!H9I3}-5dJdVJf2(^^xY7fVE
xFM2NUWe@^J&B1Am}45Hu6rKFUwWTA3S-V1l)(pV;hff6VKtC[;b/FHD58Nvsn^d.2bg#OZ/1,]Ey6?8Tq{uHug^Ip+QDb[R}OlD&#Wf0E?X;apu
QLB?4AOh@=7Mr#unAGbhD[CeE@674(YuU,2aP8a$^T21cV3{;$sHr9ypg^Rx7ue1IqY.C4X"oZ)8CEs4C-h=YP^H)%s^udYoe9P$'h^e@ujJU}zB
"6w4ag];Jmd?4^l9)[gQeN)t?EE@Upijk9O^0j='uB7J3dL/kv7xU8PWiKOa'Om7wljJ^&,!.S/DqBzVEH$LPMEuhyuF]gd]uu{HcVo{u!D/C^Y=
@I]tFp8J6cJzou#E^KWP4$!=F]o+W%!4k2#4K'ykK?.6qkqQlkUVTV6c,44UHljPaXN]ST6Tq51Fp.vEQ8&^@G0o}lBV,3f[RIaB=Q.C&F{/edL4
(ym[6Y(Z1!i.Jd8k^AkQ]Lv&O)iI7y55gc{x"5FAFJ0Imh]m3AW5Gx%WO^6ySm,7=@@Lln;Z"m9TG09V[k,}LXaMSM4X#-p^/Xsr,/;"@ZR){SWl
H=HSk8z,["Gl.Iyo6#d6ydM[a&3d'sdMefi-(jet5bPO1msf(6R-+uPtGxGG6'5P%Otq/J)XF&(o%'n;=70MCa5's5='kuPfCMx&8?x+h7nLlDwS
o@]H}2-wWZ-$3A(PM$ri?5u8&Mn)nw@dp5S,6pEuo;xM,#t=s!m5^bvwEs1c.l+d%ckSkywV&5rQ,m;M$WSS,4D5,5'Gr6Xtkr^GSe4jG,;fN;4w
LbP&MXa'rdg(([%tyHS?#9+Ro'eIwqXIsD&EV}db)gAE3+5q)i;l^]?Fswp?0Ci5"R1NH"'v;o6DHPj^sb&OCdp3G2xITsb{S%q&LFWDTQHtnwNm
xlsJ)jgVZF2ft}vOJ#wFvr(^'yU2s$4S3ssyRQ[WJ'AC/wj()vqS/@USZgN3//;!]vI[a(9HZpc34D"x{ii{e#!TDIA{$Jk@JiA9KFPMl0sTK-Pr
h#y$o2-P5NQho9)gf7B1/TK!"dl75&x2BTJ]BieeBAs?o1h7gY5YNqIQpi0VQeT0Oo61F{tM)pl&5ZL[rrJudn,pvLyKVmH&+7zmHzJRwH&9;KtL
,4(d;OjFGr)du^kWQW6jcH(f@gnXz};yYSh4r;JB7kfvfv"LPyz+{JA-;;7N$.^9VQi13S]^VU"4awg)NMB@dflRiyO#GYGo6HeR#I+Yd$!krC[M
U0C+"w)/EUM{eY{zE-6zU"rZf6ru3zY.h'qc7gk/GoN-vsLK#}%5g'nCP^!NF{!OO{mnnXjI")^+obv^X{tXoE7/1i5-VCc1Y2s%]GRNS57jh4.C
h$Wqu$h?IgJ--/Xw;o{]+EGoHoc=/{V/=hINOVuK];&G3ig33&5tNHI7S[5nFZnmxnQPZT4Tfj]nfs1IIKHLtQvr3se-$=jXrB"Be;;vtk9&+6A%
{n})K-}3wgGG{M6Z0K+x5Nml+'i('ild8qKhSmz[X;-1kO6CFLyeZ3xb7k&6ozq^E7d%WzpmyikEFB1qr+UTRc^g)wO0RHky-3=)7+m2V%m@9C9l
{Z!"/}j'Wx;",Yp.3K%&rm38WMN
]=]

describe("a profile exported by 1.1.0", function()
  it("imports every table it holds", function()
    local p = profiles.load(fakeStore())
    local _, data = profilestring.read(BACKUP)
    local id = p.import(BACKUP)
    assert.are.equal("Backup", p.name(id))
    assert.is_not_nil(next(data))
    for key, saved in pairs(data) do
      assert.are.same(saved, p.store(id).get(key), key)
    end
  end)

  it("loads with each change the player made", function()
    local saved = settings.load(fakeStore())
    saved.importProfile(BACKUP)

    assert.are.equal(50, saved.appearance().playerHeight)
    assert.are.equal(0x00ff00, saved.styleColour("ranged"))
    assert.are.equal("blue", saved.windowStyles().CHAT_WINDOW.windowFrameColour)
    assert.are.equal(100, saved.partyTiers().raid.w)
    assert.is_true(saved.npcHidden("Goblin"))

    assert.are.equal(20, saved.resourceBars().resource.height)
    assert.are.equal(60, saved.markers().threshold)
    assert.is_true(saved.ammo().icon.on)
    assert.are.equal("Burst", saved.cooldownBar("custom3").title)
    assert.are.same({ "MAGIC_SURGE" }, saved.barAbilities("custom3", "magic"))

    assert.are.same({ ["30000"] = "upkeep" }, saved.buffCategories())
    assert.is_false(saved.showsOtherBuffs())
    assert.is_true(saved.tracked("target")["30001"])
    assert.is_false(saved.tracked("player")["30002"])
    assert.is_true(saved.keepsUp(30003))
    assert.are.same({ "overload" }, saved.keptFamilies())
    assert.is_true(saved.buffRule("buffs", 30004).styles.melee)
    assert.are.equal("bars", saved.buffTimers("combatBuffs").show)
    assert.are.equal(0x123456, saved.buffColour(30005))
    assert.are.equal(150, saved.buffIcon(30006).zoom)
    assert.are.same({ buffs = { 30008, 30007 }, target = { 30010, 30009 }, player = { 30012, 30011 } }, saved.orders())
    assert.are.equal("Pots", saved.addedBuffRow("buffs1").title)
    assert.are.same({ 30013 }, saved.addedBuffRow("buffs1").sprites)

    assert.are.same({ x = 100, y = 120, anchorX = 0, anchorY = 0 }, saved.positions().meter)
    assert.are.equal("stacks", saved.anchors().castbar.target)
    assert.is_true(saved.stackAlone("souls"))
    assert.is_true(saved.stacksPerStyle())
    assert.is_false(saved.snap())
  end)
end)
