-- The player's runeui.com account, saved once for this install and outside every profile, so a shared profile never
-- holds it: the key they made there, and what they share. Pure: reads and writes go through a store with get(key) and
-- set(key, table), so specs use a fake.
local util = require("src/lib/util")

local savedaccount = {}

local KEY = "account"
-- How runeui.com can list a shared profile: only by its code, until it is approved, for everyone, or taken off again.
local LISTINGS = { private = true, waiting = true, public = true, off = true }
-- The most characters a player can say about what a profile is for.
savedaccount.ABOUT_MAX = 60

-- The key and its secret in text, one line with a dot between them, or nil when it is not that.
function savedaccount.key(text)
  return type(text) == "string" and text:match("^%s*(RU%w+%.%w+)%s*$") or nil
end

-- A profile's code, how it is listed and what it is for, or nil when one is not as runeui.com gives them.
local function shareOf(id, code, listing, about)
  if math.tointeger(id) and type(code) == "string" and code:match("^%w+$") and LISTINGS[listing] then
    return { id = id, code = code, listing = listing, about = util.title(about, savedaccount.ABOUT_MAX) }
  end
end

-- Loads the account from store, dropping what is malformed.
function savedaccount.load(store)
  local saved = util.tableOr(store.get(KEY))
  local key, shares = savedaccount.key(saved.key), {}
  for _, share in ipairs(util.tableOr(saved.shares)) do
    share = util.tableOr(share)
    shares[#shares + 1] = shareOf(share.id, share.code, share.listing, share.about)
  end

  local s = {}

  local function save()
    store.set(KEY, { key = key, shares = shares })
  end

  -- The key and its secret as one line, or nil while no account is connected.
  function s.accountKey()
    return key
  end

  -- Takes line as the key, or nil to forget it. What is shared stays known, for when the account is connected again.
  function s.setAccountKey(line)
    key = line
    save()
  end

  -- What profile id is shared as, { id, code, listing, about }, or nil. about is nil when the player gave none.
  function s.sharedAs(id)
    for _, share in ipairs(shares) do
      if share.id == id then
        return share
      end
    end
  end

  -- Takes what runeui.com answered for profile id, or with no code forgets that it is shared. Returns whether it is a
  -- code and a listing.
  function s.setShared(id, code, listing, about)
    local share = shareOf(id, code, listing, about)
    if code ~= nil and share == nil then
      return false
    end
    local at = util.indexOf(shares, s.sharedAs(id))
    if at ~= nil then
      table.remove(shares, at)
    end
    shares[#shares + 1] = share
    save()
    return true
  end

  return s
end

return savedaccount
