local parent,root, M = newModule(...)

local layerProps = require(M.layerMod).layerProps or {}

local M = {
  name ="{{layer}}_button",
  properties = {
    {{#properties}}
    target = "{{layer}}",
    type  = "{{type}}",
    eventType = "{{eventType}}",  -- tap, touch
    over = "{{over}}",
    btaps = {{btaps}},
    mask = "{{mask}}",
    -- In-App Purchase (kwik4's "Buy" button). These two are inside `properties`, not beside it:
    -- the interaction panel lists `properties`, so that is the only placement a reader can edit
    -- (and `layer_button` reads them from there, with the module level as the old spelling).
    -- `buyProductHide` is a section so a project that does not sell this button renders no line
    -- at all — a false rendered as nothing would leave `buyProductHide = ,`. `product` is always
    -- emitted as a string: "" is what "this button sells nothing" means.
    {{#buyProductHide}}buyProductHide = true,{{/buyProductHide}}
    product = "{{product}}",
    {{/properties}}
  },
  actions={
  {{#actions}}
    onTap = "{{onTap}}"
  {{/actions}}
  },

    -- TV = {{TV}}
  layerProps = layerProps
}

function M:create(UI)
  local sceneGroup = UI.sceneGroup
  local obj =  self:createButton(UI)
  UI.layers[self.properties.target] = obj
  sceneGroup[self.properties.target] = obj
  sceneGroup:insert(obj)
  self.obj = obj

end

function M:didShow(UI)
  -- for debug
  -- function self.obj:tap(event)
  --   print("tap")
  -- end
 self:addEventListener(UI)
end

function M:didHide(UI)
  self:removeEventListener(UI)
end

return require("components.kwik.layer_button").set(M)