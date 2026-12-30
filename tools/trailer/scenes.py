"""85-second editorial timeline. Times in seconds, canvas in 1080p pixels."""
from functools import lru_cache
from math import sin
from PIL import Image, ImageDraw
from battle import field, match, pawn
from graphics import (W,H,AQUA,RED,INK,GOLD,WHITE,MIST,ELEMENTS,COLORS,compass,
                      flash,flotsam,impact,put,symbol,diamond,text,ring,ocean,
                      mix,pop,ease)

CUTS=(0,6,13,23,35,39,43,47,52,57,63,70,79,85)


def headline(im, t, label, lines, sub, accent=AQUA):
    d=ImageDraw.Draw(im)
    center=505
    y=center-62*len(lines)
    off=110*(1-ease(t/.42))
    d.line((106,y-71,162,y-71),accent,4)
    text(im,label,186-off,y-71,27,accent,"mono",3,525,"left")
    for i,line in enumerate(lines):
        x=106-105*(1-ease((t-i*.08)/.5))
        text(im,line,x,y+45+i*126,125,accent if i==len(lines)-1 else WHITE,
             "display",1,692,"left")
    for i,line in enumerate(sub):
        text(im,line,106,center+64*len(lines)+52+i*47,34,MIST,"body",0,698,"left")


def footer(im, t, label):
    d=ImageDraw.Draw(im)
    text(im,"TACTICAL SIMULATION   /   ACTUAL MOD RULES",98,1010,22,MIST,"mono",2,805,"left")
    text(im,label,1820,1010,22,GOLD,"mono",3,730,"right")
    d.line((105,1040,1815,1040),"#284354",2)
    x=105+1710*t/85
    d.line((105,1040,x,1040),GOLD,2)
    diamond(d,x,1040,5,GOLD)


def title(t,end=False):
    im=ocean().copy()
    d=ImageDraw.Draw(im,"RGBA")
    # Wave crests are drawn as nested curves under the central insignia.
    for side in (-1,1):
        for layer in range(5):
            u=.88*t+layer*.42
            pts=[]
            for n in range(0,1060,8):
                x=960+side*n
                y=780+layer*64-325*(n/1100)**1.8+54*sin(.012*n+u)+30*sin(.019*n-u)
                pts.append((x,y))
            d.polygon(pts+[(960+side*1060,H),(960,H)],(6,47+layer*4,61+layer*5,210))
            d.line(pts,(93,217,207,125-layer*13),3)
            for n in (2,4,7):
                d.line([(x,y+4*n) for x,y in pts],(72,183,182,75),1)
    compass(im,960,423,523+14*sin(t*.63),t,True)
    flash(im,960,380,1072,"#09868d")
    flotsam(im,t)
    k=pop(t/.74)
    size=round(408*k)+round(9*sin(t*1.3))
    symbol(im,"crest",960,329+8*sin(t*1.35),max(2,size))
    if t<1.2:
        impact(im,960,320,t/1.2,392,GOLD)
    y=633+75*(1-ease(t/.65))
    text(im,"TIDE LEGION",960,y+9,153,INK,"serif",5,1550)
    text(im,"TIDE LEGION",960,y,153,WHITE,"serif",5,1550)
    for side in (-1,1):
        d.line((960+side*80,782,960+side*428,782),GOLD,3)
        diamond(d,960+side*428,782,9,GOLD)
    text(im,"TD",960,782,65,GOLD,"serif",4)
    text(im,"CAN YOU SURVIVE 20 WAVES?" if end else "A CO-OP TOWER DEFENSE MOD FOR DON'T STARVE TOGETHER",
         960,889,46 if end else 34,AQUA,"body",3,1670)
    if end:
        text(im,"OPEN SOURCE   /   MIT LICENSE   /   v2.6.1",960,950,23,MIST,"mono",3)
    return im


def hook(t):
    step=294+t*52
    scale=16.5+18*ease(t/6)
    focus=(0,34+14*ease(t/5))
    im=field(t,13,step,focus,scale,(1310,542))
    n=match()["match"]["waves"][12]["leaks"]
    v=round(n*ease(t/.72))
    text(im,"WAVE 13   /   BOTH TEAMS",107,223,29,GOLD,"mono",3,None,"left")
    text(im,v,96,423,323,RED,"display",3,None,"left")
    text(im,"ENEMIES",104,646,129,WHITE,"display",2,None,"left")
    text(im,"BROKE THROUGH.",104,776,118,WHITE,"display",1,725,"left")
    if t>3.3:
        text(im,"Can the thrones hold?",109,897,39,GOLD,"body",0,None,"left")
    return im


def overview(t):
    sc=7.2+.8*ease(t/8)
    im=field(t,1,min(157,2+t*16),(0,0),sc,(1330,528))
    headline(im,t,"TIDE ISLAND",["FOUR LANES.","ONE THRONE."],
             ["Play solo or with up to","three friends.","AI fills the open lanes."])
    for i in range(4):
        p=pop((t-.6-.32*i)/.52)
        if p<=0:
            continue
        x,y=1330,528+(i-1.5)*25*sc
        d=ImageDraw.Draw(im)
        r=24*p
        d.ellipse(ring(x,y,r),INK,GOLD,2)
        if p>.77:
            text(im,i+1,x,y,26,WHITE,"mono")
    for side,txt,col in ((-1,"ALLIES",AQUA),(1,"RIVALS",RED)):
        text(im,txt,1330+side*54*sc,528+sc*10,23,col,"mono",2)
    return im


def board(t):
    im=ocean("right").copy()
    flotsam(im,t)
    x,y=1335,525
    compass(im,x,y,496,t,True)
    d=ImageDraw.Draw(im)
    gap=127+4*ease(t/10)
    d.rounded_rectangle((x-gap*3-13,y-gap*2.5-13,x+gap*3+13,y+gap*2.5+13),20,INK,"#4b9394",3)
    lane=match()["match"]["waves"][0]["lanes"][0]
    intro=[1.2,3.4,5.65]
    for c in range(30):
        a=x+(c%6-2.5)*gap
        b=y+(c//6-2)*gap
        r=gap*.47*ease((t-.045*(c%6+c//6))/.48)
        if r>2:
            d.rounded_rectangle((a-r,b-r,a+r,b+r),9,"#103744","#2e6773",2)
            diamond(d,a,b,3,"#3b7881")
    names=["OX GUARD","MANTIS","FROST MAGE"]
    for j,(cell,unit,level) in enumerate(lane["board"]):
        start=intro[j]
        u=t-start
        a=x+((cell-1)%6-2.5)*gap
        b=y+((cell-1)//6-2)*gap
        if u>-.54:
            r=gap*.47
            d.rounded_rectangle((a-r,b-r,a+r,b+r),9,"#20424a",GOLD if u>=0 else AQUA,4)
            col=[2,4,3][j]
            if u>=0:
                put(im,pawn(["shield","swords","star"][j],108,True),a,b)
                symbol(im,ELEMENTS[col],a+37,b+32,49)
                impact(im,a,b,u/.72,124,COLORS[col])
            else:
                p=ease(1+u/.54)
                put(im,pawn(["shield","swords","star"][j],108,True),mix(1720,a,p),mix(967,b,p))
        c=1075+260*j
        text(im,names[j],c,902,24,GOLD if u>=0 else MIST,"mono",2,241)
        if u>=0:
            d.line((c-80,930,c+80,930),COLORS[col],3)
    text(im,"FRONT LINE",x,143,24,GOLD,"mono",4)
    if t<7.5:
        headline(im,t,"DEPLOY   /   6 × 5",["BUILD YOUR","LEGION"],["Choose from six recruits.","Place a frontline.","Protect your ranged guards."])
    else:
        headline(im,t-7.5,"PREPARE FOR BATTLE",["POSITION","MATTERS"],["Upgrade or move your guards.","They fight automatically."],GOLD)
        for j in range(3):
            for k in range(4):
                a=x+(k-1.5)*gap
                b=y-(2.93+((t*.85+j/3)%1)*.53)*gap
                if k in [0,3]:
                    d.line([(a-12,b-7),(a,b+4),(a+12,b-7)],RED,4)
    return im


def combo(t,j):
    # Reaction IDs and target positions taken from wave one's event log.
    rid,step,uid,pair,word,desc = [
        (3,65,1037,(3,1),"FREEZE","Stop an enemy in its tracks."),
        (2,65,1006,(2,3),"MELT","The second hit deals more damage."),
        (4,125,1056,(2,4),"OVERLOAD","Blast nearby enemies.")][j]
    event=next(r for r in match()["waves"]["1"]["frames"][step][1] if r[:2]==[rid,uid])
    point=event[2:]
    clock=step+(t-1.56)*(8 if t<1.56 else 4)
    im=field(t,1,clock,point,84+13*ease(t/4),(1320,529),True,uid)
    a,b=pair
    c=(COLORS[3],GOLD,COLORS[4])[j]
    text(im,"ELEMENTAL REACTIONS     0"+str(j+1)+" / 03",109,240,28,GOLD,"mono",2,650,"left")
    for k,n in enumerate((a,b)):
        s=pop((t-.4*k)/.6)
        x=216+293*k
        if s>0:
            flash(im,x,416,309*s,COLORS[n])
            symbol(im,ELEMENTS[n],x,416,159*s)
            text(im,["","WATER","FIRE","ICE","STORM"][n],x,542,25,WHITE,"mono",3)
    text(im,"+",363,419,64,WHITE,"body")
    text(im,word,104,685,149,c,"display",1,697,"left")
    text(im,desc,109,823,35,WHITE,"body",0,690,"left")
    impact(im,1320,529,(t-1.56)/1.05,355,c)
    return im


def tactics(t):
    im=ocean("right").copy()
    compass(im,1320,520,476,t,True)
    flotsam(im,t)
    if t<5:
        headline(im,t,"THE OUTPOST",["INVEST.","SEND.","ADAPT."],["Send troops with wood.","Earn more gold each wave."],GOLD)
        d=ImageDraw.Draw(im)
        for j,(key,name,cost,col) in enumerate([("axe","WOOD","20",AQUA),("helmet","TIDE SCOUT","1",RED),
                                                 ("coin","GOLD / WAVE","+2",GOLD)]):
            a=1000+316*j
            if j>0:
                for k in range(3):
                    x=a-185+k*26+7*sin(6*t)
                    d.line([(x-7,486),(x+5,500),(x-7,514)],GOLD,4)
            p=pop((t-j*1.16)/.7)
            if p<=0:
                continue
            r=116*p
            flash(im,a,500,324*p,col)
            d.ellipse(ring(a,500,r),INK,col,4)
            symbol(im,key,a,500,130*p,col)
            text(im,name,a,681,26,col,"mono",2,293)
            text(im,cost,a,773,87,WHITE,"display")
            impact(im,a,500,(t-j*1.16)/.94,176,col)
        return im
    t-=5
    headline(im,t,"FREE EVERY WAVE",["PICK ONE","OF THREE"],["Press the attack or","reinforce your defense."])
    d=ImageDraw.Draw(im)
    names=["EXECUTION","SWIFTNESS","COLOSSUS"]
    kinds=["swords","wing","gem"]
    for j,x in enumerate((998,1323,1648)):
        q=pop((t-.18*j)/.65)
        if not q:
            continue
        y=540+(1-q)*300+6*sin(2*t+j)
        chosen=j==0 and t>2.1
        if chosen:
            y-=62*ease((t-2.1)/.48)
            flash(im,x,y,592,GOLD)
        col=RED if j!=1 else AQUA
        c=GOLD if chosen else col
        d.rounded_rectangle((x-140,y-224,x+140,y+224),20,INK,c,5)
        d.rounded_rectangle((x-128,y-212,x+128,y+212),15,"#271f2b" if j!=1 else "#0c3842",c,1)
        text(im,"ATTACK" if j!=1 else "DEFENSE",x,y-159,23,col,"mono",3)
        symbol(im,kinds[j],x,y-32,142,c)
        text(im,names[j],x,y+102,37,WHITE,"display",1,234)
        text(im,["+30% vs. low HP","+12% attack speed","+12% health"][j],x,y+164,22,c,"body",0,236)
        if chosen:
            text(im,"SELECTED",x,y+273,27,GOLD,"mono",3)
            impact(im,x,y,(t-2.1)/.89,278,GOLD)
    return im


def finale(t):
    if t<6:
        s=12+3.8*ease(t/6)
        im=field(t,20,10+t*53,(0,15),s,(1295,536))
        headline(im,t,"WAVE 20    /    BOSS",["HOLD","THE LINE"],["Melee in front.","Ranged enemies behind.","One last boss wave."],RED)
    else:
        t-=6
        s=15+28*ease(t/7)
        follow=mix(-27,-18,ease(t/6))
        im=field(t,20,314+t*41,(follow,32),s,(1340,537))
        headline(im,t,"LANE 01    /    SUPPORT",["RUSH TO","THE THRONE"],["Surviving guards protect","the other lanes."],AQUA)
        if t>4.4:
            text(im,"13 CROSS-LANE KILLS",110,851,32,GOLD,"mono",2,None,"left")
    return im


def verdict(t):
    im=ocean().copy()
    d=ImageDraw.Draw(im)
    flotsam(im,t)
    text(im,"WAVE 20     /     FINAL COUNT",960,145,28,MIST,"mono",4)
    text(im,"BOTH THRONES STAND" if t<3.7 else "FEWER LEAKS WIN",960,257,114,WHITE,"display",3,1560)
    m=match()["match"]
    for j,(x,col) in enumerate(((545,AQUA),(1375,RED))):
        compass(im,x,563,257,t*(1-2*j))
        text(im,("ALLIES","RIVALS")[j],x,393,32,col,"mono",4)
        if t<3.7:
            symbol(im,"crown",x,560,210,col)
        else:
            score=m[("first","second")[j]]
            text(im,round(score*ease((t-3.7)/1.5)),x,551,232,col,"display")
            text(im,"LEAKS",x,707,25,MIST,"mono",4)
        d.rounded_rectangle((x-241,760,x+241,777),8,col)
        text(im,"6,000 / 6,000 HP",x,820,27,WHITE,"mono",3)
    text(im,"VS",960,553,70,GOLD,"serif")
    if t>6.02:
        impact(im,545,550,(t-6.02)/1.24,288,GOLD)
        text(im,"VICTORY",960,905,83,GOLD,"display",5)
    return im


def scene(t):
    if t<6:
        im=hook(t)
    elif t<13:
        im=title(t-6)
    elif t<23:
        im=overview(t-13)
    elif t<35:
        im=board(t-23)
    elif t<47:
        im=combo((t-35)%4,int((t-35)//4))
    elif t<57:
        im=tactics(t-47)
    elif t<70:
        im=finale(t-57)
    elif t<79:
        im=verdict(t-70)
    else:
        im=title(t-79,True)
    return im


boundary = lru_cache(maxsize=2)(scene)


def frame(t):
    im=scene(t)
    # A diagonal wipe points in the same direction as the incoming waves.
    for cut in CUTS[1:-1]:
        if abs(t-cut)<.22:
            x=int(-400+(t-cut+.22)*6150)
            mask=Image.new("L",im.size)
            ImageDraw.Draw(mask).polygon([(0,0),(x+200,0),(x-155,H),(0,H)],255)
            if t<cut:
                im.paste(boundary(cut),mask=mask)
            else:
                im=Image.composite(im,boundary(cut-1/30),mask)
            d=ImageDraw.Draw(im)
            for pos,c,w in [(x-26,AQUA,8),(x,INK,400),(x+408,GOLD,4)]:
                d.polygon([(pos,0),(pos+w,0),(pos+w-355,H),(pos-355,H)],c)
    footer(im,t,"TIDE LEGION TD    /    1–4 PLAYERS" if t<79 else "DON'T STARVE TOGETHER MOD")
    if t>84.38:
        im=Image.blend(im,Image.new("RGB",im.size,INK),ease((t-84.38)/.64))
    return im
