--[[
    COGNI QUEST  ——  入口文件
    ─────────────────────────────────────────────
    状态机：
      "hub"    → Hub 主菜单
      "leaf"   → 叶子游戏
      "marine" → 海洋记忆游戏
      "ball"   → Ball Tracker 追踪游戏
--]]

UI     = require("ui")
Hub    = require("hub")
Leaf   = require("games.leaf.leaf")
Marine = require("games.marine.marine")
Ball   = require("games.ball.ball")

G = {
    screenWidth  = 1300,
    screenHeight = 800,
    gamestate    = "hub",
    totalScore   = 0,
    fontSm       = nil,
    fontMd       = nil,
    fontLg       = nil,
    fontXL       = nil,
    backgroundImg = nil,
}

function love.load()
    love.window.setMode(G.screenWidth, G.screenHeight)
    love.window.setTitle("Cogni Quest")
    math.randomseed(os.time())

    local function tryFont(path, size)
        local ok, f = pcall(love.graphics.newFont, path, size)
        return ok and f or love.graphics.newFont(size)
    end
    local pf     = "assets/pixel.ttf"
    G.fontSm     = tryFont(pf, 14)
    G.fontMd     = tryFont(pf, 20)
    G.fontLg     = tryFont(pf, 32)
    G.fontXL     = tryFont(pf, 52)
    love.graphics.setFont(G.fontMd)

    G.backgroundImg = love.graphics.newImage("assets/background.png")

    Hub:load()
    Leaf:load()
    Marine:load()
    Ball:load()
end

function love.update(dt)
    if     G.gamestate == "hub"    then Hub:update(dt)
    elseif G.gamestate == "leaf"   then Leaf:update(dt)
    elseif G.gamestate == "marine" then Marine:update(dt)
    elseif G.gamestate == "ball"   then Ball:update(dt)
    end
end

function love.draw()
    if     G.gamestate == "hub"    then Hub:draw()
    elseif G.gamestate == "leaf"   then Leaf:draw()
    elseif G.gamestate == "marine" then Marine:draw()
    elseif G.gamestate == "ball"   then Ball:draw()
    end
end

function love.keypressed(key)
    if     G.gamestate == "hub"    then Hub:keypressed(key)
    elseif G.gamestate == "leaf"   then Leaf:keypressed(key)
    elseif G.gamestate == "marine" then Marine:keypressed(key)
    elseif G.gamestate == "ball"   then Ball:keypressed(key)
    end
end

function love.mousepressed(x, y, button)
    if     G.gamestate == "hub"    then Hub:mousepressed(x, y, button)
    elseif G.gamestate == "leaf"   then Leaf:mousepressed(x, y, button)
    elseif G.gamestate == "marine" then Marine:mousepressed(x, y, button)
    elseif G.gamestate == "ball"   then Ball:mousepressed(x, y, button)
    end
end

function love.mousemoved(x, y)
    if G.gamestate == "hub" then Hub:mousemoved(x, y) end
end

-- ── iPad / touch support ─────────────────────────────────
-- Leaf: swipe gesture → directional key
-- Ball / Marine: tap → treated as mouse click (LÖVE2D maps touch to
--   mousepressed automatically on most platforms, but we add explicit
--   handlers for reliability on iOS)

local touchStart = {}   -- [id] = {x, y}
local MIN_SWIPE  = 40   -- minimum pixels to count as a swipe

function love.touchpressed(id, x, y)
    touchStart[id] = {x = x, y = y}
    -- Ball and Marine: treat tap as left-click immediately on press
    if G.gamestate == "ball"   then Ball:mousepressed(x, y, 1)   end
    if G.gamestate == "marine" then Marine:mousepressed(x, y, 1) end
    if G.gamestate == "hub"    then Hub:mousepressed(x, y, 1)    end
end

function love.touchreleased(id, x, y)
    local s = touchStart[id]
    if not s then return end

    local dx = x - s.x
    local dy = y - s.y

    if G.gamestate == "leaf" then
        -- Determine swipe direction only if distance >= MIN_SWIPE
        if math.abs(dx) < MIN_SWIPE and math.abs(dy) < MIN_SWIPE then
            -- Short tap: treat as starting the game (same as any key on start screen)
            Leaf:keypressed("space")
        elseif math.abs(dx) >= math.abs(dy) then
            -- Horizontal swipe
            if dx > 0 then
                Leaf:keypressed("d")   -- swipe right → D
            else
                Leaf:keypressed("a")   -- swipe left  → A
            end
        else
            -- Vertical swipe
            if dy > 0 then
                Leaf:keypressed("s")   -- swipe down  → S
            else
                Leaf:keypressed("w")   -- swipe up    → W
            end
        end
    end

    touchStart[id] = nil
end
