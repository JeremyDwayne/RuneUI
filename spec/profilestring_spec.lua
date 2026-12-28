local profilestring = require("src/settings/profilestring")

describe("profilestring", function()
  it("round-trips a profile's name and nested tables of strings, numbers and booleans", function()
    local data = {
      layout = { player = { x = -427, y = 10, anchorX = 0.5 } },
      cooldownGroups = { groups = { rotation = { keys = { "A", "B" }, shared = true } } },
      trackedTarget = { ["21239"] = "seen" },
      appearance = { font = 'say "hi" \\ <col=ff0000> ~~ ~AAA', nameplates = false },
    }
    local text = profilestring.write("Bossing", data)
    assert.are.equal("RuneUI:3:", text:sub(1, 9))
    local name, read = profilestring.read("  " .. text .. "\n")
    assert.are.equal("Bossing", name)
    assert.are.same(data, read)
  end)

  it("fits 400 buff icons with ten settings of their own each in a text field", function()
    local seed = 1
    local function pick(...)
      seed = (seed * 1103515245 + 12345) % 2147483648
      return (select(seed // 65536 % select("#", ...) + 1, ...))
    end
    local icons = {}
    for i = 1, 400 do
      icons[tostring(14000 + 7 * i)] = {
        background = pick(1710618, 3815994, 6055280),
        border = { colour = pick(1710618, 3815994), outside = pick(true, false), width = pick(1, 2, 4) },
        size = pick(24, 32, 40, 56),
        time = {
          align = pick("left", "center", "right"),
          on = pick(true, false),
          place = pick(1, 5, 9),
          x = pick(-4, 0, 4),
        },
        zoom = pick(100, 150, 200),
      }
    end
    local text = profilestring.write("P", { auraIcons = icons })
    assert.is_true(#text <= profilestring.MAX, #text)
    assert.are.same(icons, select(2, profilestring.read(text)).auraIcons)
  end)

  it("reads strings that this version and earlier ones wrote", function()
    local data = {
      layout = { player = { x = -4, on = true }, target = { x = -4, on = false } },
      appearance = { font = "a ~ b" },
    }
    for _, text in ipairs({
      'RuneUI:1:{"data":{"appearance":{"font":"a ~ b"},"layout":{"player":{"on":t,"x":-4},"target":{"on":f,"x":-4}}},'
        .. '"name":"Old"}',
      'RuneUI:2:{"data":{"appearance~ANAfont":"a ~~ b"},"layout~AZAplayer~AJAon":t,"x":-4},"targe~AiB~AYAf~AYE}},'
        .. '"name":"Old"}',
      [[RuneUI:3:O#h?U]}B&3E@;D6GTLtekO3}d+7=vdBl{o#TdqGK@c1p7+Fceszv5=BT]##W#0x6@9MVQD-XBCHRG"rafPZDg]],
    }) do
      local name, read = profilestring.read(text)
      assert.are.equal("Old", name)
      assert.are.same(data, read)
    end
  end)

  it("writes whole floats as integers", function()
    local _, read = profilestring.read(profilestring.write("P", { layout = { x = 34171.0 } }))
    assert.are.equal("integer", math.type(read.layout.x))
  end)

  it("rejects a wrong tag, a cut string, a newer format, deep nesting, huge numbers and an oversize string", function()
    local text = profilestring.write("P", { layout = { x = 1 } })
    assert.are.same({ nil, "unreadable" }, { profilestring.read("hello") })
    assert.are.same({ nil, "unreadable" }, { profilestring.read(text:sub(1, -3)) })
    assert.are.same({ nil, "unreadable" }, { profilestring.read(text:sub(1, -6)) })
    assert.are.same({ nil, "newer" }, { profilestring.read("RuneUI:4:{}") })
    -- A repeat of text before the start, and one cut short.
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:2:{"name"~//A') })
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:2:{"name"~A') })
    local deep = string.rep("{", 40) .. string.rep("}", 40)
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:1:{"name":"P","data":' .. deep .. "}") })
    for _, number in ipairs({ "1e999", "-1e999", "1e300" }) do
      local huge = 'RuneUI:1:{"name":"P","data":{"layout":{"x":' .. number .. "}}}"
      assert.are.same({ nil, "unreadable" }, { profilestring.read(huge) })
    end
    local long = 'RuneUI:1:{"name":"' .. string.rep("a", profilestring.MAX) .. '","data":{}}'
    assert.are.same({ nil, "unreadable" }, { profilestring.read(long) })
  end)
end)
