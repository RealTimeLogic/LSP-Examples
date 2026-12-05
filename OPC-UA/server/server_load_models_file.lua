-- Load the required modules
local ua = require("opcua.api")

local server = ua.newServer()
server:initialize()

-- Resolve the NodeSet directory next to this script, regardless of the launch directory.
local source = debug.getinfo(1, "S").source:gsub("^@", "")
local directory = source:match("^(.*[/\\])") or ""
local rootPath = ba.openio("home"):realpath(directory)

server:loadModels({
  rootPath.."euromap83_1_03/Opc.Ua.Di.NodeSet2.xml",
  rootPath.."euromap83_1_03/Opc.Ua.PlasticsRubber.GeneralTypes.NodeSet2.xml"
})

server:run()
server:shutdown()
