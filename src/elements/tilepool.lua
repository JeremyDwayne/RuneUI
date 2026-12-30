-- The tiles of a cooldown bar, each a src/elements/cooldowntile built as the bar first needs it, with what its look and
-- models need: labels with an edge of their own, an icon that can zoom, which takes a layer each, and a prayer's ring.
local cooldowntile = require("src/elements/cooldowntile")

local tilepool = {}

-- A pool on layer. show(i) runs for tooltip as the mouse enters tile i, and swipe() says whether a tile is built with
-- the global cooldown's wipe. Returns:
--
-- - tiles, those built so far, and layers, the cooldowntile.layers they are on, nil until the client has room for them.
-- - hover, the src/ui/tooltip hover of those tiles.
-- - build(n) builds up to n, or as many as the client allows, and returns how many of the n there are.
-- - need(edges, clips, rings) has the ones built from now on take these, dropping those built without.
-- - restyle(edges) drops the tiles whose labels have an edge they no longer need or lack one, or that were built for
--   another swipe. Returns whether it did.
-- - drop() destroys every tile, for build to make again.
-- - retry() lets build ask again for tiles the client refused.
function tilepool.create(layer, tooltip, show, swipe)
  local tiles = {}
  local pool = { tiles = tiles, hover = tooltip.hover({}, show) }
  local edged, clipped, ringed = false, false, false
  -- The number of tiles asked for when the client last refused one, so a full pool is tried again only for another.
  local refusedFor = nil

  function pool.drop()
    for i = #tiles, 1, -1 do
      cooldowntile.destroy(tiles[i])
      tiles[i] = nil
    end
    refusedFor = nil
    pool.hover.clear()
    pool.hover = tooltip.hover({}, show)
  end

  function pool.need(edges, clips, rings)
    if edges and not edged or clips and not clipped or rings and not ringed then
      edged, clipped, ringed = edged or edges, clipped or clips, ringed or rings
      pool.drop()
    end
  end

  function pool.restyle(edges)
    edged = edges
    local first = tiles[1]
    if first == nil or first.edged == edged and (first.swipe ~= nil) == swipe() then
      return false
    end
    pool.drop()
    return true
  end

  function pool.build(n)
    if refusedFor ~= n then
      refusedFor = nil
    end
    while #tiles < n and refusedFor == nil do
      pool.layers = pool.layers or cooldowntile.layers(layer)
      local parts = pool.layers and cooldowntile.create(pool.layers, edged, clipped, swipe(), ringed)
      if parts == nil then
        refusedFor = n
      else
        tiles[#tiles + 1] = parts
        pool.hover.add(parts)
      end
    end
    return math.min(n, #tiles)
  end

  function pool.retry()
    refusedFor = nil
  end

  return pool
end

return tilepool
