-- The client's web requests for specs, set as the HTTPRequest, Plugin and PluginPermissions globals. Returns the fake:
-- allowed is whether the game gives RuneUI its permission, sent lists the requests sent since reset(), each { url,
-- method, body, headers }, and answer(status, data) answers the last of them, as with no answer at all for status 0. An
-- answer without data has none.
local web = { allowed = true, sent = {} }

function web.reset()
  web.allowed, web.sent = true, {}
end

_G.Plugin = {
  urls = { site = "https://runeui.com" },
  HasPermission = function(permission)
    return permission == "httpAccess" and web.allowed
  end,
}
_G.PluginPermissions = { httpAccess = "httpAccess" }

_G.HTTPRequest = {
  new = function(base, path)
    local request = { url = base .. path, headers = {}, responseCode = 0 }
    local done = nil
    local function send(method, body, answered)
      assert(done == nil, "the request is active")
      done = answered
      request.method, request.body = method, body
      web.sent[#web.sent + 1] = request
    end
    function request:AddHeader(key, value)
      assert(done == nil, "the request is active")
      self.headers[key] = value
    end
    function request.Get(_, answered)
      send("GET", nil, answered)
    end
    function request.Post(_, body, answered)
      assert(type(body) == "string", "stack index 2, expected string")
      send("POST", body, answered)
    end
    function request:answer(status, data)
      self.responseCode, self.data = status, data
      done(self)
    end
    return request
  end,
}

function web.answer(status, data)
  web.sent[#web.sent]:answer(status, data)
end

return web
