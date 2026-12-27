local profilestring = require("src/settings/profilestring")
local samples = require("spec/support/samples")

describe("profilestring", function()
  it("round-trips a profile's name and nested tables of strings, numbers and booleans", function()
    local data = {
      layout = { player = { x = -427, y = 10, anchorX = 0.5 } },
      cooldownGroups = { groups = { rotation = { keys = { "A", "B" }, shared = true } } },
      trackedTarget = { ["21239"] = "seen" },
      appearance = { font = 'say "hi" \\ <col=ff0000> ~~ ~AAA', nameplates = false },
    }
    local text = profilestring.write("Bossing", data)
    assert.are.equal("RuneUI:2:", text:sub(1, 9))
    local name, read = profilestring.read("  " .. text .. "\n")
    assert.are.equal("Bossing", name)
    assert.are.same(data, read)
  end)

  it("packs a profile's repeated text into a string a fraction of its length", function()
    local anchors = {}
    for i = 1, 60 do
      anchors["custom" .. i] = { align = "center", gap = 6, offset = 0, side = "bottom", target = "custom" .. i - 1 }
    end
    local text = profilestring.write("P", { anchors = anchors })
    assert.is_true(#text < 1500, #text)
    assert.are.same(anchors, select(2, profilestring.read(text)).anchors)
  end)

  it("reads a string an earlier version wrote as plain text", function()
    local name, read = profilestring.read('RuneUI:1:{"data":{"layout":{"x":-4,"on":t}},"name":"Old"}')
    assert.are.equal("Old", name)
    assert.are.same({ layout = { x = -4, on = true } }, read)
  end)

  it("writes whole floats as integers", function()
    local _, read = profilestring.read(profilestring.write("P", { layout = { x = 34171.0 } }))
    assert.are.equal("integer", math.type(read.layout.x))
  end)

  it("writes only printable ASCII, which a text field keeps, and reads any text back", function()
    local data = { bars = { title = "D\195\169fense", note = "\194\160\\x41" } }
    local text = profilestring.write("\195\156berlast", data)
    assert.is_nil(text:find("[^ -~]"))
    local name, read = profilestring.read(text)
    assert.are.same({ "\195\156berlast", data }, { name, read })
  end)

  it("rejects a wrong tag, a cut string, a newer format, deep nesting and huge numbers", function()
    local text = profilestring.write("P", { layout = { x = 1 } })
    assert.are.same({ nil, "unreadable" }, { profilestring.read("hello") })
    assert.are.same({ nil, "unreadable" }, { profilestring.read(text:sub(1, -3)) })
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
  end)

  -- The strings that share a profile holding about length characters that packing cannot shorten, and what it holds.
  local function shared(length)
    local data = { appearance = { font = samples.noise(length) } }
    return profilestring.split(profilestring.write("Big", data)), data
  end

  it("shares what fits a text field as one string, and anything longer in parts that each fit", function()
    assert.are.equal(1, #shared(9900))
    for length, count in pairs({ [10000] = 2, [100000] = 11 }) do
      local parts, data = shared(length)
      assert.are.equal(count, #parts)
      local take = profilestring.reader()
      for i, part in ipairs(parts) do
        assert.is_true(#part <= profilestring.MAX, #part)
        local name, read, progress = take(" " .. part .. "\n")
        if i < count then
          assert.are.same({ nil, "part", { i, count, i + 1 } }, { name, read, progress })
        else
          assert.are.same({ "Big", data }, { name, read })
        end
      end
    end
  end)

  it("takes parts in any order, and one twice, and starts over with a part of another profile", function()
    local take, parts, data = profilestring.reader(), shared(25000)
    local other = shared(26000)
    assert.are.same({ 3, 3, 1 }, select(3, take(parts[3])))
    assert.are.same({ 1, 3, 2 }, select(3, take(other[1])))
    assert.are.same({ 3, 3, 1 }, select(3, take(parts[3])))
    assert.are.same({ 1, 3, 2 }, select(3, take(parts[1])))
    assert.are.same({ 1, 3, 2 }, select(3, take(parts[1])))
    assert.are.same({ "Big", data }, { take(parts[2]) })
    -- A whole profile is read as it is.
    assert.are.equal("Small", (take(profilestring.write("Small", {}))))
  end)

  it("refuses a part that was cut or changed, and keeps those before it", function()
    local take, parts, data = profilestring.reader(), shared(10000)
    take(parts[1])
    for _, bad in ipairs({
      parts[2]:sub(1, -2),
      parts[2]:sub(1, 20),
      parts[2]:gsub("a", "b", 1),
      (parts[1] .. parts[2]):sub(1, profilestring.MAX),
    }) do
      assert.are.same({ nil, "cut" }, { take(bad) })
    end
    assert.are.same({ "Big", data }, { take(parts[2]) })
  end)
end)
