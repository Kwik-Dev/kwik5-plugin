local M = {
  name = "button0",
  class="button",
  properties = {
    target = NIL,
    isActive = true,
    type   = NIL,
    eventType  = "tap", -- tap, touch
    over = NIL,
    btaps = 1,
    mask = NIL,
    -- In-App Purchase (kwik4's "Buy" button). `product` is the catalogue name in
    -- components/store/model.lua; `buyProductHide` hides this button once that product is in
    -- the inventory, so a page that has been bought stops offering its Buy button.
    product = NIL,
    buyProductHide = false,
  },
  actions = {onTap = ""}
}

return M