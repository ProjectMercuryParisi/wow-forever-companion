local frame = CreateFrame("Frame")
local bankOpen = false
local ready = false
local pending = false
local inWorld = false
local closing = false
local trainerOpen = false
local recipeDirty = true
local lastRecipeScan = -10
local function identity()
  local name = UnitName("player")
  local realm = GetRealmName()
  if not name or not realm then return end
  return realm .. ":" .. name, name, realm
end
local itemCache={}
local function metadata(id,link)
  local key=link or id
  if itemCache[key] then return itemCache[key] end
  local out={}
  local ok,name,_,quality,ilevel,minlevel,itype,subtype,_,equipLoc,_,sellPrice,classID,subclassID,bindType=pcall(function()
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(link or id) end
    if GetItemInfo then return GetItemInfo(link or id) end
  end)
  if ok and name then
    out.name=name;out.quality=quality;out.itemLevel=ilevel;out.requiredLevel=minlevel
    out.itemType=itype;out.subtype=subtype;out.equipLoc=equipLoc
    out.sellPrice=sellPrice;out.classID=classID;out.subclassID=subclassID;out.bindType=bindType
    if equipLoc and equipLoc~="" then
      local s,stats=pcall(function()
        if C_Item and C_Item.GetItemStats then return C_Item.GetItemStats(link or id) end
        if GetItemStats then return GetItemStats(link or id) end
      end)
      if s and type(stats)=="table" then out.stats=stats end
    end
    itemCache[key]=out
  end
  return out
end
local function item(link, id, count)
  if not id and link then id = tonumber(link:match("item:(%d+)")) end
  if not id then return end
  local name = link and link:match("%[(.-)%]")
  if not name and GetItemInfo then name = GetItemInfo(id) end
  local entry={id=id, name=name or ("Item "..id), count=count or 1, link=link}
  for k,v in pairs(metadata(id,link)) do entry[k]=v end
  return entry
end
local function bagSnapshot(ids)
  local result = {}
  local slots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
  if not slots then return nil end
  for _,bag in ipairs(ids) do
    local ok,n = pcall(slots,bag)
    if not ok or type(n)~="number" then return nil end
    for slot=1,n do
      local entry
      if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag,slot)
        if info then entry=item(info.hyperlink,info.itemID,info.stackCount) end
      elseif GetContainerItemInfo then
        local texture,count,locked,quality,readable,lootable,link = GetContainerItemInfo(bag,slot)
        if not link and GetContainerItemLink then link=GetContainerItemLink(bag,slot) end
        entry=item(link,nil,count)
      else return nil end
      if entry then entry.bag=bag; entry.slot=slot; result[bag..":"..slot]=entry end
    end
  end
  return result
end

-- Each optional collector is isolated from the proven inventory scanner.
local function optional(c,key,fn)
  local ok,result=pcall(fn)
  c.capabilities=c.capabilities or {}
  c.capabilities[key]=ok and result~=nil and "captured" or (ok and "unavailable" or "error")
  if ok and result~=nil then c[key]=result; c[key.."At"]=time() end
end
local function experience()
  if not UnitXP or not UnitXPMax then return end
  return {current=UnitXP("player"),maximum=UnitXPMax("player"),rested=GetXPExhaustion and GetXPExhaustion() or 0}
end
local function questLog()
  local out={}
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    for i=1,C_QuestLog.GetNumQuestLogEntries() do
      local q=C_QuestLog.GetInfo(i)
      if q and not q.isHeader and q.questID then
        local row={id=q.questID,title=q.title,level=q.level,complete=q.isComplete==true}
        if C_QuestLog.IsComplete then row.complete=C_QuestLog.IsComplete(q.questID) end
        if C_QuestLog.GetQuestObjectives then row.objectives=C_QuestLog.GetQuestObjectives(q.questID) end
        out[tostring(q.questID)]=row
      end
    end
    return out
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    for i=1,GetNumQuestLogEntries() do
      local title,level,_,header,_,complete,_,id=GetQuestLogTitle(i)
      if title and not header then out[tostring(id or i)]={id=id,title=title,level=level,complete=complete==1} end
    end
    return out
  end
end
local function completedQuests()
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    local out={}
    local ids=C_QuestLog.GetAllCompletedQuestIDs()
    if type(ids)~="table" then return end
    for _,id in pairs(ids) do if type(id)=="number" then out[tostring(id)]=true end end
    return out
  end
end
local function talents()
  if not GetNumTalentTabs or not GetNumTalents or not GetTalentInfo then return end
  local out={}
  for tab=1,GetNumTalentTabs() do
    local name=GetTalentTabInfo and GetTalentTabInfo(tab) or ("Tree "..tab)
    for i=1,GetNumTalents(tab) do
      local n,_,tier,column,rank,maxRank=GetTalentInfo(tab,i)
      if n and type(rank)=="number" and type(maxRank)=="number" then
        out[tab..":"..i]={name=n,tree=name,tier=tier,column=column,rank=rank,maxRank=maxRank}
      end
    end
  end
  return out
end
local function recipes(c)
  local api=C_TradeSkillUI
  if api and api.GetAllRecipeIDs and api.GetRecipeInfo then
    if api.IsTradeSkillReady and not api.IsTradeSkillReady() then return end
    if api.IsTradeSkillLinked and api.IsTradeSkillLinked() then return end
    if api.IsTradeSkillGuild and api.IsTradeSkillGuild() then return end
    local profession
    if api.GetBaseProfessionInfo then local p=api.GetBaseProfessionInfo(); if type(p)=="table" then profession=p.professionName end end
    if not profession and api.GetTradeSkillLine then local _,name=api.GetTradeSkillLine(); profession=name end
    if not profession or profession=="" or profession=="UNKNOWN" then return end
    local out,unlearned={},{}
    for _,id in pairs(api.GetAllRecipeIDs() or {}) do
      local r=api.GetRecipeInfo(id)
      if r and type(r.learned)=="boolean" and r.name then
        local row={id=id,name=r.name,learned=r.learned,difficulty=r.relativeDifficulty,reagents={}}
        if not r.learned then
          if type(r.source)=="string" then row.source=r.source end
          if api.GetRecipeSourceText then local ok,s=pcall(api.GetRecipeSourceText,id); if ok and type(s)=="string" then row.source=s end end
        end
        if api.GetRecipeSchematic then
          local s=api.GetRecipeSchematic(id,false)
          if s then
            row.outputItemID=s.outputItemID; row.quantityMin=s.quantityMin; row.quantityMax=s.quantityMax
            if api.GetRecipeItemLink then row.outputLink=api.GetRecipeItemLink(id) end
            for i,slot in ipairs(s.reagentSlotSchematics or {}) do
              local alternatives={}
              for j,reagent in ipairs(slot.reagents or {}) do
                if reagent.itemID then
                  local itemName=metadata(reagent.itemID).name
                  alternatives[tostring(j)]={id=reagent.itemID,name=itemName or ("Item "..reagent.itemID)}
                end
              end
              row.reagents[tostring(i)]={quantity=slot.quantityRequired,alternatives=alternatives,required=slot.required}
            end
          end
        elseif api.GetRecipeNumReagents and api.GetRecipeReagentInfo then
          for i=1,api.GetRecipeNumReagents(id) do
            local name,_,qty=api.GetRecipeReagentInfo(id,i)
            local link=api.GetRecipeReagentItemLink and api.GetRecipeReagentItemLink(id,i)
            local itemID=link and tonumber(link:match("item:(%d+)"))
            row.reagents[tostring(i)]={quantity=qty,alternatives={["1"]={id=itemID,name=name}},required=true}
          end
        end
        if row.learned then out[tostring(id)]=row else unlearned[tostring(id)]=row end
      end
    end
    if next(out) then c.recipes=c.recipes or {}; c.recipes[profession]={items=out,updatedAt=time()} end
    if next(out) or next(unlearned) then
      c.recipeCatalogue=c.recipeCatalogue or {}; c.recipeCatalogue[profession]={items=unlearned,updatedAt=time()}; return true
    end
  elseif GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo then
    local profession=GetTradeSkillLine()
    if not profession or profession=="UNKNOWN" then return end
    local out={}
    for i=1,GetNumTradeSkills() do
      local name,kind=GetTradeSkillInfo(i)
      if name and kind~="header" and kind~="subheader" then
        local row={name=name,difficulty=kind,learned=true,reagents={}}
        local link=GetTradeSkillItemLink and GetTradeSkillItemLink(i)
        row.outputLink=link; row.outputItemID=link and tonumber(link:match("item:(%d+)"))
        if GetTradeSkillNumReagents and GetTradeSkillReagentInfo then
          for j=1,GetTradeSkillNumReagents(i) do
            local reagent,_,qty=GetTradeSkillReagentInfo(i,j)
            local rlink=GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i,j)
            row.reagents[tostring(j)]={quantity=qty,required=true,alternatives={["1"]={name=reagent,id=rlink and tonumber(rlink:match("item:(%d+)"))}}}
          end
        end
        out[name]=row
      end
    end
    if next(out) then c.recipes=c.recipes or {};c.recipes[profession]={items=out,updatedAt=time()};return true end
  end
end

-- Record training availability from the actual trainer, without altering filters or buying anything.
local function trainerSnapshot(c)
  if not trainerOpen or not GetNumTrainerServices or not GetTrainerServiceInfo or not GetTrainerServiceSkillReq then return end
  local trainer=UnitName("npc") or UnitName("target")
  if not trainer or trainer=="" then return end
  local rows={}
  for i=1,GetNumTrainerServices() do
    local name,_,status=GetTrainerServiceInfo(i)
    if name and (status=="available" or status=="unavailable" or status=="used") then
      local profession,skill=GetTrainerServiceSkillReq(i)
      if type(profession)~="string" then profession="" end
      local cost=GetTrainerServiceCost and GetTrainerServiceCost(i)
      rows[profession..":"..name]={name=name,profession=profession,requiredSkill=type(skill)=="number" and skill>=0 and skill or nil,status=status,cost=type(cost)=="number" and cost or nil}
    end
  end
  if next(rows) then
    local key=(GetZoneText and GetZoneText() or "")..":"..trainer
    c.trainers=c.trainers or {}
    c.trainers[key]={name=trainer,zone=GetZoneText and GetZoneText(),updatedAt=time(),items=rows}
    return true
  end
end

-- Enrich saved snapshots even after closing the bank or profession window.
-- This does not change quantities, locations, or bank scan timestamps.
local function auctionPrice(id)
  if not Auctionator or not Auctionator.API or not Auctionator.API.v1 then return end
  local api=Auctionator.API.v1
  if not api.GetAuctionPriceByItemID then return end
  local ok,price=pcall(api.GetAuctionPriceByItemID,"ForeverCompanionSync",id)
  if ok and type(price)=="number" and price>0 then return price end
end
local function marketSnapshot(c)
  local ids={}
  for _,kind in ipairs({"bags","bank","gear"}) do
    for _,x in pairs(c[kind] or {}) do if x.id then ids[x.id]=true end end
  end
  for _,p in pairs(c.recipes or {}) do
    for _,r in pairs(p.items or {}) do
      if r.outputItemID then ids[r.outputItemID]=true end
      for _,slot in pairs(r.reagents or {}) do
        for _,a in pairs(slot.alternatives or {}) do if a.id then ids[a.id]=true end end
      end
    end
  end
  local out={}
  for id in pairs(ids) do local price=auctionPrice(id);if price then out[tostring(id)]=price end end
  if next(out) then return out end
end
local function enrich(c)
  for _,kind in ipairs({"bags","bank","gear"}) do
    for _,entry in pairs(c[kind] or {}) do
      if entry.id then
        for k,v in pairs(metadata(entry.id,entry.link)) do entry[k]=v end
      end
    end
  end
  for _,p in pairs(c.recipes or {}) do
    for _,r in pairs(p.items or {}) do
      if r.outputItemID then
        local m=metadata(r.outputItemID,r.outputLink)
        if m.name then r.output={id=r.outputItemID}; for k,v in pairs(m) do r.output[k]=v end end
      end
      for _,slot in pairs(r.reagents or {}) do
        for _,a in pairs(slot.alternatives or {}) do
          if a.id then local m=metadata(a.id); if m.name then a.name=m.name end end
        end
      end
    end
  end
end
local safeScan
local function scan()
  if not ready or not inWorld or closing then return false end
  local key,name,realm=identity()
  if not key then return end
  local db=ForeverCompanionSyncDB
  local old=db.characters[key] or {}
  local level=UnitLevel("player")
  local xpMax=UnitXPMax and UnitXPMax("player")
  local money=GetMoney()
  if type(level)~="number" or level<1 or type(money)~="number" then return false end
  if level<60 and type(xpMax)=="number" and xpMax<=0 then return false end
  if old.level and level<old.level then return false end
  local c={}
  for k,v in pairs(old) do c[k]=v end
  c.capabilities={}
  for k,v in pairs(old.capabilities or {}) do c.capabilities[k]=v end
  c.recipes={}
  for k,v in pairs(old.recipes or {}) do c.recipes[k]=v end
  c.recipeCatalogue={}
  for k,v in pairs(old.recipeCatalogue or {}) do c.recipeCatalogue[k]=v end
  c.trainers={}
  for k,v in pairs(old.trainers or {}) do c.trainers[k]=v end
  c.name=name; c.realm=realm; c.level=level
  c.race=UnitRace("player"); c.class=UnitClass("player"); c.faction=UnitFactionGroup("player")
  c.goldCopper=money; c.updatedAt=time()
  local ids={}
  for i=0,(NUM_BAG_SLOTS or 4) do ids[#ids+1]=i end
  local bags=bagSnapshot(ids)
  if not bags then return false end
  if old.bags and next(old.bags) and not next(bags) and money==0 then return false end
  c.bags=bags; c.bagsAt=time()
  local gear={}
  for slot=1,19 do
    local link=GetInventoryItemLink("player",slot)
    local entry=item(link,nil,1)
    if entry then entry.slot=slot; gear[tostring(slot)]=entry end
  end
  if old.gear and next(old.gear) and not next(gear) and money==0 then return false end
  if not next(gear) and not next(bags) and money==0 then return false end
  c.gear=gear
  optional(c,"experience",experience)
  optional(c,"quests",questLog)
  optional(c,"completedQuests",completedQuests)
  if old.completedQuests and next(old.completedQuests) and (not c.completedQuests or not next(c.completedQuests)) then
    c.completedQuests=old.completedQuests; c.completedQuestsAt=old.completedQuestsAt; c.capabilities.completedQuests="retained"
  end
  optional(c,"talents",talents)
  -- Recipe lists are expensive; refresh on profession events, not every bag or XP event.
  local now=GetTime and GetTime() or time()
  if recipeDirty and now-lastRecipeScan>=2 then
    lastRecipeScan=now
    optional(c,"recipeScan",function() return recipes(c) end)
    recipeDirty=c.capabilities.recipeScan~="captured"
  elseif recipeDirty and C_Timer and C_Timer.After and not pending then
    pending=true
    C_Timer.After(math.max(0.1,2-(now-lastRecipeScan)),function() pending=false; if ready and inWorld and not closing and recipeDirty then safeScan() end end)
  end
  if trainerOpen then optional(c,"trainerScan",function() return trainerSnapshot(c) end) end
  for _,entry in pairs(gear) do
    local ok,stats=pcall(function()
      if C_Item and C_Item.GetItemStats then return C_Item.GetItemStats(entry.link) end
      if GetItemStats then return GetItemStats(entry.link) end
    end)
    if ok and type(stats)=="table" then entry.stats=stats end
  end
  if bankOpen then
    local bankIds={-1}
    local first=(NUM_BAG_SLOTS or 4)+1
    for i=first,first+(NUM_BANKBAGSLOTS or 7)-1 do bankIds[#bankIds+1]=i end
    local bank=bagSnapshot(bankIds)
    if bank then c.bank=bank; c.bankAt=time() end
  end
  local professions={}
  if GetProfessions and GetProfessionInfo then
    local indices={GetProfessions()}
    for _,i in pairs(indices) do
      local pname,_,skill,cap=GetProfessionInfo(i)
      if pname and skill and cap then professions[pname]={skill=skill,cap=cap} end
    end
  elseif GetNumSkillLines and GetSkillLineInfo then
    local names={Alchemy=true,Blacksmithing=true,Leatherworking=true,Engineering=true,Enchanting=true,Tailoring=true,Mining=true,Herbalism=true,Skinning=true,Cooking=true,Fishing=true,["First Aid"]=true}
    for i=1,GetNumSkillLines() do
      local pname,header,_,rank,_,_,cap=GetSkillLineInfo(i)
      if names[pname] and not header and rank and cap then professions[pname]={skill=rank,cap=cap} end
    end
  end
  if next(professions) then c.professions=professions end
  pcall(enrich,c)
  optional(c,"marketPrices",function() return marketSnapshot(c) end)
  local staged={}
  for k,v in pairs(db.characters) do staged[k]=v end
  staged[key]=c
  -- WoW already serializes SavedVariables. Do not duplicate the roster as JSON.
  -- The Companion website reads this declarative Lua table without executing it.
  db.characters=staged; db.format=2; db.exportJSON=nil
  return true
end
safeScan=function()
  local ok,result=pcall(scan)
  if not ok then print("FCS scan error: "..tostring(result)) end
  return ok and result==true
end
local function schedule()
  if pending or closing or not inWorld then return end
  if C_Timer and C_Timer.After then
    pending=true
    C_Timer.After(0.5,function() pending=false; safeScan() end)
  else safeScan() end
end
frame:SetScript("OnEvent",function(self,event,arg)
  if event=="ADDON_LOADED" then
    if arg~="ForeverCompanionSync" then return end
    ForeverCompanionSyncDB=type(ForeverCompanionSyncDB)=="table" and ForeverCompanionSyncDB or {}
    ForeverCompanionSyncDB.characters=ForeverCompanionSyncDB.characters or {}
    ready=true
  elseif event=="BANKFRAME_OPENED" then bankOpen=true; safeScan()
  elseif event=="BANKFRAME_CLOSED" then bankOpen=false; schedule()
  elseif event=="TRAINER_SHOW" then trainerOpen=true; schedule()
  elseif event=="TRAINER_CLOSED" then trainerOpen=false
  elseif event=="TRAINER_UPDATE" then if trainerOpen then schedule() end
  elseif event=="PLAYER_ENTERING_WORLD" then inWorld=true; closing=false; recipeDirty=true; lastRecipeScan=-10; schedule()
  elseif event=="PLAYER_LEAVING_WORLD" then inWorld=false; bankOpen=false; trainerOpen=false
  elseif event=="PLAYER_LOGOUT" then closing=true; inWorld=false; bankOpen=false; trainerOpen=false
  elseif event=="GET_ITEM_INFO_RECEIVED" then if arg then schedule() end
  elseif event=="TRADE_SKILL_SHOW" or event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_DATA_SOURCE_CHANGED" or event=="TRADE_SKILL_UPDATE" or event=="SKILL_LINES_CHANGED" or event=="CHAT_MSG_SKILL" then recipeDirty=true; schedule()
  elseif event=="TRADE_SKILL_CLOSE" then recipeDirty=false; schedule()
  else schedule() end
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_LOGOUT","BAG_UPDATE","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED","PLAYER_EQUIPMENT_CHANGED","PLAYER_MONEY","PLAYER_LEVEL_UP","SKILL_LINES_CHANGED","CHAT_MSG_SKILL","QUEST_LOG_UPDATE","QUEST_TURNED_IN","PLAYER_XP_UPDATE","UPDATE_EXHAUSTION","PLAYER_TALENT_UPDATE","CHARACTER_POINTS_CHANGED","TRADE_SKILL_SHOW","TRADE_SKILL_LIST_UPDATE","TRADE_SKILL_DATA_SOURCE_CHANGED","TRADE_SKILL_UPDATE","TRADE_SKILL_CLOSE","TRAINER_SHOW","TRAINER_UPDATE","TRAINER_CLOSED","GET_ITEM_INFO_RECEIVED"}) do pcall(frame.RegisterEvent,frame,event) end

-- Read-only interoperability. Route searches run only at the player's explicit request.
-- ShortestPathForever does the search under its own frame budget.
local routeOwner="ForeverCompanionSync"
local routeSequence=0
local cancelRoute=nil
local function finite(v) return type(v)=="number" and v==v and v>-math.huge and v<math.huge end
local function place(map,x,y)
  if not finite(map) or map<1 or map%1~=0 or not finite(x) or not finite(y) or x<0 or x>1 or y<0 or y>1 then return nil end
  return {map=map,x=x,y=y}
end
local function location()
  if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then return nil end
  local m=C_Map.GetBestMapForUnit("player")
  if not m then return nil end
  local p=C_Map.GetPlayerMapPosition(m,"player")
  if not p or not p.GetXY then return nil end
  local x,y=p:GetXY()
  local r=place(m,x,y)
  if not r then return nil end
  r.zone=GetZoneText and GetZoneText()
  r.subzone=GetSubZoneText and GetSubZoneText()
  r.hearth=GetBindLocation and GetBindLocation()
  r.speed=GetUnitSpeed and GetUnitSpeed("player")
  r.updatedAt=time()
  return r
end
local function spfAPI()
  local a=ShortestPathForever and ShortestPathForever.API
  if type(a)=="table" and (a.version==1 or a.version==2) then return a end
end
local function travelRecord()
  if not ready or not inWorld or closing then return nil end
  local k=identity()
  local db=ForeverCompanionSyncDB
  local c=k and db and db.characters and db.characters[k]
  if not c then return nil end
  c.travel=type(c.travel)=="table" and c.travel or {}
  return c.travel,c
end
local function cleanPoint(p)
  if type(p)~="table" then return nil end
  local r=place(p.map,p.x,p.y)
  if r and type(p.title)=="string" then r.title=p.title:sub(1,160) end
  return r
end
local function cleanLegs(legs)
  local out={}
  for i=1,math.min(type(legs)=="table" and #legs or 0,80) do
    local l=legs[i]
    if type(l)=="table" then
      out[#out+1]={mode=type(l.mode)=="string" and l.mode:sub(1,40) or "unknown",text=type(l.text)=="string" and l.text:sub(1,320) or (type(l.to)=="string" and l.to:sub(1,320) or ""),seconds=finite(l.seconds) and math.max(0,l.seconds) or nil,from=cleanPoint(l.from),to=cleanPoint(l.to),newFlightPath=type(l.newFlightPath)=="boolean" and l.newFlightPath or nil}
    end
  end
  return out
end
local function captureTravel()
  local t=travelRecord()
  if not t then return end
  local ok,p=pcall(location)
  if ok and p then t.position=p end
  local api=spfAPI()
  t.provider={status=api and "available" or "not available",version=api and api.version,minor=api and api.minor,canPlan=api and type(api.PlanRoute)=="function" or false,canGuide=api and type(api.Navigate)=="function" or false,updatedAt=time()}
  if api and type(api.Journey)=="function" then
    local good,j,why=pcall(api.Journey)
    if good and type(j)=="table" and finite(j.secondsLeft) then
      t.journey={status="captured",goal=cleanPoint(j.goal),seconds=math.max(0,j.secondsLeft),legs=cleanLegs(j.legs),guided=j.guided==true,updatedAt=time()}
    else t.journey={status=good and tostring(why or "unavailable") or "error",updatedAt=time()} end
  else t.journey={status="not available",updatedAt=time()} end
  t.updatedAt=time()
end
local function captureTaxi()
  local t=travelRecord()
  if not t or not NumTaxiNodes or not TaxiNodeName or not TaxiNodeGetType then return end
  local ok,n=pcall(NumTaxiNodes)
  if not ok or not finite(n) or n<1 then return end
  t.flightPoints=type(t.flightPoints)=="table" and t.flightPoints or {}
  for i=1,math.min(n,300) do
    local yes,kind=pcall(TaxiNodeGetType,i)
    if yes and (kind=="CURRENT" or kind=="REACHABLE") then
      local valid,name=pcall(TaxiNodeName,i)
      if valid and type(name)=="string" and name~="" then t.flightPoints[name]={status=kind,seenAt=time()} end
    end
  end
  t.flightPointsAt=time(); t.updatedAt=time()
end
local function routeArgs(msg)
  local m,x,y,title=msg:match("^%s*(%d+)%s+([%d.]+)%s+([%d.]+)%s*(.-)%s*$")
  local p=place(tonumber(m), (tonumber(x) or -1)/100, (tonumber(y) or -1)/100)
  if p then p.title=title~="" and title:sub(1,120) or "Companion destination" end
  return p
end
local function requestRoute(msg)
  local p=routeArgs(msg or "")
  if not p then print("FCS: /fcroute mapID x y [label] (x/y are 0-100).");return end
  local t=travelRecord()
  if not t then print("FCS: wait until the character snapshot is ready.");return end
  local api=spfAPI()
  if not api or type(api.PlanRoute)~="function" then print("FCS: install/update Shortest Path Forever (PlanRoute API required).");return end
  if InCombatLockdown and InCombatLockdown() then print("FCS: request a route outside combat.");return end
  routeSequence=routeSequence+1
  local sequence=routeSequence
  if cancelRoute then pcall(cancelRoute);cancelRoute=nil end
  local key=identity()
  local ok,origin=pcall(location)
  t.estimate={status="pending",goal=p,origin=ok and origin or nil,requestedAt=time(),updatedAt=time()}
  t.updatedAt=time()
  local function finish(route,why)
    if sequence~=routeSequence or not inWorld or closing or identity()~=key then return end
    cancelRoute=nil
    local current=travelRecord()
    if not current then return end
    local result={goal=p,origin=ok and origin or nil,updatedAt=time(),status="unavailable"}
    if type(route)=="table" and finite(route.seconds) and route.seconds>=0 then
      result.status="captured";result.seconds=route.seconds;result.legs=cleanLegs(route.legs)
      if type(route.navVersion)=="string" then result.navVersion=route.navVersion:sub(1,120) end
    else result.reason=tostring(why or "unavailable"):sub(1,100) end
    current.estimate=result;current.updatedAt=time()
    if result.status=="captured" then print("FCS: route estimate saved ("..math.floor(result.seconds+0.5).."s). /reload or log out to sync.") else print("FCS: route unavailable: "..result.reason) end
  end
  local started,cancel,why=pcall(api.PlanRoute,routeOwner,"player",p,finish)
  if started and type(cancel)=="function" then cancelRoute=cancel else finish(nil,started and why or "API error") end
end
local function guideRoute(msg)
  local p=routeArgs(msg or "")
  if not p then print("FCS: /fcgo mapID x y [label] (x/y are 0-100).");return end
  local api=spfAPI()
  if not api or type(api.Navigate)~="function" then print("FCS: Shortest Path Forever navigation unavailable.");return end
  local ok,accepted,why=pcall(api.Navigate,routeOwner,p.map,p.x,p.y,p.title)
  print(ok and accepted==true and "FCS: guidance started." or "FCS: guidance refused: "..tostring(ok and why or "API error"))
end
local travelFrame=CreateFrame("Frame")
travelFrame:SetScript("OnEvent",function(_,event)
  if event=="TAXIMAP_OPENED" then pcall(captureTaxi)
  elseif event=="PLAYER_LOGOUT" then routeSequence=routeSequence+1;if cancelRoute then pcall(cancelRoute);cancelRoute=nil end
  else pcall(captureTravel) end
end)
for _,event in ipairs({"TAXIMAP_OPENED","ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","PLAYER_LOGOUT"}) do pcall(travelFrame.RegisterEvent,travelFrame,event) end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15,function() pcall(captureTravel) end) end
SLASH_FOREVERCOMPANIONROUTE1="/fcroute"
SlashCmdList["FOREVERCOMPANIONROUTE"]=requestRoute
SLASH_FOREVERCOMPANIONGUIDE1="/fcgo"
SlashCmdList["FOREVERCOMPANIONGUIDE"]=guideRoute

SLASH_FOREVERCOMPANIONSYNC1="/fcs"
SlashCmdList["FOREVERCOMPANIONSYNC"]=function()
  recipeDirty=true; lastRecipeScan=-10
  if safeScan() then
    pcall(captureTravel)
    print("FCS: snapshot captured. Open your bank to include bank items, then /reload or log out to save.")
  else print("FCS: scan not ready; last valid snapshot retained. Try again while fully in the world.") end
end
