local ua = require("opcua.api")

-- Use a full-profile example server on this computer.
local client = ua.newClient({
  cosocketMode = false,
  securePolicies = {
    {securityPolicyUri = ua.SecurityPolicy.None}
  }
})
local err = client:connect("opc.tcp://localhost:4841")
assert(err == nil, tostring(err))
local response
response, err = client:openSecureChannel(120000, ua.SecurityPolicy.None, ua.MessageSecurityMode.None)
assert(response, tostring(err))
response, err = client:createSession("add-nodes-example", 120000)
assert(response, tostring(err))
response, err = client:activateSession()
assert(response, tostring(err))

-- Add a folder under Objects and keep the NodeId assigned by the server.
local folder = ua.newFolderParams("i=85", "TestFolder")
response, err = client:addNodes({NodesToAdd = {folder}})
assert(response, tostring(err))
local result = response.Results[1]
assert(result.StatusCode == ua.StatusCode.Good, tostring(result.StatusCode))
local folderId = result.AddedNodeId

-- Put a variable inside the new folder. Check the service and item results.
local value = {
  Type = ua.VariantType.UInt32,
  Value = 30000,
  StatusCode = ua.StatusCode.Good
}
local variable = ua.newVariableParams(folderId, "Counter", value)
response, err = client:addNodes({NodesToAdd = {variable}})
assert(response, tostring(err))
result = response.Results[1]
assert(result.StatusCode == ua.StatusCode.Good, tostring(result.StatusCode))
trace("Added Counter with NodeId " .. result.AddedNodeId)

client:closeSession()
client:disconnect()
