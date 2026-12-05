local ua = require("opcua.api")

-- Use the anonymous OPC TCP endpoint of the example server.
local config = {
  cosocketMode = false,
  securePolicies = {
    {securityPolicyUri = ua.SecurityPolicy.None}
  }
}
local client = ua.newClient(config)
local err = client:connect("opc.tcp://localhost:4841")
assert(err == nil, tostring(err))

local response
response, err = client:openSecureChannel(120000, ua.SecurityPolicy.None, ua.MessageSecurityMode.None)
assert(response, tostring(err))
response, err = client:createSession("read-example", 120000)
assert(response, tostring(err))
response, err = client:activateSession()
assert(response, tostring(err))

-- The NodeId shorthand requests every attribute of the Objects folder.
response, err = client:read("i=85")
assert(response, tostring(err))
for attributeId, value in ipairs(response.Results) do
  if value.StatusCode == ua.StatusCode.Good then
    ua.printTable("Attribute " .. attributeId, value.Value)
  end
end

-- Select the two attributes explicitly to get one result per variable.
local request = {
  NodesToRead = {
    {NodeId = "i=2258", AttributeId = ua.AttributeId.Value}, -- CurrentTime
    {NodeId = "i=2264", AttributeId = ua.AttributeId.Value}  -- SoftwareVersion
  }
}
response, err = client:read(request)
assert(response, tostring(err))

-- A successful service call can include individual reads that failed.
for i, value in ipairs(response.Results) do
  local nodeId = request.NodesToRead[i].NodeId
  if value.StatusCode == ua.StatusCode.Good then
    ua.printTable(nodeId, value.Value)
  else
    trace(string.format("Read %s failed (0x%X)", nodeId, value.StatusCode))
  end
end

client:closeSession()
client:disconnect()
