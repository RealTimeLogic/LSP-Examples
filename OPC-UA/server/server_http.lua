local ua = require("opcua.api")

local config = {
  endpoints = {
    {
      endpointUrl = "opc.http://localhost:9357/opcua",
    },
    {
      endpointUrl = "opc.https://localhost:9357/opcua",
    },
    {
      endpointUrl = "http://localhost:9357/opcua",
    },
    {
      endpointUrl = "https://localhost:9357/opcua",
    },
  },

  securePolicies = {
    { -- #1
      securityPolicyUri = ua.SecurityPolicy.None,
    },
  }
}

-- Mount the handler at the path advertised in the endpoint URLs above.
config.httpDirName = "opcua"
local server = ua.newServer(config)
server:initialize()
server:run()

-- Shut down the listener and remove the directory before the example exits.
server:shutdown()
