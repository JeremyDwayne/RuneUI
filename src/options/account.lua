-- The player's runeui.com account, as the Profiles page and src/options/sharedialog show it. A request goes out only as
-- the player presses a button, one at a time. What comes of it is kept here and drawn on the next frame, so an answer
-- that comes once the window is closed has nothing to draw on.
local profilestring = require("src/settings/profilestring")
local savedaccount = require("src/settings/savedaccount")

local account = {}

local WAITING = "Asking runeui.com..."
local ODD = "runeui.com gave an odd answer. Try again later."
-- What stopped an import, by the reason src/settings/profilestring gives.
local UNREAD = {
  unreadable = "That is not a RuneUI profile.",
  newer = "That is from a newer RuneUI. Update yours first.",
}
-- The most parts of the HUD runeui.com draws in a profile's picture.
local MOST_PARTS = 80

-- A code as a player reads it, such as K7QM-2XDP.
function account.show(code)
  return code:sub(1, 4) .. "-" .. code:sub(5)
end

-- text as the 8 characters of a code, or nil when it is none.
local function codeIn(text)
  return text:gsub("[%s-]", ""):match("^%w%w%w%w%w%w%w%w$")
end

-- deps is what src/options/optionswindow.create takes. changed() runs when there is something new to draw, and isOpen
-- is whether the window is open. Every place below names where the player pressed: "connect", "share" or "import".
function account.create(deps, isOpen, changed)
  local saved = deps.saved
  local a = {}
  -- The request whose answer is still to come, { check }, nil for none, and what to say at each place. check is whether
  -- it only asks how a profile is listed.
  local out, said = nil, {}

  -- What there is to say at place, or nothing.
  function a.said(place)
    return said[place] or ""
  end

  function a.say(place, words)
    said[place] = words
    changed()
  end

  function a.connected()
    return saved.accountKey() ~= nil
  end

  -- What profile id is shared as, as src/settings/savedaccount has it, or nil.
  function a.sharedAs(id)
    return saved.sharedAs(id)
  end

  -- Asks for path as src/game/site's send does, unless an answer is still to come. One that is only a check gives way
  -- to what the player presses meanwhile. answered(text) runs with the answer and gone(), optional, when runeui.com has
  -- no such profile. Each returns what to say, or nil.
  local function ask(place, key, path, body, answered, gone, check)
    if key == nil then
      a.say(place, "Connect your account first.")
      return
    end
    a.say(place, WAITING)
    if out ~= nil and not out.check then
      return
    end
    local request = { check = check }
    out = request
    deps.askSite(key, path, body, function(text, why, status)
      if out ~= request then
        return
      end
      out, said = nil, {}
      if text ~= nil then
        why = answered(text)
      elseif status == 404 and gone ~= nil then
        why = gone()
      elseif status == 401 and key == saved.accountKey() then
        saved.setAccountKey(nil)
      end
      a.say(place, why)
    end)
  end

  -- Connects the account whose key and secret are line, once runeui.com knows them.
  function a.connect(line)
    local key = savedaccount.key(line)
    if key == nil then
      a.say("connect", "Paste the whole line from runeui.com, key and secret.")
      return
    end
    ask("connect", key, "key", nil, function()
      saved.setAccountKey(key)
    end)
  end

  function a.disconnect()
    saved.setAccountKey(nil)
    changed()
  end

  -- Asks about what profile id is shared as, at path under it, and keeps the answer. done is what to say after it, and
  -- check as ask takes it.
  local function askShared(id, path, body, about, done, check)
    ask("share", saved.accountKey(), path, body, function(text)
      local code, listing = text:match("^(%w+) (%w+)%s*$")
      return not saved.setShared(id, code or "", listing, about) and ODD or done
    end, function()
      saved.setShared(id)
      return "Its code no longer works. Share it again for a new one."
    end, check)
  end

  -- Reads how profile id is listed now, when it is shared.
  function a.check(id)
    local shared = saved.sharedAs(id)
    if shared ~= nil then
      askShared(id, "profiles/" .. shared.code .. "/listing", nil, shared.about, nil, true)
    end
  end

  -- Where each part of the HUD is, for the picture runeui.com draws of it: "name x y w h;" for each, in thousandths of
  -- the screen from its top left.
  local function layout()
    local h, w = saved.hudWindow()
    if h == nil or w == nil then
      return ""
    end
    local resolved = deps.view.resolve(deps.elements, saved.positions(), saved.anchors(), saved.homes())
    local parts = {}
    for i, box in ipairs(deps.view.shown(deps.elements, resolved, true)) do
      local place = { (box.x + w / 2) / w, (box.y + h) / h, box.w / w, box.h / h }
      for j, share in ipairs(place) do
        place[j] = math.floor(1000 * share + 0.5)
      end
      parts[i] = i <= MOST_PARTS and box.name .. " " .. table.concat(place, " ") .. ";" or nil
    end
    return table.concat(parts)
  end

  -- Shares profile id, or replaces what is shared of it: public for everyone, once approved the first time, or only by
  -- its code. about is what it is for, or nil.
  function a.share(id, public, about)
    local list, shared = saved.profiles(), saved.sharedAs(id)
    local text = list.export(id)
    if #text > profilestring.MAX then
      a.say("share", "This profile is too long to share.")
      return
    end
    local body = { public and "public" or "private", list.name(id), about or "", layout(), text }
    local path = shared and "profiles/" .. shared.code or "profiles"
    askShared(id, path, table.concat(body, "\n"), about, shared and "Updated." or nil)
  end

  -- Stops sharing profile id, which deletes it on runeui.com.
  function a.stop(id)
    local function stopped()
      saved.setShared(id)
      return "No longer shared."
    end
    local shared = saved.sharedAs(id)
    if shared ~= nil then
      ask("share", saved.accountKey(), "profiles/" .. shared.code .. "/stop", "stop", stopped, stopped)
    end
  end

  -- Adds the profile text holds and puts it in use. Returns what to say when it holds none.
  local function add(text)
    local id, reason = saved.importProfile(text)
    if id == nil then
      return UNREAD[reason]
    end
    deps.reloadAll()
  end

  -- Adds the profile text holds, or the one shared by the code it is.
  function a.import(text)
    local code = codeIn(text)
    if code == nil then
      a.say("import", add(text))
      return
    end
    ask("import", saved.accountKey(), "profiles/" .. code, nil, function(answer)
      -- Once the window is closed the player may be in a fight, or trying other settings.
      return isOpen() and add(answer) or nil
    end)
  end

  return a
end

return account
