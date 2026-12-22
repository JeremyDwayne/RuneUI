local catalog = require("src/data/catalog")

-- The characters the Buffs page search shows of a row's line.
local LINE = 64

describe("catalog", function()
  it("names every search row and keeps its own line short enough to read whole", function()
    assert.is_true(#catalog.rows > 400)
    for _, row in ipairs(catalog.rows) do
      assert.is_true(row.name ~= "", row.struct)
      assert.is_true(row.info == nil or #row.info <= LINE and not row.info:find("\u{2014}"), row.name)
    end
  end)

  it("lists one row for an icon effects of one kind share under near names", function()
    local named = {}
    for _, row in ipairs(catalog.rows) do
      local key = row.kind .. row.sprite .. row.source
      for _, other in ipairs(named[key] or {}) do
        local a, b = row.name:lower(), other:lower()
        assert.is_false(a:find(b, 1, true) == 1 or b:find(a, 1, true) == 1, row.name .. " and " .. other)
      end
      named[key] = named[key] or {}
      table.insert(named[key], row.name)
    end
  end)
end)
