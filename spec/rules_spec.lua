-- What main.lua and every module in src keep to, so a change that breaks one fails here and not in a review. CLAUDE.md
-- has the reasons. A failure is fixed in the code, never by raising a limit here.

-- The longest function in lines, the longest paragraph of a comment in words, and how many lines in a row two places
-- may have in common.
local FUNCTION_LINES = 300
local COMMENT_WORDS = 120
local SHARED_LINES = 9
-- Words in the client's names for purchases, banking and account security. An amount to withdraw is typed in
-- MESLAYERINPUT.
local OFF_LIMITS = {}
for word in
  ([[MTX WOF TRH TREASUREHUNTER RUNECOIN RUNECOINS BOND LOYALTY PREMIER SOLOMON SUBSCRIBE SUBSCRIPTION BANK
  BANKPIN MESLAYERINPUT PASSWORD AUTHENTICATOR]]):gmatch("%a+")
do
  OFF_LIMITS[word] = true
end

-- Each file as { path, text, lines }.
local FILES = {}
for path in io.popen("ls main.lua src/*/*.lua"):lines() do
  local text = io.open(path):read("a")
  local lines = {}
  for line in text:gmatch("([^\n]*)\n") do
    lines[#lines + 1] = line
  end
  FILES[#FILES + 1] = { path = path, text = text, lines = lines }
end

-- Runs check(file, report) on each file and expects no report(line, what).
local function expectNone(check)
  local found = {}
  for _, file in ipairs(FILES) do
    check(file, function(line, what)
      found[#found + 1] = file.path .. ":" .. line .. " " .. what
    end)
  end
  assert.are.same({}, found)
end

-- Expects pattern in no file but the one at path, and the one at other when given, and calls what has it what.
local function expectOnlyIn(path, pattern, what, other)
  expectNone(function(file, report)
    for i, line in ipairs(file.path ~= path and file.path ~= other and file.lines or {}) do
      if line:match(pattern) then
        report(i, what)
      end
    end
  end)
end

describe("the code", function()
  it("names nothing to do with purchases, banking or account security", function()
    expectNone(function(file, report)
      for i, line in ipairs(file.lines) do
        for name in line:gmatch("%u[%u%d_]+") do
          for word in name:gmatch("%u+") do
            if OFF_LIMITS[word] then
              report(i, name)
            end
          end
        end
      end
    end)
  end)

  it("names every id in its data through the client's tables", function()
    expectNone(function(file, report)
      for i, line in ipairs(file.path:match("^src/data/") and file.lines or {}) do
        local number = line:gsub("%-%-.*", ""):match("%f[%w_.]%d%d%d%d+%f[^%w_.]")
        if number then
          report(i, "bare number " .. number)
        end
      end
    end)
  end)

  it("calls buffs and debuffs that, as an aura is something else in the game", function()
    expectNone(function(file, report)
      -- Text in quotes can name a saved key or a buff of the game's, and savedupgrade reads settings from before.
      for i, line in ipairs(file.path ~= "src/settings/savedupgrade.lua" and file.lines or {}) do
        if line:gsub('"[^"]*"', ""):lower():match("aura") then
          report(i, "says aura")
        end
      end
    end)
  end)

  it("builds every component through draw.new", function()
    expectOnlyIn("src/ui/draw.lua", "ui%.%u%a+%.new", "a component built outside src/ui/draw")
  end)

  it("subscribes to components and destroys them through src/ui/draw, which lets go of their callbacks", function()
    expectOnlyIn("src/ui/draw.lua", ":Destroy%(", "a component destroyed outside src/ui/draw")
    expectOnlyIn("src/ui/draw.lua", ":Subscribe%(", "a callback added outside src/ui/draw", "src/game/hovers.lua")
    expectOnlyIn("src/game/hovers.lua", ":Unsubscribe%(", "an Unsubscribe, which can close the game in a callback")
  end)

  it("draws on every canvas through src/ui/paint", function()
    expectOnlyIn("src/ui/paint.lua", "[:.]Add%u", "a canvas drawn on outside src/ui/paint")
  end)

  it("holds every press through src/ui/grab, which knows when another mouse button interrupts one", function()
    expectOnlyIn("src/ui/grab.lua", "ONRELEASE", "a press held outside src/ui/grab")
  end)

  it("scrolls everything through src/ui/scrollbar, which keeps a list on whole rows", function()
    expectOnlyIn("src/ui/scrollbar.lua", "ONSCROLLWHEEL", "a scroll outside src/ui/scrollbar")
  end)

  it("indexes no table by a bare comparison, which Lua 5.4.6 can compile to read another table", function()
    expectNone(function(file, report)
      for i, line in ipairs(file.lines) do
        local index = line:match('[%w_%)]%[([^%]"]*[=~<>]=?[^%]"]*)%]')
        if index and index:find("%s[=~<>]=?%s") and not index:find(" and ") then
          report(i, "indexes by " .. index)
        end
      end
    end)
  end)

  it("uses everything a module gives", function()
    local uses = {}
    for _, file in ipairs(FILES) do
      for name in file.text:gmatch("%.([%a_][%w_]*)") do
        uses[name] = (uses[name] or 0) + 1
      end
    end
    expectNone(function(file, report)
      local module = file.text:match("\nreturn (%a+)%s*$")
      for i, line in ipairs(module and file.lines or {}) do
        local name = line:match("^function " .. module .. "%.([%w_]+)") or line:match("^" .. module .. "%.([%w_]+) =")
        if name and uses[name] < 2 then
          report(i, module .. "." .. name .. " is used nowhere")
        end
      end
    end)
  end)

  it("keeps what two places share in one of them", function()
    local seen = {}
    expectNone(function(file, report)
      local run, last = {}, 0
      for i, line in ipairs(file.lines) do
        local code = line:match("^%s*(.-)%s*$")
        if code ~= "" and not code:match("^%-%-") then
          run[#run + 1] = code
          if #run > SHARED_LINES then
            local block = table.concat(run, "\n", #run - SHARED_LINES)
            if seen[block] and i > last + SHARED_LINES then
              report(i, "ends the same " .. SHARED_LINES + 1 .. " lines as " .. seen[block])
              last = i
            end
            seen[block] = seen[block] or file.path .. ":" .. i
          end
        end
      end
    end)
  end)

  it("closes the options before it gives the game's interfaces back, since closing them can redraw the HUD", function()
    local stop = FILES[1].text:match("\nfunction PluginShutdown%(%)(.-)\nend")
    assert.is_true(stop:find("optionsWindow.shutdown", 1, true) < stop:find("gameui.restore", 1, true))
  end)

  it("tells the options all they read of the fight", function()
    local told = io.open("main.lua"):read("a"):match("\n  state = function%(%)(.-)\n  end")
    expectNone(function(file, report)
      for i, line in ipairs(file.path:match("^src/options/") and file.lines or {}) do
        for name in line:gmatch("%f[%w]state%.(%a+)") do
          if not told:find(name .. " =", 1, true) then
            report(i, "main.lua gives no " .. name)
          end
        end
      end
    end)
  end)

  it("keeps functions and comments short enough to read", function()
    expectNone(function(file, report)
      local open, words = {}, 0
      for i, line in ipairs(file.lines) do
        local indent, code = line:match("^(%s*)(.*)$")
        if code:match("^end%f[^%w_]") and open[indent] then
          if i - open[indent] >= FUNCTION_LINES then
            report(open[indent], i - open[indent] + 1 .. " lines in a function")
          end
          open[indent] = nil
        elseif code:match("%f[%w_]function%f[^%w_]") and not code:match("%f[%w_]end%f[^%w_]") then
          open[indent] = i
        end
        local comment = code:match("^%-%-(.*)")
        words = comment and comment:match("%S") and words + select(2, comment:gsub("%S+", "")) or 0
        if words > COMMENT_WORDS then
          report(i, "a comment of over " .. COMMENT_WORDS .. " words")
          words = 0
        end
      end
    end)
  end)
end)
