local frame = CreateFrame("Frame")
local bankOpen = false
local ready = false
local pending = false
local function quote(s)
  return '"' .. tostring(s or ""):gsub('[%z\1-\31\\"]', function(c)
    if c == '"' then return '\\"' end
    if c == '\\' then return '\\\\' end
    return string.format("\\u%04x", string.byte(c))
  end) .. '"'
end
local function json(v)
  local t = type(v)
  if t == "string" then return quote(v) end
  if t == "number" then return tostring(v) end
  if t == "boolean" then return v and "true" or "false" end
  if t ~= "table" then return "null" end
  local a = {}
  for k,x in pairs(v) do a[#a+1] = quote(k)..":"..json(x) end
  table.sort(a)
  return "{"..table.concat(a,",").."}"
end
local function identity()
  local name = UnitName("player")
  local realm = GetRealmName()
  if not name or not realm then return end
  return realm .. ":" .. name, name, realm
end
local function item(link, id, count)
  if not id and link then id = tonumber(link:match("item:(%d+)")) end
  if not id then return end
  local name = link and link:match("%[(.-)%]")
  if not name and GetItemInfo then name = GetItemInfo(id) end
  return {id=id, name=name or ("Item "..id), count=count or 1, link=link}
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
local function scan()
  if not ready then return end
  local key,name,realm=identity()
  if not key then return end
  local db=ForeverCompanionSyncDB
  local c=db.characters[key] or {}
  db.characters[key]=c
  c.name=name; c.realm=realm; c.level=UnitLevel("player")
  c.race=UnitRace("player"); c.class=UnitClass("player"); c.faction=UnitFactionGroup("player")
  c.goldCopper=GetMoney(); c.updatedAt=time()
  local ids={}
  for i=0,(NUM_BAG_SLOTS or 4) do ids[#ids+1]=i end
  local bags=bagSnapshot(ids)
  if bags then c.bags=bags; c.bagsAt=time() end
  local gear={}
  for slot=1,19 do
    local link=GetInventoryItemLink("player",slot)
    local entry=item(link,nil,1)
    if entry then entry.slot=slot; gear[tostring(slot)]=entry end
  end
  c.gear=gear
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
  db.exportJSON=json({schema=1,characters=db.characters})
end
local function safeScan()
  local ok,err=pcall(scan)
  if not ok then print("FCS scan error: "..tostring(err)) end
end
local function schedule()
  if pending then return end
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
  elseif event=="PLAYER_LOGOUT" then safeScan()
  else schedule() end
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","BAG_UPDATE","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED","PLAYER_EQUIPMENT_CHANGED","PLAYER_MONEY","PLAYER_LEVEL_UP","SKILL_LINES_CHANGED","CHAT_MSG_SKILL"}) do pcall(frame.RegisterEvent,frame,event) end
SLASH_FOREVERCOMPANIONSYNC1="/fcs"
SlashCmdList["FOREVERCOMPANIONSYNC"]=function()
  safeScan()
  print("FCS: snapshot captured. Open your bank to include bank items, then /reload or log out to save.")
end
