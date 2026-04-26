--[[
    ui.lua  ──  공용 UI 모듈   (Hub 스타일 통일판)
    모든 패널: 흰색 카드 + 황금 헤더 + 파란 테두리 = Hub와 동일
--]]

UI = {}

local CORNER = 6
local COL_GOLD_FILL = {1.00, 0.85, 0.43}
local COL_GOLD_LINE = {0.80, 0.60, 0.00}
local COL_GOLD_TEXT = {0.35, 0.23, 0.00}
local COL_BLUE_LINE = {0.17, 0.48, 0.73}
local COL_BODY      = {0.12, 0.22, 0.40}

local BTN_SIZE = 32

-- ── 내부: Hub 스타일 카드 패널 ─────────────────────────
local function drawCard(cx, cW, cH, header_text)
    local cX = cx - cW/2
    local cY = G.screenHeight/2 - cH/2

    -- 오버레이
    love.graphics.setColor(0, 0, 0, 0.55)
    love.graphics.rectangle("fill", 0, 0, G.screenWidth, G.screenHeight)

    -- 흰 카드
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", cX, cY, cW, cH, CORNER, CORNER)

    -- 파란 테두리
    love.graphics.setColor(COL_BLUE_LINE[1], COL_BLUE_LINE[2], COL_BLUE_LINE[3], 1)
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", cX, cY, cW, cH, CORNER, CORNER)
    love.graphics.setLineWidth(1)

    -- 황금 헤더
    local hH = 48
    love.graphics.setColor(COL_GOLD_FILL[1], COL_GOLD_FILL[2], COL_GOLD_FILL[3], 1)
    love.graphics.rectangle("fill", cX+3, cY+3, cW-6, hH, CORNER-1, CORNER-1)
    love.graphics.setColor(COL_GOLD_LINE[1], COL_GOLD_LINE[2], COL_GOLD_LINE[3], 1)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", cX+3, cY+3, cW-6, hH, CORNER-1, CORNER-1)
    love.graphics.setLineWidth(1)

    -- 헤더 텍스트
    love.graphics.setFont(G.fontLg)
    love.graphics.setColor(COL_GOLD_TEXT[1], COL_GOLD_TEXT[2], COL_GOLD_TEXT[3], 1)
    local tw = G.fontLg:getWidth(header_text)
    love.graphics.print(header_text, cx - tw/2, cY + (hH - G.fontLg:getHeight())/2 + 3)

    return cX, cY
end

-- ── HUD ─────────────────────────────────────────────────
function UI.drawHUD(score)
    local W = G.screenWidth

    -- 점수 (배경 없이 흰색 텍스트만)
    love.graphics.setFont(G.fontMd)
    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.print(tostring(score), 16, 12)

    -- H 힌트
    love.graphics.setFont(G.fontSm)
    love.graphics.setColor(1, 1, 1, 0.40)
    love.graphics.print("H", W - 26, 16)

    -- [II] 버튼
    local bx = W - 26 - BTN_SIZE - 8
    local by = 8
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.rectangle("fill", bx, by, BTN_SIZE, BTN_SIZE, 4, 4)
    love.graphics.setColor(1, 1, 1, 0.75)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", bx, by, BTN_SIZE, BTN_SIZE, 4, 4)
    love.graphics.setLineWidth(1)
    local mx = bx + BTN_SIZE/2
    local my = by + BTN_SIZE/2
    love.graphics.setColor(1, 1, 1, 0.90)
    love.graphics.setLineWidth(2.5)
    love.graphics.line(mx-5, my-7, mx-5, my+7)
    love.graphics.line(mx+3, my-7, mx+3, my+7)
    love.graphics.setLineWidth(1)

    love.graphics.setFont(G.fontMd)
end

function UI.hitPause(x, y)
    local bx = G.screenWidth - 26 - BTN_SIZE - 8
    return x >= bx and x <= bx+BTN_SIZE and y >= 8 and y <= 8+BTN_SIZE
end

-- ── 일시정지 패널 ─────────────────────────────────────────
local P_BTN_W, P_BTN_H, P_GAP = 220, 42, 12

local function pauseLayout()
    local cW = P_BTN_W + 60
    local cH = 48 + 16 + (P_BTN_H + P_GAP) * 3 - P_GAP + 24
    return G.screenWidth/2 - cW/2, G.screenHeight/2 - cH/2, cW, cH
end

function UI.drawPause()
    local cx = G.screenWidth/2
    local cX, cY, cW, cH = pauseLayout()
    drawCard(cx, cW, cH, "PAUSED")

    local labels = {"RESUME",  "RESTART",  "HUB"}
    local bgs    = {{0.10,0.30,0.14}, {0.10,0.27,0.50}, {0.85,0.65,0.00}}
    local lns    = {{0.20,0.85,0.35}, {0.35,0.72,0.94}, {0.70,0.50,0.00}}
    local txts   = {{0.20,0.85,0.35}, {0.55,0.82,1.00}, {0.28,0.18,0.00}}

    local y0 = cY + 56 + 8
    love.graphics.setFont(G.fontMd)
    for i, lbl in ipairs(labels) do
        local by = y0 + (i-1)*(P_BTN_H+P_GAP)
        local bx = cx - P_BTN_W/2
        love.graphics.setColor(bgs[i][1], bgs[i][2], bgs[i][3], 0.92)
        love.graphics.rectangle("fill", bx, by, P_BTN_W, P_BTN_H, 6, 6)
        love.graphics.setColor(lns[i][1], lns[i][2], lns[i][3], 0.80)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", bx, by, P_BTN_W, P_BTN_H, 6, 6)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(txts[i][1], txts[i][2], txts[i][3], 1)
        love.graphics.print(lbl, cx - G.fontMd:getWidth(lbl)/2,
            by + (P_BTN_H - G.fontMd:getHeight())/2)
    end
end

function UI.hitPauseButtons(x, y)
    local cX, cY, cW, cH = pauseLayout()
    local cx = G.screenWidth/2
    local bx = cx - P_BTN_W/2
    local y0 = cY + 56 + 8
    local keys = {"resume", "restart", "hub"}
    for i, k in ipairs(keys) do
        local by = y0 + (i-1)*(P_BTN_H+P_GAP)
        if x >= bx and x <= bx+P_BTN_W and y >= by and y <= by+P_BTN_H then
            return k
        end
    end
    return nil
end

-- ── Game Over 패널 ────────────────────────────────────────
local GO_W, GO_H = 420, 228

local function goPanelPos()
    return G.screenWidth/2 - GO_W/2, G.screenHeight/2 - GO_H/2
end

function UI.drawGameOver(score, best, label)
    local cx = G.screenWidth/2
    local pX, pY = goPanelPos()

    drawCard(cx, GO_W, GO_H, "GAME  OVER")

    local y = pY + 58

    if label then
        love.graphics.setFont(G.fontSm)
        love.graphics.setColor(0.40, 0.52, 0.70, 0.90)
        love.graphics.print(label, cx - G.fontSm:getWidth(label)/2, y)
        y = y + G.fontSm:getHeight() + 4
    end

    -- 구분선
    love.graphics.setColor(COL_BLUE_LINE[1], COL_BLUE_LINE[2], COL_BLUE_LINE[3], 0.18)
    love.graphics.line(pX+20, y, pX+GO_W-20, y)
    y = y + 10

    -- 점수
    love.graphics.setFont(G.fontLg)
    love.graphics.setColor(COL_BODY[1], COL_BODY[2], COL_BODY[3], 1)
    local sc = "Score   " .. tostring(score)
    love.graphics.print(sc, cx - G.fontLg:getWidth(sc)/2, y)
    y = y + G.fontLg:getHeight() + 6

    -- 최고 기록
    love.graphics.setFont(G.fontMd)
    love.graphics.setColor(COL_GOLD_LINE[1], COL_GOLD_LINE[2], COL_GOLD_LINE[3], 1)
    local bs = "Best   " .. tostring(best)
    love.graphics.print(bs, cx - G.fontMd:getWidth(bs)/2, y)

    -- 버튼 두 개 (하단 고정)
    local btnY = pY + GO_H - 48
    local btnW = (GO_W - 20*2 - 10) / 2
    local btnH = 36
    local bx1  = pX + 20
    local bx2  = bx1 + btnW + 10

    love.graphics.setFont(G.fontSm)

    -- RESTART (파랑)
    love.graphics.setColor(0.10, 0.27, 0.58, 1)
    love.graphics.rectangle("fill", bx1, btnY, btnW, btnH, 5, 5)
    love.graphics.setColor(0.35, 0.72, 0.94, 0.80)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", bx1, btnY, btnW, btnH, 5, 5)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
    local r1 = "RESTART"
    love.graphics.print(r1, bx1+(btnW-G.fontSm:getWidth(r1))/2,
        btnY+(btnH-G.fontSm:getHeight())/2)

    -- HUB (황금)
    love.graphics.setColor(COL_GOLD_FILL[1], COL_GOLD_FILL[2], COL_GOLD_FILL[3], 1)
    love.graphics.rectangle("fill", bx2, btnY, btnW, btnH, 5, 5)
    love.graphics.setColor(COL_GOLD_LINE[1], COL_GOLD_LINE[2], COL_GOLD_LINE[3], 1)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", bx2, btnY, btnW, btnH, 5, 5)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(COL_GOLD_TEXT[1], COL_GOLD_TEXT[2], COL_GOLD_TEXT[3], 1)
    local r2 = "HUB"
    love.graphics.print(r2, bx2+(btnW-G.fontSm:getWidth(r2))/2,
        btnY+(btnH-G.fontSm:getHeight())/2)

    love.graphics.setFont(G.fontMd)
end

function UI.hitGameOver(x, y)
    local pX, pY = goPanelPos()
    local btnY = pY + GO_H - 48
    local btnW = (GO_W - 20*2 - 10) / 2
    local btnH = 36
    local bx1  = pX + 20
    local bx2  = bx1 + btnW + 10
    if y >= btnY and y <= btnY+btnH then
        if x >= bx1 and x <= bx1+btnW then return "restart" end
        if x >= bx2 and x <= bx2+btnW then return "hub"     end
    end
    return nil
end

-- ── 공용 시작 패널 ────────────────────────────────────────
-- lines: { {text, r, g, b}, ... }
-- extra_fn(cX,cY,cW,cH,cx): 버튼 등 추가 콘텐츠 그리기 콜백
function UI.drawStartPanel(title, lines, pulse_text, extra_fn)
    local W  = G.screenWidth
    local H  = G.screenHeight
    local cx = W / 2

    -- 全屏深色背景
    love.graphics.setColor(0.04, 0.10, 0.20, 1)
    love.graphics.rectangle("fill", 0, 0, W, H)

    -- 顶部金色标题栏（全宽）
    local hH = 64
    love.graphics.setColor(COL_GOLD_FILL[1], COL_GOLD_FILL[2], COL_GOLD_FILL[3], 1)
    love.graphics.rectangle("fill", 0, 0, W, hH)
    love.graphics.setColor(COL_GOLD_LINE[1], COL_GOLD_LINE[2], COL_GOLD_LINE[3], 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(0, hH, W, hH)
    love.graphics.setLineWidth(1)

    -- 标题文字居中
    love.graphics.setFont(G.fontLg)
    love.graphics.setColor(COL_GOLD_TEXT[1], COL_GOLD_TEXT[2], COL_GOLD_TEXT[3], 1)
    local tw = G.fontLg:getWidth(title)
    love.graphics.print(title, cx - tw/2, (hH - G.fontLg:getHeight())/2)

    -- 内容文字（从标题栏下方开始，垂直居中于剩余空间）
    local lineH     = 34
    local extraH    = extra_fn and 110 or 0
    local totalH    = #lines * lineH + extraH + 40   -- 40 for pulse text
    local startY    = hH + (H - hH - totalH) / 2

    love.graphics.setFont(G.fontSm)
    local y = startY
    for _, ln in ipairs(lines) do
        love.graphics.setColor(ln[2], ln[3], ln[4], 1)
        -- 文字居中
        local lw = G.fontSm:getWidth(ln[1])
        love.graphics.print(ln[1], cx - lw/2, y)
        y = y + lineH
    end

    -- 额外内容回调（ball 的模式按钮）
    if extra_fn then
        extra_fn(0, 0, W, H, cx)
    end

    -- 底部点멸提示（固定在底部）
    local pulse = 0.55 + 0.45 * math.sin(love.timer.getTime() * 3.2)
    love.graphics.setFont(G.fontSm)
    love.graphics.setColor(COL_BLUE_LINE[1], COL_BLUE_LINE[2], COL_BLUE_LINE[3], pulse)
    local pw = G.fontSm:getWidth(pulse_text)
    love.graphics.print(pulse_text, cx - pw/2, H - 36)

    love.graphics.setFont(G.fontMd)
    -- 兼容旧调用方：返回全屏坐标
    return 0, 0, W, H
end

return UI
