local sceneName = ...
--
local model = {
  --name = "{{name}}",
  components = {
    layers = {
        {{#layers}}
         {{>recursive}}
         {{/layers}}
        },
    audios = {
      {{#audios}}
        long={ {{#long}} "{{.}}", {{/long}} }, short={ {{#short}}"{{.}}", {{/short}}  }
      {{/audios}}
    },
    groups = {
      {{#groups}}
      {{>recursive}}
      {{/groups}}
    },
    timers = { {{#timers}} "{{.}}", {{/timers}} },
    variables = { {{#variables}} "{{.}}", {{/variables}} },
    joints    = { {{#joints}} "{{.}}", {{/joints}} },
    page = { {{#page}}"{{.}}", {{/page}} }
  },
  commands = { {{#events}}  "{{.}}", {{/events}} },
  {{#unlock}}
  -- In-App Purchase: this page is sold as `product`, and a reader who does not own it is sent
  -- back to `redirect` (empty = the page is hidden instead). components/kwik/page_unlock.lua
  -- enforces it after the page is on screen.
  unlock = { product = "{{product}}", redirect = "{{redirect}}"{{#delay}}, delay = {{delay}}{{/delay}} },
  {{/unlock}}
  onInit = function(scene)  end
}

local scene = require('controller.scene').new(sceneName, model)
--
return scene
