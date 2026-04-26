--[[
    hub.lua  ——  主菜单模块
    ─────────────────────────────────────────────
    负责绘制游戏选择界面，点击卡片后通过 G.gamestate
    切换到对应游戏模块。

    后续加新游戏：
      1. 在 Hub.cards 里加一条记录
      2. 在 Hub:handleClick() 里加 elseif 分支
      3. 在 Hub:drawThumb() 里加缩略图绘制
--]]

Hub = {}

-- ── 卡片配置表（加新游戏在这里加一行）──────────────────
Hub.cards = {
    {
        id       = "leaf",
        title    = "Leaf Reflex",
        tag      = "Prefrontal Cortex",
        unlocked = true,
        thumbCol = {0.35, 0.72, 0.91},
    },
    {
        id       = "marine",
        title    = "Marine Memory",
        tag      = "Temporal Lobe",
        unlocked = true,
        thumbCol = {0.52, 0.80, 0.96},
    },
    {
        id       = "ball",
        title    = "Ball Tracker",
        tag      = "Parietal Lobe",
        unlocked = true,
        thumbCol = {0.25, 0.55, 0.85},
    },
}

Hub.hoverIndex = 0
Hub.clouds     = {}

-- ── load ────────────────────────────────────────────────
function Hub:load()
    for i = 1, 5 do
        table.insert(self.clouds, {
            x = love.math.random(0, G.screenWidth - 120),
            y = love.math.random(10, 55),
            w = love.math.random(80, 140),
        })
    end
end

-- ── update ──────────────────────────────────────────────
function Hub:update(dt)
    for _, c in ipairs(self.clouds) do
        c.x = c.x + dt * 12
        if c.x > G.screenWidth + 20 then c.x = -c.w end
    end
end

-- ── draw ────────────────────────────────────────────────
function Hub:draw()
    local W, H = G.screenWidth, G.screenHeight

    -- 天空
    love.graphics.setColor(0.48, 0.72, 0.94, 1)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(0.60, 0.83, 0.98, 1)
    love.graphics.rectangle("fill", 0, 0, W, 160)

    -- 云朵
    for _, c in ipairs(self.clouds) do
        self:drawCloud(c.x, c.y, c.w)
    end

    -- 地面
    love.graphics.setColor(0.35, 0.78, 0.35, 1)
    love.graphics.rectangle("fill", 0, 160, W, 22)
    love.graphics.setColor(0.25, 0.58, 0.25, 1)
    love.graphics.rectangle("fill", 0, 182, W, 14)
    love.graphics.setColor(0.20, 0.65, 0.20, 1)
    love.graphics.setLineWidth(4)
    love.graphics.line(0, 160, W, 160)
    love.graphics.setLineWidth(1)

    -- 标题
    love.graphics.setFont(G.fontXL)
    local title = "COGNI  QUEST"
    local tw    = G.fontXL:getWidth(title)
    love.graphics.setColor(0.10, 0.30, 0.60, 0.5)
    love.graphics.print(title, W/2 - tw/2 + 4, 36)
    love.graphics.setColor(0.10, 0.28, 0.70, 1)
    love.graphics.print(title, W/2 - tw/2,     32)

    love.graphics.setFont(G.fontSm)
    local sub = "brain  training  games"
    love.graphics.setColor(0.17, 0.48, 0.85, 1)
    love.graphics.print(sub, W/2 - G.fontSm:getWidth(sub)/2, 94)

    -- 黄色 section bar
    love.graphics.setColor(1.0, 0.85, 0.43, 1)
    love.graphics.rectangle("fill", 0, 196, W, 36)
    love.graphics.setColor(0.80, 0.60, 0.00, 1)
    love.graphics.setLineWidth(4)
    love.graphics.line(0, 196, W, 196)
    love.graphics.line(0, 232, W, 232)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.35, 0.23, 0.00, 1)
    love.graphics.print("SELECT  GAME", 30, 208)

    -- 卡片
    local cW, cH  = self:cardSize()
    local totalW  = #self.cards * cW + (#self.cards - 1) * 20
    local startX  = (W - totalW) / 2
    local cardY   = 248
    for i, card in ipairs(self.cards) do
        local cx = startX + (i - 1) * (cW + 20)
        self:drawCard(card, cx, cardY, cW, cH, i == self.hoverIndex)
    end

    love.graphics.setFont(G.fontMd)
end

-- ── 卡片尺寸 ────────────────────────────────────────────
function Hub:cardSize()
    local cW = math.min(280, (G.screenWidth - 80) / #self.cards - 20)
    local cH = cW * 1.45
    return cW, cH
end

-- ── 绘制单张卡片 ────────────────────────────────────────
function Hub:drawCard(card, cx, cy, cw, ch, hovered)
    local thumbH = ch * 0.55
    local footH  = ch - thumbH

    -- 白色主体
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", cx, cy, cw, ch)

    -- 边框
    if hovered and card.unlocked then
        love.graphics.setColor(1.0, 0.80, 0.00, 1)
        love.graphics.setLineWidth(4)
    else
        love.graphics.setColor(0.17, 0.48, 0.73, 1)
        love.graphics.setLineWidth(4)
    end
    love.graphics.rectangle("line", cx, cy, cw, ch)
    love.graphics.setLineWidth(1)

    -- 缩略图
    local tc = card.thumbCol
    if card.unlocked then
        love.graphics.setColor(tc[1], tc[2], tc[3], 1)
    else
        love.graphics.setColor(0.78, 0.85, 0.90, 1)
    end
    love.graphics.rectangle("fill", cx, cy, cw, thumbH)
    self:drawThumb(card.id, cx, cy, cw, thumbH)

    -- 缩略图底边线
    love.graphics.setColor(0.17, 0.48, 0.73, 1)
    love.graphics.setLineWidth(4)
    love.graphics.line(cx, cy+thumbH, cx+cw, cy+thumbH)
    love.graphics.setLineWidth(1)

    -- 信息区背景
    love.graphics.setColor(0.93, 0.97, 1.0, 1)
    love.graphics.rectangle("fill", cx, cy+thumbH, cw, footH)

    -- 文字
    love.graphics.setFont(G.fontSm)
    love.graphics.setColor(card.unlocked and {0.10,0.23,0.42,1} or {0.53,0.63,0.72,1})
    love.graphics.print(card.title, cx+12, cy+thumbH+12)
    love.graphics.setColor(0.29, 0.48, 0.67, 1)
    love.graphics.print(card.tag,   cx+12, cy+thumbH+34)

    -- PLAY / LOCKED 按钮
    local btnX = cx + 12
    local btnY = cy + thumbH + 58
    local btnW = cw - 24
    local btnH = 36
    if card.unlocked then
        love.graphics.setColor(hovered and {1,0.88,0.20,1} or {1,0.80,0.00,1})
        love.graphics.rectangle("fill", btnX, btnY, btnW, btnH)
        love.graphics.setColor(0.80, 0.55, 0.00, 1)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", btnX, btnY, btnW, btnH)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(0.35, 0.20, 0.00, 1)
        local pt = "PLAY >"
        love.graphics.print(pt, btnX+(btnW-G.fontSm:getWidth(pt))/2, btnY+11)
    else
        love.graphics.setColor(0.78, 0.85, 0.90, 1)
        love.graphics.rectangle("fill", btnX, btnY, btnW, btnH)
        love.graphics.setColor(0.60, 0.68, 0.75, 1)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", btnX, btnY, btnW, btnH)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(0.55, 0.63, 0.70, 1)
        local lt = "LOCKED"
        love.graphics.print(lt, btnX+(btnW-G.fontSm:getWidth(lt))/2, btnY+11)
    end

    love.graphics.setFont(G.fontMd)
end

-- ── 缩略图内容（加新游戏在这里加 elseif）────────────────
function Hub:drawThumb(id, cx, cy, cw, ch)
    -- 像素绘制辅助：画一个像素块
    local function px(x, y, s, r, g, b, a)
        love.graphics.setColor(r, g, b, a or 1)
        love.graphics.rectangle("fill", cx+x, cy+y, s, s)
    end

    if id == "leaf" then
        -- ── Leaf Reflex 封面 ────────────────────────────────
        -- 天空渐变背景
        love.graphics.setColor(0.55, 0.82, 0.95, 1)
        love.graphics.rectangle("fill", cx, cy, cw, ch*0.6)
        love.graphics.setColor(0.38, 0.68, 0.88, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.4, cw, ch*0.2)
        -- 地面
        love.graphics.setColor(0.28, 0.62, 0.28, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.6, cw, ch*0.4)
        -- 地面深色条纹（像素感）
        love.graphics.setColor(0.22, 0.50, 0.22, 1)
        for i = 0, 3 do
            love.graphics.rectangle("fill", cx, cy+ch*0.6+i*6, cw, 3)
        end
        -- 像素云（白色方块组合）
        local function cloud(bx, by, s)
            local c = {{0,0},{s,0},{s*2,0},{-s,s},{0,s},{s,s},{s*2,s},{s*3,s},{0,s*2},{s,s*2},{s*2,s*2}}
            for _, b in ipairs(c) do
                px(bx+b[1], by+b[2], s, 1, 1, 1, 0.90)
            end
        end
        cloud(cw*0.05, 8, 5)
        cloud(cw*0.55, 4, 4)

        -- 大绿叶（像素块拼成叶形）
        local function drawLeaf(lx, ly, col, dark, angle)
            -- 叶片主体（斜的菱形）
            local body = {
                {4,0},{8,0},{12,0},
                {0,4},{4,4},{8,4},{12,4},{16,4},
                {0,8},{4,8},{8,8},{12,8},{16,8},{20,8},
                {4,12},{8,12},{12,12},{16,12},
                {8,16},{12,16},
                {12,20},
            }
            for _, b in ipairs(body) do
                px(lx+b[1], ly+b[2], 4, col[1], col[2], col[3])
            end
            -- 叶脉（深色线）
            local vein = {{8,4},{8,8},{12,8},{12,12},{12,16}}
            for _, v in ipairs(vein) do
                px(lx+v[1], ly+v[2], 4, dark[1], dark[2], dark[3], 0.7)
            end
            -- 高光
            px(lx+4, ly+4, 4, 1, 1, 1, 0.25)
            px(lx+8, ly, 4, 1, 1, 1, 0.20)
        end

        -- 绿叶（左，稍大，直立）
        drawLeaf(cw*0.08, ch*0.08,
            {0.22, 0.85, 0.30}, {0.10, 0.50, 0.15})
        -- 绿叶（右下，倾斜效果）
        drawLeaf(cw*0.62, ch*0.18,
            {0.30, 0.90, 0.38}, {0.12, 0.55, 0.18})
        -- 红叶（中，稍小）
        drawLeaf(cw*0.35, ch*0.10,
            {0.95, 0.28, 0.22}, {0.60, 0.10, 0.08})

        -- 方向箭头（像素风，白色）
        -- 上箭头（在绿叶上方）
        local ax, ay = cx+cw*0.15, cy+ch*0.05
        love.graphics.setColor(1,1,1,0.95)
        love.graphics.polygon("fill", ax+6,ay, ax+12,ay+10, ax+8,ay+10, ax+8,ay+18, ax+4,ay+18, ax+4,ay+10, ax,ay+10)
        -- 右箭头（在红叶右侧）
        ax, ay = cx+cw*0.52, cy+ch*0.28
        love.graphics.polygon("fill", ax+14,ay+5, ax+4,ay, ax+4,ay+4, ax-4,ay+4, ax-4,ay+6, ax+4,ay+6, ax+4,ay+10)

        -- 像素计时条（底部）
        love.graphics.setColor(0.10, 0.10, 0.10, 0.55)
        love.graphics.rectangle("fill", cx+8, cy+ch-14, cw-16, 8)
        love.graphics.setColor(0.22, 0.88, 0.35, 1)
        love.graphics.rectangle("fill", cx+8, cy+ch-14, (cw-16)*0.65, 8)
        -- 计时条刻度（像素感）
        for i = 1, 6 do
            love.graphics.setColor(0,0,0,0.3)
            love.graphics.rectangle("fill", cx+8+(cw-16)/7*i, cy+ch-14, 2, 8)
        end

    elseif id == "marine" then
        -- ── Marine Memory 封面 ──────────────────────────────
        -- 深海渐变背景
        love.graphics.setColor(0.04, 0.14, 0.38, 1)
        love.graphics.rectangle("fill", cx, cy, cw, ch*0.35)
        love.graphics.setColor(0.06, 0.22, 0.52, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.25, cw, ch*0.4)
        love.graphics.setColor(0.10, 0.32, 0.62, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.55, cw, ch*0.45)

        -- 海底沙地
        love.graphics.setColor(0.38, 0.30, 0.18, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.82, cw, ch*0.18)
        love.graphics.setColor(0.30, 0.22, 0.12, 1)
        love.graphics.rectangle("fill", cx, cy+ch*0.82, cw, 3)

        -- 气泡（小圆圈）
        local bubbles = {{cw*0.08,ch*0.15},{cw*0.18,ch*0.42},{cw*0.72,ch*0.22},{cw*0.85,ch*0.55},{cw*0.45,ch*0.08}}
        for _, b in ipairs(bubbles) do
            love.graphics.setColor(0.6, 0.85, 1, 0.35)
            love.graphics.circle("fill", cx+b[1], cy+b[2], 4)
            love.graphics.setColor(1, 1, 1, 0.5)
            love.graphics.circle("fill", cx+b[1]-1, cy+b[2]-1, 1.5)
        end

        -- 像素鱼绘制函数
        local function pixelFish(fx, fy, s, col, flip)
            local body = {
                {1,0},{2,0},{3,0},{4,0},
                {0,1},{1,1},{2,1},{3,1},{4,1},{5,1},
                {0,2},{1,2},{2,2},{3,2},{4,2},{5,2},
                {1,3},{2,3},{3,3},{4,3},
            }
            local tail = flip and
                {{6,0},{7,1},{6,2},{7,3}} or
                {{-1,0},{-2,1},{-1,2},{-2,3}}
            local eye_x = flip and 1 or 4

            for _, b in ipairs(body) do
                local bx2 = flip and (fx + b[1]*s) or (fx + b[1]*s)
                px(fx+b[1]*s, fy+b[2]*s, s, col[1], col[2], col[3])
            end
            for _, t in ipairs(tail) do
                px(fx+t[1]*s, fy+t[2]*s, s, col[1]*0.75, col[2]*0.75, col[3]*0.75)
            end
            -- 眼睛
            px(fx+eye_x*s, fy+s, s, 1,1,1)
            px(fx+(eye_x)*s+math.floor(s*0.5), fy+s+math.floor(s*0.5), math.max(1,s-2), 0,0,0)
            -- 鳍高光
            px(fx+(eye_x+1)*s, fy, s, 1,1,1,0.30)
        end

        -- 左鱼（橙色，较大）
        pixelFish(math.floor(cw*0.05), math.floor(ch*0.22), 5,
            {0.95, 0.50, 0.15}, false)
        -- 右鱼（蓝紫色）
        pixelFish(math.floor(cw*0.52), math.floor(ch*0.38), 5,
            {0.35, 0.55, 0.95}, true)
        -- 小鱼（绿色，底部）
        pixelFish(math.floor(cw*0.20), math.floor(ch*0.60), 4,
            {0.20, 0.82, 0.55}, false)

        -- 问号（记忆感）
        love.graphics.setFont(G.fontLg)
        love.graphics.setColor(1, 0.90, 0.40, 0.85)
        love.graphics.print("?", cx+cw*0.72, cy+ch*0.12)
        love.graphics.setFont(G.fontMd)

        -- 珊瑚（底部）
        local function coral(bx, by, col)
            local c = {{0,0},{0,-4},{0,-8},{-4,-6},{4,-6},{-4,-2},{4,-2}}
            for _, seg in ipairs(c) do
                px(bx+seg[1], by+seg[2], 4, col[1], col[2], col[3])
            end
        end
        coral(math.floor(cx+cw*0.15), math.floor(cy+ch*0.85), {0.85,0.25,0.45})
        coral(math.floor(cx+cw*0.70), math.floor(cy+ch*0.88), {0.90,0.55,0.15})
        coral(math.floor(cx+cw*0.88), math.floor(cy+ch*0.85), {0.55,0.25,0.85})

    elseif id == "ball" then
        -- ── Ball Tracker 封面 ───────────────────────────────
        -- 深蓝夜空背景
        love.graphics.setColor(0.04, 0.08, 0.20, 1)
        love.graphics.rectangle("fill", cx, cy, cw, ch)

        -- 星点
        local stars2 = {{0.08,0.06},{0.22,0.15},{0.65,0.04},{0.80,0.18},{0.42,0.10},
                        {0.90,0.08},{0.15,0.28},{0.55,0.22},{0.72,0.32},{0.30,0.35}}
        for _, s2 in ipairs(stars2) do
            local bri = 0.5 + love.math.random()*0.5
            love.graphics.setColor(bri, bri, 1, 0.8)
            love.graphics.rectangle("fill", cx+s2[1]*cw, cy+s2[2]*ch, 2, 2)
        end

        -- 游戏区域边框（像素风虚线）
        love.graphics.setColor(0.25, 0.55, 0.85, 0.5)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", cx+6, cy+4, cw-12, ch-8, 2, 2)
        love.graphics.setLineWidth(1)

        -- 球绘制函数
        local function drawBall(bx, by, r, isGold, label)
            -- 阴影
            love.graphics.setColor(0, 0, 0, 0.4)
            love.graphics.circle("fill", bx+2, by+2, r)
            -- 球体
            if isGold then
                love.graphics.setColor(1.0, 0.82, 0.12, 1)
            else
                love.graphics.setColor(0.55, 0.78, 1.0, 0.70)
            end
            love.graphics.circle("fill", bx, by, r)
            -- 高光
            love.graphics.setColor(1, 1, 1, isGold and 0.45 or 0.30)
            love.graphics.circle("fill", bx-r*0.28, by-r*0.28, r*0.38)
            -- 轮廓
            love.graphics.setColor(isGold and {0.70,0.50,0.0,0.8} or {0.2,0.5,0.9,0.6})
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", bx, by, r)
            love.graphics.setLineWidth(1)
            -- 编号
            if label and label ~= "" then
                love.graphics.setFont(G.fontSm)
                love.graphics.setColor(isGold and {0.10,0.05,0} or {0.05,0.12,0.28})
                local lw2 = G.fontSm:getWidth(label)
                local lh2 = G.fontSm:getHeight()
                love.graphics.print(label, bx-lw2/2, by-lh2/2)
                love.graphics.setFont(G.fontMd)
            end
        end

        -- 金色目标球（4个，带编号）
        drawBall(cx+cw*0.22, cy+ch*0.28, 13, true,  "1")
        drawBall(cx+cw*0.72, cy+ch*0.22, 13, true,  "2")
        drawBall(cx+cw*0.35, cy+ch*0.68, 13, true,  "3")
        drawBall(cx+cw*0.78, cy+ch*0.62, 13, true,  "4")
        -- 普通球（灰蓝，无编号）
        drawBall(cx+cw*0.50, cy+ch*0.40, 11, false, "")
        drawBall(cx+cw*0.15, cy+ch*0.58, 11, false, "")
        drawBall(cx+cw*0.60, cy+ch*0.78, 11, false, "")
        drawBall(cx+cw*0.88, cy+ch*0.42, 11, false, "")

        -- 运动轨迹线（虚线效果，连接金色球）
        love.graphics.setColor(1, 0.82, 0.12, 0.22)
        love.graphics.setLineWidth(1.5)
        love.graphics.line(cx+cw*0.22, cy+ch*0.28, cx+cw*0.72, cy+ch*0.22)
        love.graphics.line(cx+cw*0.72, cy+ch*0.22, cx+cw*0.78, cy+ch*0.62)
        love.graphics.line(cx+cw*0.78, cy+ch*0.62, cx+cw*0.35, cy+ch*0.68)
        love.graphics.setLineWidth(1)

    else
        -- 锁定状态
        local lx = cx + cw/2 - 14
        local ly = cy + ch/2 - 24
        love.graphics.setColor(0.67, 0.75, 0.82, 1)
        love.graphics.rectangle("fill", lx, ly+18, 28, 20)
        love.graphics.setColor(0.55, 0.63, 0.70, 1)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", lx, ly+18, 28, 20)
        love.graphics.arc("line", "open", lx+14, ly+18, 11, math.pi, 0)
        love.graphics.setLineWidth(1)
        love.graphics.setFont(G.fontSm)
        love.graphics.setColor(0.55, 0.63, 0.70, 1)
        local st = "COMING SOON"
        love.graphics.print(st, cx+(cw-G.fontSm:getWidth(st))/2, ly+48)
        love.graphics.setFont(G.fontMd)
    end
end

-- ── 云朵 ─────────────────────────────────────────────────
function Hub:drawCloud(x, y, w)
    love.graphics.setColor(1, 1, 1, 0.92)
    love.graphics.rectangle("fill", x,          y+22,    w,       14)
    love.graphics.rectangle("fill", x+w*0.15,   y+11,    w*0.55,  22)
    love.graphics.rectangle("fill", x+w*0.50,   y,       w*0.35,  22)
end

-- ── 事件 ─────────────────────────────────────────────────
function Hub:keypressed(key) end

function Hub:mousepressed(x, y, button)
    if button ~= 1 then return end
    local cW, cH = self:cardSize()
    local totalW = #self.cards * cW + (#self.cards-1) * 20
    local startX = (G.screenWidth - totalW) / 2
    local cardY  = 248
    for i, card in ipairs(self.cards) do
        if not card.unlocked then goto continue end
        local cx = startX + (i-1) * (cW+20)
        if x >= cx and x <= cx+cW and y >= cardY and y <= cardY+cH then
            self:launch(card.id)
            return
        end
        ::continue::
    end
end

function Hub:mousemoved(x, y)
    self.hoverIndex = 0
    local cW, cH = self:cardSize()
    local totalW = #self.cards * cW + (#self.cards-1) * 20
    local startX = (G.screenWidth - totalW) / 2
    local cardY  = 248
    for i, card in ipairs(self.cards) do
        local cx = startX + (i-1) * (cW+20)
        if x >= cx and x <= cx+cW and y >= cardY and y <= cardY+cH then
            self.hoverIndex = i
        end
    end
end

-- ── 启动游戏（加新游戏在这里加 elseif）──────────────────
function Hub:launch(id)
    if id == "leaf" then
        Leaf:startFresh()
        G.gamestate = "leaf"
    elseif id == "marine" then
        Marine:startFresh()
        G.gamestate = "marine"
    elseif id == "ball" then
        Ball:startFresh()
        G.gamestate = "ball"
    end
end

return Hub
