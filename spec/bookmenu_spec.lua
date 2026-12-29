local fake = require("spec/support/fake_ui")
local gamemenu = require("spec/support/gamemenu")
local mouse = require("spec/support/mouse")
local books = require("src/data/abilitybooks")
local bookmenu = require("src/hud/bookmenu")
local dropdown = require("src/game/dropdown")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

local COMBAT, TELEPORTS = books[1].pages[2], books[1].pages[3]
local MAGIC = 1461
-- Four rows of the game's own, and RuneUI's two.
local OWN_H, TALL = 68, 98

describe("bookmenu", function()
  local added, game, seen

  -- One cycle of the client and what RuneUI does on it.
  local function cycle()
    game.cycle()
    mouse.to(fake.mouse.x, fake.mouse.y)
    dropdown.hold()
  end

  -- A click that opens the game's menu at x, y, and the frame after it.
  local function open(x, y)
    game.open(x, y, 4)
    added.clicked()
    added.frame()
  end

  before_each(function()
    fake.reset()
    local opener = fake.component()
    opener.y, opener.width, opener.height = 100, 190, 32
    game = gamemenu.create(opener)
    _G.var = { VarPlayer = { DYNAMIC_DROPDOWN_SELECTED_LAYER = { value = MAGIC << 16 | 7 } } }
    seen = { page = COMBAT, owner = MAGIC, filtered = {}, reads = 0 }
    added = bookmenu.create({
      menu = function()
        seen.reads = seen.reads + 1
        return not game.panel.hidden and seen.page or nil, seen.owner
      end,
      isOn = function(page)
        return seen.filtered[page.id] == true
      end,
      set = function(page, on)
        seen.filtered[page.id] = on
      end,
      list = function(page)
        seen.listed = page.id
      end,
    })
  end)

  after_each(function()
    added.close()
  end)

  it("adds its rows to the menu a click opens, under the game's own and drawn as they are", function()
    game.open(100, 132, 4)
    added.frame()
    assert.are.equal(0, seen.reads)
    added.clicked()
    added.frame()
    assert.is_true(rig.shows("RuneUI filter", "Choose combat spells"))
    local first, second = samples.label("RuneUI filter"), samples.label("Choose combat spells")
    assert.are.same({ x = 121, y = 132 + OWN_H - 4 }, fake.place(first))
    assert.are.same({ x = 121, y = 132 + OWN_H + 11 }, fake.place(second))
    assert.are.same({ 26, 0xc8c0b0, 15 }, { first.font, first.rgb, first.height })
    assert.are.same({ 100, 132, 192, TALL }, { game.panel.x, game.panel.y, game.panel.width, game.panel.height })
  end)

  it("keeps the menu open while the mouse is on its rows, and only then", function()
    open(100, 132)
    mouse.to(150, 132 + OWN_H + 5)
    for _ = 1, 200 do
      cycle()
    end
    assert.is_false(game.panel.hidden)
    mouse.to(150, 400)
    for _ = 1, 51 do
      cycle()
    end
    assert.is_true(game.panel.hidden)
  end)

  it("writes nothing but the size and place the game set back, and reads nothing once the menu is gone", function()
    open(100, 132)
    fake.writes = 0
    dropdown.hold()
    added.frame()
    assert.are.equal(0, fake.writes)
    game.shut()
    added.frame()
    assert.are.equal(2, fake.live(game.panel))
    for _ = 1, 60 do
      added.frame()
    end
    seen.reads, fake.writes = 0, 0
    game.open(100, 132, 4)
    added.frame()
    dropdown.hold()
    assert.are.same({ 0, 0, OWN_H }, { seen.reads, fake.writes, game.panel.height })
  end)

  it("grows up from a menu that opened over its button, and stays on the screen under one", function()
    open(100, 100 - OWN_H)
    assert.are.equal(100 - TALL, game.panel.y)
    cycle()
    assert.are.equal(100 - TALL, game.panel.y)
    added.close()
    open(100, gamemenu.SCREEN_H - OWN_H - 10)
    assert.are.equal(gamemenu.SCREEN_H - TALL, game.panel.y)
  end)

  it("lights the row the mouse is on in place of the game's", function()
    open(100, 132)
    local layer = fake.parentOf(samples.label("RuneUI filter"))
    local function lit()
      local light = fake.find(function(c, d)
        return d.parent == layer and d.rgb == game.light.rgb and c.clickthrough ~= false
      end)
      return light and light.y, game.light.hidden
    end
    assert.are.same({ nil, false }, { lit() })
    mouse.to(150, 132 + OWN_H)
    assert.are.same({ 0, true }, { lit() })
    mouse.to(150, 132 + OWN_H + 15)
    assert.are.same({ 15, true }, { lit() })
    mouse.to(150, 140)
    assert.are.same({ nil, false }, { lit() })
  end)

  it("turns the page's filter on and off, and opens the list of the page the book is turned to", function()
    open(100, 132)
    local function ticked()
      return fake.find(function(_, d)
        return d.sprite == id.Sprite.RS3_BTN_CHECKBOX_SMALL_2
      end) ~= nil
    end
    assert.is_false(ticked())
    fake.press("RuneUI filter")
    added.frame()
    assert.are.same({ true, true }, { seen.filtered.combat, ticked() })
    fake.press("RuneUI filter")
    added.frame()
    assert.are.same({ false, false }, { seen.filtered.combat, ticked() })
    seen.page = TELEPORTS
    added.frame()
    assert.are.equal(TALL, game.panel.height)
    fake.press("Choose teleports")
    assert.are.equal("teleports", seen.listed)
  end)

  it("gives the menu back as it was, and stays out of any other window's", function()
    open(100, 132)
    mouse.to(150, 132 + OWN_H)
    added.close()
    assert.are.same({ OWN_H, false, 2 }, { game.panel.height, game.light.hidden, fake.live(game.panel) })
    seen.page = nil
    open(100, 132)
    assert.are.same({ OWN_H, 2 }, { game.panel.height, fake.live(game.panel) })
  end)
end)
