-- Aero | Phonk Chess. Single client Luau script. No network or remotes.
-- Place ID from the supplied URL. No internal instance paths or build assumed.
local Config = {
    place = 98440368952605,
    -- User's 1280x575 lobby screenshot: approximate outer edge of the squares.
    reference = {435, 60, 454, 1280, 575},
    -- Existing 1672x941 mockup used as a texture atlas, not a game asset ID.
    atlas = "AeroAtlas.png",
    portraits = {{36,47,144}, {272,279,100}},
    maxSprites = 4096,
}
-- 10x12 mailbox. a1 = 21, white positive, black negative.
local P,N,B,R,Q,K,WALL = 1,2,3,4,5,6,99
local back = {R,N,B,Q,K,B,N,R}
local knight = {-21,-19,-12,-8,8,12,19,21}
local diagonal = {-11,-9,9,11}
local straight = {-10,-1,1,10}
local around = {-11,-10,-9,-1,1,9,10,11}
local steps = {[N]=knight,[B]=diagonal,[R]=straight,[Q]=around,[K]=around}
local flags = {[21]=2,[28]=1,[91]=8,[98]=4,[25]=3,[95]=12}
local function initial()
    local b = table.create(120,WALL)
    for rank=2,9 do
        for file=1,8 do
            b[rank*10+file] = if rank==2 then back[file] elseif rank==3 then P
                elseif rank==8 then -P elseif rank==9 then -back[file] else 0
        end
    end
    return {b=b, turn=1, rights=15, ep=0, wk=25, bk=95, half=0}
end
local function square(s)
    return string.char(96+s%10)..tostring(math.floor(s/10)-1)
end
local function uci(m)
    return square(m.a)..square(m.z)..(m.p and string.sub(" pnbrq",m.p+1,m.p+1) or "")
end
local function attacked(b,s,c)
    if b[s-c*10-1]==c or b[s-c*10+1]==c then return true end
    for _,d in ipairs(knight) do if b[s+d]==c*N then return true end end
    for _,d in ipairs(around) do
        local t = s+d
        if b[t]==c*K then return true end
        while b[t]==0 do t+=d end
        local p = b[t]*c
        if p==Q or p==(if d%10==0 or math.abs(d)==1 then R else B) then return true end
    end
    return false
end
local function checked(pos,c)
    return attacked(pos.b,c==1 and pos.wk or pos.bk,-c)
end
local function apply(pos,m)
    local a,z,c = m.a,m.z,pos.turn
    local b = table.clone(pos.b)
    local piece = b[a]*c
    local nextPos = {b=b,turn=-c,wk=pos.wk,bk=pos.bk,ep=0,
        half=(piece==P or b[z]~=0) and 0 or pos.half+1,
        rights=bit32.band(pos.rights,bit32.bnot(bit32.bor(flags[a] or 0,flags[z] or 0)))}
    if piece==K then
        if c==1 then nextPos.wk=z else nextPos.bk=z end
        if z-a==2 then b[a+1],b[a+3]=c*R,0 end
        if a-z==2 then b[a-1],b[a-4]=c*R,0 end
    elseif piece==P then
        if math.abs(z-a)==20 then nextPos.ep=a+c*10 end
        if z==pos.ep then b[z-c*10]=0 end
    end
    b[z],b[a]=c*(m.p or piece),0
    return nextPos
end
local value = {100,320,334,500,940,20000}
local function moves(pos, captures)
    local b,c,out = pos.b,pos.turn,{}
    local function add(a,z,p)
        local victim = math.abs(b[z])
        if victim==K then return end
        if victim==0 and math.abs(b[a])==P and z==pos.ep then victim=P end
        if captures and not p and victim==0 then return end
        local order = (p and value[p]*10 or 0)+(victim>0 and value[victim]*16-value[math.abs(b[a])] or 0)
        table.insert(out,{a=a,z=z,p=p,order=order})
    end
    local function pawn(a,z)
        if z>=91 or z<=28 then
            for p=Q,N,-1 do add(a,z,p) end
        else add(a,z) end
    end
    for a=21,98 do
        local piece = b[a]*c
        if piece==P then
            local z = a+c*10
            if b[z]==0 then
                pawn(a,z)
                if (c==1 and a<39 or c==-1 and a>80) and b[z+c*10]==0 then add(a,z+c*10) end
            end
            for d=-1,1,2 do
                local t=z+d
                if b[t]~=WALL and (b[t]*c<0 or t==pos.ep) then pawn(a,t) end
            end
        elseif piece>=N and piece<=K then
            for _,d in ipairs(steps[piece]) do
                local z=a+d
                while b[z]~=WALL and b[z]*c<=0 do
                    add(a,z)
                    if b[z]~=0 or piece==N or piece==K then break end
                    z+=d
                end
            end
            if piece==K and not captures and a==(c==1 and 25 or 95) and not checked(pos,c) then
                local mask=c==1 and 1 or 4
                if bit32.band(pos.rights,mask)~=0 and b[a+3]==c*R and b[a+1]==0 and b[a+2]==0
                    and not attacked(b,a+1,-c) then add(a,a+2) end
                if bit32.band(pos.rights,mask*2)~=0 and b[a-4]==c*R and b[a-1]==0 and b[a-2]==0
                    and b[a-3]==0 and not attacked(b,a-1,-c) then add(a,a-2) end
            end
        end
    end
    return out
end
local function legal(pos)
    local result={}
    for _,m in ipairs(moves(pos,false)) do
        local child=apply(pos,m)
        if not checked(child,pos.turn) then table.insert(result,{move=m,pos=child}) end
    end
    return result
end
local function same(b,other)
    for i=21,98 do if b[i]~=other[i] then return false end end
    return true
end
local function byText(pos,text)
    text=string.lower(text):gsub("%s","")
    for _,item in ipairs(legal(pos)) do
        local name=uci(item.move)
        if name==text or name==text.."q" then return item end
    end
end
local function evaluate(pos)
    local score=0
    for a=21,98 do
        local p=pos.b[a]
        if p~=0 and p~=WALL then
            local c=math.sign(p)
            local t=math.abs(p)
            local x,y=a%10,math.floor(a/10)-1
            if c<0 then y=9-y end
            local center=7-math.abs(x-4.5)-math.abs(y-4.5)
            local bonus=if t==P then (y-2)*7+center*4+(y==7 and 50 or 0)
                elseif t==N then center*10 elseif t==B then center*6
                elseif t==R then (y==7 and 22 or 0) elseif t==Q then center*2
                else (y==1 and (x==7 or x==3) and 35 or -center*5)
            score+=c*(value[t]+bonus)
        end
    end
    return pos.turn*score
end
-- Elo labels are uncalibrated strength presets for the built-in engine.
local function choose(pos,elo,poll)
    local level=math.clamp((elo-600)/2000,0,1)
    local depthLimit=1+math.floor(level*4)
    local nodeLimit=500+math.floor(level^2*38000)
    local nodes=0
    local function search(state,depth,alpha,beta,ply)
        nodes+=1
        if nodes>nodeLimit or (nodes%64==0 and not poll()) then return nil end
        local check=checked(state,state.turn)
        local quiet=depth<=0 and not check
        local best=-100000
        if quiet then
            best=evaluate(state)
            if best>=beta then return best end
            alpha=math.max(alpha,best)
        end
        if depth<=-4 then return evaluate(state) end
        local list=moves(state,quiet)
        table.sort(list,function(a,b) return a.order>b.order end)
        for _,m in ipairs(list) do
            local child=apply(state,m)
            if not checked(child,state.turn) then
                local score=search(child,depth-1,-beta,-alpha,ply+1)
                if not score then return nil end
                best=math.max(best,-score)
                alpha=math.max(alpha,best)
                if alpha>=beta then break end
            end
        end
        if best==-100000 then return check and -90000+ply or 0 end
        return best
    end
    local roots=legal(pos)
    if #roots==0 then return nil,checked(pos,pos.turn) and "Мат" or "Пат" end
    local best,completed=roots[1],0
    for depth=1,depthLimit do
        local high=-100000
        local current=nil
        for _,item in ipairs(roots) do
            local noise=math.random()*260*(1-level)^3
            local s=search(item.pos,depth-1,-100000,-high+noise,1)
            if not s then return best,completed end
            item.score=-s+noise
            if item.score>high then high,current=item.score,item end
        end
        best,completed=current,depth
        table.sort(roots,function(a,b) return a.score>b.score end)
    end
    return best,completed
end

-- Board reader. Infer a grid from the two lines of pawns, then require
-- twelve distinct sprite signatures and a legal starting arrangement.
local function index(col,row,side)
    if side==-1 then col,row=7-col,7-row end
    return 91+col-row*10
end
local function point(g,s)
    local x,y=s%10-1,9-math.floor(s/10)
    if g.side==-1 then x,y=7-x,7-y end
    return g.x+x*g.step,g.y+y*g.step
end
local function cell(g,sp)
    local x,y=(sp.x-g.x)/g.step,(sp.y-g.y)/g.step
    local i,j=math.round(x),math.round(y)
    if i>=0 and i<8 and j>=0 and j<8 and math.abs(x-i)<0.24 and math.abs(y-j)<0.24
        and sp.w>g.step*0.28 and sp.w<g.step*1.32 and sp.h>g.step*0.35 and sp.h<g.step*1.32 then
        return index(i,j,g.side)
    end
end
local function readGrid(g,sprites)
    local b=table.create(120,WALL)
    for r=2,9 do for f=1,8 do b[r*10+f]=0 end end
    local count=0
    for _,sp in ipairs(sprites) do
        local code=g.map[sp.key]
        if code then
            local s=cell(g,sp)
            if s then
                if b[s]~=0 then return nil end
                b[s]=code
                count+=1
            end
        end
    end
    if count<2 or count>32 then return nil end
    return b,count
end
local function learn(g,sprites)
    local slots,counts={},{}
    for _,sp in ipairs(sprites) do
        local s=cell(g,sp)
        if s then
            if not slots[s] then slots[s]={} end
            table.insert(slots[s],sp)
            counts[sp.key]=(counts[sp.key] or 0)+1
        end
    end
    local start=initial()
    local map,keys={},{}
    for s=21,98 do
        local piece=start.b[s]
        if piece~=0 and piece~=WALL and slots[s] then
            for _,sp in ipairs(slots[s]) do
                local n=counts[sp.key]
                local t=math.abs(piece)
                if n==(t==P and 8 or (t==K or t==Q) and 1 or 2) then
                    if map[sp.key] and map[sp.key]~=piece then return nil end
                    if keys[piece] and keys[piece]~=sp.key then return nil end
                    map[sp.key],keys[piece]=piece,sp.key
                end
            end
        end
    end
    for t=1,6 do if not keys[t] or not keys[-t] then return nil end end
    g.map=map
    local board,count=readGrid(g,sprites)
    if not board or count~=32 then return nil end
    if same(board,start.b) then return start end
    for _,item in ipairs(legal(start)) do if same(item.pos.b,board) then return item.pos end end
end
local function detect(sprites,side,rectangles)
    local groups={}
    for _,sp in ipairs(sprites) do
        local group=groups[sp.key] or {}
        groups[sp.key]=group
        table.insert(group,sp)
    end
    local attempts=0
    for _,group in pairs(groups) do
        if #group==8 then
            table.sort(group,function(a,b) return a.x<b.x end)
            local first,last=group[1],group[8]
            local step=(last.x-first.x)/7
            if step<12 or math.abs(first.y-last.y)>step*0.15 then continue end
            local line=true
            for k,sp in ipairs(group) do
                if math.abs(sp.x-first.x-(k-1)*step)>step*0.18 or math.abs(sp.y-first.y)>step*0.18 then
                    line=false break
                end
            end
            if not line then continue end
            for _,row in ipairs({1,6}) do
                attempts+=1
                if attempts>64 then break end
                local g={x=first.x,y=first.y-row*step,step=step,side=side}
                local state=learn(g,sprites)
                if state then return g,state end
            end
        end
    end
    -- Extra pawn icons outside the board can invalidate a whole-screen count.
    -- In that case only accept a square UI container with the same 32-piece proof.
    for _,box in ipairs(rectangles or {}) do
        local step=box.w/8
        local g={x=box.x+step/2,y=box.y+step/2,step=step,side=side}
        local state=learn(g,sprites)
        if state then return g,state end
    end
end
local function reconcile(pos,board,response)
    if same(pos.b,board) then return pos end
    for _,item in ipairs(legal(pos)) do
        if same(item.pos.b,board) then return item.pos end
    end
    -- A fast reply may arrive before the next sample, only trust a known first move.
    if response then
        for _,item in ipairs(legal(response)) do
            if same(item.pos.b,board) then return item.pos end
        end
    end
end

-- Roblox client
assert(game.PlaceId==Config.place,"Aero • другой PlaceId: "..tostring(game.PlaceId))
local players=game:GetService("Players")
local guiService=game:GetService("GuiService")
local input=game:GetService("UserInputService")
local run=game:GetService("RunService")
local player=assert(players.LocalPlayer,"Aero • нет LocalPlayer")
local gui=assert(player:WaitForChild("PlayerGui",10),"Aero • нет PlayerGui")
local id="AeroPhonk_"..Config.place
local old=gui:FindFirstChild(id)
if old and old:IsA("ScreenGui") and old:GetAttribute("AeroUI") then old:Destroy() end
local function create(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent
    return o
end
local screen=create("ScreenGui",gui,{Name=id,DisplayOrder=241,ResetOnSpawn=false,
    ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
screen:SetAttribute("AeroUI",true)
local connections={}
local function connect(signal,callback)
    table.insert(connections,signal:Connect(callback))
end
local function visible(o)
    for _=1,64 do
        if not o then return false end
        if o:IsA("ScreenGui") then return o~=screen and o.Enabled and o:IsDescendantOf(gui) end
        if o:IsA("GuiObject") and not o.Visible then return false end
        if o:IsA("CanvasGroup") and o.GroupTransparency>=0.97 then return false end
        o=o.Parent
    end
    return false
end
local function signature(o)
    if o:IsA("ImageLabel") or o:IsA("ImageButton") then
        if o.Image~="" and o.ImageTransparency<0.8 then
            return table.concat({o.Image,tostring(o.ImageRectOffset),tostring(o.ImageRectSize),
                tostring(o.ImageColor3)},"|")
        end
    elseif o:IsA("TextLabel") or o:IsA("TextButton") then
        local t=o.ContentText
        if #t<=4 and t~="" and o.TextTransparency<0.8 then
            local cp=utf8.codepoint(t)
            if (cp>=0x2654 and cp<=0x265F) or t:match("^[KQRBNPkqrbnp]$") then
                return "T|"..t.."|"..tostring(o.TextColor3)
            end
        end
    end
end
local function collect(root,calibrate)
    local sprites,rectangles={},{}
    local lobby=false
    for _,o in ipairs(root:GetDescendants()) do
        if not o:IsA("GuiObject") or o:IsDescendantOf(screen) then continue end
        if (o:IsA("TextButton") or o:IsA("TextLabel")) and o.TextTransparency<0.8 then
            local t=o.ContentText:gsub("^%s+",""):gsub("%s+$","")
            if (t=="ИГРАТЬ" or t=="Играть" or t:lower()=="play") and visible(o) then lobby=true end
        end
        local size=o.AbsoluteSize
        if size.X<6 or size.Y<6 then continue end
        if calibrate and #rectangles<36 and size.X>120 and math.abs(size.X-size.Y)<size.X*0.03
            and visible(o) then
            local xy=o.AbsolutePosition
            table.insert(rectangles,{x=xy.X,y=xy.Y,w=size.X})
        end
        local key=signature(o)
        if key and visible(o) then
            if #sprites>=Config.maxSprites then return {},true end
            local mid=o.AbsolutePosition+size*0.5
            table.insert(sprites,{key=key,x=mid.X,y=mid.Y,w=size.X,h=size.Y,obj=o})
        end
    end
    return sprites,lobby,rectangles
end
local function boardRoot(g,sprites)
    local root=nil
    for _,sp in ipairs(sprites) do
        if g.map[sp.key] and cell(g,sp) then
            if not root then root=sp.obj.Parent end
            while root and not sp.obj:IsDescendantOf(root) do root=root.Parent end
            if not root then return nil end
        end
    end
    return root
end

-- Flat mobile UI. Use atlas only when local assets are available.
local px,vec,rgb=UDim2.fromOffset,Vector2.new,Color3.fromRGB
local bg,card,accent,muted,white=rgb(28,23,40),rgb(48,40,65),rgb(173,141,235),rgb(193,182,213),rgb(248,245,255)
local function rounded(o,r)
    create("UICorner",o,{CornerRadius=UDim.new(0,r)})
    return o
end
local function frame(parent,x,y,w,h,color)
    return create("Frame",parent,{Position=px(x,y),Size=px(w,h),BorderSizePixel=0,
        BackgroundColor3=color or bg,BackgroundTransparency=color and 0 or 1})
end
local function label(parent,class,t,x,y,w,h,size,color)
    local obj=create(class,parent,{Position=px(x,y),Size=px(w,h),Text=t,TextSize=size,
        Font=Enum.Font.GothamMedium,TextColor3=color or white,BackgroundColor3=card,
        BackgroundTransparency=class=="TextLabel" and 1 or 0,BorderSizePixel=0})
    if class~="TextLabel" then rounded(obj,10) end
    return obj
end
local function btn(parent,t,x,y,w,h)
    return label(parent,"TextButton",t,x,y,w,h,14)
end
local atlas
pcall(function()
    if type(getcustomasset)=="function" and type(isfile)=="function" and isfile(Config.atlas) then
        atlas=getcustomasset(Config.atlas)
    end
end)
local function portrait(parent,i,w)
    if not atlas then return end
    local r=Config.portraits[i]
    rounded(create("ImageLabel",parent,{Size=px(w,w),Image=atlas,BackgroundTransparency=1,
        ImageRectOffset=vec(r[1],r[2]),ImageRectSize=vec(r[3],r[3])}),w)
end
local launch=rounded(btn(screen,"A",8,8,44,44),30)
launch.TextSize,launch.TextColor3,launch.Font=23,accent,Enum.Font.GothamBold
portrait(launch,1,44)
local panel=rounded(frame(screen,10,60,272,328,bg),18)
panel.Visible=false
panel.Active=true
local scale=create("UIScale",panel,{Scale=1})
local title=label(panel,"TextLabel","Aero",12,8,70,36,24,accent)
title.Font=Enum.Font.GothamBold
local avatar=rounded(label(panel,"TextLabel","♞",86,10,32,32,21,white),18)
avatar.BackgroundTransparency=0
portrait(avatar,2,32)
local close=btn(panel,"×",224,9,36,34)
local exit=btn(panel,"Выйти",148,9,69,34)
local sideWhite=btn(panel,"Старт белыми",12,52,121,36)
local sideBlack=btn(panel,"Старт чёрными",139,52,121,36)
label(panel,"TextLabel","Сила",12,94,50,24,14,muted)
local rating=label(panel,"TextLabel","",112,94,148,24,15,accent)
rating.TextXAlignment=Enum.TextXAlignment.Right
local slider=btn(panel,"",12,118,248,28)
slider.BackgroundTransparency=1
local track=rounded(frame(slider,5,11,238,6,card),4)
local fill=rounded(frame(track,0,0,0,6,accent),4)
local knob=rounded(frame(track,0,-5,16,16,white),9)
local hintsButton=btn(panel,"",12,152,248,35)
local autoButton=btn(panel,"",12,193,248,35)
local field=label(panel,"TextBox","",12,235,117,34,15)
field.ClearTextOnFocus=false
field.PlaceholderText="Ход e2e4"
field.PlaceholderColor3=muted
local submit=btn(panel,"Записать",135,235,125,34)
local status=label(panel,"TextLabel","Начни партию и выбери цвет фигур снизу.",12,274,248,47,13,muted)
status.TextWrapped=true
local arrow=frame(screen,0,0,0,0)
local shaft=rounded(frame(arrow,0,0,1,5,accent),3)
local left=rounded(frame(arrow,0,0,1,5,accent),3)
local right=rounded(frame(arrow,0,0,1,5,accent),3)
local badge=rounded(label(screen,"TextLabel","",8,56,90,28,14,white),9)
badge.BackgroundTransparency=0
local function hide()
    arrow.Visible,badge.Visible=false,false
end
hide()
local function line(o,a,b)
    local delta=b-a
    o.AnchorPoint=vec(0.5,0.5)
    o.Position=px((a.X+b.X)/2,(a.Y+b.Y)/2)
    o.Size=px(delta.Magnitude,5)
    o.Rotation=math.deg(math.atan2(delta.Y,delta.X))
end
local function show(g,m)
    local a,z=vec(point(g,m.a)),vec(point(g,m.z))
    local d=(z-a).Unit*g.step*0.31
    local n=vec(-d.Y,d.X)*0.64
    line(shaft,a,z)
    line(left,z,z-d+n)
    line(right,z,z-d-n)
    arrow.Visible=true
    badge.Text=uci(m)
    badge.Visible=not panel.Visible
end
local function layout()
    local size=screen.AbsoluteSize
    local x,y=launch.Position.X.Offset,launch.Position.Y.Offset
    x,y=math.clamp(x,0,math.max(0,size.X-44)),math.clamp(y,0,math.max(0,size.Y-44))
    launch.Position=px(x,y)
    scale.Scale=math.clamp(math.min((size.Y-8)/328,(size.X-8)/272),0.45,1)
    local w,h=272*scale.Scale,328*scale.Scale
    local dx=if y+52+h<size.Y then x elseif x+52+w<size.X then x+52 else x-w-8
    panel.Position=px(math.clamp(dx,0,math.max(0,size.X-w)),math.clamp(y+52,0,math.max(0,size.Y-h)))
    badge.Position=px(math.min(x,math.max(0,size.X-90)),y+76<size.Y and y+48 or y-32)
    badge.Visible=arrow.Visible and not panel.Visible
end
layout()
local alive,focused,hints,auto=true,true,true,false
local elo=1800
local virtual
local grid,pos,root,choice,expected,pending
local manual,busy,thinking=false,false,false
local epoch=0
local lastChange,invalidSince,waiting=0,nil,nil
local stable=0
local function updateButtons()
    rating.Text="≈ "..elo.." Elo"
    local posX=(elo-600)/2000*238
    fill.Size,knob.Position=px(posX,6),px(posX-8,-5)
    hintsButton.Text="Подсказки ходов     "..(hints and "ВКЛ" or "ВЫКЛ")
    autoButton.Text="Автоигра     "..(auto and "ВКЛ" or "ВЫКЛ")
    hintsButton.TextColor3=hints and accent or muted
    autoButton.TextColor3=auto and accent or muted
    field.Visible,submit.Visible=manual,manual
end
local mode=label(panel,"TextLabel","Phonk Chess   •   v"..game.PlaceVersion,12,235,248,34,13,muted)
local function refresh()
    updateButtons()
    mode.Visible=not manual
    if grid and not manual then
        mode.Text=(grid.side==1 and "Белые" or "Чёрные").."   •   "..(pos.turn==grid.side and "Твой ход" or "Ход соперника")
    else mode.Text="Phonk Chess   •   v"..game.PlaceVersion end
end
refresh()
local function invalidate()
    epoch+=1
    choice,thinking=nil,false
    hide()
end
local function disableAuto(msg)
    auto=false
    refresh()
    if msg then status.Text=msg end
end
local function reset(msg)
    invalidate()
    grid,pos,root,expected,pending=nil,nil,nil,nil,nil
    manual,waiting,invalidSince,stable=false,nil,nil,0
    field.Text=""
    disableAuto(msg)
end
local function manualGrid(side)
    local ref=Config.reference
    local size=screen.AbsoluteSize
    local inset=guiService:GetGuiInset()
    local h=size.Y+inset.Y
    local step=ref[3]/ref[5]*h/8
    return {side=side,step=step,x=(ref[1]+ref[3]/2)/ref[4]*size.X-3.5*step,
        y=(ref[2]+ref[3]/2)/ref[5]*h-3.5*step-inset.Y}
end
local function start(side)
    if busy then return end
    reset("Проверяю расстановку…")
    local sprites,lobby,boxes=collect(gui,true)
    grid,pos=detect(sprites,side,boxes)
    if grid then root=boardRoot(grid,sprites) end
    if not root or not (root:IsA("GuiObject") or root:IsA("ScreenGui")) or lobby then
        manual=true
        grid,pos,root=manualGrid(side),initial(),nil
        status.Text=(lobby and "Возможно, лобби. " or "Доска не распознана. ").."Вводи ходы обеих сторон."
        warn("Aero",game.PlaceId,game.PlaceVersion,"sprites",#sprites,"lobby",lobby,"manual")
    else
        status.Text="Доска распознана. Проверяю позицию."
    end
    lastChange=os.clock()
    refresh()
end
local function advance(nextPos)
    invalidate()
    pos,waiting,expected=nextPos,nil,nil
    lastChange,stable,invalidSince=os.clock(),0,nil
    refresh()
    status.Text=manual and "Вводи ходы за обе стороны по очереди." or "Позиция обновлена"
end
local function record()
    if not manual then return end
    local item=byText(pos,field.Text)
    if not item then status.Text="Недопустимый ход. Пример e2e4." return end
    field.Text=""
    advance(item.pos)
end
connect(submit.Activated,record)
connect(field.FocusLost,function(enter) if enter then record() end end)
connect(sideWhite.Activated,function() start(1) end)
connect(sideBlack.Activated,function() start(-1) end)
connect(hintsButton.Activated,function()
    hints=not hints
    if not hints then
        hide()
        status.Text="Подсказки выключены"
    elseif choice and not invalidSince then
        show(grid,choice.move)
        status.Text=uci(choice.move)
    else status.Text="Подсказки включены" end
    refresh()
end)
connect(autoButton.Activated,function()
    if auto then disableAuto("Автоигра остановлена") return end
    if root and not root:IsA("GuiObject") then
        status.Text="Нет отдельной области доски. Доступны подсказки."
        return
    end
    if manual or not root or invalidSince or busy or waiting then
        status.Text="Начни матч и выбери свой цвет. Нужна распознанная доска."
        return
    end
    local ok,result=pcall(function()
        local v=input:CreateVirtualInput()
        v.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
        return v
    end)
    if not ok or not result then
        warn("Aero • VirtualInput",result)
        disableAuto("VirtualInput недоступен. Играй по подсказкам.")
        return
    end
    virtual,auto=result,true
    lastChange=os.clock()
    status.Text="Автоигра включена"
    refresh()
end)
local drag,slide
local function primary(e)
    return e.UserInputType==Enum.UserInputType.Touch or e.UserInputType==Enum.UserInputType.MouseButton1
end
local function follows(e,held)
    return held and (e==held or (held.UserInputType==Enum.UserInputType.MouseButton1
        and e.UserInputType==Enum.UserInputType.MouseMovement))
end
local function adjust(x)
    local fraction=(x-track.AbsolutePosition.X)/math.max(1,track.AbsoluteSize.X)
    local newElo=600+100*math.round(20*math.clamp(fraction,0,1))
    if newElo~=elo then
        elo=newElo
        invalidate()
        refresh()
    end
end
connect(slider.InputBegan,function(e)
    if primary(e) then slide=e adjust(e.Position.X) end
end)
connect(launch.InputBegan,function(e)
    if primary(e) then drag={input=e,from=e.Position,at=launch.AbsolutePosition} end
end)
connect(input.InputChanged,function(e)
    if follows(e,slide) then adjust(e.Position.X) end
    if drag and follows(e,drag.input) then
        local delta=e.Position-drag.from
        if delta.Magnitude>6 or drag.moved then
            drag.moved=true
            launch.Position=px(drag.at.X+delta.X,drag.at.Y+delta.Y)
            layout()
        end
    end
end)
connect(input.InputEnded,function(e)
    if e==slide then slide=nil end
    if drag and e==drag.input then
        if not drag.moved then panel.Visible=not panel.Visible layout() end
        drag=nil
    end
end)
connect(close.Activated,function() panel.Visible=false layout() end)
connect(exit.Activated,function() screen:Destroy() end)
connect(screen:GetPropertyChangedSignal("AbsoluteSize"),function()
    layout()
    if manual then grid=manualGrid(grid.side) invalidate()
    elseif grid then reset("Размер изменился. Нужен новый старт.") end
end)

-- Input goes only to the calibrated board. Never retry unconfirmed moves.
local down=nil
local function release()
    if not down then return true end
    local at=down
    local ok=pcall(function()
        virtual:SendTouch(1,Enum.UserInputState.End,at)
    end)
    if ok then down=nil end
    return ok
end
local function allowed()
    return alive and screen.Parent==gui and focused and not guiService.MenuIsOpen
        and not input:GetFocusedTextBox() and not slide and not drag
end
local function hitBoard(at)
    local size=screen.AbsoluteSize
    if at.X<0 or at.Y<0 or at.X>=size.X or at.Y>=size.Y then return false end
    for _,o in ipairs(gui:GetGuiObjectsAtPosition(math.round(at.X),math.round(at.Y))) do
        if o==root or o:IsDescendantOf(root) then return true end
        if o:IsDescendantOf(arrow) then continue end
        if o.Active or o:IsA("GuiButton") or o:IsA("TextBox") or o.BackgroundTransparency<0.98 then return false end
    end
    return false
end
local function verified(token,item)
    if token~=epoch or not auto or not allowed() or not root or not visible(root)
        or invalidSince or item~=choice or pos.turn~=grid.side or down then return false end
    local sprites,lobby=collect(gui)
    if lobby then return false end
    local b=readGrid(grid,sprites)
    return b and same(b,pos.b)
end
local function tap(at)
    virtual:SendTouch(1,Enum.UserInputState.Begin,at)
    down=at
    task.wait(0.055)
    return release()
end
local function sendMove()
    local token,item=epoch,choice
    local m=item.move
    if m.p then disableAuto("Превращение. Сыграй "..uci(m).." вручную.") return end
    local from,to=vec(point(grid,m.a)),vec(point(grid,m.z))
    busy=true
    task.spawn(function()
        local ok,result=pcall(function()
            if not verified(token,item) or not hitBoard(from) or not hitBoard(to) then return false end
            if not tap(from) then return false end
            task.wait(0.12)
            if not verified(token,item) or not hitBoard(to) then return false end
            expected=item.pos
            return tap(to)
        end)
        if not release() then virtual=nil down=nil result=false end
        busy=false
        if not alive then return end
        if not ok then warn("Aero • SendTouch",result) end
        if not ok or not result then
            disableAuto("Касание не подтверждено. Проверь доску и ход.")
        elseif token==epoch then
            waiting=os.clock()
            status.Text="Проверяю "..uci(m)
        end
    end)
end
local function analyze()
    local token,state,level=epoch,pos,elo
    thinking=true
    task.spawn(function()
        local slice=os.clock()
        local function poll()
            if os.clock()-slice>0.004 then
                task.wait()
                slice=os.clock()
            end
            return alive and token==epoch and focused
        end
        local ok,item,info=pcall(choose,state,level,poll)
        if epoch~=token or not alive then return end
        thinking=false
        if not ok then
            warn("Aero • search",item)
            reset("Ошибка расчёта")
        elseif not item then
            reset(info)
        elseif focused and not invalidSince then
            choice=item
            if hints then
                show(grid,item.move)
                status.Text=(manual and "Ручной ввод • " or "Ход • ")..uci(item.move)
            end
        end
    end)
end
local function observe(now)
    local board
    if root and root:IsDescendantOf(gui) and visible(root) then
        local sprites=collect(root)
        board=readGrid(grid,sprites)
    end
    if board and same(board,pos.b) then
        if invalidSince and choice and hints then show(grid,choice.move) end
        stable+=1
        pending,invalidSince=nil,nil
        return true
    end
    hide()
    stable=0
    invalidSince=invalidSince or now
    if board and pending and same(board,pending) then
        local nextPos=reconcile(pos,board,expected or (choice and choice.pos))
        if nextPos then
            pending=nil
            advance(nextPos)
            return false
        end
    end
    pending=board
    if now-invalidSince>1.8 then
        reset("Связь с доской потеряна. Автоигра выключена.")
        pending=nil
    end
    return false
end
local function tickBoard()
    if not grid or not focused or busy then return end
    local now=os.clock()
    if not manual and not observe(now) then return end
    if waiting then
        if now-waiting>2 then
            waiting,expected=nil,nil
            disableAuto("Ход не принят. Повтора не будет.")
        end
        return
    end
    if pos.turn~=grid.side then return end
    if not choice and not thinking and (auto or hints) and not slide then analyze() end
    if auto and choice and stable>=3 and now-lastChange>0.7 and allowed() then sendMove() end
end
connect(input.WindowFocusReleased,function()
    focused=false
    drag,slide=nil,nil
    release()
    invalidate()
    disableAuto("Фокус потерян. Автоигра выключена.")
end)
connect(input.WindowFocused,function() focused=true end)
connect(guiService.MenuOpened,function()
    release()
    if auto then disableAuto("Меню Roblox открыто. Автоигра выключена.") end
end)
local function cleanup()
    if not alive then return end
    alive,auto=false,false
    epoch+=1
    release()
    for _,c in ipairs(connections) do c:Disconnect() end
    table.clear(connections)
end
connect(screen.Destroying,cleanup)
local elapsed=0
connect(run.Heartbeat,function(dt)
    if screen.Parent~=gui then cleanup() return end
    elapsed+=dt
    if elapsed<0.19 then return end
    elapsed=0
    local ok,err=pcall(tickBoard)
    if not ok then
        warn("Aero • board",err)
        reset("Не удалось прочитать доску.")
    end
end)
