-- Smoke test: loads the addon against minimal stubs of the WoW API, then
-- drives the slash commands, the options panel and combat transitions, and
-- asserts that nothing protected is touched during combat lockdown.
-- Run from the repo root: lua tests/smoke.lua  (ends with SMOKE_OK)
local now = 100
local inCombat, formID = false, 0
local lockdown = false   -- InCombatLockdown: starts after PLAYER_REGEN_DISABLED, ends before PLAYER_REGEN_ENABLED
local handlers, frames = {}, {}
local played = 0
local function obj()
  local o = {shown=false, alpha=1, scripts={}, events={}}
  local mt = {}
  mt.__index = function(t,k)
    if k=="IsShown" then return function(self) return self.shown end end
    if k=="Show" then return function(self) self.shown=true end end
    if k=="Hide" then return function(self) self.shown=false end end
    if k=="SetScript" then return function(self,n,f) self.scripts[n]=f end end
    if k=="GetAlpha" then return function(self) return self.alpha end end
    if k=="SetAlpha" then return function(self,a) assert(type(a)=="number") self.alpha=a end end
    if k=="RegisterEvent" then return function(self,e) self.events[e]=true end end
    if k=="RegisterUnitEvent" then return function(self,e) self.events[e]=true end end
    if k=="CreateTexture" or k=="CreateFontString" then return function(self) local c=obj(); self.kids=self.kids or {}; table.insert(self.kids,c); return c end end
    if k=="SetVertexColor" then return function(self,r,g,b,a) self.vc={r,g,b,a} end end
    if k=="SetStatusBarColor" then return function(self,r,g,b) self.color={r,g,b} end end
    if k=="SetValue" then return function(self,v) self.value=v end end
    if k=="SetShown" then return function(self,v) self.shown=v and true or false end end
    if k=="GetStatusBarTexture" then return function(self) self.fillTex = self.fillTex or obj(); return self.fillTex end end
    if k=="SetDesaturated" then return function(self,v) self.desat = v and true or false end end
    if k=="SetBlendMode" then return function(self,m) self.blend = m end end
    if k=="GetCenter" then return function(self) return self.cx or 500, self.cy or 400 end end
    if k=="GetScale" then return function() return 1 end end
    if k=="EnableMouse" then return function(self,on) self.mouse=on end end
    if k=="SetPoint" then return function(self,_,_,_,x,y) self.px, self.py = x, y end end
    if k=="GetWidth" then return function() return 440 end end
    if k=="GetHeight" then return function() return 10 end end
    if k=="IsVisible" then return function() return true end end
    if k=="SetAtlas" then return function(self,a) self.atlas=a end end
    if k=="CreateMaskTexture" then return function(self) return obj() end end
    if k=="AddMaskTexture" then return function(self,m) assert(m) self.mask=m end end
    if k=="RemoveMaskTexture" then return function(self,m) assert(self.mask==m, "removing a mask that isn't on") self.mask=nil end end
    if k=="SetClipsChildren" then return function(self,v) self.clips=v end end
    if k=="CreateAnimationGroup" or k=="CreateAnimation" then return function(self) local c=obj(); self.anims=c; return c end end
    if k=="SetStatusBarTexture" then return function(self,t) self.tex=t end end
    if k=="SetMinMaxValues" then return function(self,a,b) self.min, self.max = a, b end end
    if k=="HookScript" then return function(self,n,f) self.hooks=self.hooks or {}; self.hooks[n]=f end end
    if k=="GetFrameLevel" then return function() return 1 end end
    if k=="SetFont" then return function(self,p,s,f) assert(type(p)=="string" and type(s)=="number" and type(f)=="string") return true end end
    if k=="SetFormattedText" then return function(self,fmt,...) self.text=fmt:format(...) end end
    if k=="SetText" then return function(self,t) assert(t~=nil) self.text=t end end
    if k=="SetScale" then return function(self,s) assert(s>0) end end
    if k:match('^%l') then return nil end
    return function() end
  end
  return setmetatable(o, mt)
end
_G.UnitClass=function() return "Druid","DRUID" end
_G.CreateFrame=function(ftype, name, parent) local f=obj(); f.ftype=ftype; f.parent=parent; table.insert(frames,f); if name then _G[name]=f end return f end
_G.UIParent=obj()
_G.InCombatLockdown=function() return lockdown end
_G.GetTime=function() return now end
_G.UnitAffectingCombat=function() return inCombat end
_G.GetShapeshiftFormID=function() return formID end
_G.GetShapeshiftForm=function() return 0 end
_G.GetShapeshiftFormInfo=function() end
_G.hooksecurefunc=function() end
_G.PlaySound=function(id, ch) assert(type(id)=="number" and ch=="Master") played=played+1 end
_G.print=function(...) io.write("[print] ", table.concat({...}," "), "\n") end
_G.strlower=string.lower
_G.strtrim=function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
_G.Enum={PlayerSwingType={MainHand=0,OffHand=1,Ranged=2}, PowerType={Mana=0, Energy=3}, LuaCurveType={Linear=0,Step=1}}
local mana, maxMana = 1000, 1000
local energy = 0
local COSTS = { [768]=100, Rejuvenation=80, ["Healing Touch"]=200 }
local known = { Rejuvenation=true, ["Healing Touch"]=true, Shred=true, Claw=true, ["Ferocious Bite"]=true, Rip=true }
local ENERGY_COSTS = { Shred=60, Claw=45, ["Ferocious Bite"]=35, Rip=30 }
local clearcast = false   -- "0" = listed as costing 0, "none" = no energy cost listed
_G.UnitPower=function(u,t) assert(t==0 or t==3) if t==3 then return energy end return mana end
-- curve stubs: linear interpolation over sorted points
local function mkcurve(color)
  local c={pts={}}
  function c:SetType() end
  function c:AddPoint(x,y) table.insert(self.pts,{x,y}) table.sort(self.pts,function(a,b) return a[1]<b[1] end) end
  function c:Evaluate(x)
    local p=self.pts
    if x<=p[1][1] then return p[1][2] end
    for i=1,#p-1 do local a,b=p[i],p[i+1]
      if x>=a[1] and x<=b[1] then local t=(b[1]==a[1]) and 1 or (x-a[1])/(b[1]-a[1])
        if color then return CreateColor(a[2].r+(b[2].r-a[2].r)*t, a[2].g+(b[2].g-a[2].g)*t, a[2].b+(b[2].b-a[2].b)*t, 1) end
        return a[2]+(b[2]-a[2])*t end end
    return p[#p][2]
  end
  return c
end
_G.C_CurveUtil={CreateCurve=function() return mkcurve(false) end, CreateColorCurve=function() return mkcurve(true) end}
_G.CreateColor=function(r,g,b,a) return {r=r,g=g,b=b,a=a, GetRGBA=function(self) return self.r,self.g,self.b,self.a end} end
_G.UnitPowerPercent=function(u,t,unmod,curve)
  assert(t==0 or t==3)
  if t==3 then local e = (energy=="S") and 50 or energy; return curve:Evaluate(e/100) end
  local m = (mana==777) and 300 or mana; return curve:Evaluate(m/maxMana)
end
_G.UnitPowerMax=function(u,t) assert(t==0 or t==3) if t==3 then return 100 end return maxMana end
_G.C_Spell={
  GetSpellInfo=function(n) if type(n)=="number" or known[n] then return {name=n} end end,
  GetSpellPowerCost=function(n)
    if ENERGY_COSTS[n] and known[n] then
      if clearcast == "none" then return {} end
      local c = clearcast and 0 or ENERGY_COSTS[n]
      return {{type=3, cost=c, minCost=c, requiredAuraID=0}}
    end
    if COSTS[n] and (type(n)=="number" or known[n]) then return {{type=0, cost=COSTS[n], minCost=COSTS[n], requiredAuraID=0}} end
    return {}
  end,
}

-- Settings API stubs
local registered, notified, buttons, inits, opened = {}, {}, {}, {}, nil
local function mkInit(kind, setting) local i={kind=kind, setting=setting}; function i:SetParentInitializer(p) self.parent=p end; function i:AddModifyPredicate(f) self.preds=self.preds or {}; table.insert(self.preds,f) end; table.insert(inits,i); return i end
_G.Settings = {
  VarType={Boolean="boolean",String="string",Number="number"},
  RegisterVerticalLayoutCategory=function() return {GetID=function() return 42 end}, {AddInitializer=function() end} end,
  RegisterProxySetting=function(cat, var, t, name, def, get, set) assert(type(def)==t, var.." default type") local st={get=get,set=set,def=def}; function st:GetValue() return get() end; function st:SetValue(v) assert(type(v)==t) set(v) end; registered[var]=st; return st end,
  CreateControlTextContainer=function() local c={data={}}; function c:Add(v) table.insert(self.data,{value=v}) end; function c:GetData() return self.data end; return c end,
  CreateDropdown=function(cat,s,opts) local i=mkInit("dropdown",s); i.opts=opts; return i end,
  CreateCheckbox=function(cat,s) return mkInit("checkbox",s) end,
  CreateSlider=function(cat,s) return mkInit("slider",s) end,
  CreateSliderOptions=function() return {SetLabelFormatter=function() end} end,
  RegisterAddOnCategory=function() end, OpenToCategory=function(id) opened=id end,
  NotifyUpdate=function(v) notified[v]=(notified[v] or 0)+1 end,
}
_G.CreateSettingsListSectionHeaderInitializer=function() return mkInit("header") end
_G.CreateSettingsButtonInitializer=function(name, text, click) local i=mkInit("button"); i.click=click; buttons[name]=i; return i end
_G.UnitExists=function() return false end
local swimming, knowsAquatic = false, true
_G.IsSwimming=function() return swimming end
_G.UnitIsDeadOrGhost=function() return false end
_G.UnitOnTaxi=function() return false end
_G.C_SpellBook={IsSpellKnown=function(id) assert(id==1066) return knowsAquatic end}
_G.UnitCanAttack=function() return false end
_G.GetComboPoints=function() return 0 end
local drivers = {}
_G.RegisterStateDriver=function(f, kind, cond) assert(kind=="visibility") assert(not lockdown, "RegisterStateDriver in combat") drivers[f]=cond end
_G.UnregisterStateDriver=function(f, kind) assert(not lockdown, "UnregisterStateDriver in combat") drivers[f]=nil end
_G.SlashCmdList={}
_G.math.random = math.random

local ns = {}
-- Load the files the way the game does: in TOC order.
local toc, savedVars = {}, nil
for raw in io.lines("Moonglade/Moonglade.toc") do
  local line = raw:gsub("%s+$", "")
  savedVars = line:match("^## SavedVariables:%s*(.+)$") or savedVars
  if line ~= "" and not line:match("^#") then toc[#toc+1] = line end
end
assert(savedVars == "MoongladeDB", "TOC saves MoongladeDB")
assert(#toc == 6 and toc[1] == "Moonglade.lua", "TOC lists the core file first")
for _, f in ipairs(toc) do
  assert(loadfile("Moonglade/" .. f))("Moonglade", ns)
end
assert(SLASH_MOONGLADE1 == "/moonglade" and SLASH_MOONGLADE2 == "/mg" and SLASH_MOONGLADE3 == nil, "slash commands")
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end end end
local function tick(dt) now=now+dt for _, f in ipairs(frames) do if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end end end
local root = _G.MoongladeFunFrame
local blizz = {}
for _, n in ipairs({"SwingTimerMainHandFrame","SwingTimerOffHandFrame","SwingTimerRangedFrame"}) do blizz[n]=obj(); _G[n]=blizz[n] end
local mh = blizz.SwingTimerMainHandFrame
local function setForm(id) formID=id; fire("UPDATE_SHAPESHIFT_FORM") end
local function combat(on) inCombat=on; if on then fire("PLAYER_REGEN_DISABLED"); lockdown=true else lockdown=false; fire("PLAYER_REGEN_ENABLED") end end

-- old saved setting: fun was on (Cat), migrates to modes.cat = "fun"
MoongladeDB = { fun = true, pos = {x=10, y=20}, combo = { scale = 1.4, glowStyle = "square" } }
fire("ADDON_LOADED","Blizzard_SwingTimer"); fire("ADDON_LOADED","Moonglade"); fire("PLAYER_ENTERING_WORLD")
assert(MoongladeDB.modes.cat=="fun" and MoongladeDB.fun==nil, "migrated")
assert(MoongladeDB.bar.scale==1.4 and MoongladeDB.bar.glowStyle==nil and MoongladeDB.combo==nil, "combo settings moved to the power bar")
MoongladeDB.bar.scale = nil
assert(not root.shown and mh.alpha==0, "all hidden out of combat")

-- defaults: bear shows Blizzard bars in combat, cat is fun, caster hides
setForm(5); combat(true)
assert(mh.alpha==1 and not root.shown, "bear: show")
setForm(1)
assert(mh.alpha==0 and root.shown, "cat: fun")
for i=1,120 do if i%60==1 then fire("PLAYER_SWING",1.0,0) end tick(1/60) end
setForm(0)
assert(mh.alpha==0 and not root.shown, "caster: hide")
-- set current form (caster) to show, in combat
SlashCmdList.MOONGLADE("show")
assert(mh.alpha==1 and not root.shown, "caster now show")
SlashCmdList.MOONGLADE("fun bear"); setForm(5)
assert(mh.alpha==0 and root.shown, "bear now fun")
SlashCmdList.MOONGLADE("hide")   -- current = bear
assert(mh.alpha==0 and not root.shown, "bear now hide")
SlashCmdList.MOONGLADE("show boomkin"); assert(MoongladeDB.modes.moonkin=="show")
SlashCmdList.MOONGLADE("fun nonsense")
SlashCmdList.MOONGLADE("hide all"); for _,v in pairs(MoongladeDB.modes) do assert(v=="hide") end
setForm(1); assert(not root.shown and mh.alpha==0)
SlashCmdList.MOONGLADE("fun"); assert(root.shown, "cat fun again")
combat(false); assert(not root.shown)
-- unknown form -> other
formID=nil; _G.GetShapeshiftForm=function() return 3 end; _G.GetShapeshiftFormInfo=function() return "icon", true, true, 99999 end
fire("UPDATE_SHAPESHIFT_FORM"); SlashCmdList.MOONGLADE("show"); assert(MoongladeDB.modes.other=="show")
_G.GetShapeshiftForm=function() return 0 end; _G.GetShapeshiftFormInfo=function() end; formID=1

-- preview and move still work
SlashCmdList.MOONGLADE("preview"); assert(root.shown); for i=1,60*11 do tick(1/60) end; assert(not root.shown, "preview ends")
SlashCmdList.MOONGLADE("move"); assert(root.shown and root.mouse); tick(1/60)
assert(root.px==10 and root.py==20, "saved pos kept")
SlashCmdList.MOONGLADE("move"); assert(not root.shown and not root.mouse)
SlashCmdList.MOONGLADE("help")
SlashCmdList.MOONGLADE("")
-- mana HUD
local hud = _G.MoongladeManaHud
local function kidsOf(p) local out={} for _,k in ipairs(p.kids or {}) do out[#out+1]=k end for _,f in ipairs(frames) do if f.parent==p and f.kids then for _,k in ipairs(f.kids) do out[#out+1]=k end end end return out end
local function tierIs(t) return ns.HudStatus():match("^tier=(%S+)") == t end
_G.GetShapeshiftForm=function() return 0 end
fire("UPDATE_SHAPESHIFT_FORM"); assert(not hud.shown and tierIs("hidden"), "caster: hidden")
_G.GetShapeshiftForm=function() return 3 end; _G.GetShapeshiftFormInfo=function() return "icon", true, true, 768 end
local COLORS = { none={0.33,0.37,0.43}, rejuv={0.18,0.44,0.85}, touch={0.18,0.44,0.85}, both={0.18,0.44,0.85} }
local LABELS = { none="Stay in form", rejuv="Rejuv", touch="Rejuv or Touch", both="Rejuv + Touch" }
local IS_TIER = { ["Healing Touch"]=true }; for _, v in pairs(LABELS) do IS_TIER[v]=true end
local bar; for _, f in ipairs(frames) do if f.parent==hud and f.ftype=="StatusBar" then bar=f end end; assert(bar, "hud bar")
local function visibleLabels() local out={} for _, k in ipairs(kidsOf(hud)) do if k.text and k.alpha==1 and LABELS[k.text] ~= nil or (k.text and k.alpha==1) then table.insert(out,k.text) end end return out end
local function check(m, tier)
  mana = m; fire("UNIT_POWER_FREQUENT", "player")
  assert(hud.shown and tierIs(tier), ("mana %d -> %s, got %s"):format(m, tier, ns.HudStatus()))
  local c, want = bar.color, COLORS[tier]
  assert(math.abs(c[1]-want[1])<0.01 and math.abs(c[2]-want[2])<0.01 and math.abs(c[3]-want[3])<0.01, ("color at %d: %.2f %.2f %.2f want %s"):format(m, c[1],c[2],c[3], tier))
  local vis = {}
  for _, k in ipairs(kidsOf(hud)) do if IS_TIER[k.text] and k.alpha and k.alpha > 0.99 then vis[#vis+1]=k.text end end
  assert(#vis==1 and vis[1]==LABELS[tier], ("labels at %d: %s want %s"):format(m, table.concat(vis,","), LABELS[tier]))
  for _, k in ipairs(kidsOf(hud)) do if k.text and LABELS[k.text] and k.alpha and k.alpha>0.01 and k.alpha<0.99 then error("blended alpha at "..m) end end
  assert(bar.value==m or m==777)
end
for _, c in ipairs({{0,"none"},{150,"none"},{179,"none"},{180,"rejuv"},{299,"rejuv"},{300,"touch"},{379,"touch"},{380,"both"},{1000,"both"}}) do check(c[1], c[2]) end
-- odd max mana (rounding), thresholds near each other
maxMana = 1237; for _, c in ipairs({{179,"none"},{180,"rejuv"},{299,"rejuv"},{300,"touch"},{380,"both"}}) do check(c[1], c[2]) end
maxMana = 1000
known["Healing Touch"]=nil; mana=1000; fire("SPELLS_CHANGED"); assert(tierIs("rejuv"), "HT unknown -> rejuv tier max")
known["Healing Touch"]=true
_G.issecretvalue=function(v) return v==777 end; mana=777; fire("UNIT_POWER_FREQUENT","player"); assert(tierIs("secret"), "secret mana: "..ns.HudStatus())
local vis={} for _, k in ipairs(kidsOf(hud)) do if IS_TIER[k.text] and k.alpha and k.alpha>0.99 then vis[#vis+1]=k.text end end
assert(#vis==1 and vis[1]=="Rejuv or Touch", "secret mana (stub=300) still shows Rejuv or Touch via curves: "..table.concat(vis,","))
_G.issecretvalue=nil; mana=500
SlashCmdList.MOONGLADE("hud"); assert(not hud.shown, "toggled off")
SlashCmdList.MOONGLADE("hud"); assert(hud.shown, "toggled on")
SlashCmdList.MOONGLADE("hud move"); assert(hud.mouse)
hud.scripts.OnDragStart(hud); hud.cx, hud.cy = 600, 300; hud.scripts.OnDragStop(hud)
SlashCmdList.MOONGLADE("hud move"); assert(not hud.mouse and MoongladeDB.hud.pos.x==100 and MoongladeDB.hud.pos.y==-100)
SlashCmdList.MOONGLADE("hud move"); combat(true); assert(not hud.mouse, "auto-lock in combat"); combat(false)
SlashCmdList.MOONGLADE("hud scale 1.5"); assert(MoongladeDB.hud.scale==1.5)
SlashCmdList.MOONGLADE("hud scale 9"); assert(MoongladeDB.hud.scale==3, "clamped")
SlashCmdList.MOONGLADE("hud scale"); SlashCmdList.MOONGLADE("hud scale abc")
SlashCmdList.MOONGLADE("hud reset"); assert(MoongladeDB.hud.pos==nil and MoongladeDB.hud.scale==nil)
_G.GetShapeshiftForm=function() return 0 end; fire("UPDATE_SHAPESHIFT_FORM"); assert(not hud.shown)

-- ===== docked on the player frame =====
local container = {FrameTexture=obj(), AlternatePowerFrameTexture=obj()}
container.FrameTexture.shown=true
local manaBar = obj(); manaBar.ManaBarMask = obj(); manaBar.ManaBarMask.atlas="UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask"
_G.PlayerFrame = obj(); PlayerFrame.PlayerFrameContainer = container
_G.PlayerFrame_GetManaBar = function() return manaBar end
local pt = 3
_G.UnitPowerType = function() return pt end
local function hostIs(h) return ns.HudStatus():match("host=(%S+)") == h end
_G.GetShapeshiftForm=function() return 3 end; _G.GetShapeshiftFormInfo=function() return "icon", true, true, 768 end
mana=1000; fire("UPDATE_SHAPESHIFT_FORM")
local docked = _G.MoongladeManaHudDocked
assert(hostIs("frame") and docked and docked.shown and not hud.shown, "cat: docked third bar "..ns.HudStatus())
assert(docked.parent==PlayerFrame)
assert(container.AlternatePowerFrameTexture.shown and not container.FrameTexture.shown and manaBar.ManaBarMask.atlas=="Unit_BarMask", "art swapped")
local function dockCheck(m, tier, col)
  mana=m; fire("UNIT_POWER_FREQUENT","player")
  assert(tierIs(tier), m.." "..ns.HudStatus())
  local c=docked.color; assert(math.abs(c[1]-col[1])<0.01 and math.abs(c[3]-col[3])<0.01, ("dock color at %d: %.2f %.2f %.2f"):format(m,c[1],c[2],c[3]))
  local vis={} for _,k in ipairs(kidsOf(docked)) do if IS_TIER[k.text] and k.alpha and k.alpha>0.99 then vis[#vis+1]=k.text end end
  assert(#vis==1 and vis[1]==LABELS[tier], "dock labels at "..m..": "..table.concat(vis,","))
end
dockCheck(100,"none",{0.42,0.44,0.50}); dockCheck(200,"rejuv",{1,1,1}); dockCheck(1000,"both",{1,1,1})
local ticksShown=0 for _,k in ipairs(docked.kids) do if k.shown then ticksShown=ticksShown+1 end end
assert(ticksShown==3, "3 notches on docked bar, got "..ticksShown)
docked.scripts.OnEnter(docked)
local nums; for _,k in ipairs(kidsOf(docked)) do if k.text=="1000 / 1000" and k.shown then nums=k end end
assert(nums, "hover shows numbers")
docked.scripts.OnLeave(docked)
-- travel form: power is mana -> notches on the stock bar, art restored
pt=0; fire("UNIT_DISPLAYPOWER","player")
assert(hostIs("stock") and not docked.shown and not hud.shown, "travel: stock "..ns.HudStatus())
assert(container.FrameTexture.shown and not container.AlternatePowerFrameTexture.shown and manaBar.ManaBarMask.atlas=="UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", "art restored")
local overlay; for _,f in ipairs(frames) do if f.parent==PlayerFrame and f~=docked and f.ftype=="Frame" and f.shown then overlay=f end end
assert(overlay, "stock overlay shown")
local labelsFrame; for _,f in ipairs(frames) do if f.parent==overlay then labelsFrame=f end end
assert(not labelsFrame.shown, "text off by default")
assert(not MoongladeDB.hud.text)
SlashCmdList.MOONGLADE("hud text"); assert(MoongladeDB.hud.text==true)
assert(labelsFrame.shown, "stock label shows with status text off")
_G.C_CVar={GetCVar=function(n) if n=="statusTextDisplay" then return "NUMERIC" end end}; fire("CVAR_UPDATE")
assert(not labelsFrame.shown, "stock label steps aside for status text")
_G.C_CVar=nil; fire("CVAR_UPDATE"); assert(labelsFrame.shown)
manaBar.hooks.OnEnter(); assert(not labelsFrame.shown, "hover stock hides label"); manaBar.hooks.OnLeave(); assert(labelsFrame.shown)
-- float toggle
pt=3; fire("UNIT_DISPLAYPOWER","player"); assert(hostIs("frame"))
SlashCmdList.MOONGLADE("hud move"); assert(not hud.mouse, "no move while docked")
SlashCmdList.MOONGLADE("hud float"); assert(hostIs("float") and hud.shown and not docked.shown and container.FrameTexture.shown, "float")
SlashCmdList.MOONGLADE("hud move"); assert(hud.mouse, "move when floating"); SlashCmdList.MOONGLADE("hud move")
SlashCmdList.MOONGLADE("hud float"); assert(hostIs("frame") and docked.shown and MoongladeDB.hud.float==nil, "docked again")
SlashCmdList.MOONGLADE("hud off"); assert(not docked.shown and container.FrameTexture.shown, "off restores art")
SlashCmdList.MOONGLADE("hud on"); assert(docked.shown)
-- secret power type keeps last answer
_G.issecretvalue=function(v) return v=="S" end; pt="S"; fire("UNIT_DISPLAYPOWER","player"); assert(hostIs("frame"), "secret power type")
_G.issecretvalue=nil; pt=3
_G.GetShapeshiftForm=function() return 0 end; fire("UPDATE_SHAPESHIFT_FORM"); assert(hostIs("nil") and not docked.shown and container.FrameTexture.shown, "caster: art restored")
local dockLabels; for _,f in ipairs(frames) do if f.parent==docked and f.kids and f.kids[1] and IS_TIER[f.kids[1].text] then dockLabels=f end end
_G.GetShapeshiftForm=function() return 3 end; fire("UPDATE_SHAPESHIFT_FORM"); assert(hostIs("frame"))
assert(dockLabels.shown, "dock label with text on")
docked.scripts.OnEnter(docked); assert(not dockLabels.shown, "hover hides label"); docked.scripts.OnLeave(docked); assert(dockLabels.shown)
SlashCmdList.MOONGLADE("hud text off"); assert(not dockLabels.shown and MoongladeDB.hud.text==nil, "text off")
docked.scripts.OnEnter(docked); docked.scripts.OnLeave(docked); assert(not dockLabels.shown, "leave keeps label off")
SlashCmdList.MOONGLADE("hud float"); local floatLabels; for _,f in ipairs(frames) do if f.parent==hud and f.kids and f.kids[1] and IS_TIER[f.kids[1].text] then floatLabels=f end end
assert(hostIs("float") and not floatLabels.shown, "float label off")
SlashCmdList.MOONGLADE("hud text on"); assert(floatLabels.shown); SlashCmdList.MOONGLADE("hud text off"); SlashCmdList.MOONGLADE("hud float")

-- ===== options panel =====
assert(registered.Moonglade_Mode_cat and registered.Moonglade_Hud_enabled, "settings registered")
for var, st in pairs(registered) do local v = st:GetValue(); assert(v ~= nil, var.." value") end
for _, i in ipairs(inits) do if i.opts then for _, o in ipairs(i.opts()) do assert(o.value) end end end
registered.Moonglade_Mode_cat:SetValue("show"); assert(MoongladeDB.modes.cat=="show" and registered.Moonglade_Mode_cat:GetValue()=="show")
local before = notified.Moonglade_Mode_cat or 0
SlashCmdList.MOONGLADE("fun cat"); assert(notified.Moonglade_Mode_cat==before+1 and registered.Moonglade_Mode_cat:GetValue()=="fun", "slash notifies panel")
SlashCmdList.MOONGLADE("settings"); assert(opened==42, "/mg settings opens panel")
buttons["Preview fun mode"].click()
-- HUD in cat form, docked
_G.GetShapeshiftForm=function() return 3 end; pt=3; mana=100; fire("UPDATE_SHAPESHIFT_FORM"); assert(hostIs("frame"))
local function shownTicks() local n=0 for _,k in ipairs(docked.kids) do if k.shown then n=n+1 end end return n end
assert(shownTicks()==3)
registered.Moonglade_Hud_ticks:SetValue(false); assert(shownTicks()==0 and MoongladeDB.hud.ticks==false, "ticks off")
registered.Moonglade_Hud_ticks:SetValue(true); assert(shownTicks()==3 and MoongladeDB.hud.ticks==nil, "ticks on, stored as unset")
assert(math.abs(docked.color[1]-0.42)<0.01, "dimmed at 100")
registered.Moonglade_Hud_dim:SetValue(false); assert(math.abs(docked.color[1]-1)<0.01, "dim off keeps normal fill")
registered.Moonglade_Hud_dim:SetValue(true); assert(math.abs(docked.color[1]-0.42)<0.01)
registered.Moonglade_Hud_text:SetValue(true); assert(dockLabels.shown and MoongladeDB.hud.text==true)
local lbl; for _,k in ipairs(dockLabels.kids) do lbl=k end
assert(lbl.py==0, "label on bar")
registered.Moonglade_Hud_textPos:SetValue("below"); assert(lbl.py==-4 and MoongladeDB.hud.textPos=="below", "label below")
docked.scripts.OnEnter(docked); assert(dockLabels.shown, "label below stays on hover"); docked.scripts.OnLeave(docked)
registered.Moonglade_Hud_textPos:SetValue("on"); assert(lbl.py==0 and MoongladeDB.hud.textPos==nil)
registered.Moonglade_Hud_hoverNumbers:SetValue(false)
docked.scripts.OnEnter(docked); assert(dockLabels.shown, "no hover numbers: label stays"); docked.scripts.OnLeave(docked)
registered.Moonglade_Hud_hoverNumbers:SetValue(true)
registered.Moonglade_Hud_text:SetValue(false); assert(not dockLabels.shown and MoongladeDB.hud.text==nil)
registered.Moonglade_Hud_placement:SetValue("float"); assert(hostIs("float") and MoongladeDB.hud.float==true)
registered.Moonglade_Hud_scale:SetValue(1.5); assert(MoongladeDB.hud.scale==1.5)
registered.Moonglade_Hud_scale:SetValue(1); assert(MoongladeDB.hud.scale==nil)
buttons["Floating bar position"].click(); assert(hud.mouse, "move button"); buttons["Floating bar position"].click(); assert(not hud.mouse)
registered.Moonglade_Hud_placement:SetValue("frame"); assert(hostIs("frame") and MoongladeDB.hud.float==nil)
registered.Moonglade_Hud_enabled:SetValue(false); assert(hostIs("nil") and MoongladeDB.hud.enabled==false and container.FrameTexture.shown, "disabled")
local n = notified.Moonglade_Hud_enabled or 0
SlashCmdList.MOONGLADE("hud on"); assert(hostIs("frame") and registered.Moonglade_Hud_enabled:GetValue()==true and notified.Moonglade_Hud_enabled==n+1)
-- dependent controls are parented
for _, i in ipairs(inits) do if i.setting==registered.Moonglade_Hud_textPos then assert(i.parent and #i.preds==2) end end

-- ===== power bar (cat energy + combo points) =====
local cp, hasTarget, hostile = 0, true, true
_G.GetComboPoints=function(u,t) assert(u=="player" and t=="target") return cp end
_G.UnitExists=function(u) return u=="target" and hasTarget end
_G.UnitCanAttack=function(a,b) return hasTarget and hostile end
local pbar = _G.MoongladePowerBar; assert(pbar, "power bar frame")
local energyBar, segments, golds = nil, {}, {}   -- golds: the glow pieces at five
for _, f in ipairs(frames) do
  if f.ftype=="StatusBar" and f.parent and f.parent.parent==pbar then
    if f.tex=="UI-HUD-UnitFrame-Player-PortraitOn-Bar-Energy" then energyBar=f
    elseif f.tex=="Interface\\TargetingFrame\\UI-StatusBar" then segments[#segments+1]=f
    elseif f.tex and f.tex:match("^newplayertutorial%-yellowGlow") then golds[#golds+1]=f end
  end
end
assert(energyBar and #segments==5 and #golds==3, "energy bar, 5 combo segments, 3 glow pieces")
assert(energyBar.parent ~= segments[1].parent, "energy and combo points in separate frames")
for i, sg in ipairs(segments) do assert(sg.min==i-1 and sg.max==i, "segment "..i.." ranged i-1..i") end
for _, g in ipairs(golds) do assert(g.min==4 and g.max==5, "glow piece ranged 4..5") end
local goldLayer = golds[1].parent
local tickLayer
for _, f in ipairs(frames) do if f.parent==energyBar.parent and f.ftype=="Frame" and f.kids and #f.kids==2 then tickLayer=f end end
assert(tickLayer, "tick layer")
local ticks = tickLayer.kids   -- Claw, Ferocious Bite
local function ready(t) return t.shown and t.vc and t.vc[1]==1 and t.vc[2]==1 end
local function segVals(v) for _, sg in ipairs(segments) do if sg.value~=v then return false end end for _, g in ipairs(golds) do if g.value~=v then return false end end return true end

formID=5; fire("UPDATE_SHAPESHIFT_FORM"); assert(not pbar.shown, "not cat: hidden")
hasTarget=false; formID=1; fire("UPDATE_SHAPESHIFT_FORM"); assert(pbar.shown, "cat, no target: shown "..ns.BarStatus())
energy=40; fire("UNIT_POWER_FREQUENT","player"); assert(energyBar.value==40 and energyBar.max==100, "energy on the bar")
assert(not ready(ticks[1]) and ready(ticks[2]), "40 energy: Bite ready, Claw not")
assert(math.abs(ticks[1].px - 0.45*150) < 0.01 and math.abs(ticks[2].px - 0.35*150) < 0.01, "ticks sit at cost/max")
energy=45; fire("UNIT_POWER_FREQUENT","player"); for i=1,2 do assert(ready(ticks[i]), "45 energy: tick "..i.." ready") end
energy=44; fire("UNIT_POWER_FREQUENT","player"); assert(not ready(ticks[1]) and ready(ticks[2]), "44: Claw not yet")
local function dimmed() return math.abs(energyBar.color[1]-0.42) < 0.01 end
assert(not dimmed() and energyBar.color[1]==1, "44: bright (Bite affordable)")
energy=35; fire("UNIT_POWER_FREQUENT","player"); assert(not dimmed(), "35: bright at Bite's cost")
energy=34; fire("UNIT_POWER_FREQUENT","player"); assert(dimmed(), "34: dim below the cheapest ability")
SlashCmdList.MOONGLADE("bar dim"); assert(energyBar.color[1]==1 and MoongladeDB.bar.dim==false, "dim off: bright at 34")
registered.Moonglade_Bar_dim:SetValue(true); assert(dimmed() and MoongladeDB.bar.dim==nil, "dim on via panel")
known["Ferocious Bite"]=nil; fire("SPELLS_CHANGED"); assert(dimmed(), "only Claw known: 34 still dim")
energy=40; fire("UNIT_POWER_FREQUENT","player"); assert(dimmed(), "40 < Claw's 45: dim")
known.Claw=nil; fire("SPELLS_CHANGED"); assert(energyBar.color[1]==1, "nothing known: never dim")
known.Claw=true; known["Ferocious Bite"]=true; fire("SPELLS_CHANGED")

-- Clearcasting: abilities report free. Blue glow, ticks stay put and white, no dim.
local ccLayer
for _, f in ipairs(frames) do if f.parent==energyBar.parent and f.kids and f.kids[1] and f.kids[1].blend=="ADD" then ccLayer=f end end
local fill = energyBar.fillTex
assert(ccLayer and not ccLayer.shown and fill, "clearcast sheen exists, hidden")
local blueGlow
for _, f in ipairs(frames) do if f.parent==pbar and f.kids and f.kids[1] and f.kids[1].atlas and f.kids[1].atlas:match("yellowGlow") and f.kids[1].desat then blueGlow=f end end
assert(blueGlow and not blueGlow.shown and #blueGlow.kids==3, "blue glow: three pieces, hidden")
local function blueFill() return fill.desat and math.abs(energyBar.color[1]-0.55) < 0.01 and blueGlow.shown end
energy=10; fire("UNIT_POWER_FREQUENT","player"); assert(dimmed() and not ready(ticks[1]), "10 energy: dim")
local clawX = ticks[1].px
for _, mode in ipairs({ "0", "none" }) do
  clearcast = (mode=="0") and true or "none"; fire("UNIT_AURA","player")
  assert(ccLayer.shown and blueFill(), mode..": clearcast sheen on, fill pale blue "..ns.BarStatus())
  assert(ready(ticks[1]) and ready(ticks[2]) and ticks[1].px==clawX, mode..": ticks stay at their cost, white")
  assert(not dimmed(), mode..": no dim while it's free")
  assert(goldLayer.shown, mode..": the combo glow layer is separate")
  clearcast = false; fire("UNIT_AURA","player")
  assert(not ccLayer.shown and not blueGlow.shown and not fill.desat and dimmed() and not ready(ticks[1]), mode..": back to normal")
end
clearcast = true; SlashCmdList.MOONGLADE("bar clearcast"); assert(not ccLayer.shown and not blueGlow.shown and not fill.desat and not dimmed() and energyBar.color[1]==1 and MoongladeDB.bar.clearcast==false, "clearcast look off: plain bright bar")
registered.Moonglade_Bar_clearcast:SetValue(true); assert(ccLayer.shown and blueFill(), "on via panel")
formID=5; fire("UPDATE_SHAPESHIFT_FORM"); SlashCmdList.MOONGLADE("bar move"); assert(pbar.shown and not ccLayer.shown and not blueGlow.shown and not fill.desat, "no clearcast look out of cat"); SlashCmdList.MOONGLADE("bar move")
formID=1; clearcast = false; fire("UPDATE_SHAPESHIFT_FORM"); energy=40; fire("UNIT_POWER_FREQUENT","player")
known.Claw=nil; fire("SPELLS_CHANGED"); assert(not ticks[1].shown and ticks[2].shown, "unknown ability: no tick"); known.Claw=true; fire("SPELLS_CHANGED")
_G.issecretvalue=function(v) return v=="S" end; energy="S"; cp="S"; combat(true); fire("UNIT_POWER_FREQUENT","player")
assert(pbar.shown and energyBar.value=="S" and segVals("S"), "secret energy and combo points passed through"); combat(false); _G.issecretvalue=nil; energy=40
hasTarget=true; cp=3; fire("PLAYER_TARGET_CHANGED"); assert(segVals(3) and goldLayer.shown, "3 points on segments and gold overlays")
cp=5; fire("UNIT_POWER_FREQUENT","player"); assert(segVals(5))
formID=5; fire("UPDATE_SHAPESHIFT_FORM"); assert(not pbar.shown, "bear: hidden"); formID=1; fire("UPDATE_SHAPESHIFT_FORM"); assert(pbar.shown)
SlashCmdList.MOONGLADE("bar glow"); assert(not goldLayer.shown and MoongladeDB.bar.glow==false and registered.Moonglade_Bar_glow:GetValue()==false, "glow off")
registered.Moonglade_Bar_glow:SetValue(true); assert(goldLayer.shown and MoongladeDB.bar.glow==nil, "glow on via panel")
SlashCmdList.MOONGLADE("bar ticks"); for i=1,2 do assert(not ticks[i].shown) end; assert(MoongladeDB.bar.ticks==false, "ticks off")
registered.Moonglade_Bar_ticks:SetValue(true); assert(ticks[2].shown, "ticks on via panel")
SlashCmdList.MOONGLADE("bar off"); assert(not pbar.shown and registered.Moonglade_Bar_enabled:GetValue()==false)
registered.Moonglade_Bar_enabled:SetValue(true); assert(pbar.shown and MoongladeDB.bar.enabled==nil, "panel turns it on")
cp=1; fire("UNIT_POWER_FREQUENT","player")
formID=5; fire("UPDATE_SHAPESHIFT_FORM")
SlashCmdList.MOONGLADE("bar move"); assert(pbar.shown and pbar.mouse and segVals(5), "move preview (full combo, glowing), even in bear")
pbar.scripts.OnDragStart(pbar); pbar.cx, pbar.cy = 500, 250; pbar.scripts.OnDragStop(pbar)
buttons["Power bar position"].click(); assert(not pbar.mouse and not pbar.shown and MoongladeDB.bar.pos.y==-150, "locked + saved")
registered.Moonglade_Bar_scale:SetValue(1.2); assert(MoongladeDB.bar.scale==1.2)
registered.Moonglade_Bar_scale:SetValue(1); assert(MoongladeDB.bar.scale==nil and registered.Moonglade_Bar_scale:GetValue()==1)
SlashCmdList.MOONGLADE("bar scale 9"); assert(MoongladeDB.bar.scale==3 and registered.Moonglade_Bar_scale:GetValue()==3)
SlashCmdList.MOONGLADE("bar reset"); assert(MoongladeDB.bar.pos==nil and MoongladeDB.bar.scale==nil)
SlashCmdList.MOONGLADE("bar move"); combat(true); assert(not pbar.mouse, "combat locks"); combat(false)
formID=1; fire("UPDATE_SHAPESHIFT_FORM"); hasTarget=true

-- ===== aquatic form reminder (secure button) =====
local aq = _G.MoongladeAquaticReminder; assert(aq and aq.ftype=="Button")
-- protected methods must never run in combat lockdown
for _, m in ipairs({"Show","Hide","SetShown","SetPoint","ClearAllPoints","SetAttribute","SetSize"}) do
  aq[m] = function(self, a, ...) assert(not lockdown, "protected "..m.." in combat")
    if m=="Show" then self.shown=true elseif m=="Hide" then self.shown=false elseif m=="SetShown" then self.shown=a and true or false
    elseif m=="SetAttribute" then self.attrs=self.attrs or {}; self.attrs[a]=... end end
end
local FORMS_KNOWN = {5487, 1066, 768}     -- bear, aquatic, cat: aquatic is slot 2
local forms, curIndex = FORMS_KNOWN, 3
local oldNum, oldForm, oldInfo = _G.GetNumShapeshiftForms, _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo
_G.GetNumShapeshiftForms=function() return #forms end
_G.GetShapeshiftForm=function() return curIndex end
_G.GetShapeshiftFormInfo=function(i) return "icon", i==curIndex, true, forms[i] end
local function driverTick()   -- what the game's state driver would do
  local cond = drivers[aq]; if cond == nil then return end
  local n = cond:match("noform:(%d+)")
  aq.shown = (n ~= nil) and swimming and curIndex ~= tonumber(n) or false
end
local function wait(sec) for i=1, math.floor(sec*20) do driverTick(); tick(0.05) end end
local aqTicker; for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.parent==nil and f.ftype=="Frame" then aqTicker=f end end
aqTicker.shown = true
formID=1; fire("UPDATE_SHAPESHIFT_FORMS")
assert(drivers[aq]=="[swimming,noform:2] show; hide", "driver: "..tostring(drivers[aq]))
assert(aq.attrs==nil or aq.attrs.type==nil or aq.attrs.type=="spell")
swimming=false; wait(11); assert(not aq.shown)  -- also lets the earlier fun preview finish
local p0 = played
swimming=true; wait(1); assert(aq.shown and aq.alpha==0 and played==p0, "grace: shown but invisible, no ping")
wait(2); assert(aq.alpha==1 and played==p0+1, "after grace: visible + one ping "..ns.AquaticStatus())
wait(5); assert(aq.alpha==1 and played==p0+1, "no repeat pings")
curIndex=2; wait(0.5); assert(not aq.shown and aq.alpha==0, "in aquatic: hidden")
curIndex=3; wait(1); assert(aq.alpha==0, "grace again"); wait(2); assert(aq.alpha==1 and played==p0+2)
swimming=false; wait(0.5); assert(not aq.shown and aq.alpha==0)
-- combat: the driver keeps working, nothing protected is called
combat(true)
swimming=true; wait(3); assert(aq.shown and aq.alpha==1 and played==p0+3, "in combat")
SlashCmdList.MOONGLADE("swim off"); assert(drivers[aq]:match("noform"), "off waits for combat to end")
SlashCmdList.MOONGLADE("swim test")   -- refused in combat
combat(false); assert(drivers[aq]=="hide", "off applied after combat"); wait(0.5); assert(not aq.shown)
SlashCmdList.MOONGLADE("swim on"); assert(drivers[aq]:match("noform:2"))
swimming=false; wait(0.5)
-- not learned yet
forms = {5487, 768}; fire("SPELLS_CHANGED"); assert(drivers[aq]=="hide", "unknown: hide")
forms = FORMS_KNOWN; fire("UPDATE_SHAPESHIFT_FORMS"); assert(drivers[aq]=="[swimming,noform:2] show; hide")
-- sound off
registered.Moonglade_Aquatic_sound:SetValue(false)
local p1 = played; swimming=true; wait(3); assert(aq.alpha==1 and played==p1, "sound off"); swimming=false; wait(0.5)
registered.Moonglade_Aquatic_sound:SetValue(true)
-- test button
p1 = played
buttons["Test the reminder"].click(); assert(drivers[aq]==nil and aq.shown and aq.alpha==1 and played==p1+1, "test")
wait(3); assert(aq.shown); wait(2.5); assert(drivers[aq] and not aq.shown and aq.alpha==0, "test ends, driver back")
buttons["Test the reminder"].click(); combat(true); assert(drivers[aq] and aq.alpha==0, "combat ends the test"); combat(false)
-- move: clicks don't cast while placing it
SlashCmdList.MOONGLADE("swim move"); assert(aq.shown and aq.alpha==1 and aq.attrs.type==nil and drivers[aq]==nil, "move")
aq.scripts.OnDragStart(aq); aq.cx, aq.cy = 520, 600; aq.scripts.OnDragStop(aq)
SlashCmdList.MOONGLADE("swim move"); assert(aq.attrs.type=="spell" and drivers[aq] and MoongladeDB.aquatic.pos.x==20 and MoongladeDB.aquatic.pos.y==200, "locked")
SlashCmdList.MOONGLADE("swim move"); combat(true); assert(aq.attrs.type=="spell" and drivers[aq], "combat locks the move"); combat(false)
SlashCmdList.MOONGLADE("swim reset"); assert(MoongladeDB.aquatic.pos==nil)
aqTicker.shown = false
_G.GetNumShapeshiftForms, _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo = oldNum, oldForm, oldInfo
-- ===== regression: every on/off flips both ways, from slash and panel =====
local function flips(slash, var, dbt, key)
  local st = registered[var]
  st:SetValue(true);  assert(MoongladeDB[dbt][key]==nil and st:GetValue()==true, var.." panel on")
  st:SetValue(false); assert(MoongladeDB[dbt][key]==false and st:GetValue()==false, var.." panel off")
  st:SetValue(true);  assert(MoongladeDB[dbt][key]==nil, var.." panel on again")
  SlashCmdList.MOONGLADE(slash); assert(MoongladeDB[dbt][key]==false, slash.." toggles off")
  SlashCmdList.MOONGLADE(slash); assert(MoongladeDB[dbt][key]==nil, slash.." toggles back on")
end
flips("bar", "Moonglade_Bar_enabled", "bar", "enabled")
flips("bar ticks", "Moonglade_Bar_ticks", "bar", "ticks")
flips("bar dim", "Moonglade_Bar_dim", "bar", "dim")
flips("bar clearcast", "Moonglade_Bar_clearcast", "bar", "clearcast")
flips("bar glow", "Moonglade_Bar_glow", "bar", "glow")
flips("swim", "Moonglade_Aquatic_enabled", "aquatic", "enabled")
flips("swim sound", "Moonglade_Aquatic_sound", "aquatic", "sound")
SlashCmdList.MOONGLADE("")
print("sounds played:", played, "SMOKE_OK")
