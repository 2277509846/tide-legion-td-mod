"""Direct the camera over the Lua samples. All actor coordinates are world units."""
import gzip
import json
from functools import lru_cache
from math import cos, sin, pi, tau, hypot
from PIL import Image, ImageDraw
from capture import TRACE
from graphics import (W, H, WHITE, INK, AQUA, GOLD, RED, COLORS, ELEMENTS,
                      coastline, island, flash, impact, ocean, icon, mix,
                      text, put, ring, polar, shade, clamp, symbol)


@lru_cache(maxsize=1)
def match():
    with gzip.open(TRACE, "rt", encoding="utf8") as f:
        data = json.load(f)
    data["border"] = coastline(data.pop("land"))
    for track in data["waves"].values():
        track["meta"] = {u[0]:u for u in track.pop("units")}
        # Cache just the attack edges. Targets are allowed to die on the hit.
        old = {}
        for i, (units, reactions) in enumerate(track["frames"]):
            current = {u[0]:u for u in units}
            hits = []
            for uid,u in current.items():
                if uid in old and u[4] != old[uid][4] and u[5] in old:
                    hits.append((u, current.get(u[5],old[u[5]])))
            track["frames"][i] = current, reactions, hits
            old = current
    return data


def clipped(x, y, pad=90):
    return x < -pad or y < -pad or x > W+pad or y > H+pad


def chart(im, t, X, Y, s):
    draw = ImageDraw.Draw(im)
    mapdata = match()
    if s<45:
        island(draw, mapdata["border"], X, Y, s)
    else:
        draw.rectangle((0,0,W,H), "#0e303c")
        for i in range(-19,21):
            draw.line((0,Y+i*4*s,W,Y+i*4*s),"#163942",1)
            draw.line((X+i*4*s,0,X+i*4*s,H),"#163942",1)
    draw.line((X,Y-59*s,X,Y+59*s),"#916e49",max(1,int(.2*s)))
    for i,lane in enumerate(mapdata["lanes"]):
        x,z = lane["look"]
        kx,kz = mapdata["kings"][i//4]
        a,b = X-z*s,Y+x*s
        color = AQUA if i<4 else RED
        line = [(X,b),(a,b),(X-z*1.22*s,b),(X-kz*s,Y+kx*s)]
        for w,c in ((4.5,"#08202b"),(3.9,"#315662" if i<4 else "#553d44"),
                    (3.32,"#193c4b" if i<4 else "#2a2f3b")):
            draw.line(line,c,max(2,round(w*s)),joint="curve")
        for p,q in zip(line[::2],line[1::2]):
            for j in range(5):
                u = (j/5+t*.175)%1
                draw.line([(mix(p[0],q[0],v),mix(p[1],q[1],v)) for v in (u,u+.026)],
                          "#4f959a" if i<4 else "#ac645b",max(1,round(.14*s)))
        if clipped(a,b,9*s):
            continue
        draw.rectangle((a-6.3*s,b-7.5*s,a+6.3*s,b+7.5*s), "#0b2430",color,max(1,round(.095*s)))
        for cx,cz in lane["cells"]:
            u,v = X-cz*s,Y+cx*s
            r=1.08*s
            draw.rectangle((u-r,v-r,u+r,v+r),"#143c48" if i<4 else "#382f36",
                           "#305663" if i<4 else "#623e3d",max(1,round(.04*s)))
    for i,(x,z) in enumerate(mapdata["kings"]):
        u,v=X-z*s,Y+x*s
        if not clipped(u,v,7*s):
            col=AQUA if i==0 else RED
            for r,c in ((7.5,INK),(7.25,col),(7,INK),(5.9,"#19424a" if i==0 else "#512f36")):
                draw.ellipse(ring(u,v,s*r),c)
            for j in range(8):
                a=t*.32+j*pi/4
                draw.arc(ring(u,v,s*6.4),a*180/pi,a*180/pi+18,col,max(1,round(.18*s)))


@lru_cache(maxsize=480)
def pawn(kind, size, ally):
    n=size*2
    f=Image.new("RGBA",(n,n))
    d=ImageDraw.Draw(f)
    col=AQUA if ally else RED
    if kind=="crown":
        col=GOLD
    for ratio,c in ((.50,INK),(.44,col),(.36,"#154756" if ally else "#582d38")):
        d.ellipse(ring(n/2,n/2,n*ratio),fill=c)
    d.arc(ring(n/2,n/2,n*.406),204,302,WHITE,max(1,n//25))
    d.arc(ring(n/2,n/2,n*.406),34,123,"#13827c" if ally else "#c34337",max(1,n//32))
    put(f,icon(kind,round(n*.55),WHITE if kind!="crown" else GOLD),n*.5,n*.49)
    return f.resize((size,size),Image.Resampling.LANCZOS)


def field(t,wave,step,focus,scale,center=(1310,540),left=True,highlight=None):
    track=match()["waves"][str(wave)]
    frames=track["frames"]
    step=min(len(frames)-1,max(0,step))
    i=int(step)
    X,Y=center[0]+focus[1]*scale,center[1]-focus[0]*scale
    im=ocean("right").copy()
    chart(im,t,X,Y,scale)
    d=ImageDraw.Draw(im)
    units=frames[i][0]
    nxt=frames[min(i+1,len(frames)-1)][0]
    pieces=[]
    for uid,u in units.items():
        _,kind,side,lane,hp,elem,role,idx=track["meta"][uid]
        v=nxt.get(uid,u)
        x=X-mix(u[2],v[2],step-i)*scale
        y=Y+mix(u[1],v[1],step-i)*scale
        if clipped(x,y,6*scale):
            continue
        own=(side==1)==(kind in ("guard","king"))
        if kind=="king":
            pieces.append((x,y,min(224,round(9.4*scale)),own,"crown",u,hp,0))
            continue
        mark= ("boss" if role=="boss" else "arrow" if role=="ranged" else
               "wing" if kind=="send" else "helmet" if kind=="creep" else
               "shield" if idx<=3 else "swords" if idx<=6 else "star")
        size=round(max(12,min(111,scale*(2.34 if role=="boss" else 1.36))))
        if scale>35:
            y+=sin(t*4+uid)*1.6
        pieces.append((x,y,size,own,mark,u,hp,elem))
    # Draw links under the markers and then resolve impacts on top.
    for k in range(max(i-3,0),i+1):
        for a,b in frames[k][2]:
            p=(X-a[2]*scale,Y+a[1]*scale)
            q=(X-b[2]*scale,Y+b[1]*scale)
            if clipped(*p) and clipped(*q):
                continue
            color=COLORS[track["meta"][a[0]][5]]
            frac=(step-k)/4
            tail=tuple(mix(p[j],q[j],frac) for j in (0,1))
            d.line([tail,q],color,max(1,round(.055*scale)))
            d.ellipse(ring(*q,2+scale*.09*(1-frac)),color)
    for x,y,size,own,mark,u,hp,elem in sorted(pieces,key=lambda p:p[2]):
        r=size/2
        if u[6]>0:
            d.ellipse(ring(x,y,r*1.17),COLORS[3])
        if size<18 and mark!="boss":
            d.ellipse(ring(x,y,r),AQUA if own else RED,INK,2)
        else:
            put(im,pawn(mark,size,own),x,y)
        if size>=40 and elem:
            symbol(im,ELEMENTS[elem],x+r*.68,y+r*.67,round(size*.47))
        if size>32 and (u[3]<hp or mark=="crown" or u[7]):
            w=r*.85
            by=y-r-max(4,size*.08)
            d.rectangle((x-w-2,by-2,x+w+2,by+6),INK)
            d.rectangle((x-w,by,x-w+2*w*u[3]/hp,by+4),AQUA if own else RED)
            if u[7]:
                symbol(im,ELEMENTS[u[7]],x+w+11,by,round(min(25,size*.33)))
    colors=[WHITE,GOLD,RED,COLORS[3],COLORS[4],AQUA,MIST_COLOR]
    for k in range(max(i-5,0),i+1):
        for rid,uid,cx,cz in frames[k][1]:
            x,y=X-cz*scale,Y+cx*scale
            if not clipped(x,y):
                impact(im,x,y,(step-k)/6,scale*(2.5 if highlight==uid else 1),colors[rid])
    if highlight and highlight in units:
        obj=units[highlight]
        x,y=X-obj[2]*scale,Y+obj[1]*scale
        for j in range(4):
            a=j*90+42*t
            d.arc(ring(x,y,scale*1.1),a,a+54,GOLD,4)
    put(im,shade(left),960,540)
    return im


MIST_COLOR = "#9da9ff"
