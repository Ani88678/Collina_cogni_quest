--[[
    games/marine/marine.lua  ——  海洋记忆游戏模块
    ─────────────────────────────────────────────
    Sprite sheet 规格（从 HTML 导出）：
      每张图：256 × 64 px（4帧 × 64px，横向排列）
      导出时选 1× (64px) 即可
      文件名对应 animals.json 里的 image 字段

    动效：
      Normal   → 帧动画切换（180ms/帧）+ math.sin 上下浮动
      Correct  → 弹跳 + 绿色光晕扩散
      Wrong    → 左右抖动 + 红色遮罩

    文件放置：
      lib/animals.json
      assets/clownfish_spritesheet.png
      assets/blue_tang_spritesheet.png
      ... 共20张
--]]

Marine = {}
UI = UI or require("ui")

-- ── Sprite Sheet 规格 ───────────────────────────────────
local FRAME_W  = 64    -- 单帧宽度（px）
local FRAME_H  = 64    -- 单帧高度（px）
local FRAME_N  = 4     -- 帧数
local FRAME_DT = 0.18  -- 每帧持续时间（秒）
local SCALE    = 2.0   -- 显示缩放（64px × 2 = 128px 显示）

-- ── 动效常数 ────────────────────────────────────────────
local SWIM_AMP   = 8
local SWIM_FREQ  = 1.5
local BOUNCE_H   = 36
local BOUNCE_DUR = 0.55
local SHAKE_AMP  = 16
local SHAKE_FREQ = 5
local SHAKE_DUR  = 0.40

-- ── 内部状态 ────────────────────────────────────────────
Marine.substate           = "intro"
Marine.score              = 0
Marine.highScore          = 0
Marine.timer              = 3
Marine.timerMax           = 3
Marine.showPreviousOnLeft = true

Marine.animals            = {}   -- { name, cn, img, quads }
Marine.previousAnimal     = nil
Marine.prePreviousAnimal  = nil
Marine.currentAnimal      = nil
Marine.animalX1           = 0
Marine.animalY1           = 0
Marine.animalX2           = 0
Marine.animalY2           = 0

Marine.paused        = false
Marine.flashRed      = false
Marine.flashTimer    = 0
Marine.flashDuration = 0.35
Marine.hp            = 3
-- combo
Marine.combo         = 0
Marine.comboPopTimer = 0
Marine.comboDuration = 0.8

-- ── FishAnim 构造 ────────────────────────────────────────
local function newAnim(phase)
    return {
        phase     = phase or 0,
        time      = phase or 0,
        frameTime = 0,
        frame     = 0,
        state     = "swim",
        stTimer   = 0,
        offsetY   = 0,
        shakeX    = 0,
        bounceY   = 0,
        scaleX    = 1,
        scaleY    = 1,
        glowR     = 0,
        glowA     = 0,
        wrongA    = 0,
    }
end

Marine.animL = newAnim(0)
Marine.animR = newAnim(1.1)

-- ── 资源 ────────────────────────────────────────────────
local correctSound
local json = require("lib.dkjson")

-- ── load ────────────────────────────────────────────────
function Marine:load()
    local ok, src = pcall(love.audio.newSource, "assets/correct.ogg", "static")
    correctSound = ok and src or nil

    local contents = love.filesystem.read("lib/animals.json")
    if not contents then error("Cannot read lib/animals.json") end
    local data, _, err = json.decode(contents)
    if not data then error("Cannot parse animals.json: " .. tostring(err)) end

    for _, a in ipairs(data) do
        local img   = love.graphics.newImage(a.image)
        -- 预生成4个 Quad（避免每帧 newQuad）
        local quads = {}
        for f = 0, FRAME_N - 1 do
            quads[f] = love.graphics.newQuad(
                f * FRAME_W, 0, FRAME_W, FRAME_H,
                img:getWidth(), img:getHeight()
            )
        end
        table.insert(self.animals, {
            name  = a.name,
            cn    = a.cn or a.name,
            img   = img,
            quads = quads,
        })
    end
end

-- ── startFresh ──────────────────────────────────────────
function Marine:startFresh()
    self.score              = 0
    self.timer              = self.timerMax
    self.flashRed           = false
    self.flashTimer         = 0
    self.paused             = false
    self.hp                 = 3
    self.combo              = 0
    self.comboPopTimer      = 0
    self.previousAnimal     = nil
    self.prePreviousAnimal  = nil
    self.showPreviousOnLeft = math.random() < 0.5
    self.currentAnimal      = self:getRandom()
    self.substate           = "intro"
    self.animL              = newAnim(0)
    self.animR              = newAnim(1.1)
    self.animalX1, self.animalY1,
    self.animalX2, self.animalY2 = self:getPositions()
end

-- ── update ──────────────────────────────────────────────
function Marine:update(dt)
    if self.paused then return end

    -- combo 弹出计时
    if self.comboPopTimer > 0 then
        self.comboPopTimer = self.comboPopTimer - dt
    end

    if self.flashRed then
        self.flashTimer = self.flashTimer + dt
        self:updateAnim(self.animL, dt)
        self:updateAnim(self.animR, dt)
        if self.flashTimer >= self.flashDuration then
            self.flashRed   = false
            self.flashTimer = 0
            if self.hp <= 0 then
                self.substate = "gameover"
                self:saveCSV()
            else
                -- 还有血：重置 timer，继续当前轮
                self.timer = self.timerMax
            end
        end
        return
    end

    if self.substate == "gameover" then return end

    -- intro / first 단계: 타이머 없이 클릭 대기
    if self.substate == "intro" or self.substate == "first" then
        self:updateAnim(self.animL, dt)
        return
    end

    if self.substate == "playing" then
        self.timer = self.timer - dt
        if self.timer <= 0 then
            self.timer = self.timerMax  -- 立刻重置，防止下帧重复触发
            self:triggerWrong(self.animL)
            self:triggerWrong(self.animR)
            self.hp    = self.hp - 1
            self.combo = 0
            self.flashRed   = true
            self.flashTimer = 0
        end
    end

    self:updateAnim(self.animL, dt)
    self:updateAnim(self.animR, dt)
end

-- ── 单个 anim 更新 ───────────────────────────────────────
function Marine:updateAnim(a, dt)
    a.time    = a.time + dt
    a.stTimer = a.stTimer + dt

    -- 帧切换（始终进行）
    a.frameTime = a.frameTime + dt
    if a.frameTime >= FRAME_DT then
        a.frameTime = a.frameTime - FRAME_DT
        a.frame     = (a.frame + 1) % FRAME_N
    end

    if a.state == "swim" then
        local s   = math.sin(a.time * SWIM_FREQ * math.pi * 2)
        a.offsetY = s * SWIM_AMP
        a.shakeX  = 0
        a.bounceY = 0
        a.scaleX  = 1
        a.scaleY  = 1
        a.glowA   = 0
        a.wrongA  = 0

    elseif a.state == "correct" then
        local t   = math.min(a.stTimer / BOUNCE_DUR, 1)
        a.bounceY = -math.sin(t * math.pi) * BOUNCE_H
        -- 挤压拉伸
        if t < 0.3 then
            local p  = t / 0.3
            a.scaleY = 1 + math.sin(p * math.pi) * 0.28
            a.scaleX = 1 - math.sin(p * math.pi) * 0.10
        elseif t < 0.65 then
            local p  = (t - 0.3) / 0.35
            a.scaleY = 1 - math.sin(p * math.pi) * 0.18
            a.scaleX = 1 + math.sin(p * math.pi) * 0.08
        else
            local p  = (t - 0.65) / 0.35
            a.scaleY = 1 + math.sin(p * math.pi) * 0.06
            a.scaleX = 1
        end
        a.glowR  = 20 + t * 80
        a.glowA  = math.max(0, 1 - t * 1.6)
        a.wrongA = 0
        -- 游动叠加
        a.offsetY = math.sin(a.time * SWIM_FREQ * math.pi * 2) * 4
        if t >= 1 then
            a.state   = "swim"
            a.stTimer = 0
            a.bounceY = 0
            a.scaleX  = 1
            a.scaleY  = 1
            a.glowA   = 0
        end

    elseif a.state == "wrong" then
        local t  = math.min(a.stTimer / SHAKE_DUR, 1)
        a.shakeX = math.sin(t * SHAKE_FREQ * math.pi * 2) * SHAKE_AMP * (1 - t)
        a.wrongA = math.max(0, 1 - t * 2.5)
        a.bounceY = 0
        a.scaleX  = 1
        a.scaleY  = 1
        a.glowA   = 0
        if t >= 1 then
            a.state   = "swim"
            a.stTimer = 0
            a.shakeX  = 0
            a.wrongA  = 0
        end
    end
end

-- ── 触发动效 ─────────────────────────────────────────────
function Marine:triggerCorrect(a)
    a.state   = "correct"
    a.stTimer = 0
end

function Marine:triggerWrong(a)
    a.state   = "wrong"
    a.stTimer = 0
end

-- ── draw ────────────────────────────────────────────────
function Marine:draw()
    local sx = G.screenWidth  / G.backgroundImg:getWidth()
    local sy = G.screenHeight / G.backgroundImg:getHeight()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(G.backgroundImg, 0, 0, 0, sx, sy)

    if self.flashRed then
        local a = 0.6 * (1 - self.flashTimer / self.flashDuration)
        love.graphics.setColor(1, 0.1, 0.1, a)
        love.graphics.rectangle("fill", 0, 0, G.screenWidth, G.screenHeight)
    end

    if self.substate == "gameover" then
        self:drawGameOver()
        return
    end

    -- intro: 교재 패널
    if self.substate == "intro" then
        local lines = {
            {"Step 1 -- A single animal appears. Memorize it.",      0.90, 0.92, 0.95},
            {"Step 2 -- Two animals appear. Click the one",          0.90, 0.92, 0.95},
            {"         you saw in the previous round.",              0.90, 0.92, 0.95},
            {"A timer counts down -- click before time runs out!",   1.00, 0.85, 0.43},
        }
        if self.highScore > 0 then
            table.insert(lines, {"Best:  " .. self.highScore,        1.00, 0.85, 0.43})
        end
        UI.drawStartPanel("MARINE  MEMORY", lines, "Click to start")
        if self.paused then UI.drawPause() end
        return
    end

    if self.substate == "first" then
        -- 동물 1마리 먼저 표시 (기억해야 할 동물)
        local iw = FRAME_W * SCALE
        local ih = FRAME_H * SCALE
        local ax = (G.screenWidth  - iw) / 2
        local ay = (G.screenHeight - ih) / 2
        self:drawFish(self.currentAnimal, ax, ay, self.animL)

        -- 간단한 안내 (상단 반투명 배너만, 타이머 없음)
        local cx = G.screenWidth / 2
        local bW, bH = 420, 44
        local bX = cx - bW/2
        local bY = 20
        -- love.graphics.setColor(0, 0, 0, 0.50)
        -- love.graphics.rectangle("fill", bX, bY, bW, bH, 6, 6)
        love.graphics.setColor(1, 1, 1, 0.90)
        love.graphics.setFont(G.fontSm)
        local t1 = "Memorize this animal — Click to continue"
        love.graphics.print(t1, cx - G.fontSm:getWidth(t1)/2, bY + (bH - G.fontSm:getHeight())/2)

        -- H 힌트만 (HUD 전체 아님)
        love.graphics.setColor(1, 1, 1, 0.40)
        love.graphics.print("H", G.screenWidth - 26, 16)
        love.graphics.setFont(G.fontMd)

        if self.paused then UI.drawPause() end
        return
    end

    -- playing 단계: HUD + 타이머 바 + 동물 2마리
    self:drawHUD()

    if self.substate == "playing" then
        local lA = self.showPreviousOnLeft and self.previousAnimal or self.currentAnimal
        local rA = self.showPreviousOnLeft and self.currentAnimal  or self.previousAnimal
        local lx = self.showPreviousOnLeft and self.animalX1 or self.animalX2
        local ly = self.showPreviousOnLeft and self.animalY1 or self.animalY2
        local rx = self.showPreviousOnLeft and self.animalX2 or self.animalX1
        local ry = self.showPreviousOnLeft and self.animalY2 or self.animalY1
        self:drawFish(lA, lx, ly, self.animL)
        self:drawFish(rA, rx, ry, self.animR)
    end
end

-- ── 绘制单条鱼（sprite sheet 帧动画 + 动效）─────────────
function Marine:drawFish(animal, x, y, a)
    local dw = FRAME_W * SCALE * a.scaleX
    local dh = FRAME_H * SCALE * a.scaleY
    local cx = x + FRAME_W * SCALE / 2 + a.shakeX
    local cy = y + FRAME_H * SCALE / 2 + a.offsetY + a.bounceY

    -- 绿色光晕（前两轮才显示，score<2 对应第1-2次答题前）
    if a.glowA > 0 and self.score <= 2 then
        love.graphics.setColor(0.25, 1.0, 0.4, a.glowA * 0.55)
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", cx, cy, a.glowR)
        love.graphics.setColor(0.25, 1.0, 0.4, a.glowA * 0.20)
        love.graphics.circle("line", cx, cy, a.glowR * 0.55)
        love.graphics.setLineWidth(1)
    end

    -- 鱼本体（sprite sheet 当前帧）
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(
        animal.img,
        animal.quads[a.frame],
        cx, cy,
        0,                        -- 旋转（swim 动效已用 offsetY 代替旋转）
        SCALE * a.scaleX,
        SCALE * a.scaleY,
        FRAME_W / 2,              -- 原图中心 ox
        FRAME_H / 2               -- 原图中心 oy
    )

    -- 红色遮罩
    if a.wrongA > 0 then
        love.graphics.setColor(1, 0.08, 0.08, a.wrongA * 0.52)
        love.graphics.draw(
            animal.img,
            animal.quads[a.frame],
            cx, cy, 0,
            SCALE * a.scaleX, SCALE * a.scaleY,
            FRAME_W / 2, FRAME_H / 2
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

-- ── keypressed ──────────────────────────────────────────
function Marine:keypressed(key)
    if key == "h" then self:returnToHub(); return end
    if key == "escape" or key == "p" then
        if self.substate == "first" or self.substate == "playing" then
            self.paused = not self.paused
        end
        return
    end
end

-- ── mousepressed ────────────────────────────────────────
function Marine:mousepressed(x, y, button)
    if button ~= 1 then return end
    if self.flashRed then return end

    if self.paused then
        local hit = UI.hitPauseButtons(x, y)
        if hit == "resume"  then self.paused = false
        elseif hit == "restart" then self.paused = false; self:startFresh()
        elseif hit == "hub"     then self:returnToHub()
        end
        return
    end

    if UI.hitPause(x, y) and
       (self.substate == "first" or self.substate == "playing") then
        self.paused = true
        return
    end

    if self.substate == "gameover" then
        local hit = UI.hitGameOver(x, y)
        if hit == "restart" then self:startFresh()
        elseif hit == "hub" then self:returnToHub()
        end
        return
    end

    -- intro: 클릭하면 동물 보여주는 first 단계로
    if self.substate == "intro" then
        self.substate = "first"
        return
    end

    -- first: 클릭하면 게임 시작 (2마리 등장)
    if self.substate == "first" then
        self:advanceToPlaying()
        return
    end

    if self.substate == "playing" then
        self:handlePlayClick(x, y)
    end
end

-- ── 点击判断 ─────────────────────────────────────────────
function Marine:handlePlayClick(mx, my)
    local lx = self.showPreviousOnLeft and self.animalX1 or self.animalX2
    local ly = self.showPreviousOnLeft and self.animalY1 or self.animalY2
    local rx = self.showPreviousOnLeft and self.animalX2 or self.animalX1
    local ry = self.showPreviousOnLeft and self.animalY2 or self.animalY1
    local lA = self.showPreviousOnLeft and self.previousAnimal or self.currentAnimal
    local rA = self.showPreviousOnLeft and self.currentAnimal  or self.previousAnimal

    local hitLeft  = self:hitTest(mx, my, lx, ly)
    local hitRight = self:hitTest(mx, my, rx, ry)

    if not hitLeft and not hitRight then return end

    local clickedPrev = (hitLeft  and lA == self.previousAnimal)
                     or (hitRight and rA == self.previousAnimal)

    if clickedPrev then
        self.score = self.score + 1
        if self.score > self.highScore then self.highScore = self.score end
        if correctSound then correctSound:stop(); correctSound:play() end
        -- combo
        self.combo = self.combo + 1
        if self.combo >= 3 then
            self.comboPopTimer = self.comboDuration
        end
        self:triggerCorrect(self.animL)
        self:triggerCorrect(self.animR)
        self.prePreviousAnimal  = self.previousAnimal
        self.previousAnimal     = self.currentAnimal
        self.currentAnimal      = self:getExcluding(self.previousAnimal, self.prePreviousAnimal)
        self.showPreviousOnLeft = math.random() < 0.5
        self.timer              = self.timerMax
        self.animalX1, self.animalY1,
        self.animalX2, self.animalY2 = self:getPositions()
    else
        self:triggerWrong(self.animL)
        self:triggerWrong(self.animR)
        self.hp    = self.hp - 1
        self.combo = 0   -- 答错重置 combo
        if self.hp <= 0 then
            self.flashRed   = true
            self.flashTimer = 0
        else
            self.flashRed   = true
            self.flashTimer = 0
        end
    end
end

-- ── 辅助 ─────────────────────────────────────────────────
function Marine:advanceToPlaying()
    self.prePreviousAnimal  = self.previousAnimal
    self.previousAnimal     = self.currentAnimal
    self.currentAnimal      = self:getExcluding(self.previousAnimal, self.prePreviousAnimal)
    self.substate           = "playing"
    self.showPreviousOnLeft = math.random() < 0.5
    self.timer              = self.timerMax
    self.animL              = newAnim(0)
    self.animR              = newAnim(1.1)
    self.animalX1, self.animalY1,
    self.animalX2, self.animalY2 = self:getPositions()
end

function Marine:returnToHub()
    G.totalScore = G.totalScore + self.score
    G.gamestate  = "hub"
end

function Marine:hitTest(mx, my, x, y)
    local w = FRAME_W * SCALE
    local h = FRAME_H * SCALE
    return mx >= x and mx <= x + w and my >= y and my <= y + h
end

function Marine:getRandom()
    return self.animals[math.random(#self.animals)]
end

function Marine:getExcluding(e1, e2)
    local c
    if #self.animals <= 2 then
        repeat c = self:getRandom() until c ~= e1
    else
        repeat c = self:getRandom() until c ~= e1 and c ~= e2
    end
    return c
end

-- ── 难度分级位置（基于显示尺寸）────────────────────────
function Marine:getPositions()
    local w    = FRAME_W * SCALE
    local h    = FRAME_H * SCALE
    local pad  = 60
    local maxX = G.screenWidth  - w - pad
    local maxY = G.screenHeight - h - 40
    local minX = pad
    local minY = 180
    local minGap = w + 40
    local x1, y1, x2, y2

    if self.score < 15 then
        -- 固定距离，但随机决定哪边是 x1 哪边是 x2
        -- 这样 previousAnimal 和 currentAnimal 各自随机出现在左或右
        local xLeft  = 220
        local xRight = G.screenWidth - w - 220
        local yMid   = (G.screenHeight - h) / 2
        if math.random() < 0.5 then
            x1, y1 = xLeft,  yMid
            x2, y2 = xRight, yMid
        else
            x1, y1 = xRight, yMid
            x2, y2 = xLeft,  yMid
        end
    elseif self.score < 30 then
        repeat
            x1 = math.random(minX, maxX)
            x2 = math.random(minX, maxX)
        until math.abs(x1 - x2) > minGap
        y1 = (G.screenHeight - h) / 2
        y2 = (G.screenHeight - h) / 2
    elseif self.score < 50 then
        local sy = math.random(minY, maxY)
        repeat
            x1 = math.random(minX, maxX)
            x2 = math.random(minX, maxX)
        until math.abs(x1 - x2) > minGap
        y1, y2 = sy, sy
    else
        repeat
            x1 = math.random(minX, maxX)
            x2 = math.random(minX, maxX)
            y1 = math.random(minY, maxY)
            y2 = math.random(minY, maxY)
        until math.abs(x1-x2) > minGap
           or math.abs(y1-y2) > h + 30
    end
    return x1, y1, x2, y2
end

-- ── HUD ─────────────────────────────────────────────────
function Marine:drawHUD()
    local timeLeft = math.max(0, self.timer)
    local progress = timeLeft / self.timerMax

    UI.drawHUD(self.score)

    -- HP 爱心
    love.graphics.setFont(G.fontSm)
    for i = 1, 3 do
        if i <= self.hp then
            love.graphics.setColor(1, 0.20, 0.30, 1)
        else
            love.graphics.setColor(0.40, 0.40, 0.40, 0.50)
        end
        love.graphics.print("\226\153\165", 14 + (i-1)*22, 36)
    end

    -- Combo 弹出
    self:drawCombo()

    -- 计时条
    local barH = 8
    local barY = G.screenHeight - barH - 8
    local barW = G.screenWidth  - 40
    local barX = 20
    local pw   = barW * progress

    love.graphics.setColor(0.08, 0.08, 0.12, 0.80)
    love.graphics.rectangle("fill", barX, barY, barW, barH)
    if     timeLeft < 1.0 then love.graphics.setColor(1, 0.15, 0.15, 0.95)
    elseif timeLeft < 2.0 then love.graphics.setColor(1, 0.55, 0.05, 0.95)
    else                       love.graphics.setColor(0.15, 0.9, 0.3, 0.95) end
    love.graphics.rectangle("fill", barX,           barY, pw/2, barH)
    love.graphics.rectangle("fill", barX+barW-pw/2, barY, pw/2, barH)

    if self.paused then UI.drawPause() end
end

-- ── Combo 弹出（和 leaf 一致）────────────────────────────
function Marine:drawCombo()
    if self.combo < 3 or self.comboPopTimer <= 0 then return end
    local t    = self.comboPopTimer / self.comboDuration
    local a    = math.min(1, t / 0.3)
    local yOff = -(1-t) * 30
    local s    = self.combo .. "x  COMBO!"
    love.graphics.setFont(G.fontLg)
    local sw = G.fontLg:getWidth(s)
    love.graphics.setColor(0, 0, 0, a*0.5)
    love.graphics.print(s, G.screenWidth/2 - sw/2 + 2, 160 + yOff + 2)
    if     self.combo >= 10 then love.graphics.setColor(1, 0.3, 1, a)
    elseif self.combo >= 6  then love.graphics.setColor(1, 0.6, 0.1, a)
    else                         love.graphics.setColor(0.3, 1, 0.5, a) end
    love.graphics.print(s, G.screenWidth/2 - sw/2, 160 + yOff)
    love.graphics.setFont(G.fontMd)
end

-- ── Game Over ────────────────────────────────────────────
function Marine:drawGameOver()
    UI.drawGameOver(self.score, self.highScore)
end

-- ── 保存 CSV ─────────────────────────────────────────────
function Marine:saveCSV()
    local lines = {"score", tostring(self.score)}
    love.filesystem.write("marine_score" .. self.score .. ".csv",
        table.concat(lines, "\n"))
end

return Marine
