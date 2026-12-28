local squeeze = require("src/lib/squeeze")

describe("squeeze", function()
  it("gives back lists, names, texts, numbers and booleans as they were", function()
    local bytes = {}
    for i = 0, 255 do
      bytes[i + 1] = string.char(i)
    end
    local value = {
      { "A", "B", false, true, { 3, 1, 2 }, {} },
      [7] = "seven",
      [-49039] = 0.5,
      ["-49039"] = "-49039",
      ["007"] = "1e5",
      [""] = table.concat(bytes),
      far = { 2 ^ 31, -2 ^ 31, 0, -0.125 },
    }
    assert.are.same(value, squeeze.read(squeeze.write(value)))
  end)

  it("writes a whole float as an integer, and what it cannot read back or a gap in a list as false", function()
    local value = { x = 34171.0, f = print, huge = math.huge, none = 0 / 0, far = 2 ^ 40, list = { 1, nil, 3 } }
    local read = squeeze.read(squeeze.write(value))
    assert.are.equal("integer", math.type(read.x))
    assert.are.same({ x = 34171, f = false, huge = false, none = false, far = false, list = { 1, false, 3 } }, read)
  end)

  it("uses no character that chat programs or the game format, and reads past added line breaks", function()
    local list = {}
    for i = 1, 500 do
      list[i] = i * i % 977
    end
    local text = squeeze.write(list)
    assert.is_nil(text:find("[^!-~]") or text:find("[*_~`|\\<>:]"))
    assert.are.same(list, squeeze.read(text:gsub(("."):rep(70), "%0\n")))
  end)

  it("refuses text that was cut, changed or never written by it", function()
    local text = squeeze.write({ name = "P", data = { x = 1, y = "two" } })
    for i = 1, #text do
      assert.is_nil(squeeze.read(text:sub(1, i - 1)))
      assert.is_nil(squeeze.read(text:sub(1, i - 1) .. (text:sub(i, i) == "A" and "B" or "A") .. text:sub(i + 1)))
    end
    assert.is_nil(squeeze.read("hello"))
  end)

  it("writes nothing for tables too deep or too long for it to read back", function()
    local deep, long = {}, {}
    for _ = 1, 40 do
      deep = { deep }
    end
    for i = 1, 60000 do
      long[i] = true
    end
    assert.is_nil(squeeze.write(deep))
    assert.is_nil(squeeze.write(long))
  end)
end)
