-- The player's runeui.com account in the options, pressed as a player would over the client's web requests: connecting
-- it, sharing the profile in use, and importing by code.
local fake = require("spec/support/fake_ui")
local profilestring = require("src/settings/profilestring")
local rig = require("spec/support/optionsrig")
local web = require("spec/support/fake_web")

local LINE = "RU7K2MXD.Q8ZT4VNW6YHC3RBK9PMS2FDJ0A"

describe("the runeui.com account", function()
  local r, list

  -- Opens the Profiles page over data, a store's saved tables.
  local function open(data)
    fake.reset()
    web.reset()
    r = rig.create(nil, data)
    list = r.saved.profiles()
    r.window.open("profiles")
    rig.frame()
  end

  -- What runeui.com answers the last request, and the frame that draws it.
  local function answer(status, data)
    web.answer(status, data)
    rig.frame()
  end

  local function last()
    return web.sent[#web.sent]
  end

  -- The text of the field below the heading reading words.
  local function field(words)
    local heading = fake.find(function(c)
      return c.content == words
    end)
    return fake.find(function(c)
      return fake.parentOf(c) == fake.parentOf(heading)
        and c.y == heading.y + 26
        and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
  end

  local function type(words, text)
    fake.hook(field(words), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, text)
    rig.frame()
  end

  local function inUse()
    return list.name(list.active())
  end

  -- Shares the profile in use for the code K7QM2XDP, listed so. The first Share is the heading of the page.
  local function shareAs(listing)
    rig.press("Share profile")
    rig.press("Share", 2)
    answer(200, "K7QM2XDP " .. listing)
  end

  it("connects with the line from runeui.com once the site knows it, and forgets it on Disconnect", function()
    open()
    assert.is_true(rig.shows("Not connected", "Connect your account to share by code."))
    rig.press("Connect")
    type("Key and secret", "  " .. LINE .. "\n")
    rig.press("Connect", 2)
    assert.are.same(
      { "https://runeui.com/api/key", "GET", "Bearer " .. LINE },
      { last().url, last().method, last().headers.Authorization }
    )
    assert.are.same({ true, nil }, { rig.shows("Asking runeui.com..."), r.saved.accountKey() })
    answer(200)
    assert.are.same(
      { true, false, LINE },
      { rig.shows("Connected"), rig.shows("Key and secret"), r.saved.accountKey() }
    )
    rig.press("Disconnect")
    assert.are.same({ true, nil, 1 }, { rig.shows("Not connected"), r.saved.accountKey(), #web.sent })
  end)

  it("says why it cannot connect", function()
    open()
    rig.press("Connect")
    type("Key and secret", "RU7K2MXD")
    rig.press("Connect", 2)
    assert.is_true(rig.shows("Paste the whole line from runeui.com, key and secret."))
    assert.are.equal(0, #web.sent)
    type("Key and secret", LINE)
    for status, words in pairs({
      [401] = "runeui.com does not know this key. Make a new one there.",
      [429] = "That was too much at once. Try again in a minute.",
      [500] = "runeui.com did not answer. Try again later.",
      [0] = "runeui.com did not answer. Try again later.",
    }) do
      rig.press("Connect", 2)
      answer(status, "<html>")
      assert.is_true(rig.shows(words))
    end
    -- A client without web requests, or one that refuses this one.
    local request = HTTPRequest
    _G.HTTPRequest = nil
    rig.press("Connect", 2)
    _G.HTTPRequest = request
    assert.is_true(rig.shows("runeui.com did not answer. Try again later."))
    web.allowed = false
    rig.press("Connect", 2)
    assert.is_true(rig.shows("Let RuneUI use the web first: type ppr runeui in the game's console."))
    assert.are.same({ 4, nil }, { #web.sent, r.saved.accountKey() })
  end)

  it(
    "shares the profile in use for a code, with its name and where its parts are, and nothing of the account",
    function()
      open({ account = { key = LINE } })
      list.rename(list.active(), "Zuk")
      r.window.open("profiles")
      rig.press("Share profile")
      -- Nothing goes out before Share is pressed.
      assert.are.equal(0, #web.sent)
      type("What it is for", "Solo bosses")
      rig.press("Share", 2)
      local listing, name, about, layout, text = last().body:match("^(%a+)\n([^\n]+)\n([^\n]*)\n([^\n]*)\n(.+)$")
      assert.are.same(
        { "https://runeui.com/api/profiles", "POST", "private", "Zuk", "Solo bosses", list.export(list.active()) },
        { last().url, last().method, listing, name, about, text }
      )
      local places = {}
      for part, x, y, w, h in layout:gmatch("(%w+) (%-?%d+) (%-?%d+) (%d+) (%d+);") do
        places[part] = { tonumber(x), tonumber(y), tonumber(w), tonumber(h) }
      end
      -- The target's frame counts with no target.
      for _, part in ipairs({ "player", "target" }) do
        local x, y, w, h = table.unpack(places[part])
        assert.is_true(x > 0 and y > 0 and w > 0 and h > 0 and x + w < 1000 and y + h < 1000)
      end
      assert.is_nil(select(2, profilestring.read(text)).account)
      answer(200, "K7QM2XDP private")
      assert.are.equal("K7QM-2XDP", field("Code").content)
      assert.is_true(rig.shows("Players you give the code to can import it.", "Shared as K7QM-2XDP.", "Update"))
    end
  )

  it("makes a shared profile public with Update, which keeps its code", function()
    open({ account = { key = LINE } })
    shareAs("private")
    rig.press("Public")
    assert.is_true(rig.shows("Press Update to share it this way."))
    rig.press("Update")
    assert.are.same({ "https://runeui.com/api/profiles/K7QM2XDP", "public" }, { last().url, last().body:match("^%a+") })
    answer(200, "K7QM2XDP waiting")
    assert.is_true(rig.shows("Updated.", "Shared as K7QM-2XDP, waiting for approval."))
    -- Opened again, it asks how the profile is listed by now.
    rig.press("Close")
    rig.press("Share profile")
    assert.are.equal("https://runeui.com/api/profiles/K7QM2XDP/listing", last().url)
    answer(200, "K7QM2XDP public")
    assert.is_true(rig.shows("Listed on runeui.com.", "Shared as K7QM-2XDP, listed on runeui.com."))
  end)

  it("stops sharing once that is confirmed, and forgets a code runeui.com no longer has", function()
    open({ account = { key = LINE } })
    shareAs("private")
    rig.press("Stop sharing")
    rig.press("Stop sharing", 2)
    assert.are.equal("https://runeui.com/api/profiles/K7QM2XDP/stop", last().url)
    answer(200)
    assert.is_true(rig.shows("No longer shared.", "Share"))
    rig.press("Share", 2)
    answer(200, "K7QM2XDP private")
    rig.press("Update")
    answer(404)
    assert.is_true(rig.shows("Its code no longer works. Share it again for a new one."))
    assert.is_nil(r.saved.sharedAs(list.active()))
  end)

  it("sends what is pressed while it asks how the profile is listed, and leaves out that answer", function()
    open({ account = { key = LINE } })
    shareAs("public")
    rig.press("Close")
    rig.press("Share profile")
    local check = last()
    rig.press("Stop sharing")
    rig.press("Stop sharing", 2)
    assert.are.equal("https://runeui.com/api/profiles/K7QM2XDP/stop", last().url)
    check:answer(200, "K7QM2XDP public")
    rig.frame()
    assert.is_true(rig.shows("Asking runeui.com..."))
    answer(200)
    assert.are.same({ true, nil }, { rig.shows("No longer shared."), r.saved.sharedAs(list.active()) })
  end)

  it("keeps the code of a profile that another account shares", function()
    open({ account = { key = LINE } })
    shareAs("private")
    rig.press("Update")
    answer(403)
    assert.is_true(rig.shows("Another account shares this. Connect that one, or share a copy.", "Shared as K7QM-2XDP."))
  end)

  it("imports the profile shared by a code however it is typed, even one too long for a text field", function()
    open({ account = { key = LINE } })
    local labels = {}
    for i = 1, 3000 do
      labels[tostring(i * 7919)] = "Label " .. i * 104729
    end
    local text = profilestring.write("Huge", { appearance = { playerWidth = 300, labels = labels } })
    assert.is_true(#text > profilestring.FIELD)
    type("Import", " k7qm-2xdp ")
    rig.press("Import profile")
    assert.are.equal("https://runeui.com/api/profiles/k7qm2xdp", last().url)
    answer(404)
    assert.are.same({ true, "Default" }, { rig.shows("runeui.com has no profile with that code."), inUse() })
    rig.press("Import profile")
    answer(200, text)
    assert.are.same({ "Huge", 300 }, { inUse(), r.saved.appearance().playerWidth })
    -- Its answer adds nothing once the window is closed.
    type("Import", "K7QM2XDP")
    rig.press("Import profile")
    r.window.shutdown()
    answer(200, text)
    assert.are.equal("Huge", inUse())
  end)

  it("sends one request at a time, and forgets a key that was removed on runeui.com", function()
    open({ account = { key = LINE } })
    rig.press("Share profile")
    rig.press("Share", 2)
    rig.press("Share", 2)
    assert.are.equal(1, #web.sent)
    answer(401)
    assert.are.same({ true, nil }, { rig.shows("Not connected"), r.saved.accountKey() })
    rig.press("Share", 2)
    assert.are.same({ true, 1 }, { rig.shows("Connect your account first."), #web.sent })
  end)

  it("points a profile too long for a text field to its code", function()
    open()
    list.export = function()
      return string.rep("a", profilestring.FIELD + 1)
    end
    rig.press("Export as text")
    assert.is_true(rig.shows("Too long for the game's text field. Share it by code."))
  end)

  it("drops what is malformed in the saved account", function()
    local good = { id = 1.0, code = "K7QM2XDP", listing = "public" }
    open({
      account = {
        key = "RU1\r\nX: 1",
        shares = {
          "x",
          { id = 1, code = "a\nb", listing = "public" },
          { id = 1, code = "K7QM2XDP", listing = "sold" },
          good,
        },
      },
    })
    assert.are.same({ nil, good }, { r.saved.accountKey(), r.saved.sharedAs(1) })
  end)
end)
