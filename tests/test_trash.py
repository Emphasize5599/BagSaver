"""Offline tests for BagSaver's trash decisions (mocked WoW)."""
import os
from lupa.lua51 import LuaRuntime
HERE = os.path.dirname(os.path.abspath(__file__))
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r"""
local function stub() return setmetatable({}, {__index=function(t,k) return function() return nil end end}) end
CreateFrame=function() local f=stub(); return f end
UIParent=stub(); WorldFrame=stub()
GetBuildInfo=function() return '1.60.1','1','x',16001 end
C_Timer={After=function() end}
UnitClass=function() return 'Hunter','HUNTER',3 end
UnitLevel=function() return 12 end
NUM_BAG_SLOTS=4
printed={}; print=function(...) local t={} for i=1,select('#',...) do t[#t+1]=tostring(select(i,...)) end printed[#printed+1]=table.concat(t,' ') end
GetCoinTextureString=nil
SlashCmdList={}
hooksecurefunc=function() end
tinsert=table.insert; format=string.format
GetCursorInfo=function() return nil end
""")
for f in ['BagSaverCompat.lua', 'BagSaverTables.lua', 'BagSaver.lua', 'BagSaverTooltip.lua']:
    src = open(os.path.join(HERE, '..', f), encoding='utf-8').read()
    lua.execute(src)
lua.execute(r"""
realIsJunk=BagSaver.IsJunkItem
BagSaver.GetConfigValue=function(k) return cfg[k] end
cfg={trashNonJunk=true,trashMaxWorth=1000000}  -- the 1s safety limit has its own check
prices={}
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) return prices[id] end}}}
-- bag contents: each item {id, name, quality, value(vendor each), count, junk, bound}
function setBags(items)
  bagItems=items
  BagSaver.BagSearch=function(filter)
    local found={} for q=0,8 do found[q]={} end
    for i,it in ipairs(items) do
      local item={bag=0,slot=i,id=it.id,link='['..it.name..']',name=it.name,quality=it.quality,value=it.value,count=it.count,isSoulbound=it.bound,classID=7}
      filter(item,found)
    end
    return found
  end
  BagSaver.IsJunkItem=function(item,found) if BagSaverTables.ItemIsProtected(item) then return false end if items[item.slot].junk then table.insert(found[item.quality],item) return true end return false end
end
BagSaver.IsItemExcludedFromDisposal=function() return false end
BagSaver.ItemIsCraftingTool=function() return false end
BagSaver.ItemIsInEquipmentSet=function() return false end
""")
checks=[]
def check(n,c): checks.append((n,c))
check('net AH value uses 5% cut and the 24h deposit formula', r"""
  prices[2589]=10   -- Linen Cloth 10c each
  local it={id=2589,count=20,value=13,quality=1,link='x'}
  local net=BagSaver.GetAuctionNet(it)
  -- deposit 24h = 30% of vendor stack value (78c) but at least 1 silver
  assert(BagSaver.GetDepositEstimate(it)==100)
  assert(net==math.floor(200*0.95)-100, net)  -- 190-100=90
  cfg.minDeposit=1; assert(BagSaver.GetDepositEstimate(it)==78,'after the 1c hotfix'); cfg.minDeposit=nil
  assert(BagSaver.GetDepositEstimate({value=5000,count=1})==1500,'formula above the minimum')
  local w,src=BagSaver.GetStackWorth(it)
  assert(w==260 and src=='vendor' and not it.worthAuctioning)  -- vendor 13*20 beats 90
  prices[2589]=50  -- 50c each: 1000*0.95-100=850 > 260
  w,src=BagSaver.GetStackWorth(it); assert(w==950-100 and src=='ah' and it.worthAuctioning)
  assert(BagSaver.GetDepositEstimate({value=0,count=5})==100,'min applies to no-vendor items')
""")
check('white stack worth auctioning is never trashed even if cheaper than junk', r"""
  prices={[2589]=50}
  setBags({
    {id=1,name='Gray junk',quality=0,value=2000,count=1,junk=true},
    {id=2589,name='Linen Cloth',quality=1,value=13,count=20,junk=false},
  })
  -- Linen worth 850 (AH) < junk 2000, but it's worth auctioning -> junk goes
  local t=BagSaver.PickTrashTarget(); assert(t.name=='Gray junk', t.name)
""")
check('cheap white stack not worth auctioning can still go instead of pricier junk', r"""
  prices={[2589]=4}  -- 76-100<0, vendor 13*20=260
  setBags({
    {id=1,name='Gray junk',quality=0,value=2000,count=1,junk=true},
    {id=2589,name='Linen Cloth',quality=1,value=13,count=20,junk=false},
  })
  local t=BagSaver.PickTrashTarget(); assert(t.name=='Linen Cloth' and t.cheaperThanJunk)
  cfg.trashNonJunk=false
  t=BagSaver.PickTrashTarget(); assert(t.name=='Gray junk','option off: junk only')
  cfg.trashNonJunk=true
""")
check('greens and no-price items are never picked; junk worth auctioning is skipped', r"""
  prices={[5]=5000}
  setBags({
    {id=5,name='Gray but valuable',quality=0,value=10,count=1,junk=true},
    {id=6,name='Green thing',quality=2,value=5,count=1,junk=false},
    {id=7,name='White no price',quality=1,value=1,count=1,junk=false},
    {id=8,name='Cheap gray',quality=0,value=50,count=1,junk=true},
  })
  local t=BagSaver.PickTrashTarget(); assert(t.name=='Cheap gray', t.name)
  setBags({{id=5,name='Gray but valuable',quality=0,value=10,count=1,junk=true}})
  assert(BagSaver.PickTrashTarget()==nil,'nothing safe to trash')
""")
check('TrashItem re-checks value right before deleting', r"""
  prices={[2589]=4}
  local it={bag=0,slot=1,id=2589,link='[Linen Cloth]',quality=1,value=13,count=20}
  BagSaverCompat.GetContainerItemInfo=function() return {hyperlink='[Linen Cloth]'} end
  picked=false; BagSaverCompat.PickupContainerItem=function() picked=true end
  CursorHasItem=function() return false end
  prices[2589]=500  -- price jumped since it was armed
  assert(BagSaver.TrashItem(it)==false and not picked,'refused')
  prices[2589]=4
  BagSaver.TrashItem(it); assert(picked,'allowed when not worth auctioning')
""")
check('/bs value and /bs next print without errors', r"""
  prices={[2589]=50}
  setBags({{id=1,name='Gray junk',quality=0,value=2000,count=1,junk=true},{id=2589,name='Linen Cloth',quality=1,value=13,count=20}})
  BagSaver.IsDiscardCandidate=BagSaver.IsDiscardCandidate
  BagSaver.SlashCmdHandler('value'); BagSaver.SlashCmdHandler('next')
  local all=table.concat(printed,'\n')
  assert(all:find('worth auctioning %- never trashed'),all)
  assert(all:find('next to trash would be %[Gray junk%]'),all)
""")
check('items a quest in your log needs are never sold or trashed', r"""
  qlog={{title='Elwynn',isHeader=true},{title='Bring linen',questID=900},{title='Cook boar',questID=901}}
  GetNumQuestLogEntries=function() return #qlog end
  GetQuestLogTitle=function(i) local r=qlog[i]; return r.title,1,nil,r.isHeader,false,nil,nil,r.questID end
  C_QuestLog=nil
  GetNumQuestLeaderBoards=function(i) return qlog[i].title=='Bring linen' and 1 or 0 end
  GetQuestLogLeaderBoard=function(j,i) if qlog[i].title=='Bring linen' then return 'Linen Cloth: 3/10','item',false end end
  -- Questie knows quest 901 needs Chunk of Boar Meat (id 769) via ObjectiveData
  local q={GetQuest=function(id) if id==901 then return {ObjectiveData={{Type='item',Id=769}}} end end}
  QuestieLoader={ImportModule=function(_,n) if n=='QuestieDB' then return q end end}
  BagSaver.InvalidateQuestNeeds()
  prices={[2589]=1,[769]=1}
  setBags({
    {id=1,name='Gray junk',quality=0,value=2000,count=1,junk=true},
    {id=2589,name='Linen Cloth',quality=1,value=13,count=20,junk=false},
    {id=769,name='Chunk of Boar Meat',quality=0,value=1,count=5,junk=true},
  })
  assert(BagSaver.ItemIsNeededForQuest({id=2589,name='Linen Cloth'})=='Bring linen')
  assert(BagSaver.ItemIsNeededForQuest({id=769,name='Chunk of Boar Meat'})=='Cook boar')
  -- boar meat is gray junk and cheapest, linen is cheaper than junk: both protected
  local t=BagSaver.PickTrashTarget(); assert(t.name=='Gray junk', t.name)
  -- selling path: protected items aren't junk
  cfg.autoSellGrayItems=true
  assert(not realIsJunk({id=769,name='Chunk of Boar Meat',quality=0,value=1,count=5,classID=7},{[0]={}}))
  assert(realIsJunk({id=1,name='Gray junk',quality=0,value=2000,count=1,classID=7},{[0]={}}),'control: real junk still junk')
  -- final safety in TrashItem
  BagSaverCompat.GetContainerItemInfo=function() return {hyperlink='[Linen Cloth]'} end
  picked=false
  assert(BagSaver.TrashItem({bag=0,slot=2,id=2589,link='[Linen Cloth]',name='Linen Cloth',quality=1,value=13,count=20})==false and not picked)
  -- quest turned in -> no longer protected after the log updates
  table.remove(qlog,2); BagSaver.InvalidateQuestNeeds()
  assert(not BagSaver.ItemIsNeededForQuest({id=2589,name='Linen Cloth'}))
  BagSaver.SlashCmdHandler('quest'); assert(table.concat(printed,'\n'):find('Cook boar'))
""")
check('tooltip adds Vendor net and Auction net for the stack, no verdict', r"""
  lines={}
  local tip={AddDoubleLine=function(_,a,b) lines[#lines+1]=a..' = '..b end, Show=function() end}
  Auctionator.Database={GetFirstPrice=function(_,k) return dbprice end}
  Auctionator.Utilities={IsBound=function(info) return false end}
  C_Item={GetItemInfo=function() return 'Linen Cloth',nil,1,nil,nil,nil,nil,nil,nil,nil,13 end,
          GetItemCount=function() return 59 end}
  cfg.showNetTooltip=nil
  dbprice=22   -- 20 stack: gross 440, cut -> 418, deposit 1s -> 318; vendor 260
  assert(BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'[Linen Cloth]',20))
  assert(#lines==2, #lines)
  assert(lines[1]:find('^Vendor net %(20%)') and lines[1]:find('2s 60c'), lines[1])
  assert(lines[2]:find('^Auction net %(20%)') and lines[2]:find('3s 18c') and lines[2]:find('40ff40'), lines[2])
  local all=table.concat(lines,'\n'); assert(not all:find('Vendor it') and not all:find('Auction it'))
  -- Auctionator selling list: SetHyperlink reports 1, the owner button knows 59
  lines={}
  tip.GetOwner=function() return {itemInfo={itemCount=59}} end
  BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'[Linen Cloth]',1)
  assert(lines[1]:find('%(59%)') and lines[2]:find('%(59%)'), lines[1])
  -- owner without itemInfo (chat link etc.): keep the given count
  lines={}; tip.GetOwner=function() return {} end
  BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'[Linen Cloth]',1)
  assert(lines[1]=='Vendor net = |cffffffff13c|r', lines[1])
  tip.GetOwner=nil
  -- negative net shown with minus, gray
  lines={}; dbprice=1
  BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'[Linen Cloth]',20)  -- 19-100=-81
  assert(lines[2]:find('%-81c') and lines[2]:find('aaaaaa'), lines[2])
  -- bound or no price: vendor net only
  lines={}; dbprice=nil; BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'[Linen Cloth]',20)
  assert(#lines==1)
  cfg.showNetTooltip=false; assert(not BagSaverTooltip.AddNetAuctionLines(tip,{'k'},'x',1))
  cfg.showNetTooltip=nil
"""),

check('minimum profitable stack (1 silver min deposit) at 1c under the lowest price, shown after the Auction label', r"""
  -- vendor 13c: need floor(n*u*0.95) - floor(n*13*0.3) > 13n
  local function brute(low,v) local u=math.max(1,low-1) for n=1,1000 do local d=math.max(100,math.floor(v*n*0.3)); if math.floor(u*n*0.95)-d > v*n then return n end end end
  for _,c in ipairs({{22,13},{19,13},{18,13},{100,13},{5,0},{2,0},{1,0},{500,375},{14,13}}) do
    assert(BagSaverTooltip.MinProfitableStack(c[1],c[2])==brute(c[1],c[2]), c[1]..'/'..c[2])
  end
  -- Light Leather: 40c lowest, vendor 15c: 39*0.95=37.05/ea vs 15 + deposit; 1s minimum dominates small stacks
  assert(BagSaverTooltip.MinProfitableStack(40,15)==brute(40,15) and BagSaverTooltip.MinProfitableStack(40,15)>1, tostring(BagSaverTooltip.MinProfitableStack(40,15)))
  assert(BagSaverTooltip.MinProfitableStack(14,13)==nil,'never')
  -- tooltip text rewrite
  local texts={'Linen Cloth','Vendor','Auction|cff00ccff x20|r','Auction Age'}
  local fake={GetName=function() return 'FakeTip' end, NumLines=function() return #texts end}
  for i,t in ipairs(texts) do _G['FakeTipTextLeft'..i]={GetText=function() return texts[i] end, SetText=function(_,v) texts[i]=v end} end
  Auctionator.Locales={Apply=function(k) return k=='AUCTION' and 'Auction' or k end}
  assert(BagSaverTooltip.AnnotateAuctionLine(fake,15))
  assert(texts[3]=='Auction |cffaaaaaa(needs 15)|r|cff00ccff x20|r', texts[3])
  assert(texts[4]=='Auction Age','left alone')
  BagSaverTooltip.AnnotateAuctionLine(fake,15); assert(select(2,texts[3]:gsub('needs',''))==1,'no double')
  texts={'X','Auction'}; BagSaverTooltip.AnnotateAuctionLine(fake,nil); assert(texts[2]=='Auction |cffaaaaaa(never)|r')
""")
check('items that are never worth auctioning are auto-sold; gear, no-price and kept items are not', r"""
  cfg.autoSellNeverAuction=true; cfg.autoSellGrayItems=false; cfg.autoSellBaganatorJunk=false
  cfg.autoSellUnusableBoundItems=false; cfg.autoSellNonPrimaryBoundArmor=false; cfg.autoSellUselessForClass=false
  cfg.keepItems=nil
  BagSaverConfig=BagSaverConfig or {}
  QuestieLoader=nil; BagSaver.InvalidateQuestNeeds(); qlog={}
  prices={[10]=14, [11]=40, [12]=14}
  local function junk(it) return realIsJunk(it,{[0]={},[1]={},[2]={}}) end
  -- 14c on AH vs 13c vendor: never worth it
  assert(junk({id=10,name='Cheap Cloth',quality=1,value=13,count=20,classID=7,subClassID=5}))
  -- 40c vs 15c: worth auctioning (needs 5), keep
  assert(not junk({id=11,name='Light Leather',quality=1,value=15,count=10,classID=7,subClassID=6}))
  -- gear and consumables never, even if not worth auctioning
  assert(not junk({id=12,name='Some Gloves',quality=1,value=13,count=1,classID=4,subClassID=2}))
  assert(not junk({id=12,name='Some Food',quality=1,value=13,count=1,classID=0,subClassID=5}))
  -- greens never
  assert(not junk({id=10,name='Green mat',quality=2,value=13,count=1,classID=7,subClassID=5}))
  -- no AH price: don't guess
  assert(not junk({id=99,name='Unknown',quality=1,value=13,count=1,classID=7,subClassID=5}))
  -- keep list
  cfg.keepItems={[10]=true}
  assert(not junk({id=10,name='Cheap Cloth',quality=1,value=13,count=20,classID=7,subClassID=5}))
  cfg.keepItems=nil
  -- option off
  cfg.autoSellNeverAuction=false
  assert(not junk({id=10,name='Cheap Cloth',quality=1,value=13,count=20,classID=7,subClassID=5}))
""")
check('nothing worth more than the trash limit is trashed (1 silver by default)', r"""
  prices={}; qlog={}; cfg.trashMaxWorth=nil
  setBags({{id=1,name='Gray junk',quality=0,value=101,count=1,junk=true}})
  assert(BagSaver.PickTrashTarget()==nil,'over 1s')
  setBags({{id=1,name='Gray junk',quality=0,value=100,count=1,junk=true}})
  assert(BagSaver.PickTrashTarget().name=='Gray junk','at 1s')
""")
PROF=r"""
  cfg={keepReagents=true}; asked=0; timers={}
  BagSaver.SetConfigValue=function(k,v) cfg[k]=v end
  BagSaverUI={ShowProfessionWindow=function() asked=asked+1 end}
  C_Timer.After=function(_,f) timers[#timers+1]=f end
  GetProfessions=nil; combat=false; InCombatLockdown=function() return combat end
  GetNumSkillLines=function() return #skills end
  GetSkillLineInfo=function(i) local s=skills[i]; return s[1],s.h,s.open,s.r or 1 end
  function learn(...) skills={{'Professions',h=true,open=true}} for _,n in ipairs{...} do skills[#skills+1]={n} end end
  herb={id=118,name='Potion',quality=1,classID=7}  -- 118 is an Alchemy reagent
"""
check('learned professions are protected with no setup; settled characters are not asked', PROF+r"""
  learn('Skinning','Leatherworking'); BagSaver.CheckProfessions(); assert(asked==0,'settled')
  assert(not BagSaver.ProfessionProtected(herb))
  learn('Skinning','Alchemy'); assert(BagSaver.ProfessionProtected(herb))
""")
check('two gathering professions, or none: asked, until answered', PROF+r"""
  learn('Herbalism','Mining'); BagSaver.CheckProfessions(); assert(asked==1)
  BagSaver.CheckProfessions(); assert(asked==2,'closed without Done: asks next login')
  cfg.professionsAsked=true; BagSaver.CheckProfessions(); assert(asked==2)
  cfg={}; learn('Defense'); BagSaver.CheckProfessions(); assert(asked==3)
""")
check('waits for skills to load and for combat to end', PROF+r"""
  skills={}; BagSaver.CheckProfessions(); assert(asked==0 and #timers==1)
  learn('Herbalism'); combat=true; timers[1](); assert(asked==0 and #timers==2)
  combat=false; timers[2](); assert(asked==1)
""")
check('a planned profession is protected, then leaves the plan once learned', PROF+r"""
  learn('Herbalism','Mining'); BagSaver.SetPlannedProfessions({Alchemy=true,Cooking=true})
  assert(BagSaver.ProfessionProtected(herb)); BagSaver.RefreshProfessions(); assert(cfg.plannedProfessions.Alchemy)
  learn('Herbalism','Alchemy'); BagSaver.RefreshProfessions()
  assert(not cfg.plannedProfessions.Alchemy and cfg.plannedProfessions.Cooking)
  assert(BagSaver.ProfessionProtected(herb))
  learn('Herbalism','Mining'); BagSaver.RefreshProfessions(); assert(not BagSaver.ProfessionProtected(herb),'dropped')
""")
check('collapsing the skill window does not lose a profession', PROF+r"""
  learn('Herbalism','Alchemy'); BagSaver.RefreshProfessions()
  skills={{'Professions',h=true,open=false},{'Weapon Skills',h=true,open=true},{'Swords'}}
  assert(BagSaver.ProfessionProtected(herb)); BagSaver.RefreshProfessions(); assert(cfg.seenProfessions.Alchemy)
""")
check('the window: learned ones locked, ticks saved by Done', PROF+r"""
  UISpecialFrames={}
  local function widget() local w={scripts={}}
    return setmetatable(w,{__index=function(_,k)
      if k=='SetScript' then return function(s,e,f) s.scripts[e]=f end end
      if k=='SetChecked' then return function(s,v) s.on=v end end
      if k=='GetChecked' then return function(s) return s.on end end
      if k=='Disable' then return function(s) s.locked=true end end
      if k=='Enable' then return function(s) s.locked=false end end
      if k=='Hide' then return function(s) s.hidden=true end end
      if k=='CreateFontString' then return function() return widget() end end
      if k=='Text' then local t=widget(); rawset(w,'Text',t); return t end
      return function() end end}) end
  CreateFrame=function(_,name) local w=widget(); if name then _G[name]=w end return w end
"""+'local src=UISRC; assert(loadstring(src))()'+r"""
  learn('Herbalism','Cooking'); BagSaverUI.ShowProfessionWindow()
  local alchemy,cooking=BagSaverProfessionCheck1,BagSaverProfessionCheck7
  assert(cooking.on and cooking.locked and not alchemy.on and not alchemy.locked)
  alchemy.on=true; BagSaverProfessionDone.scripts.OnClick()
  assert(cfg.professionsAsked and cfg.plannedProfessions.Alchemy and not cfg.plannedProfessions.Cooking)
  assert(BagSaverProfessionFrame.hidden)
  BagSaverUI.ShowProfessionWindow(); assert(alchemy.on,'remembers')
""")
check('recipes are kept and reagents sold by default; each has its own setting', PROF+r"""
  learn('Leatherworking','Skinning'); verdict='vendor'; BagSaver.AHledgerVerdict=function() return verdict,'steady' end
  local recipe={id=1,name='Pattern: X',quality=1,classID=9,subClassID=1,value=5}
  local hide={id=2318,name='Light Leather',quality=1,classID=7,subClassID=6,value=5}
  assert(BagSaver.UsefulForYourProfessions(hide),'a leatherworking reagent')
  cfg.keepRecipes=true; cfg.keepReagents=false
  assert(BagSaver.ProfessionProtected(recipe) and not BagSaver.SellsByVerdict(recipe))
  assert(not BagSaver.ProfessionProtected(hide) and BagSaver.SellsByVerdict(hide))
  verdict='auction'; cfg.keepAHledgerAuction=true; assert(BagSaver.AHledgerSaysAuction(hide) and not BagSaver.SellsByVerdict(hide),'kept for the auction house')
  verdict='vendor'; cfg.keepReagents=true; assert(BagSaver.ProfessionProtected(hide) and not BagSaver.SellsByVerdict(hide))
  cfg.keepRecipes=false; assert(not BagSaver.ProfessionProtected(recipe) and BagSaver.SellsByVerdict(recipe))
""")
PET=r"""
  BagSaver.ItemIsNeededForQuest=function() return false end; BagSaver.ProfessionProtected=function() return false end
  cfg={autoSellGrayItems=true}; QuestieLoader=nil; FairPrice=nil; class='HUNTER'; UnitClass=function() return class,class,3 end
  BagSaver.SetConfigValue=function(k,v) cfg[k]=v end
  UnitLevel=function(u) return u=='pet' and petLevel or 30 end
  petLevel=30; out=true; diet={'Meat','Raw Meat'}
  HasPetUI=function() return out,out end
  C_PetInfo={GetPetFoodTypes=function() return out and diet or {} end}
  levels={[5000]=1,[769]=5,[5001]=1}; BagSaverCompat.GetItemInfo=function(id) return 'n','l',1,levels[id] or 20,1 end
  loadQuestie=function() QuestieLoader={ImportModule=function(_,n) if n=='LibQuestieDB' then return {Support={Get=function() return
    {itemIdsByFoodType={[1]={769,5000},[2]={787,2674},[3]={422}},foodTypesByName={Meat=1,Fish=2,Cheese=3,['Raw Meat']=7}} end}} end return {} end} end
  function it(id,class,sub,name) return {id=id,classID=class,subClassID=sub,name=name or 'x',quality=1,value=5,count=1} end
  function kept(i) return BagSaverTables.ItemIsProtected(i) and true or false end
"""
check('food and potions of any level are kept, each with its own toggle', PET+r"""
  local bread,healing,elixir,odd,scroll=it(1,0,5),it(858,0,1),it(2457,0,2),it(9,0,0,'Odd Potion'),it(955,0,4)
  assert(kept(bread) and kept(healing) and kept(elixir) and kept(odd) and not kept(scroll))
  cfg.keepHealthMana=false
  cfg.keepFood=false; assert(not kept(bread) and kept(healing))
  cfg.keepFood=nil; cfg.keepPotions=false; assert(kept(bread) and not kept(healing) and not kept(elixir))
  assert(not realIsJunk(bread,{[1]={}}),'the sell rule itself honours it')
""")
check('without Questie, pet food is simply unknown', PET+r"""
  assert(not kept(it(769,7,0)))
""")
check('pet food follows the pet that is out, and is remembered while it is not', PET+r"""
  loadQuestie(); local meat,fish=it(769,7,8),it(2674,7,8)
  assert(kept(meat) and not kept(fish))
  out=false; assert(kept(meat) and not kept(fish),'dismissed'); assert(cfg.petDiet.level==30)
  out=true; diet={'Fish'}; assert(kept(fish) and not kept(meat),'new pet')
  diet={}; assert(kept(fish),'diet not loaded yet: keeps the last one')
  cfg.keepPetFood=false; assert(not kept(fish))
""")
check('pet food: too low level, unknown pet, and other classes', PET+r"""
  loadQuestie(); petLevel=31; assert(not kept(it(5000,7,8)),'refused'); petLevel=30; assert(kept(it(5000,7,8)))
  cfg.petDiet=nil; out=false; assert(kept(it(2674,7,8)),'no pet seen yet: keep all')
  class='PALADIN'; assert(not kept(it(769,7,8)) and kept(it(422,0,0)),'cheese is still food')
""")
check('secret diet values are ignored', PET+r"""
  loadQuestie(); issecretvalue=function(v) return v=='Meat' end
  BagSaver.UpdatePetDiet(); assert(cfg.petDiet.types[1]==nil and cfg.petDiet.types[7]); issecretvalue=nil
""")
lua.globals().UISRC=open(os.path.join(HERE,'..','BagSaverUI.lua'),encoding='utf-8').read()
for n,c in checks:
    lua.execute(c); print('PASS:',n)
print(len(checks),'groups passed (mocked). In-game testing still required.')
