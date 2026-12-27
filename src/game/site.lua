-- RuneUI's requests to runeui.com, where a player with an account shares a profile for a code. src/options/account
-- sends each one as the player presses its button, and nothing else here or in RuneUI uses the web.
local site = {}

-- What to tell the player for each code runeui.com answers with when a request came to nothing.
local REASONS = {
  [400] = "runeui.com could not read that. Update RuneUI.",
  [401] = "runeui.com does not know this key. Make a new one there.",
  [403] = "Another account shares this. Connect that one, or share a copy.",
  [404] = "runeui.com has no profile with that code.",
  [409] = "You already share 50 profiles. Stop sharing one of them first.",
  [429] = "That was too much at once. Try again in a minute.",
}
local NO_ANSWER = "runeui.com did not answer. Try again later."
-- Without the game's permission for it no request can go out.
local NOT_ALLOWED = "Let RuneUI use the web first: type ppr runeui in the game's console."

-- Asks runeui.com for path under /api, with the player's key and its secret as one line. body is what to send, or nil
-- to only read. done(text) gets the answer, or done(nil, why, status) with why in words for the player and the code
-- runeui.com answered with, when it did.
function site.send(key, path, body, done)
  local function answered(request)
    local status = request.responseCode
    if status == 200 then
      done(request.data or "")
    else
      done(nil, REASONS[status] or NO_ANSWER, status)
    end
  end
  local allowed = false
  local sent, problem = pcall(function()
    allowed = Plugin.HasPermission(PluginPermissions.httpAccess)
    if not allowed then
      return
    end
    local request = HTTPRequest.new(Plugin.urls.site, "/api/" .. path)
    request:AddHeader("Authorization", "Bearer " .. key)
    if body == nil then
      request:Get(answered)
    else
      request:Post(body, answered)
    end
  end)
  if not sent then
    log("cannot ask runeui.com:", problem)
    done(nil, NO_ANSWER)
  elseif not allowed then
    done(nil, NOT_ALLOWED)
  end
end

return site
