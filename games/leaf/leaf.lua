--[[
    games/leaf/leaf.lua  ——  叶子游戏模块
    ─────────────────────────────────────────────
    内部子状态：
      "start"    → 开始界面（按任意键进入）
      "playing"  → 游戏进行中
      "gameover" → 游戏结束
    
    通过 G.gamestate = "hub" 返回主菜单。
--]]

Leaf = {}
UI = UI or require("ui")

-- ── 내부状態 ────────────────────────────────────────────
Leaf.substate     = "start"
Leaf.paused       = false
Leaf.score        = 0
Leaf.highScore    = 0
Leaf.combo        = 0
Leaf.isNewRecord  = false
Leaf.reactionTimes = {}
Leaf.roundStartTime = 0

Leaf.leaves         = {}
Leaf.currentType    = {}
Leaf.ripples        = {}
Leaf.leafFadeState  = "normal"
Leaf.leafFadeTime   = 0
Leaf.leafFadeAlpha  = 1
Leaf.reactionTimer  = 0
Leaf.maxReactionTime = 0

Leaf.flashRed       = false
Leaf.flashTimer     = 0
Leaf.flashDuration  = 0.3
Leaf.gameoverPending = false
Leaf.hp             = 3

Leaf.comboPopTimer  = 0
Leaf.comboDuration  = 0.6
Leaf.scorePopTimer  = 0
Leaf.scorePopDur    = 0.4

-- ── 资源 ────────────────────────────────────────────────
local leafGreenImg, leafRedImg, rippleSheet
local rippleQuads      = {}
local RFW, RFH, RFC    = 32, 32, 6   -- ripple frame width/height/count
local COLORS           = {"green", "red"}

local diffLevels = {
    { threshold=0,  label="Easy",   r=0.3, g=1.0, b=0.4 },
    { threshold=10, label="Normal", r=1.0, g=0.9, b=0.2 },
    { threshold=25, label="Hard",   r=1.0, g=0.5, b=0.1 },
    { threshold=45, label="HELL",   r=1.0, g=0.2, b=0.2 },
}

-- ── load（只调用一次）───────────────────────────────────
local correctSound

function Leaf:load()
    local ok, src = pcall(love.audio.newSource, "assets/correct.ogg", "static")
    correctSound = ok and src or nil
    leafGreenImg = love.graphics.newImage("assets/leaf_green.png")
    leafRedImg   = love.graphics.newImage("assets/leaf_red.png")
    rippleSheet  = love.graphics.newImage("assets/ripple_sheet.png")
    for i = 0, RFC - 1 do
        rippleQuads[i] = love.graphics.newQuad(
            i * RFW, 0, RFW, RFH,
            rippleSheet:getWidth(), rippleSheet:getHeight()
        )
    end
end

-- ── startFresh（Hub 点击 PLAY 时调用）───────────────────
function Leaf:startFresh()
    self.substate       = "start"
    self.score          = 0
    self.combo          = 0
    self.isNewRecord    = false
    self.reactionTimes  = {}
    self.leafFadeState  = "normal"
    self.leafFadeAlpha  = 1
    self.flashRed       = false
    self.flashTimer     = 0
    self.gameoverPending = false
    self.paused          = false
    self.comboPopTimer  = 0
    self.scorePopTimer  = 0
    self.hp             = 3
    self:resetGroup(10)
end

-- ── update ──────────────────────────────────────────────
function Leaf:update(dt)
    if self.paused then return end
    if self.comboPopTimer > 0 then self.comboPopTimer = self.comboPopTimer - dt end
    if self.scorePopTimer > 0 then self.scorePopTimer = self.scorePopTimer - dt end

    -- 红色闪烁结束后判断
    if self.flashRed then
        self.flashTimer = self.flashTimer + dt
        if self.flashTimer >= self.flashDuration then
            self.flashRed  = false
            self.flashTimer = 0
            if self.gameoverPending then
                self.gameoverPending = false
                if self.hp <= 0 then
                    self.substate = "gameover"
                    self:saveCSV()
                else
                    -- 还有血：重置计时器继续游戏
                    self:resetGroup(10)
                end
            end
        end
        return
    end

    if self.substate == "start"    then return end
    if self.substate == "gameover" then return end

    -- 倒计时
    if self.leafFadeState == "normal" then
        self.reactionTimer = self.reactionTimer - dt
        if self.reactionTimer <= 0 then
            -- 超时扣血，不直接 gameover
            self.hp              = self.hp - 1
            self.combo           = 0
            self.flashRed        = true
            self.flashTimer      = 0
            self.gameoverPending = true
            return
        end
    end

    -- 叶子淡出
    if self.leafFadeState == "fading" then
        self.leafFadeTime  = self.leafFadeTime + dt
        self.leafFadeAlpha = math.max(0, 1 - self.leafFadeTime / 0.5)
        if self.leafFadeTime >= 0.5 then
            self.leafFadeState = "normal"
            self.leafFadeTime  = 0
            self.leafFadeAlpha = 1
            self:resetGroup(10)
            return
        end
    end

    -- 叶子移动
    if self.leafFadeState == "normal" then
        local spd = 120
        local mv  = self.currentType.move
        for _, lf in ipairs(self.leaves) do
            if     mv == 0 then lf.y = lf.y - dt * spd
            elseif mv == 2 then lf.y = lf.y + dt * spd
            elseif mv == 3 then lf.x = lf.x - dt * spd
            elseif mv == 1 then lf.x = lf.x + dt * spd
            end
            local W, H = G.screenWidth, G.screenHeight
            if lf.x < 0 then lf.x = W end
            if lf.x > W then lf.x = 0 end
            if lf.y < 0 then lf.y = H end
            if lf.y > H then lf.y = 0 end
        end
    end

    -- ripple
    for i = #self.ripples, 1, -1 do
        local r = self.ripples[i]
        r.time  = r.time + dt
        r.frame = math.floor(r.time * 12)
        r.alpha = math.max(0, 1 - r.time / r.lifetime)
        if r.time >= r.lifetime or r.frame >= RFC then
            table.remove(self.ripples, i)
        end
    end
end

-- ── draw ────────────────────────────────────────────────
function Leaf:draw()
    -- 背景
    local sx = G.screenWidth  / G.backgroundImg:getWidth()
    local sy = G.screenHeight / G.backgroundImg:getHeight()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(G.backgroundImg, 0, 0, 0, sx, sy)

    -- 开始界面
    if self.substate == "start" then
        self:drawStartScreen()
        return
    end

    -- 红色闪烁遮罩
    if self.flashRed then
        local a = 0.55 * (1 - self.flashTimer / self.flashDuration)
        love.graphics.setColor(1, 0.1, 0.1, a)
        love.graphics.rectangle("fill", 0, 0, G.screenWidth, G.screenHeight)
    end

    -- 叶子 & 涟漪
    for _, lf in ipairs(self.leaves) do
        self:drawSprite(lf.x, lf.y, self.currentType.point, self.currentType.color)
    end
    for _, rp in ipairs(self.ripples) do
        self:drawRipple(rp)
    end

    if self.substate == "playing"  then
        UI.drawHUD(self.score)
        -- HP hearts (matching ball/marine style)
        love.graphics.setFont(G.fontSm)
        for i = 1, 3 do
            if i <= self.hp then
                love.graphics.setColor(1, 0.20, 0.30, 1)
            else
                love.graphics.setColor(0.40, 0.40, 0.40, 0.45)
            end
            love.graphics.print("\226\153\165", 14 + (i-1)*22, 36)
        end
        love.graphics.setFont(G.fontMd)
        self:drawTimerBar()
        self:drawCombo()
    end
    if self.substate == "gameover" then self:drawGameOver() end
    if self.paused then UI.drawPause() end
end

-- ── keypressed ──────────────────────────────────────────
function Leaf:keypressed(key)
    if key == "h" then self:returnToHub(); return end
    if key == "escape" or key == "p" then
        if self.substate == "playing" then
            self.paused = not self.paused
        end
        return
    end
    if self.paused then return end

    if self.substate == "start" then
        self:beginPlaying()
        return
    end

    if self.substate == "gameover" then
        if key == "r" then self:beginPlaying() end
        return
    end

    if self.substate ~= "playing" or self.leafFadeState == "fading" or self.flashRed then return end

    local matched = false
    local ct = self.currentType
    if ct.color == "green" then
        if     key=="w" and ct.point==0 then matched=true
        elseif key=="d" and ct.point==1 then matched=true
        elseif key=="s" and ct.point==2 then matched=true
        elseif key=="a" and ct.point==3 then matched=true
        end
    elseif ct.color == "red" then
        if     key=="w" and ct.move==0 then matched=true
        elseif key=="d" and ct.move==1 then matched=true
        elseif key=="s" and ct.move==2 then matched=true
        elseif key=="a" and ct.move==3 then matched=true
        end
    end

    if matched then
        self:spawnRipples()
        self.score = self.score + 1
        self.combo = self.combo + 1
        if self.score > self.highScore then
            self.highScore  = self.score
            self.isNewRecord = true
        end
        table.insert(self.reactionTimes, love.timer.getTime() - self.roundStartTime)
        self.scorePopTimer = self.scorePopDur
        if self.combo >= 3 then
            self.comboPopTimer = self.comboDuration
            if correctSound then correctSound:stop(); correctSound:play() end
        end
        self.leafFadeState = "fading"
        self.leafFadeTime  = 0
    else
        self.hp              = self.hp - 1
        self.combo           = 0
        self.flashRed        = true
        self.flashTimer      = 0
        self.gameoverPending = true
    end
end

-- ── mousepressed ────────────────────────────────────────
function Leaf:mousepressed(x, y, button)
    if button ~= 1 then return end

    -- 일시정지 패널 클릭
    if self.paused then
        local hit = UI.hitPauseButtons(x, y)
        if hit == "resume"  then self.paused = false
        elseif hit == "restart" then self.paused = false; self:beginPlaying()
        elseif hit == "hub"     then self:returnToHub()
        end
        return
    end

    -- 일시정지 버튼 클릭
    if self.substate == "playing" and UI.hitPause(x, y) then
        self.paused = true
        return
    end

    if self.substate == "gameover" then
        local hit = UI.hitGameOver(x, y)
        if hit == "restart" then self:beginPlaying()
        elseif hit == "hub" then self:returnToHub()
        end
        return
    end

    if self.substate == "start" then
        self:beginPlaying()
    end
end

-- ── 内部方法 ─────────────────────────────────────────────
function Leaf:beginPlaying()
    self.substate      = "playing"
    self.score         = 0
    self.combo         = 0
    self.isNewRecord   = false
    self.reactionTimes = {}
    self.leafFadeState = "normal"
    self.leafFadeAlpha = 1
    self.flashRed      = false
    self.flashTimer    = 0
    self.gameoverPending = false
    self.paused          = false
    self.comboPopTimer  = 0
    self.scorePopTimer  = 0
    self.hp             = 3
    self:resetGroup(10)
end

function Leaf:returnToHub()
    G.totalScore = G.totalScore + self.score
    G.gamestate  = "hub"
end

function Leaf:getDifficulty()
    local res = diffLevels[1]
    for _, d in ipairs(diffLevels) do
        if self.score >= d.threshold then res = d end
    end
    return res
end

function Leaf:getReactionTime(s)
    return 0.8 + 2.5 * math.exp(-0.05 * s)
end

function Leaf:isPositionValid(x, y, minDist)
    for _, pos in ipairs(self.leaves) do
        local dx = x - pos.x
        local dy = y - pos.y
        if math.sqrt(dx*dx + dy*dy) < minDist then return false end
    end
    return true
end

function Leaf:resetGroup(n)
    self.currentType = {
        point = love.math.random(0, 3),
        move  = love.math.random(0, 3),
        color = COLORS[love.math.random(1, 2)]
    }
    self.leaves = {}
    for i = 1, n do
        local x, y, tries = 0, 0, 0
        repeat
            x = love.math.random(100, G.screenWidth  - 100)
            y = love.math.random(100, G.screenHeight - 100)
            tries = tries + 1
        until self:isPositionValid(x, y, 120) or tries >= 100
        table.insert(self.leaves, {x=x, y=y})
    end
    self.maxReactionTime = self:getReactionTime(self.score)
    self.reactionTimer   = self.maxReactionTime
    self.roundStartTime  = love.timer.getTime()
end

function Leaf:spawnRipples()
    for _, lf in ipairs(self.leaves) do
        table.insert(self.ripples, {
            x=lf.x, y=lf.y, frame=0, time=0, alpha=1, lifetime=0.5
        })
    end
end

function Leaf:saveCSV()
    if #self.reactionTimes == 0 then return end
    local lines = {"round,reactionTime"}
    for i, t in ipairs(self.reactionTimes) do
        table.insert(lines, i .. "," .. string.format("%.4f", t))
    end
    love.filesystem.write("leaf_score" .. self.score .. ".csv", table.concat(lines, "\n"))
end

-- ── 绘制函数 ─────────────────────────────────────────────
function Leaf:drawSprite(x, y, direction, color)
    local img = color == "green" and leafGreenImg or leafRedImg
    love.graphics.setColor(1, 1, 1, self.leafFadeAlpha)
    love.graphics.draw(img, x, y, direction * math.pi/2, 3, 3,
        img:getWidth()/2, img:getHeight()/2)
end

function Leaf:drawRipple(rp)
    if rp.frame >= RFC then return end
    love.graphics.setColor(1, 1, 1, rp.alpha)
    love.graphics.draw(rippleSheet, rippleQuads[rp.frame],
        rp.x, rp.y, 0, 3, 3, RFW/2, RFH/2)
end

function Leaf:drawStartScreen()
    local lines = {
        {"GREEN leaf  --  press the key it POINTS toward",  0.30, 1.00, 0.40},
        {"RED leaf    --  press the key it MOVES toward",   1.00, 0.35, 0.35},
        {"W = Up   A = Left   S = Down   D = Right",        0.90, 0.92, 0.95},
        {"React before the timer runs out!",                1.00, 0.85, 0.43},
    }
    if self.highScore > 0 then
        table.insert(lines, {"Best:  " .. self.highScore,  1.00, 0.85, 0.43})
    end
    UI.drawStartPanel("LEAF  REFLEX", lines, "Press any key to start")
end

-- ── 타이머 바만 남김 (HUD는 UI.drawHUD로) ───────────────
function Leaf:drawTimerBar()
    local W, H    = G.screenWidth, G.screenHeight
    local timeLeft = math.max(0, self.reactionTimer)
    local barH = 8
    local barY = H - barH - 8
    local barW = W - 40
    local barX = 20
    local prog = math.max(0, timeLeft / self.maxReactionTime)
    local pw   = barW * prog

    love.graphics.setColor(0.08, 0.08, 0.12, 0.80)
    love.graphics.rectangle("fill", barX, barY, barW, barH)
    if     timeLeft < 1.0 then love.graphics.setColor(1, 0.15, 0.15, 0.95)
    elseif timeLeft < 2.0 then love.graphics.setColor(1, 0.55, 0.05, 0.95)
    elseif timeLeft < 3.0 then love.graphics.setColor(1, 0.92, 0.10, 0.95)
    else                       love.graphics.setColor(0.15, 0.9, 0.3, 0.95) end
    love.graphics.rectangle("fill", barX,           barY, pw / 2, barH)
    love.graphics.rectangle("fill", barX+barW-pw/2, barY, pw / 2, barH)
end

function Leaf:drawCombo()
    if self.combo < 3 or self.comboPopTimer <= 0 then return end
    local t   = self.comboPopTimer / self.comboDuration
    local a   = math.min(1, t/0.3)
    local yOff = -(1-t)*30
    local s   = self.combo .. "x  COMBO!"
    love.graphics.setFont(G.fontLg)
    local sw = G.fontLg:getWidth(s)
    love.graphics.setColor(0,0,0,a*0.5)
    love.graphics.print(s, G.screenWidth/2-sw/2+2, 160+yOff+2)
    if     self.combo >= 10 then love.graphics.setColor(1,0.3,1,a)
    elseif self.combo >= 6  then love.graphics.setColor(1,0.6,0.1,a)
    else                         love.graphics.setColor(0.3,1,0.5,a) end
    love.graphics.print(s, G.screenWidth/2-sw/2, 160+yOff)
    love.graphics.setFont(G.fontMd)
end

function Leaf:drawGameOver()
    UI.drawGameOver(self.score, self.highScore)
end

function Leaf:drawGraph(gX, gY, gW, gH)
    love.graphics.setColor(0.03, 0.08, 0.16, 1)
    love.graphics.rectangle("fill", gX, gY, gW, gH, 6, 6)
    love.graphics.setColor(0.2, 0.5, 0.8, 0.4)
    love.graphics.rectangle("line", gX, gY, gW, gH, 6, 6)

    love.graphics.setFont(G.fontSm)
    love.graphics.setColor(0.55, 0.82, 1.0, 0.85)
    love.graphics.print("Reaction Time", gX+8, gY+6)

    local maxT, minT, sumT = 0, math.huge, 0
    for _, t in ipairs(self.reactionTimes) do
        if t > maxT then maxT = t end
        if t < minT then minT = t end
        sumT = sumT + t
    end
    local avgT = sumT / #self.reactionTimes
    if maxT == minT then maxT = minT + 0.1 end

    local range  = maxT - minT
    local padTop = 26
    local innerH = gH - padTop - 8
    local scaleX = gW / math.max(1, #self.reactionTimes - 1)
    local scaleY = innerH / range

    love.graphics.setColor(0.2, 0.35, 0.55, 0.5)
    for i = 1, 3 do
        local gy = gY + padTop + (innerH/3)*i
        love.graphics.line(gX+2, gy, gX+gW-2, gy)
    end

    local pts = {}
    for i = 1, #self.reactionTimes do
        table.insert(pts, gX + (i-1)*scaleX)
        table.insert(pts, gY + padTop + innerH - (self.reactionTimes[i]-minT)*scaleY)
    end
    if #pts >= 4 then
        love.graphics.setColor(0.2, 0.85, 1.0, 1)
        love.graphics.setLineWidth(2)
        love.graphics.line(pts)
        love.graphics.setLineWidth(1)
    end
    for i = 1, #self.reactionTimes do
        local px = gX + (i-1)*scaleX
        local py = gY + padTop + innerH - (self.reactionTimes[i]-minT)*scaleY
        love.graphics.setColor(1,1,1,1)
        love.graphics.circle("fill", px, py, 3)
        love.graphics.setColor(0.15,0.55,0.95,1)
        love.graphics.circle("line", px, py, 4.5)
    end

    local sY = gY + gH + 8
    love.graphics.setColor(0.8,0.8,0.8,1)
    love.graphics.print("Rounds: "..#self.reactionTimes,                    gX,      sY)
    love.graphics.setColor(0.4,1,0.6,1)
    love.graphics.print("Avg: "  ..string.format("%.2f",avgT).."s",        gX+105,  sY)
    love.graphics.setColor(0.3,0.9,1.0,1)
    love.graphics.print("Best: " ..string.format("%.2f",minT).."s",        gX+225,  sY)
    love.graphics.setColor(1,0.5,0.5,1)
    love.graphics.print("Worst: "..string.format("%.2f",maxT).."s",        gX+345,  sY)

    love.graphics.setFont(G.fontMd)
end

return Leaf
