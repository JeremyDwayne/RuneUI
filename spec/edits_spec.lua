local edits = require("src/settings/edits")

describe("edits", function()
  it("saves and counts a change, and leaves a refused or unchanged value", function()
    local saved = {}
    local edit = edits.new(function(id)
      saved[#saved + 1] = id
    end)
    local record, loaded = { size = 30 }, edit.version()
    assert.is_true(edit.put("major", record, "size", 40))
    local changed = edit.version()
    assert.is_true(changed > loaded)
    assert.is_false(edit.put("major", record, "size", 40))
    assert.is_false(edit.put("major", record, "size", nil))
    assert.is_false(edit.put("major", nil, "size", 50))
    assert.are.same({ 40, changed, { "major" } }, { record.size, edit.version(), saved })
  end)

  it("shows a preview without saving it, and saves it once the same value is set", function()
    local saves = 0
    local edit = edits.new(function()
      saves = saves + 1
    end)
    local record, loaded = { colour = "red" }, edit.version()
    assert.is_true(edit.put("major", record, "colour", "blue", true))
    assert.are.same({ "blue", 0 }, { record.colour, saves })
    assert.is_true(edit.version() > loaded)
    assert.is_true(edit.put("major", record, "colour", "blue"))
    assert.is_false(edit.put("major", record, "colour", "blue"))
    assert.are.equal(1, saves)
  end)

  it("never gives a part loaded again a version it gave before", function()
    local first = edits.new(function() end)
    first.changed("major")
    assert.is_true(edits.new(function() end).version() > first.version())
  end)
end)
