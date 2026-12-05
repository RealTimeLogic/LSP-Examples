local ua = require("opcua.api")
local ns0 = require("opcua_ns0").openBuiltin("ns0")
assert(ns0:getNode("i=84"), "Compiled model is missing the Root folder")

-- CreateSubscriptionRequest is present only in the full standard model.
local fullModel = ns0:getNode("i=785") ~= nil
local server = ua.newServer({
  events = {enabled = false},
  securePolicies = {
    {securityPolicyUri = ua.SecurityPolicy.None}
  }
})

-- Initialization loads the packaged services without opening a listening socket.
server:initialize(function(services)
  local fullServices = type(services.createSubscription) == "function"
  assert(fullServices == fullModel, "OPC UA native model and Lua services have different profiles")
end)
server:shutdown()
trace(fullModel and "OPC UA profile: full" or "OPC UA profile: minimal")
