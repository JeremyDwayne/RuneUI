local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")

describe("tileicon", function()
  it("reads a saved record, dropping what is malformed, and none that changes nothing", function()
    assert.are.same(
      { icon = -5, zoom = 300, x = 0, y = -50 },
      tileicon.read({ icon = -5, zoom = 900, x = "a", y = -80 })
    )
    assert.is_nil(tileicon.read({ icon = 0, zoom = 100, x = 0 }))
    assert.is_nil(tileicon.read("icon"))
  end)

  it("reads a border saved as a colour alone as the one pixel it was, and one with a width and side", function()
    local border = { colour = 0x445566, width = 4, outside = true, rounded = true }
    assert.are.same(
      { { colour = 0xffffff, width = 1, outside = false, rounded = false }, border },
      { tileicon.read({ border = 0xffffff }).border, tileicon.read({ border = border }).border }
    )
    for _, bad in ipairs({ "gold", { colour = 0xffffff }, { colour = 0xffffff, width = 9 } }) do
      assert.is_nil(tileicon.read({ border = bad }))
    end
  end)

  it("reads a background, a name and each label with settings of its own, and drops labels no tile has", function()
    local keybind =
      { on = true, place = 1, outside = true, align = "right", full = false, x = 0, y = 0, size = 11, colour = "hud" }
    local art = tileicon.read({
      background = 0xffffff,
      text = " <b>Staff ",
      labels = { keybind = keybind, seconds = 4, other = keybind },
    })
    assert.are.same({ 0xffffff, "bStaff", { keybind = keybind } }, { art.background, art.text, art.labels })
    -- A field left out takes the label's own default.
    assert.are.equal(7, tileicon.read({ labels = { keybind = { on = false } } }).labels.keybind.place)
    assert.is_nil(tileicon.read({ text = " ", labels = {} }))
  end)

  it('shows a label whose on is "bar" when its bar\'s shows', function()
    local art = tileicon.read({ labels = { name = { on = "bar", size = 20 }, seconds = { on = false } } })
    assert.are.same({ labels = { name = { on = "bar", size = 20 }, seconds = { on = false } } }, tileicon.saving(art))
    local bar = labels.with(tileicon.LABELS[5].default, "size", 11)
    for _, on in ipairs({ true, false }) do
      local shown = tileicon.label(art, "name", labels.with(bar, "on", on))
      assert.are.same({ on, 20 }, { shown.on, shown.size })
    end
    assert.is_false(tileicon.label(art, "seconds", labels.with(bar, "on", true)).on)
    assert.are.same({ bar, bar }, { tileicon.label(art, "count", bar), tileicon.label(nil, "name", bar) })
  end)

  it("gives an icon a label's own settings and takes them back, leaving the record it had", function()
    local own = {
      on = false,
      place = 5,
      outside = false,
      align = "center",
      full = false,
      x = 0,
      y = 0,
      size = "hud",
      colour = "hud",
    }
    local first = tileicon.withLabel(nil, "seconds", own)
    local second = tileicon.withLabel(first, "buff", own)
    assert.are.same({ { seconds = own }, { seconds = own, buff = own } }, { first.labels, second.labels })
    assert.is_nil(tileicon.withLabel(tileicon.withLabel(second, "buff", nil), "seconds", nil))
  end)

  it("keeps a buff's own labels, reading back what one changes of its default", function()
    local name = tileicon.BUFF_LABELS[3].default
    local art = tileicon.withLabel(tileicon.read({ text = "Vuln" }), "Name", labels.with(name, "on", true))
    local saved = tileicon.saving(art)
    assert.are.same({ text = "Vuln", labels = { Name = { on = true } } }, saved)
    assert.are.same(art, tileicon.read(saved))
    assert.is_false(name.on)
  end)

  it("centres a zoomed icon in its tile and nudges it by a share of the tile", function()
    assert.are.same({ 0, 0, 40 }, { tileicon.box(40) })
    assert.are.same({ -20, -20, 80 }, { tileicon.box(40, { zoom = 200, x = 0, y = 0 }) })
    assert.are.same({ -10, -30, 80 }, { tileicon.box(40, { zoom = 200, x = 25, y = -25 }) })
  end)

  it("saves only what an icon changes, and reads it back whole, even a label like its default", function()
    local default = tileicon.LABELS[3].default
    local art = tileicon.withLabel(tileicon.read({ zoom = 150 }), "keybind", default)
    art = tileicon.withLabel(art, "count", labels.setting({ on = false, x = 4 }, tileicon.LABELS[4].default))
    local saved = tileicon.saving(art)
    assert.are.same({ zoom = 150, labels = { keybind = { on = true }, count = { on = false, x = 4 } } }, saved)
    assert.are.same(art, tileicon.read(saved))
  end)
end)
