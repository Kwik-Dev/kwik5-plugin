local M = require(kwikGlobal.ROOT.."components.kwik.layer_base").new()
local media = require(kwikGlobal.ROOT.."lib.media_staging")
--
function M:create(UI)
  local sceneGroup = UI.sceneGroup
  local layerName  = self.properties.target
  local props = self.properties
  local layerProps = self.layerProps

  local targetObj = sceneGroup[layerName]
  local gx, gy = targetObj:localToContent(0, 0)
  local options = {}
  options.x = gx + (props.paddingX or 0)
  options.y = gy + (props.paddingY or 0)
  if layerProps.shapedWith then
    options.width = layerProps.width
    options.height = layerProps.height
  else
    options.width = layerProps.imageWidth
    options.height = layerProps.imageHeight
  end

  if props.width > 0 then
    options.width = props.width
  end
  if props.height > 0 then
    options.height = props.height
  end

  -- `localToContent(0, 0)` above is the plate's TOP-LEFT, but native.newWebView
  -- places by its CENTRE, so the view landed half a slot down-and-right of its
  -- plate. native.newVideo takes the origin instead, which is why the movie
  -- looked right in the same layout and this did not.
  options.x = options.x + options.width * 0.5
  options.y = options.y + options.height * 0.5

  printKeys(options)
  local obj = native.newWebView( options.x, options.y, options.width, options.height )

    if props.isLocal then
      -- Loads web pages
      print("@@@@", props.url, UI.props.wwwDir )
      -- Android 30+ ships `WebView.setAllowFileAccess = false`, so a local page stops at
      -- `net::ERR_ACCESS_DENIED` until the flag is on — and it has to be on BEFORE the request, which
      -- is why it lives here rather than in the caller (kwik5-plugin#41). Desktop builds have no such
      -- key, so they are skipped.
      if system.getInfo("platformName") == "Android" then
        pcall(function() obj:setNativeProperty("setAllowFileAccess", true) end)
      end
      -- a bundled `.html` cannot be read on Android: stage the `.txt` twin once and load that instead
      local rel, base = media.resolve(UI.props.wwwDir .. props.url, UI.props.systemDir)
      obj:request( rel, base )
    else
      -- Loads web pages
      obj:request( props.url )
    end

    if sceneGroup[layerName] and sceneGroup[layerName].removeSelf then
      sceneGroup[layerName]:removeSelf()
    end
    sceneGroup:insert( obj )
    sceneGroup[layerName] = obj
    self.obj = obj

end
--
function M:didShow(UI)
  if self.obj then
    self.obj.isVisible = true
  end
end

function M:didHide(UI)
  if self.obj then
    self.obj.isVisible = false
  end
end
--
function M:destroy(UI)
  if self.obj then
    self.obj:removeSelf()
    self.obj = nil
  end
end
--
M.set = function(instance)
  -- print(instance.x, instance.y, instance.width, instance.height)
  return setmetatable(instance, {__index = M})
end
--
return M