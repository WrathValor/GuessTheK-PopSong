import random, statistics, json, sys
raw="A2O LITE=9;aespa=4,4;ALLDAY PROJECT=5;ATEEZ=8;BABYMONSTER=7;BEAST=6;BLACKPINK=4,4;BTS=7,7,7;CORTIS=5;ENHYPEN=7,7;EXO=9,6;G-DRAGON=5;Girls' Generation=8,8;GOT7=7;Hearts2Hearts=8;i-dle=5,5;iKON=6;ILLIT=5;ITZY=5,5;IU=1,3;IVE=6;izna=7;KiiiKiii=5;KISS OF LIFE=4;LE SSERAFIM=5,5;LNGSHOT=4;LOONA=11;MAMAMOO=4;MEOVV=5;MOMOLAND=9;MONSTA X=7;NCT WISH=6;NewJeans=5;NEXZ=7;NMIXX=6;Red Velvet=5;RIIZE=6;SEVENTEEN=13,13;SHINee=4,4;STAYC=6;Stray Kids=8,8;TAEYEON=4;TREASURE=10,10;TUIDE=7;TWICE=9,8;TWS=6;TXT=5;WINNER=4;YENA=4;ZEROBASEONE=9"
groups=[]
for part in raw.split(";"):
    name,sizes=part.split("=")
    groups.append([int(s) for s in sizes.split(",")])
albums=[]  # (group index, members)
gal=[]
for gi,sizes in enumerate(groups):
    ids=[]
    for s in sizes:
        ids.append(len(albums)); albums.append(s)
    gal.append(ids)
agroup={}
for gi,ids in enumerate(gal):
    for a in ids: agroup[a]=gi
R=["standard","selca","store","luckydraw","fansign","polaroid"]
ODDS=[0.6019,0.25,0.12,0.025,0.0025,0.0005]  # oneofone 0.0001 folded into polaroid
ODDS[5]+=0.0001
SELL=[10,20,40,100,1000,5000]
cum=[];c=0
for o in ODDS: c+=o; cum.append(c)
def roll(rng):
    x=rng.random()*cum[-1]
    for i,v in enumerate(cum):
        if x<v: return i
    return 5
def pull(rng):
    g=rng.randrange(len(groups)); a=rng.choice(gal[g]); m=rng.randrange(albums[a]); return a,m,roll(rng)

def run(cards_day, days, rates, keep=1, scope="album", seed=0):
    rng=random.Random(seed)
    copies={}  # (a,m,r) -> n
    got_pack=[0]*6; got_trade=[0]*6; forgone=0; first={}
    for d in range(days):
        for _ in range(cards_day):
            k=pull(rng); copies[k]=copies.get(k,0)+1; got_pack[k[2]]+=1
            if k[2]>=4 and k[2] not in first: first[k[2]]=d+1
        if rates is None: continue
        # trade: repeat until stable
        changed=True
        while changed:
            changed=False
            for r in range(5):
                n=rates[r]
                if n is None: continue
                # pool spares by album (or group) at rarity r
                pools={}
                for (a,m,rr),cnt in copies.items():
                    if rr!=r or cnt<=keep: continue
                    key=a if scope=="album" else (agroup[a] if scope=="group" else 0)
                    pools.setdefault(key,[]).append((a,m,cnt-keep))
                for key,lst in pools.items():
                    spare=sum(x[2] for x in lst)
                    while spare>=n:
                        # consume n spares
                        need=n
                        for i,(a,m,s) in enumerate(lst):
                            if need==0: break
                            take=min(s,need)
                            if take==0: continue
                            copies[(a,m,r)]-=take; lst[i]=(a,m,s-take); need-=take; forgone+=take*SELL[r]
                        spare-=n
                        a=lst[0][0] if scope=="album" else (rng.choice(gal[agroup[lst[0][0]]]) if scope=="group" else rng.randrange(len(albums)))
                        out=(a,rng.randrange(albums[a]),r+1)
                        copies[out]=copies.get(out,0)+1; got_trade[r+1]+=1; changed=True
                        if r+1>=4 and r+1 not in first: first[r+1]=d+1
    uniq=sum(1 for v in copies.values() if v>0)
    return dict(pack=got_pack,trade=got_trade,forgone=forgone,first=first,uniq=uniq)

OPTIONS={
 "None":None,
 "A flat 5:1":[5,5,5,5,5],
 "B scaled":[5,5,10,20,10],
 "C strict":[8,8,15,30,15],
 "D strict, no Polaroid":[8,8,15,30,None],
}
PROFILES={"New":47,"Mid":60,"Late":230}
if __name__=="__main__":
    days=int(sys.argv[1]); runs=int(sys.argv[2]); scope=sys.argv[3] if len(sys.argv)>3 else "album"
    res={}
    for pn,cpd in PROFILES.items():
        for on,rates in OPTIONS.items():
            agg=[run(cpd,days,rates,scope=scope,seed=s) for s in range(runs)]
            res[f"{pn}|{on}"]=dict(
              pack=[statistics.mean(x["pack"][i] for x in agg) for i in range(6)],
              trade=[statistics.mean(x["trade"][i] for x in agg) for i in range(6)],
              forgone=statistics.mean(x["forgone"] for x in agg)/days,
              uniq=statistics.mean(x["uniq"] for x in agg),
              firstF=statistics.median([x["first"].get(4,days+1) for x in agg]),
              firstP=statistics.median([x["first"].get(5,days+1) for x in agg]),
            )
    json.dump(res,open(f"res_{days}_{scope}.json","w"),indent=1)
    for k,v in res.items():
        tot=[v['pack'][i]+v['trade'][i] for i in range(6)]
        up=[ (v['trade'][i]/v['pack'][i]*100 if v['pack'][i] else 0) for i in range(6)]
        print(f"{k:28s} trades Se/St/LD/F/P {v['trade'][1]:5.0f}/{v['trade'][2]:5.0f}/{v['trade'][3]:5.1f}/{v['trade'][4]:4.2f}/{v['trade'][5]:4.2f} | LD {tot[3]:7.1f} (+{up[3]:4.0f}%) F {tot[4]:6.2f} (+{up[4]:4.0f}%) P {tot[5]:5.2f} (+{up[5]:4.0f}%) uniq {v['uniq']:6.0f} forgone/day {v['forgone']:6.0f} firstF d{v['firstF']} firstP d{v['firstP']}")
