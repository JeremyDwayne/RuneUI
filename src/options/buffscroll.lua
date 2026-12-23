-- The part of the Buffs page that scrolls: content moved up under a view by pixels, by the wheel and a scrollbar,
-- with sections one under another at its end. A section hides once wholly out of view. A number field reaching past
-- the view's edge shows no text, and a name field or dropdown shows only while wholly in view. A click that reports
-- where it landed counts only in view; tick boxes and the steppers' buttons report nothing.
local draw = require("src/ui/draw")
local scrollbar = require("src/ui/scrollbar")

local buffscroll = {}

-- The room the scrollbar takes right of the content, the gap above each section and the space under the last.
buffscroll.BAR_SPACE = scrollbar.WIDTH + 8
local SECTION_GAP = 18
local END_SPACE = 24

-- A view w by h at page's top left. tab is src/options/buffspage's tab shown, whose state.scroll is how far it is
-- scrolled, not while tab.icons drags an icon. A scroll that moves hides the tooltip and closes tab.popup. Returns
-- the functions below, with content, wheel(c), which scrolls by the wheel over c, follow, cancel and destroy.
function buffscroll.create(page, w, h, tab)
  local state = tab.state
  local contentW, contentH = w - buffscroll.BAR_SPACE, 0
  local viewport = draw.new(ui.Layer, page)
  draw.size(viewport, w, h)
  local back = draw.hitArea(draw.rect(viewport, draw.WINDOW.panel, 0, 0, w, h))
  local content = draw.new(ui.Layer, viewport)
  -- The sections from the top, each { layer, y, h }, and the parts that change at the view's edge, each { y, h,
  -- clip(clipped), section }, y on section's layer, or on the content without one.
  local sections = {}
  local edged = {}
  local bar

  local function scrollTo(y)
    if tab.icons.dragging() then
      return
    end
    local to = bar.set(y, contentH)
    local moved = to ~= state.scroll
    state.scroll = to
    draw.pos(content, 0, -to)
    for _, s in ipairs(sections) do
      draw.set(s.layer, "hidden", s.y + s.h <= to or s.y >= to + h)
    end
    for _, part in ipairs(edged) do
      local top = (part.section and part.section.y or 0) + part.y - to
      part.clip(top < 0 or top + part.h > h)
    end
    if moved then
      tab.tooltip.hide()
      tab.popup.close()
    end
  end
  bar = scrollbar.create(viewport, w - scrollbar.WIDTH - 4, 0, h, scrollTo)
  bar.wheel(back)
  bar.grip(page, w - scrollbar.WIDTH - 4, 0)

  local scroll =
    { content = content, wheel = bar.wheel, follow = bar.follow, cancel = bar.cancel, destroy = bar.destroy }

  -- Whether content y shows in the view.
  function scroll.inView(y)
    return y >= state.scroll and y < state.scroll + h
  end

  -- Whether a part of the content partH tall at y shows whole.
  function scroll.holds(y, partH)
    return scroll.inView(y) and scroll.inView(y + partH - 1)
  end

  function scroll.edge(part)
    edged[#edged + 1] = part
  end

  -- The colour popup as a part of the content at part.x, part.y opens it, from its own coordinates and only from a
  -- control that shows whole.
  function scroll.popupIn(part)
    return {
      shows = tab.popup.shows,
      close = tab.popup.close,
      openBeside = function(right, top, bottom, setting, left)
        if scroll.holds(part.y + top, bottom - top) then
          local y = part.y - state.scroll
          tab.popup.openBeside(part.x + right, y + top, y + bottom, setting, left and part.x + left)
        end
      end,
    }
  end

  -- A section over those made before it, so its dropdowns' lists open over them, with its height h for its maker to
  -- set, its colour popup, and view, as src/ui/form and src/options/labeltable take one.
  function scroll.section()
    local s = { layer = draw.new(ui.Layer, content), x = 0, y = 0, h = 0 }
    table.insert(sections, 1, s)
    s.popup = scroll.popupIn(s)
    s.view = {
      wheel = bar.wheel,
      lands = function(y, partH)
        return scroll.holds(s.y + y, partH)
      end,
      edge = function(part)
        part.section = s
        scroll.edge(part)
      end,
      moved = function()
        scrollTo(state.scroll)
      end,
    }
    return s
  end

  -- Puts the sections under the parts that end at top, sizes the content and keeps the scroll in range.
  function scroll.layout(top)
    local y = top
    for _, s in ipairs(sections) do
      s.y = y + SECTION_GAP
      draw.pos(s.layer, 0, s.y)
      draw.size(s.layer, contentW, s.h)
      y = s.y + s.h
    end
    contentH = y + END_SPACE
    draw.size(content, contentW, contentH)
    scrollTo(state.scroll)
  end

  return scroll
end

return buffscroll
