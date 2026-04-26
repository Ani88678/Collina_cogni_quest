--[[
    games/ball/ball.lua  ——  Ball Tracker 追踪游戏模块
    ─────────────────────────────────────────────────────
    脑叶靶向：顶叶（Multiple Object Tracking，视觉空间追踪）

    游戏流程：共 10 轮，全部通过后胜利
      1. SHOW    阶段（2s）── 球静止
                              第1轮：目标球金色 + 金色编号（指引）
                              第2-10轮：所有球同色蓝色，目标球只显示白色编号
      2. TRACK   阶段      ── 编号消失，所有球弹射运动（时长随轮次递增）
      3. ANSWER  阶段      ── 球停止，玩家按 1→2→3→4 顺序点击
      答对→下一轮  答错/超时→gameover  10轮全对→complete

    难度曲线（轮次 1-10 线性递增）：
      speed:      160 → 400 px/s
      trackDur:   2.5 → 7.0 s
      totalBalls: 8（轮1-4）/ 10（轮5-7）/ 12（轮8-10）

    位置继承：每轮开始时球保持上一轮结束的位置，只重新指定4个目标球
--]]

Ball = {}
UI = UI or require("ui")

-- ── 常量 ────────────────────────────────────────────────
local BALL_R       = 14
local BOX_PAD_BASE = 60
local FLASH_DUR    = 0.35
local TOTAL_ROUNDS = 10
local correctSound     -- combo 音效

-- ── 模式配置 ─────────────────────────────────────────────
local MODES = {
    easy   = { label="EASY",   col={0.25,0.85,0.40} },
    normal = { label="NORMAL", col={1.00,0.75,0.10} },
    hard   = { label="HARD",   col={1.00,0.30,0.30} },
}

-- ══════════════════════════════════════════════════════════
-- 难度系统：跨局 level + 局内 round 双维度
-- ══════════════════════════════════════════════════════════
--
-- 一局 = 10轮（round 1-10）
-- 10轮全通 → 该模式 level +1（各模式独立，Game Over 不升）
-- level 无上限，越来越难
--
-- 分工：
--   speed + showDur  ← mode + level（跨局，每局固定）
--   answerDur + boxPad + trackDur + totalBalls ← mode + round（局内变化）
--
-- level 1 起点（面向普通成年人，Easy 对新手也可完成）：
--   Easy:   speed=60,  showDur=3.5s  每级 speed+15, showDur-0.15s
--   Normal: speed=80,  showDur=3.0s  每级 speed+20, showDur-0.12s
--   Hard:   speed=110, showDur=2.5s  每级 speed+25, showDur-0.10s
-- ══════════════════════════════════════════════════════════

-- ── 1. 答题时限（局内 round 变化）──────────────────────
local function getAnswerDur(mode, round)
    if mode == "hard" then
        local t = (round - 1) / (TOTAL_ROUNDS - 1)
        return 10.0 - t * 6.0    -- 10s → 4s
    elseif mode == "normal" then
        return 8.0
    else
        return 10.0
    end
end

-- ── 2. 活动边框（局内 round 变化）──────────────────────
local function getBoxPad(mode, round)
    if mode == "easy" then
        return BOX_PAD_BASE
    elseif mode == "normal" then
        local t = (round - 1) / (TOTAL_ROUNDS - 1)
        return BOX_PAD_BASE + math.floor(t * 180)
    else
        local t = (round - 1) / (TOTAL_ROUNDS - 1)
        return BOX_PAD_BASE + math.floor(t * 240)
    end
end

-- ── 3+4. 球速+记忆时长跨局基准（随 level 提升）──────────
local function getLevelBase(mode, level)
    if mode == "easy" then
        return math.min(60  + (level-1)*15, 200),
               math.max(3.5 - (level-1)*0.15, 2.0)
    elseif mode == "normal" then
        return math.min(80  + (level-1)*20, 300),
               math.max(3.0 - (level-1)*0.12, 1.5)
    else
        return math.min(110 + (level-1)*25, 400),
               math.max(2.5 - (level-1)*0.10, 1.0)
    end
end

-- ── 综合难度（传入 mode + round + level）────────────────
local function getRoundDiff(mode, round, level)
    local t = (round - 1) / (TOTAL_ROUNDS - 1)
    local e = t * t   -- ease-in

    local baseSpeed, baseShow = getLevelBase(mode, level)
    local speed, showDur, trackDur, totalBalls

    if mode == "easy" then
        speed    = math.floor(baseSpeed + e * 20)
        showDur  = math.max(baseShow - e * 0.3, 2.0)
        trackDur = 2.0 + t * 2.5
        if     round <= 5 then totalBalls = 8
        elseif round <= 9 then totalBalls = 10
        else                   totalBalls = 12 end

    elseif mode == "normal" then
        speed    = math.floor(baseSpeed + e * 30)
        showDur  = math.max(baseShow - e * 0.4, 1.5)
        trackDur = 2.0 + e * 4.0
        if     round <= 2 then totalBalls = 8
        elseif round <= 6 then totalBalls = 10
        elseif round <= 9 then totalBalls = 12
        else                   totalBalls = 14 end

    else  -- hard
        speed    = math.floor(baseSpeed + e * 40)
        showDur  = math.max(baseShow - e * 0.4, 1.0)
        trackDur = 2.5 + e * 4.5
        if     round <= 2 then totalBalls = 8
        elseif round <= 4 then totalBalls = 10
        elseif round <= 8 then totalBalls = 12
        else                   totalBalls = 14 end
    end

    return { speed=speed, trackDur=trackDur, showDur=showDur, totalBalls=totalBalls }
end
-- ── 状态 ────────────────────────────────────────────────
Ball.substate        = "start"
Ball.mode            = "normal"
Ball.round           = 1
Ball.score           = 0
Ball.hp              = 3
Ball.highScore       = { easy=0, normal=0, hard=0 }
Ball.level           = { easy=1, normal=1, hard=1 }  -- 各模式独立 level
Ball.timer           = 0
Ball.balls           = {}
Ball.nextToClick     = 1
Ball.reactionTimes   = {}
Ball.answerStartTime = 0
Ball.flashRed        = false
Ball.flashTimer      = 0
Ball.particles       = {}
Ball.paused          = false
-- combo
Ball.combo           = 0
Ball.comboPopTimer   = 0
Ball.comboDuration   = 0.8
-- 轮末反馈
Ball.roundFeedback   = false     -- 全部答完后显示反馈
Ball.roundFeedTimer  = 0
Ball.roundFeedDur    = 0.6       -- 反馈持续时间，之后才进下一轮
-- 答错后显示正确答案
Ball.showCorrect     = false
Ball.showCorrectTimer= 0
Ball.showCorrectDur  = 1.2       -- 显示正确答案时长

-- ── load ────────────────────────────────────────────────
function Ball:load()
    local ok, src = pcall(love.audio.newSource, "assets/correct.ogg", "static")
    correctSound = ok and src or nil
end

-- ── startFresh（从 Hub 进入时调用）─────────────────────
function Ball:startFresh()
    self.substate        = "start"
    self.mode            = "normal"
    self.round           = 1
    self.score           = 0
    self.hp              = 3
    self.timer           = 0
    self.balls           = {}
    self.nextToClick     = 1
    self.reactionTimes   = {}
    self.flashRed        = false
    self.flashTimer      = 0
    self.particles       = {}
    self.paused          = false
    self.combo           = 0
    self.comboPopTimer   = 0
    self.roundFeedback   = false
    self.roundFeedTimer  = 0
    self.showCorrect     = false
    self.showCorrectTimer= 0
    -- level 保留不重置（跨局持久）
end

-- ── 当前边框 padding ─────────────────────────────────────
function Ball:boxPad()
    return getBoxPad(self.mode, self.round)
end

-- ── 当前答题时限 ─────────────────────────────────────────
function Ball:answerDur()
    return getAnswerDur(self.mode, self.round)
end

-- ── getDiff ─────────────────────────────────────────────
function Ball:getDiff()
    return getRoundDiff(self.mode, self.round, self.level[self.mode] or 1)
end

-- ── assignTargets：在现有球里随机选4个作目标球 ──────────
function Ball:assignTargets()
    local n = #self.balls
    for _, b in ipairs(self.balls) do
        b.isTarget     = false
        b.label        = 0
        b.answered     = false
        b.wrong        = false
        b.wrongTimer   = 0
        b.revealTarget = false   -- 清除上一轮的正确答案高亮
    end
    -- Fisher-Yates shuffle，取前4个
    local idx = {}
    for i = 1, n do idx[i] = i end
    for i = n, 2, -1 do
        local j = love.math.random(1, i)
        idx[i], idx[j] = idx[j], idx[i]
    end
    for k = 1, 4 do
        self.balls[idx[k]].isTarget = true
        self.balls[idx[k]].label    = k
    end
    self.nextToClick = 1
end

-- ── spawnBalls ──────────────────────────────────────────
--   balls 为空 → 第1轮，全新生成
--   balls 非空 → 继承位置，补足新球数量，重新分配目标
function Ball:spawnBalls()
    local d    = self:getDiff()
    local n    = d.totalBalls
    local pad  = self:boxPad()
    local W    = G.screenWidth  - pad * 2
    local H    = G.screenHeight - pad * 2
    local minD = BALL_R * 3

    if #self.balls == 0 then
        -- 首轮：全新生成
        for i = 1, n do
            local x, y, tries = 0, 0, 0
            repeat
                x = pad + BALL_R + love.math.random(0, W - BALL_R * 2)
                y = pad + BALL_R + love.math.random(0, H - BALL_R * 2)
                tries = tries + 1
                local ok = true
                for _, b in ipairs(self.balls) do
                    local dx, dy = x - b.x, y - b.y
                    if dx*dx + dy*dy < minD*minD then ok=false; break end
                end
                if ok then break end
            until tries > 200
            local angle = love.math.random() * math.pi * 2
            table.insert(self.balls, {
                x=x, y=y,
                vx=math.cos(angle)*d.speed, vy=math.sin(angle)*d.speed,
                isTarget=false, label=0, answered=false,
                wrong=false, wrongTimer=0,
            })
        end
    else
        -- 后续轮：保留位置，更新速度；若球数增加则补充
        for _, b in ipairs(self.balls) do
            local angle = love.math.random() * math.pi * 2
            b.vx = math.cos(angle) * d.speed
            b.vy = math.sin(angle) * d.speed
        end
        for i = #self.balls + 1, n do
            local x, y, tries = 0, 0, 0
            repeat
                x = pad + BALL_R + love.math.random(0, W - BALL_R * 2)
                y = pad + BALL_R + love.math.random(0, H - BALL_R * 2)
                tries = tries + 1
                local ok = true
                for _, b in ipairs(self.balls) do
                    local dx, dy = x - b.x, y - b.y
                    if dx*dx + dy*dy < minD*minD then ok=false; break end
                end
                if ok then break end
            until tries > 200
            local angle = love.math.random() * math.pi * 2
            table.insert(self.balls, {
                x=x, y=y,
                vx=math.cos(angle)*d.speed, vy=math.sin(angle)*d.speed,
                isTarget=false, label=0, answered=false,
                wrong=false, wrongTimer=0,
            })
        end
    end

    self:assignTargets()
end

-- ── update ──────────────────────────────────────────────
function Ball:update(dt)
    if self.paused then return end

    -- combo 弹出计时
    if self.comboPopTimer > 0 then
        self.comboPopTimer = self.comboPopTimer - dt
    end

    -- 答错后显示正确答案计时
    if self.showCorrect then
        self.showCorrectTimer = self.showCorrectTimer - dt
        if self.showCorrectTimer <= 0 then
            self.showCorrect = false
            -- 扣血后再进入 gameover 判断（已在 handleClick 里处理）
        end
        -- 更新粒子
        for i = #self.particles, 1, -1 do
            local pt = self.particles[i]
            pt.x = pt.x + pt.vx * dt
            pt.y = pt.y + pt.vy * dt
            pt.life = pt.life - dt
            if pt.life <= 0 then table.remove(self.particles, i) end
        end
        return
    end

    -- 轮末反馈计时
    if self.roundFeedback then
        self.roundFeedTimer = self.roundFeedTimer - dt
        if self.roundFeedTimer <= 0 then
            self.roundFeedback = false
            if self.round >= TOTAL_ROUNDS then
                -- 10轮全通 → 升级！
                self.level[self.mode] = (self.level[self.mode] or 1) + 1
                self.substate = "complete"
                self:saveCSV()
            else
                self.round = self.round + 1
                self:beginRound()
            end
        end
        return
    end

    if self.flashRed then
        self.flashTimer = self.flashTimer + dt
        if self.flashTimer >= FLASH_DUR then
            self.flashRed   = false
            self.flashTimer = 0
            if self.hp <= 0 then
                self.substate = "gameover"
                self:saveCSV()
            else
                -- 还有血：重置当前轮
                self:beginRound()
            end
        end
        return
    end

    for i = #self.particles, 1, -1 do
        local pt = self.particles[i]
        pt.x    = pt.x + pt.vx * dt
        pt.y    = pt.y + pt.vy * dt
        pt.life = pt.life - dt
        if pt.life <= 0 then table.remove(self.particles, i) end
    end

    for _, b in ipairs(self.balls) do
        if b.wrong and b.wrongTimer > 0 then
            b.wrongTimer = b.wrongTimer - dt
            if b.wrongTimer <= 0 then b.wrong = false end
        end
    end

    if self.substate == "start"
    or self.substate == "gameover"
    or self.substate == "complete" then return end

    self.timer = self.timer - dt

    if self.substate == "show" then
        if self.timer <= 0 then
            self.substate = "track"
            self.timer    = self:getDiff().trackDur
        end
        return
    end

    if self.substate == "track" then
        self:updateBalls(dt)
        if self.timer <= 0 then
            for _, b in ipairs(self.balls) do b.vx, b.vy = 0, 0 end
            self.substate        = "answer"
            self.timer           = self:answerDur()
            self.answerStartTime = love.timer.getTime()
        end
        return
    end

    if self.substate == "answer" then
        if self.timer <= 0 then
            -- 超时：显示正确答案，扣血
            self:revealCorrectAndDeduct()
        end
        return
    end
end

-- ── 答错/超时：高亮正确答案，扣血 ─────────────────────────
function Ball:revealCorrectAndDeduct()
    -- 高亮所有未答对的目标球
    for _, b in ipairs(self.balls) do
        if b.isTarget and not b.answered then
            b.wrong      = true
            b.wrongTimer = self.showCorrectDur + 0.1
            -- 让正确的目标球显示金色（在 drawBalls 中判断 b.revealTarget）
            b.revealTarget = true
        end
    end
    self.hp              = self.hp - 1
    self.combo           = 0   -- 答错重置 combo
    self.showCorrect     = true
    self.showCorrectTimer= self.showCorrectDur
    self.flashRed        = true
    self.flashTimer      = 0
end


function Ball:updateBalls(dt)
    local pad = self:boxPad()
    local bx1 = pad + BALL_R
    local by1 = pad + BALL_R
    local bx2 = G.screenWidth  - pad - BALL_R
    local by2 = G.screenHeight - pad - BALL_R

    for _, b in ipairs(self.balls) do
        b.x = b.x + b.vx * dt
        b.y = b.y + b.vy * dt
    end
    for _, b in ipairs(self.balls) do
        if b.x <= bx1 then b.x = bx1; b.vx =  math.abs(b.vx) end
        if b.x >= bx2 then b.x = bx2; b.vx = -math.abs(b.vx) end
        if b.y <= by1 then b.y = by1; b.vy =  math.abs(b.vy) end
        if b.y >= by2 then b.y = by2; b.vy = -math.abs(b.vy) end
    end

    local n = #self.balls
    for i = 1, n - 1 do
        for j = i + 1, n do
            local a, bv = self.balls[i], self.balls[j]
            local dx, dy = bv.x - a.x, bv.y - a.y
            local dist   = math.sqrt(dx*dx + dy*dy)
            if dist < BALL_R * 2 and dist > 0 then
                local overlap = BALL_R * 2 - dist
                local nx, ny  = dx/dist, dy/dist
                a.x  = a.x  - nx * overlap * 0.5
                a.y  = a.y  - ny * overlap * 0.5
                bv.x = bv.x + nx * overlap * 0.5
                bv.y = bv.y + ny * overlap * 0.5
                local dot = (bv.vx-a.vx)*nx + (bv.vy-a.vy)*ny
                if dot < 0 then
                    a.vx  = a.vx  + dot * nx;  a.vy  = a.vy  + dot * ny
                    bv.vx = bv.vx - dot * nx;  bv.vy = bv.vy - dot * ny
                end
            end
        end
    end
end

-- ── draw ────────────────────────────────────────────────
function Ball:draw()
    local sx = G.screenWidth  / G.backgroundImg:getWidth()
    local sy = G.screenHeight / G.backgroundImg:getHeight()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(G.backgroundImg, 0, 0, 0, sx, sy)

    if self.flashRed then
        local a = 0.6 * (1 - self.flashTimer / FLASH_DUR)
        love.graphics.setColor(1, 0.1, 0.1, a)
        love.graphics.rectangle("fill", 0, 0, G.screenWidth, G.screenHeight)
    end

    if self.substate == "start"    then self:drawStart();    return end
    if self.substate == "gameover" then self:drawGameOver(); return end
    if self.substate == "complete" then self:drawComplete(); return end

    -- 游戏区域边框（普通/困难模式随轮次缩小）
    local pad   = self:boxPad()
    local modeC = MODES[self.mode].col
    -- 简单模式绿边，普通黄边，困难红边，且随轮次加深
    local alpha = 0.4 + 0.35 * ((self.round-1)/(TOTAL_ROUNDS-1))
    love.graphics.setColor(modeC[1], modeC[2], modeC[3], alpha)
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", pad, pad,
        G.screenWidth - pad*2, G.screenHeight - pad*2, 4, 4)
    love.graphics.setLineWidth(1)

    for _, pt in ipairs(self.particles) do
        local a = pt.life / pt.maxLife
        love.graphics.setColor(pt.r, pt.g, pt.b, a)
        love.graphics.rectangle("fill", pt.x-2, pt.y-2, 4, 4)
    end

    self:drawBalls()
    self:drawHUD()
    if self.paused then UI.drawPause() end
end

-- ── drawBalls ────────────────────────────────────────────
function Ball:drawBalls()
    local isRound1Show = (self.round == 1) and (self.substate == "show")

    for _, b in ipairs(self.balls) do
        -- 基础色：白色（在蓝色背景上对比度最高）
        local r, g, bv = 0.95, 0.95, 0.95
        if b.answered then r, g, bv = 0.20, 0.85, 0.30 end  -- 答对：绿色
        if b.wrong    then r, g, bv = 1.0,  0.20, 0.20 end  -- 答错：红色
        -- 答错后显示正确答案：未答对的目标球高亮金色
        if b.revealTarget and not b.answered then
            r, g, bv = 1.0, 0.82, 0.20
        end
        -- 第1轮 show 阶段：目标球金色
        if isRound1Show and b.isTarget then
            r, g, bv = 1.0, 0.82, 0.20
        end

        love.graphics.setColor(0, 0, 0, 0.35)
        love.graphics.circle("fill", b.x+2, b.y+3, BALL_R)
        love.graphics.setColor(r, g, bv, 1)
        love.graphics.circle("fill", b.x, b.y, BALL_R)
        love.graphics.setColor(1, 1, 1, 0.45)
        love.graphics.circle("fill", b.x-BALL_R*0.3, b.y-BALL_R*0.3, BALL_R*0.35)
        -- 深色轮廓：在蓝色背景上让白球边界清晰
        love.graphics.setColor(0.08, 0.12, 0.20, 1.0)
        love.graphics.setLineWidth(2.5)
        love.graphics.circle("line", b.x, b.y, BALL_R)
        love.graphics.setLineWidth(1)

        -- SHOW 阶段显示编号（目标球）
        if self.substate == "show" and b.isTarget then
            love.graphics.setFont(G.fontMd)
            local lbl = tostring(b.label)
            local lw  = G.fontMd:getWidth(lbl)
            local lh  = G.fontMd:getHeight()
            love.graphics.setColor(0.05, 0.10, 0.18, 0.85)
            love.graphics.rectangle("fill", b.x-lw/2-3, b.y-lh/2-2, lw+6, lh+4, 2, 2)
            -- 第1轮金色编号，后续白色
            love.graphics.setColor(isRound1Show and 1.0 or 1, isRound1Show and 0.9 or 1, isRound1Show and 0.20 or 1, 1)
            love.graphics.print(lbl, b.x-lw/2, b.y-lh/2)
        end

        -- ANSWER 阶段：已答对的球绿色 + 显示编号
        if self.substate == "answer" and b.answered then
            love.graphics.setFont(G.fontMd)
            local lbl = tostring(b.label)
            local lw  = G.fontMd:getWidth(lbl)
            local lh  = G.fontMd:getHeight()
            love.graphics.setColor(0.05, 0.15, 0.05, 0.85)
            love.graphics.rectangle("fill", b.x-lw/2-3, b.y-lh/2-2, lw+6, lh+4, 2, 2)
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.print(lbl, b.x-lw/2, b.y-lh/2)
        end

        -- ANSWER 阶段：下一个要点的球脉冲边框（仅第1轮）
        if self.round == 1 and self.substate == "answer" and not b.answered
            and b.isTarget and b.label == self.nextToClick then
            local pulse = 0.6 + 0.4 * math.sin(love.timer.getTime() * 6)
            love.graphics.setColor(1, 0.85, 0.20, pulse)
            love.graphics.setLineWidth(3)
            love.graphics.circle("line", b.x, b.y, BALL_R+5)
            love.graphics.setLineWidth(1)
        end
    end
    love.graphics.setFont(G.fontMd)
end

-- ── HUD ─────────────────────────────────────────────────
function Ball:drawHUD()
    local W     = G.screenWidth
    local H     = G.screenHeight
    local tLeft = math.max(0, self.timer)
    local d     = self:getDiff()

    UI.drawHUD(self.score)

    -- 轮次进度圆点（上方居中）
    local dotR   = 6
    local dotGap = 16
    local totalDotW = TOTAL_ROUNDS * (dotR*2) + (TOTAL_ROUNDS-1) * dotGap
    local dotX0     = W/2 - totalDotW/2
    local dotY      = 18
    for i = 1, TOTAL_ROUNDS do
        local cx = dotX0 + (i-1) * (dotR*2 + dotGap) + dotR
        if i < self.round then
            love.graphics.setColor(0.20, 0.85, 0.30, 1)
            love.graphics.circle("fill", cx, dotY, dotR)
        elseif i == self.round then
            local pulse = 0.75 + 0.25 * math.sin(love.timer.getTime() * 4)
            love.graphics.setColor(0.90, 0.90, 0.90, pulse)
            love.graphics.circle("fill", cx, dotY, dotR + 1)
        else
            love.graphics.setColor(0.30, 0.35, 0.40, 0.50)
            love.graphics.setLineWidth(1.2)
            love.graphics.circle("line", cx, dotY, dotR)
            love.graphics.setLineWidth(1)
        end
    end

    -- HP 爱心 + 当前 level（左上角）
    love.graphics.setFont(G.fontSm)
    for i = 1, 3 do
        if i <= self.hp then
            love.graphics.setColor(1, 0.20, 0.30, 1)
        else
            love.graphics.setColor(0.40, 0.40, 0.40, 0.50)
        end
        love.graphics.print("\226\153\165", 14 + (i-1)*22, 36)
    end
    -- level 标签（爱心右边）
    local lv = self.level[self.mode] or 1
    local mc = MODES[self.mode].col
    love.graphics.setColor(mc[1], mc[2], mc[3], 0.80)
    love.graphics.print("Lv." .. lv, 14 + 3*22 + 6, 36)

    -- 答题进度 1234 圆点（轮次圆点正下方居中，仅 answer 阶段）
    if self.substate == "answer" then
        love.graphics.setFont(G.fontSm)
        local indR   = 10
        local indGap = 14
        local indTotalW = 4*(indR*2) + 3*indGap
        local indX0     = W/2 - indTotalW/2 + indR
        local indY      = dotY + dotR + 2 + indR + 6

        for k = 1, 4 do
            local done = false
            for _, b in ipairs(self.balls) do
                if b.label == k and b.answered then done=true; break end
            end
            local sx = indX0 + (k-1)*(indR*2 + indGap)
            local sy = indY
            if done then
                love.graphics.setColor(0.20, 0.85, 0.30, 1)
                love.graphics.circle("fill", sx, sy, indR)
            elseif k == self.nextToClick then
                local pulse = 0.7 + 0.3 * math.sin(love.timer.getTime() * 6)
                love.graphics.setColor(1, 0.85, 0.20, pulse)
                love.graphics.circle("fill", sx, sy, indR)
            else
                love.graphics.setColor(0.35, 0.40, 0.45, 0.55)
                love.graphics.setLineWidth(1.2)
                love.graphics.circle("line", sx, sy, indR)
                love.graphics.setLineWidth(1)
            end
            love.graphics.setColor(0, 0, 0, 0.85)
            local ns = tostring(k)
            love.graphics.print(ns, sx - G.fontSm:getWidth(ns)/2, sy - G.fontSm:getHeight()/2)
        end
    end

    -- Combo 弹出
    self:drawCombo()

    -- 计时条（下方双端收缩）
    local barH = 8
    local barY = H - barH - 8
    local barW = W - 40
    local barX = 20
    local maxT = (self.substate=="show") and d.showDur
              or (self.substate=="track") and d.trackDur
              or self:answerDur()
    local prog = math.max(0, tLeft / maxT)
    local pw   = barW * prog

    love.graphics.setColor(0.08, 0.08, 0.12, 0.80)
    love.graphics.rectangle("fill", barX, barY, barW, barH)
    if     tLeft < 1.5 then love.graphics.setColor(1, 0.15, 0.15, 0.95)
    elseif tLeft < 3.0 then love.graphics.setColor(1, 0.55, 0.05, 0.95)
    else                    love.graphics.setColor(0.15, 0.9, 0.3, 0.95) end
    love.graphics.rectangle("fill", barX,           barY, pw/2, barH)
    love.graphics.rectangle("fill", barX+barW-pw/2, barY, pw/2, barH)

    love.graphics.setFont(G.fontMd)
end

-- ── Combo 弹出（和 leaf 一致）────────────────────────────
function Ball:drawCombo()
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

-- ── 开始界面 ─────────────────────────────────────────────
function Ball:drawStart()
    local W  = G.screenWidth
    local H  = G.screenHeight
    local cx = W / 2

    -- 全屏深色背景
    love.graphics.setColor(0.04, 0.10, 0.20, 1)
    love.graphics.rectangle("fill", 0, 0, W, H)

    -- 顶部金色标题栏（全宽）
    local hH = 64
    love.graphics.setColor(1.00, 0.85, 0.43, 1)
    love.graphics.rectangle("fill", 0, 0, W, hH)
    love.graphics.setColor(0.80, 0.60, 0.00, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(0, hH, W, hH)
    love.graphics.setLineWidth(1)
    love.graphics.setFont(G.fontLg)
    love.graphics.setColor(0.35, 0.23, 0.00, 1)
    local title = "BALL  TRACKER"
    love.graphics.print(title, cx - G.fontLg:getWidth(title)/2,
        (hH - G.fontLg:getHeight())/2)

    -- 教程说明（垂直居中，和 leaf/marine 一致）
    local lines = {
        {0.90, 0.92, 0.95, "(1) SHOW   -- 4 target balls are highlighted. Memorize them."},
        {0.90, 0.92, 0.95, "(2) TRACK  -- all balls look the same and start moving."},
        {0.90, 0.92, 0.95, "(3) ANSWER -- balls stop. Click targets in order: 1, 2, 3, 4."},
        {1.00, 0.85, 0.43, "Round 1: targets glow gold as a hint. Round 2-10: memory only."},
    }

    -- 竖向模式按钮（三个）
    local btnW = math.min(520, W - 120)
    local btnH = 60
    local gap  = 10
    local bx   = cx - btnW/2

    -- 计算垂直居中（和 UI.drawStartPanel 逻辑一致）
    local lineH  = 32
    local totalH = #lines * lineH + 20 + 3*(btnH+gap) - gap + 40
    local startY = hH + (H - hH - totalH) / 2

    love.graphics.setFont(G.fontSm)
    local textY = startY
    for _, ln in ipairs(lines) do
        love.graphics.setColor(ln[1], ln[2], ln[3], 1)
        local lw = G.fontSm:getWidth(ln[4])
        love.graphics.print(ln[4], cx - lw/2, textY)
        textY = textY + lineH
    end

    local by0 = textY + 20

    local modeOrder = {"easy", "normal", "hard"}
    local modeInfo  = {
        easy   = {sub = "Relaxed pace / arena fixed"},
        normal = {sub = "Faster / arena shrinks"},
        hard   = {sub = "Time pressure / arena shrinks"},
    }

    for i, modeKey in ipairs(modeOrder) do
        local by  = by0 + (i-1) * (btnH + gap)
        local col = MODES[modeKey].col
        local sel = (self.mode == modeKey)
        local lv  = self.level[modeKey] or 1

        -- 배경
        if sel then
            love.graphics.setColor(col[1], col[2], col[3], 0.88)
        else
            love.graphics.setColor(col[1]*0.12, col[2]*0.12, col[3]*0.12, 0.88)
        end
        love.graphics.rectangle("fill", bx, by, btnW, btnH, 6, 6)

        -- 테두리
        love.graphics.setColor(col[1], col[2], col[3], sel and 1.0 or 0.35)
        love.graphics.setLineWidth(sel and 2.5 or 1.0)
        love.graphics.rectangle("line", bx, by, btnW, btnH, 6, 6)
        love.graphics.setLineWidth(1)

        -- 左：모드명 + 부제목（垂直居中于按钮）
        local tc = sel and {0.05,0.05,0.05} or {col[1],col[2],col[3]}
        love.graphics.setColor(tc[1], tc[2], tc[3], 1)
        love.graphics.setFont(G.fontMd)
        local labelH = G.fontMd:getHeight()
        local subH   = G.fontSm:getHeight()
        local totalTH = labelH + 4 + subH
        local labelY  = by + (btnH - totalTH) / 2
        love.graphics.print(MODES[modeKey].label, bx + 18, labelY)

        local sc = sel and {0.10,0.10,0.10} or {0.65,0.65,0.70}
        love.graphics.setColor(sc[1], sc[2], sc[3], 0.90)
        love.graphics.setFont(G.fontSm)
        love.graphics.print(modeInfo[modeKey].sub, bx + 18, labelY + labelH + 4)

        -- 右：只显示 Lv.（去掉 Best）
        local lvStr = "Lv." .. lv
        local lvW   = G.fontSm:getWidth(lvStr)
        love.graphics.setColor(col[1], col[2], col[3], sel and 0.90 or 0.55)
        love.graphics.print(lvStr, bx + btnW - lvW - 18,
            by + (btnH - G.fontSm:getHeight()) / 2)
    end

    -- 底部点멸提示
    local pulse = 0.55 + 0.45 * math.sin(love.timer.getTime() * 3.2)
    love.graphics.setFont(G.fontSm)
    love.graphics.setColor(0.17, 0.48, 0.73, pulse)
    local ps = "Click mode to select   --   any key to start"
    love.graphics.print(ps, cx - G.fontSm:getWidth(ps)/2, H - 36)

    love.graphics.setFont(G.fontMd)
end

function Ball:drawGameOver()
    local label = "[ " .. MODES[self.mode].label .. " ]  " ..
        self.score .. " / " .. TOTAL_ROUNDS .. " rounds"
    local best  = (self.highScore[self.mode] or 0) .. " / " .. TOTAL_ROUNDS
    UI.drawGameOver(self.score, best, label)
end

-- ── COMPLETE 화면 ────────────────────────────────────────
function Ball:drawComplete()
    local cx  = G.screenWidth  / 2
    local cy  = G.screenHeight / 2
    local cW, cH = 440, 220
    local cX  = cx - cW/2
    local cY  = cy - cH/2

    love.graphics.setColor(0, 0, 0, 0.60)
    love.graphics.rectangle("fill", 0, 0, G.screenWidth, G.screenHeight)

    -- 패널
    love.graphics.setColor(0.05, 0.18, 0.10, 0.97)
    love.graphics.rectangle("fill", cX, cY, cW, cH, 8, 8)
    love.graphics.setColor(0.20, 0.85, 0.40, 0.55)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", cX, cY, cW, cH, 8, 8)
    love.graphics.setLineWidth(1)

    local y = cY + 14

    -- 제목
    love.graphics.setFont(G.fontLg)
    local pulse = 0.85 + 0.15 * math.sin(love.timer.getTime() * 3)
    love.graphics.setColor(0.20, 1.0, 0.50, pulse)
    local gt = "COMPLETE!"
    love.graphics.print(gt, cx - G.fontLg:getWidth(gt)/2, y)
    y = y + G.fontLg:getHeight() + 6

    -- 모드 라벨 + 新 level
    love.graphics.setFont(G.fontSm)
    local mc = MODES[self.mode].col
    love.graphics.setColor(mc[1], mc[2], mc[3], 0.85)
    local newLv = self.level[self.mode] or 1
    local ml = "[ " .. MODES[self.mode].label .. " ]  10/10  →  Lv." .. newLv
    love.graphics.print(ml, cx - G.fontSm:getWidth(ml)/2, y)
    y = y + G.fontSm:getHeight() + 10

    -- 구분선
    love.graphics.setColor(1, 1, 1, 0.10)
    love.graphics.line(cX+24, y, cX+cW-24, y)
    y = y + 12

    -- 최고 기록
    love.graphics.setColor(1, 0.85, 0.20, 0.90)
    local best = "Best [ " .. MODES[self.mode].label .. " ]   " ..
        (self.highScore[self.mode] or 0) .. " / " .. TOTAL_ROUNDS
    love.graphics.print(best, cx - G.fontSm:getWidth(best)/2, y)
    y = y + G.fontSm:getHeight() + 14

    -- 버튼 두 개 (RESTART | HUB) — UI.drawGameOver 레이아웃과 동일
    local btnY  = cY + cH - 52
    local btnW  = (cW - 24*2 - 12) / 2
    local btnH  = 38
    local bx1   = cX + 24
    local bx2   = bx1 + btnW + 12

    -- RESTART
    love.graphics.setColor(0.08, 0.28, 0.15, 0.90)
    love.graphics.rectangle("fill", bx1, btnY, btnW, btnH, 6, 6)
    love.graphics.setColor(0.20, 0.85, 0.40, 0.75)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", bx1, btnY, btnW, btnH, 6, 6)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.20, 0.85, 0.40, 1)
    local r1 = "RESTART"
    love.graphics.print(r1, bx1 + (btnW - G.fontSm:getWidth(r1))/2,
        btnY + (btnH - G.fontSm:getHeight())/2)

    -- HUB
    love.graphics.setColor(0.12, 0.12, 0.16, 0.90)
    love.graphics.rectangle("fill", bx2, btnY, btnW, btnH, 6, 6)
    love.graphics.setColor(0.55, 0.55, 0.60, 0.45)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", bx2, btnY, btnW, btnH, 6, 6)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.75, 0.75, 0.80, 1)
    local r2 = "HUB"
    love.graphics.print(r2, bx2 + (btnW - G.fontSm:getWidth(r2))/2,
        btnY + (btnH - G.fontSm:getHeight())/2)

    love.graphics.setFont(G.fontMd)
end

-- ── 输入 ─────────────────────────────────────────────────
function Ball:keypressed(key)
    if key == "h" then self:returnToHub(); return end

    if key == "escape" or key == "p" then
        if self.substate == "show" or self.substate == "track"
        or self.substate == "answer" then
            self.paused = not self.paused
        end
        return
    end

    if self.paused then return end

    if self.substate == "start" then
        if key == "1" then self.mode = "easy";   return end
        if key == "2" then self.mode = "normal"; return end
        if key == "3" then self.mode = "hard";   return end
        self:fullRestart()
        return
    end
    if self.substate == "gameover" or self.substate == "complete" then
        if key == "r" then self:fullRestart() end
        return
    end
end

function Ball:mousepressed(x, y, button)
    if button ~= 1 then return end
    if self.flashRed then return end

    -- 일시정지 패널 처리
    if self.paused then
        local hit = UI.hitPauseButtons(x, y)
        if hit == "resume"  then self.paused = false
        elseif hit == "restart" then self.paused = false; self:fullRestart()
        elseif hit == "hub"     then self:returnToHub()
        end
        return
    end

    -- 게임 중 일시정지 버튼
    local activeSubstates = {show=true, track=true, answer=true}
    if activeSubstates[self.substate] and UI.hitPause(x, y) then
        self.paused = true
        return
    end

    if self.substate == "start" then
        local W    = G.screenWidth
        local H    = G.screenHeight
        local cx   = W / 2
        local hH   = 64
        local lineH= 32
        local btnW = math.min(520, W - 120)
        local btnH = 60
        local gap  = 10
        local bx   = cx - btnW/2
        local totalH = 4*lineH + 20 + 3*(btnH+gap) - gap + 40
        local startY = hH + (H - hH - totalH) / 2
        local by0    = startY + 4*lineH + 20
        local modeList = {"easy", "normal", "hard"}
        for i, modeKey in ipairs(modeList) do
            local by = by0 + (i-1)*(btnH + gap)
            if x >= bx and x <= bx+btnW and y >= by and y <= by+btnH then
                self.mode = modeKey
                return
            end
        end
        self:fullRestart()
        return
    end
    -- Game Over / Complete: UI.hitGameOver 사용
    if self.substate == "gameover" then
        local hit = UI.hitGameOver(x, y)
        if hit == "restart" then self:fullRestart()
        elseif hit == "hub" then self:returnToHub()
        end
        return
    end

    -- Complete 화면 버튼 (별도 레이아웃)
    if self.substate == "complete" then
        local cx  = G.screenWidth  / 2
        local cy  = G.screenHeight / 2
        local cW, cH = 440, 220
        local cX  = cx - cW/2
        local cY  = cy - cH/2
        local btnY = cY + cH - 52
        local btnW = (cW - 24*2 - 12) / 2
        local btnH = 38
        local bx1  = cX + 24
        local bx2  = bx1 + btnW + 12
        if y >= btnY and y <= btnY+btnH then
            if x >= bx1 and x <= bx1+btnW then self:fullRestart()
            elseif x >= bx2 and x <= bx2+btnW then self:returnToHub()
            end
        end
        return
    end

    if self.substate ~= "answer" then return end

    local hitR = (G.isTouch and (BALL_R+14) or (BALL_R+4))
    for i, b in ipairs(self.balls) do
        local dx, dy = x-b.x, y-b.y
        if dx*dx + dy*dy <= hitR*hitR then
            self:handleClick(i); return
        end
    end
end

-- ── handleClick ──────────────────────────────────────────
function Ball:handleClick(idx)
    local b = self.balls[idx]
    if b.isTarget and not b.answered and b.label == self.nextToClick then
        b.answered       = true
        self.nextToClick = self.nextToClick + 1
        self:spawnParticles(b.x, b.y, 0.20, 0.85, 0.30)

        -- combo
        self.combo = self.combo + 1
        if self.combo >= 3 then
            self.comboPopTimer = self.comboDuration
            if correctSound then correctSound:stop(); correctSound:play() end
        end

        if self.nextToClick > 4 then
            -- 全部答对：记录反应时间，加分
            local rt = love.timer.getTime() - self.answerStartTime
            table.insert(self.reactionTimes, rt)
            self.score = self.score + 1
            if self.score > (self.highScore[self.mode] or 0) then
                self.highScore[self.mode] = self.score
            end
            G.totalScore = G.totalScore + 1

            -- 轮末反馈：先等一下再进下一轮
            self.roundFeedback  = true
            self.roundFeedTimer = self.roundFeedDur
        end
    else
        -- 答错：高亮正确答案，扣血
        b.wrong      = true
        b.wrongTimer = 0.5
        self:spawnParticles(b.x, b.y, 1.0, 0.20, 0.20)
        self.hp    = self.hp - 1
        self.combo = 0   -- 答错重置 combo
        -- 显示正确答案
        for _, tb in ipairs(self.balls) do
            if tb.isTarget and not tb.answered then
                tb.revealTarget = true
            end
        end
        self.showCorrect     = true
        self.showCorrectTimer= self.showCorrectDur
        self.flashRed        = true
        self.flashTimer      = 0
    end
end

-- ── beginRound ──────────────────────────────────────────
function Ball:beginRound()
    self:spawnBalls()
    self.substate  = "show"
    self.timer     = self:getDiff().showDur
    self.particles = {}
end

-- ── fullRestart ─────────────────────────────────────────
function Ball:fullRestart()
    self.round           = 1
    self.score           = 0
    self.hp              = 3
    self.reactionTimes   = {}
    self.flashRed        = false
    self.flashTimer      = 0
    self.balls           = {}
    self.paused          = false
    self.combo           = 0
    self.comboPopTimer   = 0
    self.roundFeedback   = false
    self.roundFeedTimer  = 0
    self.showCorrect     = false
    self.showCorrectTimer= 0
    -- level 不重置，保留跨局进度
    self:beginRound()
end

-- ── returnToHub ─────────────────────────────────────────
function Ball:returnToHub()
    G.gamestate = "hub"
end

-- ── spawnParticles ──────────────────────────────────────
function Ball:spawnParticles(x, y, r, g, bv)
    for i = 1, 12 do
        local angle = love.math.random() * math.pi * 2
        local speed = love.math.random(60, 160)
        table.insert(self.particles, {
            x=x, y=y,
            vx=math.cos(angle)*speed, vy=math.sin(angle)*speed,
            r=r, g=g, b=bv,
            life=0.4+love.math.random()*0.3, maxLife=0.7,
        })
    end
end

-- ── saveCSV ─────────────────────────────────────────────
function Ball:saveCSV()
    if #self.reactionTimes == 0 then return end
    local lines = {"round,reactionTime"}
    for i, t in ipairs(self.reactionTimes) do
        table.insert(lines, i .. "," .. string.format("%.4f", t))
    end
    love.filesystem.write("ball_score" .. self.score .. ".csv",
        table.concat(lines, "\n"))
end

return Ball
