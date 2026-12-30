_G.log = function() end
_G.var = { VarPlayer = {} }
local adapter = require("src/game/adapter")
local colour = require("src/lib/colour")
local fakeDb = require("spec/support/fake_db")
local util = require("src/lib/util")

-- The worn inventory as the client returns it, holding offhand, an item's name, in the off-hand slot.
local function wearing(offhand)
  _G.Inventory = {
    Find = function()
      return {
        GetSlot = function(_, index)
          return index == 6 and { obj = { id = 1, name = offhand }, count = 1 } or { obj = { id = -1 }, count = 0 }
        end,
      }
    end,
  }
end

describe("adapter.resourceReads", function()
  it("detects a worn soulbound lantern, augmented or not, rescanning only when worn gear changes", function()
    wearing("Augmented Soulbound lantern")
    adapter.inventoryChanged({ inv = { id = 94 } })
    assert.is_true(adapter.resourceReads({}).lantern)
    wearing("Dragon defender")
    adapter.inventoryChanged({ inv = { id = 93 } })
    assert.is_true(adapter.resourceReads({}).lantern)
    adapter.inventoryChanged({ inv = { id = 94 } })
    assert.is_false(adapter.resourceReads({}).lantern)
  end)
end)

describe("adapter.ammo", function()
  -- The worn inventory holding ammoSlot's item in slot 14, items named by names, and QUIVER_ACTIVE_AMMO at quiver.
  local function gear(quiver, ammoSlot, names)
    local reads = { slots = 0 }
    _G.var = { VarPlayer = { QUIVER_ACTIVE_AMMO = { value = quiver } } }
    _G.Inventory = {
      Find = function()
        return {
          GetSlot = function(_, index)
            reads.slots = reads.slots + 1
            return index == 14 and { obj = { id = ammoSlot } } or nil
          end,
        }
      end,
    }
    _G.config = {
      Obj = {
        FromID = function(item)
          return { name = names[item] }
        end,
      },
    }
    adapter.gearChanged()
    return reads
  end

  it("reads the quiver's active ammo, else the ammo slot's, once until the gear or ammo changes", function()
    local names = { [53055] = "Ful arrows", [53060] = "Wen arrows", [33717] = "Pernix's quiver" }
    local reads = gear(53055, 33717, names)
    assert.are.same({ item = 53055, name = "Ful arrows" }, adapter.ammo())
    assert.are.equal(0, reads.slots)
    gear(-1, 53060, names)
    assert.are.same({ item = 53060, name = "Wen arrows" }, adapter.ammo())
    gear(-1, 33717, names)
    assert.is_nil(adapter.ammo())
    gear(-1, -1, names)
    assert.is_nil(adapter.ammo())
    local counted = gear(-1, 53060, names)
    adapter.ammo()
    adapter.ammo()
    assert.are.equal(1, counted.slots)
    adapter.ammoChanged()
    adapter.ammo()
    assert.are.equal(2, counted.slots)
    adapter.inventoryChanged({ inv = { id = 94 } })
    adapter.ammo()
    assert.are.equal(3, counted.slots)
  end)
end)

-- Targets NPCTARGET and loads 1490 with the given static components, recording each static ID read.
local function targetPanel(target, statics)
  _G.var = { VarPlayer = { NPCTARGET = { value = target } }, VarClient = {} }
  local reads = {}
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID)
        if interfaceID == 1490 then
          reads[staticID] = true
          return statics[staticID]
        end
      end,
    },
  }
  return reads
end

describe("adapter.targetReads", function()
  local INCOMPLETE = { sprites = {}, known = {}, complete = false }

  it("lists only the debuff slots the panel shows, since expired slots keep their icon while invisible", function()
    targetPanel(25126, {
      [38] = { spriteID = 30097, visibleGlobal = true },
      [41] = { spriteID = 30212, visibleGlobal = false },
      [44] = { spriteID = 30098, visibleGlobal = true },
      [47] = { spriteID = -1, visibleGlobal = false },
    })
    assert.are.same({ 30097, 30098 }, adapter.targetReads(INCOMPLETE).debuffs)
  end)

  it("takes a target it cannot read, as before login, for no target", function()
    _G.var = { VarPlayer = {} }
    assert.are.same({ target = -1 }, adapter.targetReads(INCOMPLETE))
  end)

  it("reads a slot that shows an item, as Abyssal Parasite's does, as minus the item id", function()
    targetPanel(25126, {
      [38] = { spriteID = -1, associatedObjectID = 52931, visibleGlobal = true },
      [41] = { spriteID = -1, associatedObjectID = -1, visibleGlobal = true },
    })
    assert.are.same({ -52931 }, adapter.targetReads(INCOMPLETE).debuffs)
  end)

  it("takes a known debuff from its bit, and only unknown ones from the panel's slots", function()
    targetPanel(25126, {
      [38] = { spriteID = 33146, visibleGlobal = true },
      [41] = { spriteID = 30097, visibleGlobal = true },
    })
    local effects = { sprites = { 30098 }, known = { [30098] = true, [33146] = true }, complete = false }
    assert.are.same({ 30098, 30097 }, adapter.targetReads(effects).debuffs)
    assert.are.same({ 30098 }, effects.sprites)
  end)

  it("takes debuffs from complete target effects without reading the panel's debuff slots", function()
    local reads = targetPanel(25127, { [38] = { spriteID = 30097, visibleGlobal = true } })
    local effects = { sprites = { 30098, 30100 }, complete = true }
    assert.are.same({ 30098, 30100 }, adapter.targetReads(effects).debuffs)
    for staticID = 38, 71 do
      assert.is_nil(reads[staticID])
    end
  end)

  it("names the target from the game's panel, as the client can find another NPC by NPCTARGET", function()
    _G.NPCList = {
      ByUID = function()
        return { { displayName = "Imp" } }
      end,
    }
    targetPanel(25129, { [21] = { content = "Spiritual warrior" } })
    assert.are.equal("Spiritual warrior", adapter.targetReads(INCOMPLETE).name)
    targetPanel(25129, {})
    assert.is_nil(adapter.targetReads(INCOMPLETE).name)
    _G.NPCList = nil
  end)

  it("takes the most lifepoints from the boss bar only for the boss it names", function()
    local function bossMax(barName, name)
      targetPanel(25129, { [21] = { content = name } })
      _G.var.VarClient = { ACTIVITY_PROGRESS_BAR_ACTIVE_NAME = { value = barName } }
      _G.var.VarPlayer.ACTIVITY_PROGRESS_BAR_ACTIVE_MAX_PROGRESS = { value = 75000 }
      return adapter.targetReads(INCOMPLETE).bossMax
    end
    assert.are.equal(75000, bossMax("Kree'arra", "Kree'arra"))
    assert.is_nil(bossMax("Kree'arra", "Wingman Skree"))
    assert.is_nil(bossMax("", nil))
  end)
end)

describe("adapter.targetDocked", function()
  it("reads the game's own setting, and nothing before login", function()
    _G.var = { VarPlayer = { TOPLEVEL_V2_UNDOCK_TARGET_INFO = { value = 0 } } }
    assert.is_true(adapter.targetDocked())
    _G.var.VarPlayer.TOPLEVEL_V2_UNDOCK_TARGET_INFO.value = 1
    assert.is_false(adapter.targetDocked())
    _G.var = { VarPlayer = {} }
    assert.is_nil(adapter.targetDocked())
  end)
end)

describe("adapter.openMenu", function()
  it("gives the component whose button opened the game's menu, only while it is open", function()
    local menu = { visibleGlobal = true, xyGlobal = { x = 40, y = 60 }, width = 200, height = 120 }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          return interfaceID == 1477 and staticID == 938 and menu or nil
        end,
      },
    }
    local layer = { value = 1461 << 16 | 7 }
    _G.var = { VarPlayer = { DYNAMIC_DROPDOWN_SELECTED_LAYER = layer } }
    assert.are.same({ 1461, 7 }, { adapter.openMenu() })
    layer.value = { interfaceID = 1452, staticID = 9 }
    assert.are.same({ 1452, 9 }, { adapter.openMenu() })
    menu.visibleGlobal = false
    assert.is_nil(adapter.openMenu())
  end)
end)

describe("adapter.windowsUnlocked", function()
  it("tells windows the player can move from locked ones, as the game does, and says no before login", function()
    local player, client = {}, {}
    _G.var = { VarPlayer = player, VarClient = client }
    assert.is_false(adapter.windowsUnlocked())
    player.TOPLEVEL_V2_CUSTOMIZATION_LOCK = { value = 1 }
    client.TOPLEVEL_V2_EDIT_MODE = { value = false }
    assert.is_false(adapter.windowsUnlocked())
    client.TOPLEVEL_V2_EDIT_MODE.value = true
    assert.is_true(adapter.windowsUnlocked())
    client.TOPLEVEL_V2_EDIT_MODE.value = false
    assert.is_false(adapter.windowsUnlocked())
    player.TOPLEVEL_V2_CUSTOMIZATION_LOCK.value = 0
    assert.is_true(adapter.windowsUnlocked())
    player.TOPLEVEL_V2_LEGACY_INTERFACE = { value = 1 }
    client.TOPLEVEL_V2_EDIT_MODE.value = true
    assert.is_false(adapter.windowsUnlocked())
  end)
end)

describe("adapter.spriteName", function()
  it("names a sprite by id, and reads nil when the client has no name or raises", function()
    _G.id = {
      Sprite = {
        FromID = function(sprite)
          if sprite == 30212 then
            return "DEBUFF_ICON_NECROMANCY_HAUNTED"
          end
          if sprite == -2 then
            error("bad id")
          end
        end,
      },
    }
    assert.are.equal("DEBUFF_ICON_NECROMANCY_HAUNTED", adapter.spriteName(30212))
    assert.is_nil(adapter.spriteName(30098))
    assert.is_nil(adapter.spriteName(-2))
  end)
end)

describe("adapter.buffReads", function()
  it("reads every shown icon with its label, however many slots the game leaves empty before it", function()
    -- { sprite, label, label visibleGlobal } per 284 slot from :19. Visibility comes from the label, since RuneUI
    -- hides the icons themselves.
    local slots = {
      [19] = { 30093, "6m", true },
      [20] = { -1, "5m", true },
      [21] = { 18857, "", false },
      [22] = { 14766, "20<br>(5)", true },
      [27] = { 27432, "9", true },
      -- Past more empty slots than the game has been seen to leave.
      [45] = { 31925, "14", true },
    }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, _, dynamicID)
          local slot = interfaceID == 284 and slots[staticID]
          if not slot then
            return nil
          end
          if dynamicID == 0 then
            return { spriteID = slot[1], visibleGlobal = false }
          end
          return { content = slot[2], visibleGlobal = slot[3] }
        end,
      },
    }
    assert.are.same({
      buffs = {
        { sprite = 30093, label = "6m", slot = 19 },
        { sprite = 14766, label = "20<br>(5)", slot = 22 },
        { sprite = 27432, label = "9", slot = 27 },
        { sprite = 31925, label = "14", slot = 45 },
      },
      debuffs = {},
    }, adapter.buffReads())
  end)
end)

-- Action bars as the client builds them: { [interfaceID] = { [staticID] = component } }, counting label reads.
local function loadBars(bars)
  local stub = { labelReads = 0 }
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID)
        local c = bars[interfaceID] and bars[interfaceID][staticID]
        if c ~= nil and c.content ~= nil then
          stub.labelReads = stub.labelReads + 1
        end
        return c
      end,
    },
  }
  return stub
end

describe("adapter.readItem", function()
  it("names an item that can be worn, or bought on the Grand Exchange, and reads nil for any other", function()
    local items = {
      [51813] = { name = "Scripture of Jas", interfaceOpNames = { "Drop" } },
      [51814] = { name = "Scripture of Jas", interfaceOpNames = { "Check charge", "Wear", "Destroy" } },
      [4151] = { name = "Abyssal whip", interfaceOpNames = { "Wield" } },
      [2434] = { name = "Prayer potion (4)", interfaceOpNames = { "Drink" }, isStockmarket = true },
    }
    _G.config = {
      Obj = {
        FromID = function(objID)
          return items[objID] or error("no item")
        end,
      },
    }
    assert.are.same({ "Prayer potion (4)", false }, { adapter.readItem(2434) })
    assert.is_nil(adapter.readItem(51813))
    assert.are.same({ "Scripture of Jas", true }, { adapter.readItem(51814) })
    assert.are.same({ "Abyssal whip", true }, { adapter.readItem(4151) })
    assert.is_nil(adapter.readItem(1))
  end)
end)

describe("adapter.barSlots", function()
  it("reads each slot's keybind, and that its ability can't be cast while the client dims its icon", function()
    -- Main bar 1430: slot 0 Concentrated Blast on Q, slot 1 Wild Magic dimmed with no keybind.
    loadBars({
      [1430] = {
        [66] = { spriteID = 13309, rgb = 0xffffff },
        [73] = { content = "Q" },
        [79] = { spriteID = 14385, rgb = 0x333333 },
        [86] = { content = "" },
      },
    })
    assert.are.same({
      [13309] = { keybind = "Q", usable = true, main = 1 },
      [14385] = { usable = false, main = 2 },
    }, adapter.barSlots())
  end)

  it("keeps the keybind of an ability on two bars from the bar that has one", function()
    -- Concentrated Blast on the main bar's slot 0 with Q, and on action bar 5's slot 0 with no keybind.
    loadBars({
      [1430] = { [66] = { spriteID = 13309, rgb = 0xffffff }, [73] = { content = "Q" } },
      [1673] = { [16] = { spriteID = 13309, rgb = 0xffffff }, [23] = { content = "" } },
    })
    assert.are.equal("Q", adapter.barSlots()[13309].keybind)
  end)

  it("keeps an ability's first slot on the main bar, also when another bar has its keybind, and nil off it", function()
    -- Concentrated Blast on the main bar's slots 0 and 1 with no keybind and on action bar 5's slot 0 with Q, whose
    -- slot 1 has Wild Magic.
    loadBars({
      [1430] = {
        [66] = { spriteID = 13309, rgb = 0xffffff },
        [73] = { content = "" },
        [79] = { spriteID = 13309, rgb = 0xffffff },
      },
      [1673] = {
        [16] = { spriteID = 13309, rgb = 0xffffff },
        [23] = { content = "Q" },
        [29] = { spriteID = 14385, rgb = 0xffffff },
      },
    })
    local slots = adapter.barSlots()
    assert.are.same({ keybind = "Q", usable = true, main = 1 }, slots[13309])
    assert.is_nil(slots[14385].main)
  end)

  it("reads a slot's keybind label again only when its icon changes, or every 8 ticks", function()
    local bars = { [1430] = { [66] = { spriteID = 13309, rgb = 0xffffff }, [73] = { content = "Q" } } }
    local stub = loadBars(bars)
    adapter.barSlots()
    stub.labelReads = 0
    bars[1430][73].content = "W"
    assert.are.equal("Q", adapter.barSlots()[13309].keybind)
    assert.are.equal(0, stub.labelReads)
    bars[1430][66].spriteID = 14236
    assert.are.equal("W", adapter.barSlots()[14236].keybind)
    bars[1430][73].content = "E"
    for _ = 1, 8 do
      adapter.barSlots()
    end
    assert.are.equal("E", adapter.barSlots()[14236].keybind)
    assert.are.equal(2, stub.labelReads)
  end)

  it("reads a slot holding an item as minus its item id", function()
    -- Main bar 1430: slots 0 and 1 hold a vulnerability bomb and a shark.
    loadBars({
      [1430] = {
        [66] = { spriteID = 14520, associatedObjectID = 48951, rgb = 0xffffff },
        [73] = { content = "V" },
        [79] = { spriteID = 14520, associatedObjectID = 385, rgb = 0xffffff },
      },
    })
    assert.are.same({
      [-48951] = { keybind = "V", usable = true, main = 1 },
      [-385] = { usable = true, main = 2 },
    }, adapter.barSlots())
    assert.are.equal(-385, adapter.slotSprite(1003, 2))
  end)

  -- The client with the names of items, by id.
  local function nameItems(items)
    _G.config = {
      Obj = {
        FromID = function(objID)
          return { name = items[objID] }
        end,
      },
    }
  end

  it("finds an item by its name without its doses, in the first slot of it with a keybind", function()
    nameItems({ [139] = "Prayer potion (3)", [2434] = "Prayer potion (4)", [21512] = "Vecna skull" })
    -- Main bar 1430: slots 0 to 2 hold a prayer potion of three doses, one of four on Q and an item on W.
    loadBars({
      [1430] = {
        [66] = { spriteID = 14520, associatedObjectID = 139, rgb = 0xffffff },
        [79] = { spriteID = 14520, associatedObjectID = 2434, rgb = 0xffffff },
        [86] = { content = "Q" },
        [92] = { spriteID = 14520, associatedObjectID = 21512, rgb = 0xffffff },
        [99] = { content = "W" },
      },
    })
    local slots = adapter.barSlots()
    assert.are.same({ -2434, -21512 }, { slots.ITEM_PRAYER_POTION, slots.ITEM_VECNA_SKULL })
    assert.are.equal("Q", slots[-2434].keybind)
  end)

  it("lists what each of the five bars holds in slot order, without its empty slots", function()
    nameItems({ [2436] = "Super attack (4)" })
    -- Main bar 1430: slot 0 Concentrated Blast on Q, slot 1 empty, slot 2 a potion, slot 3 an item slot with none.
    -- Action bar 2: slot 0 Wild Magic.
    loadBars({
      [1430] = {
        [66] = { spriteID = 13309, rgb = 0xffffff },
        [73] = { content = "Q" },
        [79] = { spriteID = -1 },
        [92] = { spriteID = 14520, associatedObjectID = 2436, rgb = 0xffffff },
        [105] = { spriteID = 14520, associatedObjectID = -1, rgb = 0xffffff },
      },
      [1670] = { [21] = { spriteID = 14385, rgb = 0xffffff } },
    })
    local listed = {}
    for i, bar in ipairs(adapter.actionBars()) do
      listed[i] = {}
      for j, slot in ipairs(bar) do
        listed[i][j] = { slot.icon, slot.keybind or "", slot.item and slot.item.key }
      end
    end
    assert.are.same({ { { 13309, "Q" }, { -2436, "", "ITEM_SUPER_ATTACK" } }, { { 14385, "" } }, {}, {}, {} }, listed)
  end)

  it("names the icon in the queued bar and slot from the last read, without reading the client", function()
    -- Main bar 1430: slot 0 Concentrated Blast, slot 1 Wild Magic.
    loadBars({
      [1430] = { [66] = { spriteID = 13309, rgb = 0xffffff }, [79] = { spriteID = 14385, rgb = 0xffffff } },
    })
    adapter.barSlots()
    _G.ui = nil
    assert.are.same({ 13309, 14385 }, { adapter.slotSprite(1003, 1), adapter.slotSprite(1003, 2) })
    assert.is_nil(adapter.slotSprite(1003, 3))
    assert.is_nil(adapter.slotSprite(nil, nil))
    assert.is_nil(adapter.slotSprite(1, 1))
  end)

  it("names the icon queued from any of the five bars", function()
    local first = { [1430] = 66, [1670] = 21, [1671] = 19, [1672] = 16, [1673] = 16 }
    local bars = {}
    for bar, icon in pairs(first) do
      bars[bar] = { [icon + 7 * 13] = { spriteID = bar, rgb = 0xffffff } }
    end
    loadBars(bars)
    adapter.barSlots()
    local queued = {}
    for i, bar in ipairs({ 1003, 1032, 1033, 1034, 1035 }) do
      queued[i] = adapter.slotSprite(bar, 8)
    end
    assert.are.same({ 1430, 1670, 1671, 1672, 1673 }, queued)
  end)
end)

describe("adapter.spell", function()
  -- The client with the selected spell's var at number, its set var at set and Ice Barrage cast last. The game's list
  -- of magic holds Fire Surge at 214 and an ability at 166.
  local function magic(set, number)
    local params = { COMBATV2_ABILITY_NAME = 1, COMBATV2_ABILITY_ICON = 2 }
    local function struct(structID, configName, name, icon)
      return {
        id = structID,
        configName = configName,
        HasParam = function()
          return true
        end,
        GetParamValue = function(_, p)
          return p == 1 and name or icon
        end,
      }
    end
    local surge = struct(7, "MAGIC_FIRE_SURGE", "Fire Surge", 21)
    local barrage = struct(8, "MAGIC_ICE_BARRAGE", "Ice Barrage", 22)
    local blast = struct(9, "COMBATV2_ABILITY_MAGIC_CONCENTRATED_BLAST", "Concentrated Blast", 23)
    _G.var = {
      VarPlayer = {
        AUTOCAST_SET = { value = set },
        AUTOCAST_SPELL = { value = number },
        COMBATV2_LAST_MAGIC_SPELL = { value = barrage },
      },
    }
    _G.config = {
      Param = params,
      Enum = {
        COMBATV2_ABILITIES_MAGIC = {
          GetOutputValue = function(_, key)
            return ({ [214] = surge, [166] = blast })[key]
          end,
        },
      },
      Struct = {
        FromID = function(structID)
          return ({ [7] = surge, [8] = barrage, [9] = blast })[structID]
        end,
      },
    }
    adapter.ammoChanged()
    return adapter.spell()
  end

  it("reads the selected spell, and the last one cast with none selected or one that does not read", function()
    assert.are.same({ icon = 21, name = "Fire Surge" }, magic(1, 214))
    local last = { icon = 22, name = "Ice Barrage" }
    assert.are.same({ last, last, last, last }, { magic(0, 214), magic(1, 999), magic(1, 166), magic(nil, nil) })
  end)
end)

describe("adapter.iconStruct", function()
  it("reads combat and spell structs with an icon and a name, and skips other structs", function()
    local params = {
      COMBATV2_ABILITY_ICON = { id = 1 },
      COMBATV2_ABILITY_NAME = { id = 2 },
      COMBATV2_ABILITY_INFO = { id = 3 },
      COMBATV2_ABILITY_CHANNEL_IS_CAST = { id = 4 },
    }
    local function struct(configName, values)
      return {
        configName = configName,
        HasParam = function(_, p)
          return values[p.id] ~= nil
        end,
        GetParamValue = function(_, p)
          return values[p.id]
        end,
      }
    end
    local structs = {
      [1] = struct("MAGIC_VULNERABILITY", { 14395, "Vulnerability<nbsp>Bolt" }),
      [2] = struct("COMBATV2_STUNNED_DUMMY_ABILITY", { 26103, "Stunned" }),
      [3] = struct("QUEST_REWARD", { 99, "Lamp" }),
      [4] = struct("COMBATV2_ABILITY_RANGED_SNIPE", { 14700, "Snipe", nil, true }),
    }
    _G.config = {
      Param = params,
      Struct = {
        FromID = function(structID)
          return structs[structID]
        end,
      },
    }
    assert.are.same(
      { configName = "MAGIC_VULNERABILITY", icon = 14395, name = "Vulnerability Bolt", isCast = false },
      adapter.iconStruct(1)
    )
    assert.is_true(adapter.iconStruct(4).isCast)
    assert.are.equal("Stunned", adapter.iconStruct(2).name)
    assert.is_nil(adapter.iconStruct(3))
  end)
end)

describe("adapter.buffReads", function()
  it("reads a buff slot that shows an item, such as an overload, as minus the item id", function()
    local slots = {
      [19] = { icon = { spriteID = 30099 }, label = { content = "" } },
      [20] = { icon = { spriteID = -1, associatedObjectID = 49039 }, label = { content = "5m" } },
    }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, _, dynamicID)
          local slot = interfaceID == 284 and slots[staticID]
          if slot then
            return dynamicID == 0 and slot.icon or slot.label
          end
        end,
      },
    }
    assert.are.same(
      { { sprite = 30099, slot = 19 }, { sprite = -49039, label = "5m", slot = 20 } },
      adapter.buffReads().buffs
    )
  end)
end)

describe("adapter.slotEffect", function()
  it("reads the struct of the effect a buff bar slot shows, or nil where the client gives none", function()
    local effects = { [284] = { [20] = 35991 }, [291] = { [4] = 50 } }
    _G.config = {
      Param = { COMBATV2_BUFF_STRUCT = { id = 8106 } },
      Struct = {
        FromID = function(structID)
          return structID == 35991 and { configName = "COMBATV2_ARCH_EXCAVATION_FOCUS_DUMMY_ABILITY" } or nil
        end,
      },
    }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          local effect = effects[interfaceID][staticID]
          return {
            paramsConfig = effect and {
              Get = function(_, paramID)
                return paramID == 8106 and effect or nil
              end,
            },
          }
        end,
      },
    }
    assert.are.equal("COMBATV2_ARCH_EXCAVATION_FOCUS_DUMMY_ABILITY", adapter.slotEffect("buffs", 20))
    assert.is_nil(adapter.slotEffect("buffs", 21))
    assert.is_nil(adapter.slotEffect("debuffs", 4))
  end)

  it("says whether the label holds a count and no time", function()
    local count, time = { id = 8110 }, { id = 8112 }
    local set = { PORTER = { count }, POTION = { time }, FOCUS = {}, BLOODLUST = { count, time } }
    local names = { "PORTER", "POTION", "FOCUS", "BLOODLUST" }
    _G.config = {
      Param = {
        COMBATV2_BUFF_STRUCT = { id = 8106 },
        COMBATV2_BUFF_USES_STACKS = count,
        COMBATV2_BUFF_USES_ABILITY_END = time,
      },
      Struct = {
        FromID = function(structID)
          local params = set[names[structID]]
          return {
            configName = names[structID],
            HasParam = function(_, param)
              return param == params[1] or param == params[2]
            end,
            GetParamValue = function()
              return true
            end,
          }
        end,
      },
    }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, _, staticID)
          return {
            paramsConfig = {
              Get = function()
                return staticID
              end,
            },
          }
        end,
      },
    }
    local holds = {}
    for slot, name in ipairs(names) do
      local struct, isCount = adapter.slotEffect("buffs", slot)
      holds[struct] = isCount
      assert.are.equal(name, struct)
    end
    assert.are.same({ PORTER = true, POTION = false, FOCUS = false, BLOODLUST = false }, holds)
  end)
end)

describe("adapter.structInfo", function()
  it("reads a struct's description, or nil when it has none", function()
    local info = { id = 3 }
    local function struct(text)
      return {
        HasParam = function(_, p)
          return p == info and text ~= nil
        end,
        GetParamValue = function()
          return text
        end,
      }
    end
    local structs = { BLOATED = struct("Swollen."), PLAIN = struct(nil) }
    _G.config = { Param = { COMBATV2_ABILITY_INFO = info }, Struct = structs }
    assert.are.same(
      { "Swollen.", nil, nil },
      { adapter.structInfo("BLOATED"), adapter.structInfo("PLAIN"), adapter.structInfo("MISSING") }
    )
  end)

  it("falls back to the text after the dash in a struct's name when it has no description", function()
    local info = { id = 3 }
    local name = { id = 4 }
    local params = { [name] = "Drenched - Each stack slows you." }
    local struct = {
      HasParam = function(_, p)
        return params[p] ~= nil
      end,
      GetParamValue = function(_, p)
        return params[p] or error("no such param")
      end,
    }
    _G.config = {
      Param = { COMBATV2_ABILITY_INFO = info, COMBATV2_ABILITY_NAME = name },
      Struct = { DRENCHED = struct },
    }
    assert.are.equal("Each stack slows you.", adapter.structInfo("DRENCHED"))
    params[name] = "Stunned"
    assert.is_nil(adapter.structInfo("DRENCHED"))
    assert.are.equal("Stunned", adapter.structName("DRENCHED"))
    params[name] = nil
    assert.is_nil(adapter.structName("DRENCHED"))
    assert.is_nil(adapter.structName("MISSING"))
  end)
end)

describe("adapter.abilityInfo", function()
  it("reads an ability's description by its key, or nil when its struct is missing", function()
    local info = { id = 3 }
    local struct = {
      HasParam = function(_, p)
        return p == info
      end,
      GetParamValue = function()
        return "Inflict searing pain on the target."
      end,
    }
    _G.config = {
      Param = { COMBATV2_ABILITY_INFO = info },
      Struct = setmetatable({ COMBATV2_ABILITY_MAGIC_FINGER_OF_DEATH = struct }, {
        __index = function(_, structName)
          error("no struct " .. structName)
        end,
      }),
    }
    assert.are.equal("Inflict searing pain on the target.", adapter.abilityInfo("MAGIC_FINGER_OF_DEATH"))
    assert.is_nil(adapter.abilityInfo("MAGIC_DRAGON_BREATH"))
  end)
end)

describe("adapter.abilityKind", function()
  it("reads an ability's kind once, and nil for one revolution skips, one with no kind and a missing struct", function()
    local kind, skipped, reads = { id = 1 }, { id = 2 }, 0
    -- The struct of an ability with params, by param.
    local function struct(params)
      return {
        HasParam = function(_, p)
          return params[p] ~= nil
        end,
        GetParamValue = function(_, p)
          reads = reads + 1
          return params[p]
        end,
      }
    end
    _G.config = {
      Param = { COMBATV2_ABILITY_ADRENALINE_TYPE = kind, COMBATV2_SHOULD_REVOLUTION_IGNORE = skipped },
      Struct = {
        COMBATV2_ABILITY_MAGIC_WRACK = struct({ [kind] = 1 }),
        COMBATV2_ABILITY_MAGIC_SURGE = struct({ [kind] = 1, [skipped] = true }),
        MAGIC_SPELL = struct({}),
      },
    }
    assert.are.equal(1, adapter.abilityKind("MAGIC_WRACK"))
    local before = reads
    assert.are.equal(1, adapter.abilityKind("MAGIC_WRACK"))
    assert.are.equal(before, reads)
    assert.is_nil(adapter.abilityKind("MAGIC_SURGE"))
    assert.is_nil(adapter.abilityKind("MAGIC_SPELL"))
    assert.is_nil(adapter.abilityKind("MAGIC_GONE"))
  end)
end)

describe("adapter.offGlobal", function()
  it("says which abilities and spells the game marks as off the global cooldown, reading each once", function()
    local ignores, instant, reads = {}, {}, 0
    local function struct(on)
      return {
        HasParam = function(_, param)
          reads = reads + 1
          return param == on
        end,
        GetParamValue = function()
          return true
        end,
      }
    end
    _G.config = {
      Param = { COMBATV2_IGNORE_GCD_NO_ADRENALINE = ignores, COMBATV2_ABILITY_COOLDOWN_ZERO = instant },
      Struct = {
        COMBATV2_ABILITY_ATTACK_DIVE = struct(ignores),
        COMBATV2_ABILITY_ATTACK_BARGE = struct(nil),
        MAGIC_VENGEANCE = struct(instant),
      },
    }
    local function read()
      local out = {}
      for i, key in ipairs({ "ATTACK_DIVE", "MAGIC_VENGEANCE", "ATTACK_BARGE", "ATTACK_GONE" }) do
        out[i] = adapter.offGlobal(key)
      end
      return out
    end
    assert.are.same({ true, true, false, false }, read())
    local before = reads
    read()
    assert.are.equal(before, reads)
  end)
end)

describe("adapter.quest", function()
  it("reads whether a quest is finished and the base var of its progress, or nil when the client lacks it", function()
    local own = { configName = "OPN_VAR" }
    local varbit = { configName = "WORLD_WAKES_STAGE", baseVar = { configName = "WORLD_WAKES_VAR" } }
    _G.config = {
      Quest = {
        WORLD_WAKES = {
          name = "The World Wakes",
          hasFinishedQuest = false,
          masterQuestVars = { { varPlayer = varbit } },
        },
        ONE_PIERCING_NOTE = { hasFinishedQuest = true, masterQuestVars = { { varPlayer = own } } },
        BARE = { hasFinishedQuest = true, masterQuestVars = {} },
      },
    }
    assert.are.same(
      { finished = false, base = "WORLD_WAKES_VAR", name = "The World Wakes" },
      adapter.quest("WORLD_WAKES")
    )
    assert.are.same({ finished = true, base = "OPN_VAR" }, adapter.quest("ONE_PIERCING_NOTE"))
    assert.are.same({ finished = true }, adapter.quest("BARE"))
    assert.is_nil(adapter.quest("GONE"))
  end)
end)

describe("adapter.itemName", function()
  it("names an item by id, and gives nil for one the game has no name for", function()
    local items = { [49039] = { name = "Elder overload salve (6)" }, [2] = { name = "null" }, [3] = { name = "" } }
    _G.config = {
      Obj = {
        FromID = function(objID)
          return items[objID]
        end,
      },
    }
    assert.are.equal("Elder overload salve (6)", adapter.itemName(49039))
    for _, unnamed in ipairs({ 1, 2, 3 }) do
      assert.is_nil(adapter.itemName(unnamed))
    end
  end)
end)

describe("adapter.groupReads", function()
  -- Interface 1519 with its member list :3 holding the title :0 and each member's row of 23 dynamic children.
  local function groupWindow(shown, title, members)
    local children = { [0] = { content = title } }
    -- The row of a member who is away ends in what it says of them, where another's lifepoints bar starts.
    local first = 0
    for _, member in ipairs(members) do
      children[first + 1] = { content = member.name }
      children[first + 15] = { spriteID = member.rank }
      children[first + 16] = member.status and { content = member.status } or { spriteID = 18368 }
      if member.status == nil then
        children[first + 23] = { content = member.lifepoints }
      end
      first = first + (member.status and 16 or 23)
    end
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, _, dynamicID)
          if interfaceID ~= 1519 or staticID ~= 3 then
            return nil
          end
          if dynamicID == nil then
            return { visibleGlobal = shown }
          end
          return children[dynamicID]
        end,
      },
    }
  end

  it("reads the title and each member's row in order, stopping at the first row with no name", function()
    groupWindow(true, "Oakhelm's group", {
      { name = "Oakhelm", rank = 25847, lifepoints = "9400/15695" },
      { name = "Mirelle", rank = -1, lifepoints = "0/12000" },
    })
    assert.are.same({
      open = true,
      title = "Oakhelm's group",
      rows = {
        { name = "Oakhelm", rank = 25847, lifepoints = "9400/15695", first = 0, last = 23 },
        { name = "Mirelle", lifepoints = "0/12000", first = 23, last = 46 },
      },
    }, adapter.groupReads())
  end)

  it("reads what the row of a member who is away says of them, and every member after that shorter row", function()
    groupWindow(true, "Oakhelm's group", {
      { name = "Brunt", status = "Offline. Last world: 205" },
      { name = "Oakhelm", rank = 25847, lifepoints = "9400/15695" },
      { name = "Mirelle", status = "Offline. Last world: 84" },
      { name = "Ysolde", lifepoints = "0/12000" },
    })
    assert.are.same({
      { name = "Brunt", status = "Offline. Last world: 205", first = 0, last = 16 },
      { name = "Oakhelm", rank = 25847, lifepoints = "9400/15695", first = 16, last = 39 },
      { name = "Mirelle", status = "Offline. Last world: 84", first = 39, last = 55 },
      { name = "Ysolde", lifepoints = "0/12000", first = 55, last = 78 },
    }, adapter.groupReads().rows)
  end)

  it("reads an open window with no members as an empty list", function()
    groupWindow(true, nil, {})
    assert.are.same({ open = true, rows = {} }, adapter.groupReads())
  end)

  it("reads a closed or unloaded window as not open, leaving its stale rows unread", function()
    groupWindow(false, "Oakhelm's group", { { name = "Oakhelm", rank = 25847, lifepoints = "9400/15695" } })
    assert.are.same({ open = false }, adapter.groupReads())
    _G.ui = {
      Interfaces = {
        GetComponent = function() end,
      },
    }
    assert.are.same({ open = false }, adapter.groupReads())
  end)
end)

-- A shown component at screen x, y sized w by h, with other fields.
local function at(x, y, w, h, fields)
  local c = { visibleGlobal = true, xyGlobal = { x = x, y = y }, width = w, height = h }
  for k, v in pairs(fields or {}) do
    c[k] = v
  end
  return c
end

-- The group window in the window frame whose content static is content: its base, set status and hidden invite
-- buttons, selected group tab, size label and Ready button, each shown or not, with tabs windows tabbed into
-- that frame, 1 when nil, or a tab strip that cannot be walked when false.
local function groupWindow(content, shown, tabs)
  local frame = { interfaceID = 1477, staticID = content }
  local tabStrip = tabs == false and {}
    or {
      IterateDynamicComponents = function(_, fn)
        for i = 1, tabs or 1 do
          fn({ spriteID = i == 1 and 18029 or 18030 })
          fn({ spriteID = 10999 })
        end
      end,
    }
  local statics = {
    [11] = at(104, 220, 257, 231, { parentStatic = { interfaceID = 1519, staticID = 9, parentStatic = frame } }),
    [20] = at(107, 223, 24, 24, { parent = { interfaceID = 1519, staticID = 18 } }),
    [57] = { spriteID = 25853 },
    [19] = { visibleGlobal = false, xyGlobal = { x = 134, y = 223 }, width = 24, height = 24 },
    [51] = { spriteID = 25851 },
    [23] = at(240, 223, 24, 24, { parent = { interfaceID = 1519, staticID = 18 } }),
    [35] = { spriteID = 25858 },
    [31] = at(322, 227, 17, 17, { spriteID = 6028, parent = { interfaceID = 1519, staticID = 9 } }),
    [29] = at(295, 223, 26, 24, { content = "2/50" }),
    [6] = at(114, 453, 237, 27, { parent = { interfaceID = 1519, staticID = 0 } }),
    [44] = { content = "Ready" },
  }
  if not shown then
    for _, c in pairs(statics) do
      c.visibleGlobal = false
    end
  end
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID)
        if interfaceID == 1477 and staticID == 531 then
          return tabStrip
        end
        return interfaceID == 1519 and statics[staticID] or nil
      end,
    },
  }
end

describe("adapter.groupButtons", function()
  it("lists each shown button and the group size, Leave Group marked, with no list tab or Ready button", function()
    groupWindow(525, true)
    assert.are.same({
      { static = 20, sprite = 25853 },
      { static = 23, sprite = 25858, leave = true },
      { text = "2/50" },
    }, adapter.groupButtons())
    groupWindow(525, false)
    assert.are.same({}, adapter.groupButtons())
  end)

  it("says whether the window has its window frame alone or shares it with other windows' tabs", function()
    groupWindow(525, true)
    assert.are.equal("alone", adapter.groupFrame())
    groupWindow(525, true, 3)
    assert.are.equal("shared", adapter.groupFrame())
    groupWindow(493, true)
    assert.is_nil(adapter.groupFrame())
    groupWindow(525, true, false)
    assert.is_nil(adapter.groupFrame())
  end)
end)

describe("adapter.groupRowBoxes", function()
  -- A group window whose list area spans y 100 to 200, with a member row at each of tops: its portrait at x 40
  -- and its click area from x 10, 247 wide and 38 tall. The first row is an away member's, 16 parts long. Returns the
  -- rows as groupReads gives them.
  local function rows(tops)
    local parts, read = { ["5"] = at(10, 100, 247, 100) }, {}
    for i, top in ipairs(tops) do
      read[i] = { first = i == 1 and 0 or 16 + (i - 2) * 23 }
      parts["3:" .. (read[i].first + 13)] = at(40, top + 5, 28, 28)
      parts["1:" .. (i - 1)] = at(10, top, 247, 38)
    end
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, _, dynamicID)
          return interfaceID == 1519 and parts[staticID .. (dynamicID and ":" .. dynamicID or "")] or nil
        end,
      },
    }
    return read
  end

  it("boxes each row from its portrait's right edge to its click area's, inside the row's height", function()
    local listed = rows({ 105, 145 })
    assert.are.same({
      { x = 70, y = 107, w = 185, h = 34 },
      { x = 70, y = 147, w = 185, h = 34 },
    }, adapter.groupRowBoxes(listed))
  end)

  it("gives false for a row outside the list's visible area or one that does not read", function()
    local listed = rows({ 105, 180 })
    listed[3] = { first = 39 }
    local boxes = adapter.groupRowBoxes(listed)
    assert.are.same({ x = 70, y = 107, w = 185, h = 34 }, boxes[1])
    assert.are.same({ false, false }, { boxes[2], boxes[3] })
  end)
end)

-- Holds no entity, as at load.
local function none()
  return false
end

describe("adapter.nearbyPlayers", function()
  it("lists every player in view with its name and uid, and gives a player entity event's player", function()
    local oakhelm, unnamed = { displayName = "Oakhelm", uid = 7 }, { uid = 8 }
    _G.PlayerList = {
      All = function()
        return { oakhelm, unnamed }
      end,
    }
    assert.are.same(
      { { entity = oakhelm, name = "Oakhelm", uid = 7 }, { entity = unnamed, uid = 8 } },
      adapter.nearbyPlayers(none)
    )
    local brunt = { displayName = "Brunt", uid = 9 }
    assert.are.same({ entity = brunt, name = "Brunt", uid = 9 }, adapter.entityPlayer({ playerEntity = brunt }))
    _G.PlayerList = nil
    assert.are.same({}, adapter.nearbyPlayers(none))
  end)
end)

describe("adapter.nearbyNpcs", function()
  it("does not count an NPC as attackable while the game leaves it out of the right click menu", function()
    local hidden = { displayName = "Skeleton", uid = 6, config = { attackOpIndex = 2, isActive = false } }
    assert.is_false(adapter.entityNpc({ npcEntity = hidden }).attackable)
    hidden.config.isActive = true
    assert.is_true(adapter.entityNpc({ npcEntity = hidden }).attackable)
  end)

  it("lists every NPC in view, attackable when its type has an attack option, and places an entity", function()
    local spider = { displayName = "Mirrorback spider", uid = 3, config = { attackOpIndex = 2, overlayHeight = 640 } }
    local banker = { displayName = "Banker", uid = 4, config = { attackOpIndex = -1, overlayHeight = -1 } }
    _G.NPCList = {
      All = function()
        return { spider, banker }
      end,
    }
    assert.are.same({
      { entity = spider, name = "Mirrorback spider", uid = 3, attackable = true, overlay = 640 },
      { entity = banker, name = "Banker", uid = 4, attackable = false, overlay = -1 },
    }, adapter.nearbyNpcs(none))
    assert.is_false(adapter.entityNpc({ npcEntity = { uid = 5 } }).attackable)
    spider.coordGrid = { x = 3200, z = 3100 }
    assert.are.same({ 3200, 3100 }, { adapter.place(spider) })
    assert.is_nil(adapter.place(banker))
    local unknown = adapter.nearbyNpcs(function(kind, uid)
      return kind == "npc" and uid == 3
    end)
    assert.are.same({ "Banker" }, { unknown[1].name, unknown[2] })
    _G.NPCList = nil
    assert.are.same({}, adapter.nearbyNpcs(none))
  end)
end)

describe("adapter.targetPlace", function()
  it("gives the target panel's box and whether it is over the target, or nothing while it does not show", function()
    local panel = { visibleGlobal = true, xyGlobal = { x = 1006.0, y = 173.0 }, width = 200, height = 67 }
    targetPanel(25126, { [13] = panel })
    panel.parent = { interfaceID = 1488 }
    assert.are.same({ 1006, 173, 200, 67, true }, { adapter.targetPlace() })
    panel.parent = { interfaceID = 1477 }
    assert.are.same({ 1006, 173, 200, 67, false }, { adapter.targetPlace() })
    panel.visibleGlobal = false
    assert.is_nil(adapter.targetPlace())
    targetPanel(-1, {})
    assert.is_nil(adapter.targetPlace())
  end)
end)

describe("adapter.tileWidth", function()
  it("measures a tile across the view at the camera's focus, and gives nil while the camera does not read", function()
    local function vector(x, y, z)
      return { x = x, y = y, z = z }
    end
    local available = true
    _G.Vector3 = { new = vector }
    _G.Camera = {
      IsAvailable = function()
        return available
      end,
      GetPosition = function()
        return vector(0, 4000, 0)
      end,
      GetFocusPosition = function()
        return vector(3000, 0, 0)
      end,
    }
    -- A view along x at 40 UI units a tile, so only z moves a point across the screen.
    _G.ScreenConvert = {
      Vector3ToScreen = function(point)
        return { x = point.z / 512 * 40, y = point.x }
      end,
    }
    assert.are.equal(40, adapter.tileWidth())
    available = false
    assert.is_nil(adapter.tileWidth())
    _G.Camera = nil
  end)
end)

describe("adapter.bossName", function()
  it("reads the boss bar's name, and nil while the bar is down", function()
    _G.var = { VarClient = { ACTIVITY_PROGRESS_BAR_ACTIVE_NAME = { value = "Kree'arra" } } }
    assert.are.equal("Kree'arra", adapter.bossName())
    _G.var.VarClient.ACTIVITY_PROGRESS_BAR_ACTIVE_NAME.value = ""
    assert.is_nil(adapter.bossName())
  end)
end)

describe("adapter.mapOpen", function()
  it("tells the world map open from closed or never read", function()
    _G.var = { VarClient = { WORLDMAP_FOCUS = { value = 93454336.0 } } }
    assert.is_true(adapter.mapOpen())
    _G.var.VarClient.WORLDMAP_FOCUS.value = -1.0
    assert.is_false(adapter.mapOpen())
    _G.var = { VarClient = {} }
    assert.is_false(adapter.mapOpen())
  end)
end)

describe("adapter.headPosition", function()
  it(
    "gives the screen point over an entity's position at its overlay height or its box's top, and nil for none",
    function()
      _G.Vector3 = {
        new = function(x, y, z)
          return { x = x, y = y, z = z }
        end,
      }
      _G.ScreenConvert = {
        Vector3ToScreen = function(point)
          return point.z == 7 and { x = point.x, y = point.y } or nil
        end,
      }
      -- A training dummy's box reaches past its tile on one side for its staff, so its centre is off its position.
      local function standing(z)
        return { position = { x = 640, y = 0, z = z }, aabb = { centre = { x = 760, z = z }, minY = 0, maxY = 300 } }
      end
      assert.are.same({ 640, 300 }, { adapter.headPosition(standing(7)) })
      assert.are.same({ 640, 300 }, { adapter.headPosition(standing(7), -1) })
      local kree = { position = { x = 512, y = 100, z = 7 } }
      assert.are.same({ 512, 900 }, { adapter.headPosition(kree, 800) })
      -- The Arch-Glacor stands under the bridge the player fights it from, its box starting about level with that.
      local glacor = { position = { x = 512, y = 0, z = 7 }, aabb = { minY = 3500, maxY = 9000 } }
      assert.are.same({ 512, 3500 + 5 * 512 }, { adapter.headPosition(glacor, -1) })
      -- Telos has a height of its own, of nearly 7 tiles.
      assert.are.same({ 512, 100 + 5 * 512 }, { adapter.headPosition(kree, 3500) })
      assert.is_nil(adapter.headPosition(standing(8)))
      assert.is_nil(adapter.headPosition({}))
    end
  )
end)

describe("adapter.chatColours", function()
  it("reads each chat's colour from its setting's place in that chat's colours, or nil", function()
    _G.var = {
      VarPlayer = {
        OPTION_PM = { value = 2 },
        OPTION_CLANCHATCOLOUR = { value = 4 },
        OPTION_FRIENDCHATCOLOUR = { value = 9 },
      },
    }
    local function colours(list)
      return {
        GetOutputValue = function(_, key)
          return list[key]
        end,
      }
    end
    _G.config = {
      Enum = {
        PM_COLOURS = colours({ [2] = 0x00ff00 }),
        CLAN_COLOURS = colours({ [4] = 0x40e0d0 }),
        FRIEND_COLOURS = colours({ [9] = -1 }),
        GUEST_COLOURS = colours({}),
      },
    }
    assert.are.same({ friend = 0x00ff00, clan = 0x40e0d0 }, adapter.chatColours())
    assert.is_true(adapter.entityValid({ isValid = true }))
    assert.is_false(adapter.entityValid({}))
  end)
end)

describe("adapter.relationNames", function()
  it("reads a list as it opens, each open one again when asked, and with all every list that has names", function()
    -- A list whose window shows or not, holding a row for each name after that.
    local function list(shows, ...)
      local children = {}
      for i, content in ipairs({ ... }) do
        children[i] = { content = content }
      end
      return {
        visibleGlobal = shows,
        parent = { interfaceID = 1477 },
        IterateDynamicComponents = function(_, fn)
          for _, child in ipairs(children) do
            fn(child)
          end
        end,
      }
    end
    local lists = {
      ["550:9"] = list(true, "Oakhelm", "<img=3><col=ffffff>Iron Oak", ""),
      ["1110:85"] = list(false, "Brunt"),
      ["1110:41"] = list(true),
    }
    local friends = { "Oakhelm", "Iron Oak" }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          return lists[interfaceID .. ":" .. staticID]
        end,
      },
    }
    assert.are.same({ friend = friends, guest = {} }, adapter.relationNames())
    -- One that opened with no names is read again, for a client that has yet to fill it.
    assert.are.same({ guest = {} }, adapter.relationNames())
    assert.are.same({ friend = friends, guest = {} }, adapter.relationNames(true))
    assert.are.same({ friend = friends, clan = { "Brunt" }, guest = {} }, adapter.relationNames(false, true))
    lists["550:9"].visibleGlobal = false
    assert.are.same({ guest = {} }, adapter.relationNames())
    lists["550:9"].visibleGlobal = true
    assert.are.same({ friend = friends, guest = {} }, adapter.relationNames())
    -- A closed window with no names says nothing of who is on its list.
    lists["1110:85"] = list(false)
    assert.are.same({ friend = friends, guest = {} }, adapter.relationNames(false, true))
    -- One whose interface the game has closed goes on reading as shown, with no names and nothing holding it.
    lists["550:9"] = list(true)
    lists["550:9"].parent = nil
    assert.are.same({ guest = {} }, adapter.relationNames(true))
  end)
end)

describe("adapter.playerVar", function()
  it("gives a struct var as the id its changes send, and a number as it is", function()
    _G.var =
      { VarPlayer = { COMBATV2_CHANNEL_ABILITY_STRUCT = { value = { id = 14731 } }, LIFEPOINTS = { value = 9900 } } }
    assert.are.equal(14731, adapter.playerVar("COMBATV2_CHANNEL_ABILITY_STRUCT"))
    assert.are.equal(9900, adapter.playerVar("LIFEPOINTS"))
    assert.is_nil(adapter.playerVar("MISSING"))
  end)
end)

describe("adapter.typedLength", function()
  it("counts the characters in the game's chat lines, and those it cannot read as none", function()
    _G.var = { VarClient = { CHATINPUT = { value = "gz" }, CHATINPUT2 = { value = "wow" }, CHATINPUT3 = {} } }
    assert.are.equal(5, adapter.typedLength())
  end)
end)

describe("adapter.ignoredNames", function()
  it("reads as many names as the ignore list counts, or nil while the client has not filled its rows", function()
    local rows = { "Grudge", "Forgiven" }
    local box = {
      IterateDynamicComponents = function(_, fn)
        for _, name in ipairs(rows) do
          fn({ content = name })
        end
      end,
    }
    local parts = { ["550:53"] = box, ["550:89"] = { content = "1/400" } }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          return parts[interfaceID .. ":" .. staticID]
        end,
      },
    }
    -- A name taken off the list stays in its row.
    assert.are.same({ "Grudge" }, adapter.ignoredNames())
    parts["550:89"].content = "0/400"
    assert.are.same({}, adapter.ignoredNames())
    parts["550:89"], parts["550:88"] = nil, { content = "Ignore List<br><col=ffffff>2/400</col>" }
    assert.are.same({ "Grudge", "Forgiven" }, adapter.ignoredNames())
    rows = {}
    assert.is_nil(adapter.ignoredNames())
    parts["550:88"].content = ""
    assert.is_nil(adapter.ignoredNames())
    parts = {}
    assert.is_nil(adapter.ignoredNames())
  end)
end)

describe("adapter.groupRowEntry", function()
  -- A menu entry payload for op on the part with these ids.
  local function entry(interfaceID, staticID, dynamicID, op)
    local c = { interfaceID = interfaceID, staticID = staticID, dynamicID = dynamicID }
    return { entry = { componentData = { opIndex = op, component = c } } }
  end

  it("gives the member row a Set team entry sits on, and nil for any other entry", function()
    assert.are.equal(2, adapter.groupRowEntry(entry(1519, 1, 1, 7)))
    assert.is_nil(adapter.groupRowEntry(entry(1519, 1, 1, 3)))
    assert.is_nil(adapter.groupRowEntry(entry(1519, 18, 0, 7)))
    assert.is_nil(adapter.groupRowEntry({ entry = {} }))
    assert.is_nil(adapter.groupRowEntry({}))
  end)

  it("tells the component an entry is for by its combined id, and nil for any other entry", function()
    assert.are.equal(1458 << 16 | 34, adapter.componentEntry(entry(1458, 34, nil, 1)))
    assert.is_nil(adapter.componentEntry({ entry = { npcData = {} } }))
    assert.is_nil(adapter.componentEntry({}))
  end)

  it("tells the NPC or player an entry is for by uid, and nil for any other entry", function()
    local function entityEntry(fields)
      return { adapter.entityEntry({ entry = fields }) }
    end
    assert.are.same({ "npc", 7 }, entityEntry({ npcData = { entity = { uid = 7 } } }))
    assert.are.same({ "player", 9 }, entityEntry({ playerData = { entity = { uid = 9 } } }))
    assert.are.same({}, entityEntry({ componentData = {} }))
    assert.is_nil(adapter.entityEntry({}))
  end)

  it("adds a menu entry that runs its action with its argument", function()
    local added
    local menu = {
      Add = function(_, label, action, arg)
        added = { label, action, arg }
      end,
    }
    local action = function() end
    adapter.addMenuEntry({ miniMenu = menu }, "Set role Oakhelm", action, 2)
    assert.are.same({ "Set role Oakhelm", action, 2 }, added)
    adapter.addMenuEntry({}, "Set role Oakhelm", action, 2)
  end)
end)

-- Loads the Metrics window, shown or not, with a combat row of the given headers and values, as dynamic labels from
-- id 6, and names statistic 15 Dmg and Damage as the game's enums do. Returns the row's labels by
-- dynamic id and a count of the walks of the row.
local function metricsRow(headers, values, shown)
  local labels = {}
  for i, header in ipairs(headers) do
    labels[5 + i] = { content = header, categoryID = 0, dynamicID = 5 + i, visibleGlobal = shown }
    labels[5 + #headers + 4 + i] =
      { content = values[i], categoryID = 0, dynamicID = 5 + #headers + 4 + i, visibleGlobal = shown }
  end
  local row = { labels = labels, walks = 0 }
  local layer = {
    IterateDynamicComponents = function(_, fn)
      row.walks = row.walks + 1
      for _, label in pairs(labels) do
        fn(label)
      end
    end,
  }
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, _, dynamicID)
        if interfaceID == 1588 and staticID == 18 then
          if dynamicID == nil then
            return layer
          end
          return labels[dynamicID]
        end
        if interfaceID == 1588 and staticID == 0 then
          return { visibleGlobal = shown }
        end
      end,
    },
  }
  local function names(name)
    return {
      GetOutputValue = function(_, statistic)
        return statistic == 15 and name or nil
      end,
    }
  end
  _G.config = { Enum = { TELEMETRY_ALL_STATISTICS = names("Damage"), TELEMETRY_ALL_STATISTICS_SHORT = names("Dmg") } }
  return row
end

describe("adapter.metricsDamage", function()
  it("reads the damage total under its header and whether it shows, walking the row once", function()
    local row = metricsRow({ "Dmg", "DPM", "Max hit" }, { "401K", "195K", "13.7K" }, true)
    assert.are.same({ "401K", true, true }, { adapter.metricsDamage() })
    row.labels[13].content = "527K"
    assert.are.same({ "527K", true, true }, { adapter.metricsDamage() })
    assert.are.equal(1, row.walks)
  end)

  it("finds the total again when the row's columns change, under either name of the statistic", function()
    metricsRow({ "Dmg", "DPM", "Max hit" }, { "401K", "195K", "13.7K" }, true)
    adapter.metricsDamage()
    metricsRow({ "Kills", "Damage" }, { "3", "101,813" }, false)
    assert.are.same({ "101,813", false, false }, { adapter.metricsDamage() })
  end)

  it("tells an open window with no damage column from a closed one, and looks again as the window opens", function()
    metricsRow({ "Kills", "DPM" }, { "3", "195K" }, false)
    assert.are.same({ nil, false, false }, { adapter.metricsDamage() })
    metricsRow({ "Kills", "DPM" }, { "3", "195K" }, true)
    assert.are.same({ nil, false, true }, { adapter.metricsDamage() })
    metricsRow({ "Dmg", "DPM" }, { "401K", "195K" }, false)
    adapter.metricsDamage()
    metricsRow({ "Dmg", "DPM" }, { "401K", "195K" }, true)
    assert.are.same({ "401K", true, true }, { adapter.metricsDamage() })
  end)

  it("reads nothing while the window is unloaded", function()
    _G.ui = { Interfaces = {
      GetComponent = function()
        return nil
      end,
    } }
    assert.are.same({ nil, false, false }, { adapter.metricsDamage() })
  end)
end)

describe("adapter.preciseValues", function()
  it("tells whether Metrics shows precise values", function()
    _G.var = { VarPlayer = { TELEMETRY_SHOW_PRECISE_VALUES = { value = 1 } } }
    assert.is_true(adapter.preciseValues())
    _G.var.VarPlayer.TELEMETRY_SHOW_PRECISE_VALUES.value = 0
    assert.is_false(adapter.preciseValues())
  end)
end)

describe("adapter.clockText", function()
  it("reads the time on the game's clock, and nothing when it holds none", function()
    local clock = { content = "22:43" }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          return interfaceID == 1465 and staticID == 31 and clock or nil
        end,
      },
    }
    assert.are.equal("22:43", adapter.clockText())
    clock.content = ""
    assert.is_nil(adapter.clockText())
  end)
end)

describe("adapter.image and adapter.minimapBox", function()
  it("loads a plugin image before handing it over, and gives nothing for one that does not load", function()
    local image = {
      loaded = false,
      Load = function(self)
        self.loaded = true
      end,
    }
    _G.Plugin = { resources = { ribbon = image, broken = { loaded = false, Load = function() end } } }
    assert.are.equal(image, adapter.image("ribbon"))
    assert.is_nil(adapter.image("broken"))
    assert.is_nil(adapter.image("missing"))
  end)

  it("reads where the minimap sits, and nothing while it does not show", function()
    local minimap = { visibleGlobal = true, xyGlobal = { x = 1400, y = 20 }, width = 200, height = 180 }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID)
          return interfaceID == 1465 and staticID == 0 and minimap or nil
        end,
      },
    }
    assert.are.same({ 1400, 20, 200, 180 }, { adapter.minimapBox() })
    minimap.visibleGlobal = false
    assert.are.same({}, { adapter.minimapBox() })
  end)
end)

describe("adapter.abilityBook", function()
  it("reads a book's abilities and the level each needs, passing over one without a name or icon", function()
    local name, icon, level, large = { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 }
    local function struct(configName, params)
      return {
        configName = configName,
        HasParam = function(_, p)
          return params[p] ~= nil
        end,
        GetParamValue = function(_, p)
          return params[p]
        end,
      }
    end
    local surge = struct(
      "COMBATV2_ABILITY_MAGIC_SURGE",
      { [name] = "Surge<nbsp>On", [icon] = 14233.0, [level] = 7.0, [large] = 3216.0 }
    )
    _G.config = {
      Param = {
        COMBATV2_ABILITY_NAME = name,
        COMBATV2_ABILITY_ICON = icon,
        COMBATV2_ABILITY_LEVEL_REQ = level,
        COMBATV2_ABILITY_ICON_MOBILE = large,
      },
      Enum = { BOOK = { values = { { 0, surge }, { 1, struct("COMBATV2_ABILITY_BARE", {}) } } } },
      Struct = { COMBATV2_ABILITY_MAGIC_SURGE = surge },
    }
    local entry = { struct = "COMBATV2_ABILITY_MAGIC_SURGE", name = "Surge On", icon = 14233, level = 7 }
    assert.are.same({ entry }, adapter.abilityBook("BOOK"))
    assert.is_nil(adapter.abilityBook("MISSING"))
    assert.are.same(entry, adapter.abilityStruct("COMBATV2_ABILITY_MAGIC_SURGE"))
    assert.is_nil(adapter.abilityStruct("MISSING"))
    assert.are.equal(3216, adapter.largeIcon("COMBATV2_ABILITY_MAGIC_SURGE"))
    assert.is_nil(adapter.largeIcon("MISSING"))
  end)
end)

describe("adapter.bookEntries", function()
  -- A struct whose params are named as in config.Param below.
  local function struct(configName, params)
    return {
      configName = configName,
      HasParam = function(_, param)
        return params[param] ~= nil
      end,
      GetParamValue = function(_, param)
        return params[param]
      end,
    }
  end
  local function named(configName, name, level, more)
    local params = { COMBATV2_ABILITY_NAME = name, COMBATV2_ABILITY_ICON = 7.0, COMBATV2_ABILITY_LEVEL_REQ = level }
    for param, value in pairs(more or {}) do
      params[param] = value
    end
    return struct(configName, params)
  end

  it("reads a list by level, with a spell's spellbook and what the game sorts it as, once", function()
    local reads = 0
    local surge = named("SURGE", "Surge", 5, { COMBATV2_WHICH_SPELLBOOK = 3.0, COMBATV2_TYPE_OF_SPELL = 5.0 })
    local rush = named("RUSH", "Ice Rush", 58, { COMBATV2_WHICH_SPELLBOOK = 1.0, COMBATV2_TYPE_OF_SPELL = 0.0 })
    local bloat = named("BLOAT", "Bloat", 99, { COMBATV2_SPELL_CLASSIFICATION = 11.0 })
    local function list()
      reads = reads + 1
      return { { 85.0, rush }, { 2.0, surge }, { 3.0, struct("NAMELESS", {}) }, { 4.0, bloat } }
    end
    _G.config = {
      Param = setmetatable({}, {
        __index = function(_, name)
          return name
        end,
      }),
      Enum = {
        SPELLS = setmetatable({}, {
          __index = function()
            return list()
          end,
        }),
      },
    }
    local entries = adapter.bookEntries("SPELLS")
    local expected = {
      { id = 2, struct = "SURGE", name = "Surge", icon = 7, level = 5, spellbook = 3, kind = 5 },
      { id = 85, struct = "RUSH", name = "Ice Rush", icon = 7, level = 58, spellbook = 1, kind = 0 },
      { id = 4, struct = "BLOAT", name = "Bloat", icon = 7, level = 99, classification = 11 },
    }
    for _, entry in ipairs(expected) do
      entry.hash = util.hash(entry.struct)
    end
    assert.are.same(expected, entries)
    assert.are.equal(entries, adapter.bookEntries("SPELLS"))
    assert.are.equal(1, reads)
    assert.is_nil(adapter.bookEntries("MISSING"))
  end)

  it("reads a prayer with tiers as its top tier, from the level of its first, whichever way a tier reads", function()
    local steel = named("STEELSKIN", "Steel Skin", 28)
    local tiers = {
      COMBATV2_TIER1_STRUCT = named("THICKSKIN", "Thick Skin", 4),
      COMBATV2_TIER2_STRUCT = named("ROCKSKIN", "Rock Skin", 10),
      COMBATV2_TIER3_STRUCT = 40.0,
    }
    _G.config = {
      Param = config.Param,
      -- One the client has no config name for is left out.
      Enum = { PRAYERS = { values = { { 0, struct("DEFENCE_TIERS", tiers) }, { 1, struct(nil, tiers) } } } },
      Struct = {
        FromID = function(structID)
          return structID == 40 and steel or nil
        end,
      },
    }
    local entries = adapter.bookEntries("PRAYERS")
    assert.are.same({
      {
        id = 0,
        struct = "DEFENCE_TIERS",
        hash = util.hash("DEFENCE_TIERS"),
        name = "Steel Skin",
        icon = 7,
        level = 4,
        tiers = "Thick Skin, Rock Skin",
      },
    }, entries)
  end)
end)

describe("adapter.hands", function()
  -- Wears an off-hand item with id offhand, -1 for none, with the main and off-hand attack types given.
  local function wield(main, off, offhand)
    _G.var = { VarPlayer = { COMBATV2_MAINHAND_STYLE = { value = main }, COMBATV2_OFFHAND_STYLE = { value = off } } }
    _G.Inventory = {
      Find = function()
        return {
          GetSlot = function(_, i)
            return { obj = { id = i == 6 and offhand or -1 } }
          end,
        }
      end,
    }
    adapter.gearChanged()
    return adapter.hands()
  end

  it("tells dual wield, two-handed and a shield apart, and nothing before the gear reads", function()
    assert.are.same({ "dual", "two", "one", "one" }, {
      wield(6, 5, 100),
      wield(6, -1, -1),
      wield(6, -1, 200),
      wield(7, -1, -1),
    })
    assert.is_nil(wield(nil, nil, -1))
  end)
end)

describe("adapter.packCount", function()
  it("counts an item in the backpack again only after the backpack changes", function()
    local BOMB = 3
    local held, reads = 9, 0
    _G.Inventory = {
      Find = function(invID)
        return {
          GetTotal = function(_, item)
            reads = reads + 1
            return invID == 93 and item == BOMB and held or 0
          end,
        }
      end,
    }
    adapter.inventoryChanged({ inv = { id = 93 } })
    assert.are.same({ 9, 9, 1 }, { adapter.packCount(BOMB), adapter.packCount(BOMB), reads })
    held = 8
    adapter.inventoryChanged({ inv = { id = 94 } })
    assert.are.equal(9, adapter.packCount(BOMB))
    adapter.inventoryChanged({ inv = { id = 93 } })
    assert.are.equal(8, adapter.packCount(BOMB))
  end)
end)

describe("adapter.amuletChange", function()
  local PLAIN, BOW, SOULS, BOMB = 50467, 1, 2, 3
  local names = { [PLAIN] = "Essence of Finality amulet", [SOULS] = "Amulet of souls" }
  local BACKPACK, WORN = 93, 94
  -- Holds the items at the given slots of the backpack and the worn gear, with bombs of the bombs in the backpack.
  local function hold(pack, worn, bombs)
    _G.Inventory = {
      Find = function(invID)
        local items = invID == WORN and worn or pack
        return {
          GetSlots = function()
            local out = {}
            for i = 1, 28 do
              local item = items[i] or -1
              out[i] = { obj = { id = item, name = names[item] or "" }, count = item == BOMB and bombs or 1 }
            end
            return out
          end,
        }
      end,
    }
  end
  -- Reads the change after updates of the inventories with the ids given.
  local function change(...)
    for _, invID in ipairs({ ... }) do
      adapter.inventoryChanged({ inv = { id = invID } })
    end
    return adapter.amuletChange()
  end
  before_each(function()
    package.loaded["src/game/adapter"] = nil
    adapter = require("src/game/adapter")
    hold({ [5] = PLAIN, [6] = BOMB }, { [3] = PLAIN, [4] = BOW }, 9)
    adapter.amuletChange()
  end)

  it("gives the amulet worn and those in the backpack once a change", function()
    assert.is_nil(adapter.amuletChange())
    hold({ [5] = PLAIN, [7] = PLAIN }, { [3] = SOULS })
    local got = change(WORN, BACKPACK)
    assert.are.same({ nil, PLAIN, false, PLAIN }, { got.worn, got.pack[5], got.pack[6], got.pack[7] })
    assert.is_nil(adapter.amuletChange())
  end)

  it("says two of one colour may have swapped when both change and nothing in the backpack looks different", function()
    assert.is_true(change(BACKPACK, WORN).alike)
    -- Using an ability updates the worn gear alone.
    assert.is_false(change(WORN).alike)
    assert.is_false(change(BACKPACK).alike)
    -- A bomb thrown changes a count.
    hold({ [5] = PLAIN, [6] = BOMB }, { [3] = PLAIN, [4] = BOW }, 8)
    assert.is_false(change(BACKPACK, WORN).alike)
  end)
end)

describe("adapter.store", function()
  local db, store
  before_each(function()
    db = fakeDb()
    _G.PersistentDB = db
    store = adapter.store()
  end)
  after_each(function()
    _G.PersistentDB = nil
  end)

  it("keeps every see-through colour exact, which the client's save would round, and all else as it is", function()
    local colours = {}
    for opacity = 0, 100 do
      colours[opacity + 1] = { line = colour.with(0xFFFFFF, opacity), fill = colour.with(0x66AAFD, opacity) }
    end
    local look = { colours = colours, name = util.title("<268134812", 24), size = 40, on = false }
    store.set("appearance", look)
    assert.are.same(look, store.get("appearance"))
  end)

  it("reads a number an earlier version saved, and nothing for a key not saved or deleted", function()
    db:SetStructuredData("bars", { rgb = colour.with(0x202020, 85) })
    assert.are.same({ rgb = colour.with(0x202020, 85) }, store.get("bars"))
    store.delete("bars")
    assert.is_nil(store.get("bars"))
  end)

  it("says which table the client refused to save, and nothing about one it took", function()
    local said = {}
    _G.log = function(...)
      said[#said + 1] = table.concat({ ... }, " ")
    end
    store.set("bars", {})
    db.SetStructuredData = function()
      return false
    end
    store.set("windows", {})
    _G.log = function() end
    assert.are.same({ "could not save windows" }, said)
  end)
end)
