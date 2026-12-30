-- Optional, read-only TSM bridge. No AH actions, no private TSM database access.
-- One API call per timer tick, capped relevant item set, no work in combat.
local active, ticker, lastAttempt = false, nil, -600
local limit=400
local keys={"dbminbuyout","dbrecent","dbmarket","crafting","dbregionsalerate","dbregionsoldperday","salerate","mail","auctions"}
local essentials={6888,2680,724,21072,2685,3666,17222,12215,12218,118,858,929,1710,3928,13446,2455,3385,3827,6149,13443,13444,1251,2581,3531,6450,6451,8544,8545,2454,3391,2457,3390,8949,9187,3389,8951,2862,2863,2871,159,1179,1205,1708,1645,8766,2512,2515,3030,11285,2516,2519,3033,11284}
local function snapshot()
  if not active then return end
  local name,realm=UnitName("player"),GetRealmName()
  local db=ForeverCompanionSyncDB
  if name and realm and db and db.characters then return db.characters[realm..":"..name],realm..":"..name end
end
local function stop()
  if ticker then ticker:Cancel();ticker=nil end
end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function collect(c)
  local ids,seen={},{}
  local function add(id)
    if type(id)=="number" and id>0 and id%1==0 and not seen[id] and #ids<limit then seen[id]=true;ids[#ids+1]=id end
  end
  for _,id in ipairs(essentials) do add(id) end
  for _,kind in ipairs({"bags","bank","gear"}) do for _,x in pairs(c[kind] or {}) do add(x.id) end end
  for _,p in pairs(c.recipes or {}) do for _,r in pairs(p.items or {}) do
    add(r.outputItemID)
    for _,slot in pairs(r.reagents or {}) do for _,a in pairs(slot.alternatives or {}) do add(a.id) end end
  end end
  return ids
end
local function read(api,key,id)
  local f,arg=api.GetCustomPriceValue,key
  if key=="mail" then f=api.GetMailQuantity;arg=nil elseif key=="auctions" then f=api.GetAuctionQuantity;arg=nil end
  if type(f)~="function" then return end
  local ok,v
  if arg then ok,v=pcall(f,arg,"i:"..id) else ok,v=pcall(f,"i:"..id) end
  if not ok or type(v)~="number" or v~=v or v==math.huge or v<0 then return end
  if key=="dbregionsalerate" or key=="salerate" then if v<=1 then return v end
  elseif key=="mail" or key=="auctions" then if v%1==0 then return v end
  elseif key=="dbregionsoldperday" or v>0 then return v end
end
local function start(manual)
  local c,identity=snapshot()
  local api=TSM_API
  if not c or not C_Timer or not C_Timer.NewTicker or type(api)~="table" or type(api.GetCustomPriceValue)~="function" then
    if manual then print("FCS: TSM API or character snapshot unavailable.") end
    return
  end
  if ticker then if manual then print("FCS: TSM capture already running.") end;return end
  if combat() then if manual then print("FCS: request TSM capture outside combat.") end;return end
  local now=GetTime()
  if not manual and now-lastAttempt<600 then return end
  lastAttempt=now
  local ids=collect(c)
  local items,i,j,row={},1,1,{}
  -- Preserve previously read items still relevant to this pass, with their own timestamps.
  local old=c.tsm
  for _,id in ipairs(ids) do
    local previous=old and old.items and old.items[tostring(id)]
    if type(previous)=="table" then
      local saved={};for k,v in pairs(previous) do saved[k]=v end
      saved.readAt=saved.readAt or old.updatedAt
      items[tostring(id)]=saved
    end
  end
  local function publish(current,status,processed)
    current.tsm={status=status,updatedAt=time(),processed=processed,target=#ids,items=items}
  end
  ticker=C_Timer.NewTicker(0.08,function()
    local current,key=snapshot()
    if not current or key~=identity or TSM_API~=api then stop();return end
    if combat() then return end
    local id=ids[i]
    if not id then
      publish(current,"captured",#ids)
      stop()
      if manual then print("FCS: TSM capture finished. Log out or /reload to save.") end
      return
    end
    local field=keys[j]
    row[field]=read(api,field,id)
    j=j+1
    if j>#keys then
      if next(row) then row.readAt=time();items[tostring(id)]=row end
      publish(current,"capturing",i)
      i=i+1;j=1;row={}
    end
  end)
  if manual then print("FCS: TSM capture started. It runs in small steps; keep playing outside combat.") end
end
local f=CreateFrame("Frame")
f:SetScript("OnEvent",function(_,event)
  if event=="PLAYER_ENTERING_WORLD" then active=true;lastAttempt=-600
  elseif event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_LOGOUT" then active=false;stop()
  elseif event=="AUCTION_HOUSE_CLOSED" then start(false) end
end)
for _,e in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_LOGOUT","AUCTION_HOUSE_CLOSED"}) do pcall(f.RegisterEvent,f,e) end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30,function() if active then start(false) end end) end
SLASH_FOREVERCOMPANIONTSM1="/fctsm"
SlashCmdList["FOREVERCOMPANIONTSM"]=function() start(true) end
