local parent,root = newModule(...)
local Props = {
  name = "layer",
  eventName = "selectLayer"
}

local M = require(parent.."baseProps").new(Props)
return M
