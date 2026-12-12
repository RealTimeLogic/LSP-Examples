-- Automatic ACME issuer election over a full mesh of authenticated SMQ MTL links.
local runtime = require "acme/runtime"
local storage = require "acme/_util"
local serverInstaller = require "acme/_server"
local sendframe = require "smq/mtl".sendframe
local issuerRoot = "acme/cluster-issuer"
local maxFrame = 2*1024*1024
local settleSeconds = 15

local function hash(s)
   return ba.crypto.hash"sha256"(s)(true,"hex")
end

local function hostname(s)
   return type(s) == "string" and #s <= 253 and s == s:lower()
      and s:match("^[a-z0-9][a-z0-9.-]*$") and not s:find("..",1,true)
end

-- Compare the signed leaf dates, even when both sides issued during a partition.
local function dates(pem)
   local body = pem:match("%-%-%-%-%-BEGIN CERTIFICATE%-%-%-%-%-%s*(.-)%s*%-%-%-%-%-END CERTIFICATE%-%-%-%-%-")
   local der = body and ba.b64decode((body:gsub("%s","")))
   local cert = der and ba.parsecert(der)
   if cert then return ba.parsecerttime(cert.tzfrom), ba.parsecerttime(cert.tzto) end
end

local function newer(a,b)
   if not b then return true end
   if a.issuedAt ~= b.issuedAt then return a.issuedAt > b.issuedAt end
   if a.expiresAt ~= b.expiresAt then return a.expiresAt > b.expiresAt end
   return a.certificate > b.certificate
end

local function configure(config, mtl)
   local home, install = ba.openio"home", serverInstaller()
   local localNames = config.localDomains or {}
   local node = config.nodeHost or localNames[1]
   assert(hostname(node), "Set nodeHost or supply a node-specific hostname in localDomains")
   assert(type(config.sharedDomains)=="table" and #config.sharedDomains>0, "Missing shared domains")
   local sharedNames, localSet = {}, {}
   for _,name in ipairs(config.sharedDomains) do
      assert(hostname(name) and name~=node and not sharedNames[name], "Invalid shared hostname")
      sharedNames[name] = true
   end
   for _,name in ipairs(localNames) do
      assert(hostname(name) and not sharedNames[name], "Invalid local hostname")
      localSet[name] = true
   end
   local service = assert(storage.resolveService{production=config.production~=false})
   local issuerPath = issuerRoot.."/"..service.serviceId
   local cache = "acme/cluster-cache-"..service.serviceId..".json"
   local profileFile = "/services/"..service.serviceId..".json"
   local keys = assert(require"rwfile".json(home,config.peerKeys), "Cannot read ACME peer keys")
   assert(type(keys)=="table" and next(keys), "Missing ACME peers")
   local channels, used = {}, {}
   for host,hex in pairs(keys) do
      assert(hostname(host) and host~=node and not sharedNames[host], "Invalid ACME peer hostname")
      assert(type(hex)=="string" and #hex==64 and hex:match("^%x+$"), "Invalid ACME peer key")
      local key = hex:gsub("..",function(pair) return string.char(tonumber(pair,16)) end)
      assert(not used[key], "Use a distinct key for every pair of nodes")
      used[key] = true
      local pair = node < host and node.."/"..host or host.."/"..node
      channels[#channels+1] = {host=host, key=key, peers={},
         name="acme-cert-v2/"..hash(service.serviceId.."/"..pair)}
   end

   local closed, localRuntime, issuer, retiring, staleIssuer
   local winner, preferred, eligibleAt, localIP
   local own, shared, encoded, version = {}, {}, "[]", hash("[]")
   local announce, elect, redirect

   local function installSet(set,done)
      local records = {}
      for _,name in ipairs(config.sharedDomains) do
         if set[name] then records[#records+1] = set[name] end
      end
      for _,name in ipairs(localNames) do
         if own[name] then records[#records+1] = own[name] end
      end
      install(records,done)
   end

   -- On the wire and in the cache, rows contain only the configured shared PEMs
   -- and their renewal schedule. The ACME account always stays on its own node.
   local function rowsFor(set)
      local rows = {}
      for _,name in ipairs(config.sharedDomains) do
         local r = set[name]
         if r then rows[#rows+1] = {name,r.certificate,r.privateKey,r.renewAt,r.ariId} end
      end
      return rows
   end

   local function merge(rows,source)
      if type(rows) ~= "table" or #rows > #config.sharedDomains then return nil,"Invalid bundle" end
      local nextSet, changed = {}, false
      for name,r in pairs(shared) do nextSet[name] = r end
      for _,row in ipairs(rows) do
         if type(row)~="table" then return nil,"Invalid certificate row" end
         local name,pem,key = row[1],row[2],row[3]
         if not sharedNames[name] or type(pem)~="string" or type(key)~="string" then return nil,"Invalid shared record" end
         local old = nextSet[name]
         if not old or old.certificate ~= pem then
            local issued,expires = dates(pem)
            if not issued or not expires or expires<=issued then return nil,"Invalid certificate dates" end
            local renew = tonumber(row[4])
            if not renew or renew < issued or renew > expires then
               renew = expires-math.min(22*86400,(expires-issued)//3)
            end
            local r = {domain=name,certificate=pem,privateKey=key,issuedAt=issued,expiresAt=expires,
                       renewAt=renew,ariId=type(row[5])=="string" and row[5] or nil}
            if newer(r,old) then nextSet[name],changed = r,true end
         end
      end
      if not changed then return true end
      local rows = rowsFor(nextSet)
      local payload = ba.json.encode(rows)
      if #payload > (maxFrame-1024)*3//4 then return nil,"Certificate bundle too large" end
      -- The Mako TLS installer validates the key/chain and completes synchronously.
      local ok,err
      installSet(nextSet,function(result,problem) ok,err=result,problem end)
      if not ok then return nil,err end
      if source~="cache" and not storage.writeJson(home,cache,rows) then
         return nil,"Cannot save certificate cache"
      end
      shared,encoded,version = nextSet,payload,hash(payload)
      if source=="MTL" then
         staleIssuer = issuer ~= nil
         tracep(false,1,"Cluster ACME: installed shared certificates via MTL",table.concat(config.sharedDomains,", "))
      end
      if announce then announce() end
      return true
   end

   local function read(path)
      local value,exists = storage.readJson(home,path)
      assert(value or not exists,"Unreadable ACME state: "..path)
      return value
   end

   local function profile(path)
      local p = read(path..profileFile)
      if p then
         assert(p.version==2 and p.serviceId==service.serviceId and p.directoryUrl==service.directoryUrl
            and type(p.certificates)=="table" and type(p.account)=="table","Invalid ACME service profile")
      end
      return p
   end

   -- Load the previous release's state before the local-domain runtime prunes it.
   local original = profile("acme")
   for name,r in pairs(original and original.certificates or {}) do
      if localSet[name] then own[name]=r end
   end
   local saved = read(cache)
   if saved then assert(merge(saved,"cache")) end
   if original then
      assert(merge(rowsFor(original.certificates)))
      local active = read("acme/active.json")
      if not saved and active and active.serviceId==service.serviceId then
         local legacy = read("acme/cluster-cache.json")
         if legacy then assert(merge(legacy)) end
      end
   end
   local previous = profile(issuerPath)
   if previous then assert(merge(rowsFor(previous.certificates))) end

   local function runtimeFor(path,names,installer,allowed)
      local instance,err = runtime.create{io=home,path=path,install=installer,renewAllowed=allowed,
         config={email=config.email,domains=names,acceptTerms=config.acceptTerms,
                 production=config.production,keyType="rsa"}}
      assert(instance,err and err.code)
      return instance
   end

   local function startIssuer()
      if not home:stat(issuerRoot) then assert(home:mkdir(issuerRoot)) end
      if not home:stat(issuerPath) then assert(home:mkdir(issuerPath)) end
      if not home:stat(issuerPath.."/services") then assert(home:mkdir(issuerPath.."/services")) end
      local p = profile(issuerPath) or {version=2,serviceId=service.serviceId,directoryUrl=service.directoryUrl,
                                        account=original and original.account or {email=config.email},certificates={}}
      -- Seed only while the previous issuer runtime is fully closed. Reuse matching
      -- records intact to preserve the CA's ARI window across ordinary restarts.
      local records = {}
      for name,r in pairs(shared) do
         local old = p.certificates[name] or (original and original.certificates[name])
         records[name] = old and old.certificate==r.certificate and old or r
      end
      p.certificates=records
      assert(storage.writeJson(home,issuerPath..profileFile,p),"Cannot seed the ACME issuer profile")
      local instance
      local function active() return not closed and issuer==instance and not staleIssuer and winner==node end
      instance = runtimeFor(issuerPath,config.sharedDomains,function(list,done)
         if not active() then return done(nil,"ACME issuer changed") end
         local persisted = profile(issuerPath)
         local byName = {}
         for _,r in ipairs(list) do
            local details = persisted and persisted.certificates[r.domain]
            byName[r.domain] = details and details.certificate==r.certificate and details or r
         end
         done(merge(rowsFor(byName),"issuer"))
      end,active)
      issuer,staleIssuer=instance,false
      instance:start(function(ok,err)
         if err then tracep(false,0,"Cluster ACME: issuer startup",err.code)
         elseif ok and active() and config.onReady then config.onReady(instance) end
      end)
   end

   local function manageIssuer()
      if issuer and (winner~=node or staleIssuer) and not retiring then
         local old=issuer
         retiring=true
         local ok=old:close(function() issuer,retiring=nil,false end)
         if not ok then retiring=false end -- Retry if an install is completing.
      end
      if winner==node and not issuer and not closed then startIssuer() end
   end

   local function send(ch,sock,peer,msg)
      local ok,err=sendframe(sock,peer.id,ba.aesencode(ch.key,node.."\0"..msg))
      if not ok then tracep(false,1,"Cluster ACME: MTL send failed",err) end
   end
   local function ask(ch,sock,peer)
      peer.nonce=ba.rndbs(24)
      send(ch,sock,peer,"Q"..peer.nonce..version)
   end
   announce=function()
      for _,ch in ipairs(channels) do
         for sock,p in pairs(ch.peers) do
            if p.verified then send(ch,sock,p,"N"..version) end
         end
      end
   end

   elect=function()
      local host,ip=node,localIP or ""
      for _,ch in ipairs(channels) do
         for _,p in pairs(ch.peers) do
            if p.verified and (p.ip>ip or p.ip==ip and ch.host>host) then host,ip=ch.host,p.ip end
         end
      end
      if preferred~=host then
         preferred,eligibleAt=host,os.time()+settleSeconds
      end
      -- Demote immediately. Delay a promotion to allow peer discovery/cache exchange.
      local selected=host
      if host==node and winner~=node and os.time()<eligibleAt then selected=nil end
      if selected~=winner then
         local wasStandby=winner and winner~=node
         winner=selected
         if winner and winner~=node then
            if not wasStandby then redirect:insert() end
         elseif wasStandby then redirect:unlink() end
         tracep(false,1,"Cluster ACME: elected issuer",winner or "(electing)")
      end
   end

   local function receive(ch,sock,frame)
      local p=ch.peers[sock]
      if closed or not p or #frame>maxFrame then return end
      local ok,msg=pcall(ba.aesdecode,ch.key,frame:sub(7))
      local prefix=ch.host.."\0"
      if not ok or not msg or msg:sub(1,#prefix)~=prefix then return end
      msg=msg:sub(#prefix+1)
      local kind=msg:sub(1,1)
      if kind=="Q" and #msg==89 then
         local reply=msg:sub(26)==version and "A" or "D"
         send(ch,sock,p,reply..msg:sub(2,25)..(reply=="D" and encoded or ""))
      elseif kind=="N" and #msg==65 and msg:sub(2)~=version then
         ask(ch,sock,p)
      elseif (kind=="D" or kind=="A" and #msg==25) and p.nonce and msg:sub(2,25)==p.nonce then
         p.nonce=nil
         if kind=="D" then
            local merged,err=merge(ba.json.decode(msg:sub(26)),"MTL")
            if not merged then tracep(false,0,"Cluster ACME: rejected bundle",err) return end
         end
         p.verified=true
         elect()
      end
   end

   local function open(ch)
      local function data(sock,frame) receive(ch,sock,frame) end
      local status
      status=function(sock,up,id)
         if closed then return end
         if up then
            localIP=localIP or sock:sockname():gsub("^::ffff:","")
            local p={id=id,ip=sock:peername():gsub("^::ffff:","")}
            ch.peers[sock]=p
            ask(ch,sock,p)
         else
            ch.peers[sock]=nil
            if up==nil and not mtl:isopen(ch.name) then
               ch.peers={}
               mtl:open(ch.name,status,data)
            end
            elect()
         end
      end
      mtl:open(ch.name,status,data)
   end

   redirect=ba.create.dir(".well-known",101)
   redirect:setfunc(function(_ENV,path)
      if winner and winner~=node and sharedNames[request:domain():lower()]
         and path:match("^acme%-challenge/[%w_%-]+$") then
         response:sendredirect("http://"..winner.."/.well-known/"..path)
         return true
      end
      return false
   end)
   if #localNames>0 then
      localRuntime=runtimeFor("acme",localNames,function(list,done)
         if closed then return done(nil,"ACME cluster closed") end
         own={}
         for _,r in ipairs(list) do if localSet[r.domain] then own[r.domain]=r end end
         installSet(shared,done)
      end)
   end
   elect()
   for _,ch in ipairs(channels) do open(ch) end
   if localRuntime then localRuntime:start(function(_,err)
      if err then tracep(false,0,"Cluster ACME: local startup",err.code) end
   end) end
   local nextPoll=0
   local timer=ba.timer(function()
      elect()
      local ok,err=pcall(manageIssuer)
      if not ok then tracep(false,0,"Cluster ACME: issuer state",tostring(err)) end
      if os.time()>=nextPoll then
         nextPoll=os.time()+60
         for _,ch in ipairs(channels) do
            for sock,p in pairs(ch.peers) do ask(ch,sock,p) end
         end
      end
      return true
   end)
   timer:set(1000)
   return function()
      closed=true
      timer:cancel()
      for _,ch in ipairs(channels) do mtl:close(ch.name) end
      redirect:unlink()
      if issuer and not retiring then issuer:close() end
      if localRuntime then localRuntime:close() end
   end
end

return {configure=configure}
