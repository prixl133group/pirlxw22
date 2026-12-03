-- ══════════════════════════════════════════════════════════
--  KIWI · AUTO REBIRTH (inteligente)
--  • Revisa tu base: sabe qué brainrots tienes y cuánto dinero te falta.
--  • Cuando cumples TODO, presiona solo el botón de Rebirth del juego.
--  • Si faltan brainrots requeridos, compra solo esos cuando pasan por la pasarela.
--  • Si falta dinero, camina por las placas de tu base para recogerlo.
--  OJO: el rebirth te quita el dinero y los brainrots que pide ese rebirth.
--  Todo empieza APAGADO. Pruébalo primero en un servidor modificado.
-- ══════════════════════════════════════════════════════════
local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local UIS     = game:GetService("UserInputService")
local player  = Players.LocalPlayer
local guiParent = player:WaitForChild("PlayerGui")

local old = guiParent:FindFirstChild("CapitanAutoRebirth")
if old then old:Destroy() end

-- ── Datos del juego ───────────────────────────────────────
local RebirthData = {}
pcall(function() RebirthData = require(RS.Datas.Rebirth) end)
local AnimalsData = {}
pcall(function() AnimalsData = require(RS.Datas.Animals) end)
-- (NO se llama ninguna función del juego: algunas están vigiladas por el anticheat)

local SUFFIX = {K = 1e3, M = 1e6, B = 1e9, T = 1e12, Qd = 1e15, Qn = 1e18, Sx = 1e21, Sp = 1e24,
    Oc = 1e27, No = 1e30, Dc = 1e33}
local SUFFIX_LOWER = {}
for k, v in pairs(SUFFIX) do SUFFIX_LOWER[k:lower()] = v end
SUFFIX_LOWER.q = 1e15

local function parseCash(v)
    if type(v) == "number" then return v end
    if type(v) ~= "string" then return nil end
    local clean = v:gsub("[%$,%s]", "")
    local num, suf = clean:match("^([%d%.]+)(%a*)$")
    num = tonumber(num)
    if not num then return nil end
    if suf == "" then return num end
    local mult = SUFFIX[suf] or SUFFIX_LOWER[suf:lower()]
    return mult and num * mult or nil
end

local function fmt(n)
    n = tonumber(n) or 0
    local order = {{1e33, "Dc"}, {1e30, "No"}, {1e27, "Oc"}, {1e24, "Sp"}, {1e21, "Sx"}, {1e18, "Qn"},
        {1e15, "Qd"}, {1e12, "T"}, {1e9, "B"}, {1e6, "M"}, {1e3, "K"}}
    for _, o in ipairs(order) do
        if n >= o[1] then return (string.format("%.1f", n / o[1]):gsub("%.0$", "")) .. o[2] end
    end
    return tostring(math.floor(n))
end

local function stat(name)
    local ls = player:FindFirstChild("leaderstats")
    local v = ls and ls:FindFirstChild(name)
    return v and v.Value
end
local function currentRebirths() return tonumber(stat("Rebirths")) or 0 end
local function currentCash() return parseCash(stat("Cash")) end

local costCache = {}
local function nextRebirth()
    local n = currentRebirths() + 1
    local data = RebirthData[n]
    if type(data) ~= "table" then return nil, n end
    local req = data.Requirements or {}
    if costCache[n] == nil then
        costCache[n] = tonumber(req.Cash) or false
    end
    return data, n, costCache[n] or nil
end

-- nombre -> cuántos pide
local function requiredMap(t)
    local map = {}
    if type(t) ~= "table" then return map end
    for k, v in pairs(t) do
        local name, amount
        if type(k) == "number" then
            if type(v) == "string" then name, amount = v, 1
            elseif type(v) == "table" then
                name = v.Name or v.Character or v.Animal or v[1]
                amount = tonumber(v.Amount or v.Count or v[2]) or 1
            end
        else
            name, amount = k, tonumber(v) or 1
        end
        if type(name) == "string" then map[name] = (map[name] or 0) + amount end
    end
    return map
end

-- ── Tu base ───────────────────────────────────────────────
local myPlotCache = nil
local function myPlot()
    if myPlotCache and myPlotCache.Parent then return myPlotCache end
    myPlotCache = nil
    do
        -- solo tu base muestra el letrero "YOUR BASE"
        local plots = workspace:FindFirstChild("Plots")
        if plots then
            for _, p in ipairs(plots:GetChildren()) do
                local sign = p:FindFirstChild("PlotSign")
                local yb = sign and sign:FindFirstChild("YourBase")
                if yb and yb:IsA("BillboardGui") and yb.Enabled then myPlotCache = p break end
            end
        end
    end
    return myPlotCache
end

-- nombre -> cuántos tienes en tu base
local function ownedMap()
    local map = {}
    local plot = myPlot()
    if not plot then return map end
    for _, c in ipairs(plot:GetChildren()) do
        if c:IsA("Model") and AnimalsData[c.Name] then map[c.Name] = (map[c.Name] or 0) + 1 end
    end
    return map
end

-- después de comprar: esperar a que el brainrot aparezca en tu base (máx. 40 s)
local pending = nil   -- {name, had, untilT}
local function animalOnTheWay()
    if not pending then return false end
    local have = 0
    local plot = myPlot()
    if plot then
        for _, c in ipairs(plot:GetChildren()) do
            if c:IsA("Model") and c.Name == pending.name then have += 1 end
        end
    end
    if have > pending.had or os.clock() > pending.untilT then
        pending = nil
        return false
    end
    return true
end

-- qué brainrots requeridos te faltan: nombre -> cuántos
local function missingMap(req)
    local need, have, miss = requiredMap(req), ownedMap(), {}
    for name, n in pairs(need) do
        local m = n - (have[name] or 0)
        if m > 0 then miss[name] = m end
    end
    return miss, need, have
end

-- ── Presionar el botón del juego (nada de remotes a mano) ──
local function gameButton()
    local g = guiParent:FindFirstChild("Rebirth")
    local f = g and g:FindFirstChild("Rebirth")
    local c = f and f:FindFirstChild("Content")
    return c and c:FindFirstChild("Rebirth")
end

-- Presiona el botón de Rebirth del juego (su propia función, como un toque).
local function gameButton()
    local g = guiParent:FindFirstChild("Rebirth")
    local f = g and g:FindFirstChild("Rebirth")
    local c = f and f:FindFirstChild("Content")
    return c and c:FindFirstChild("Rebirth")
end

local function pressButton()
    local btn = gameButton()
    if not btn or type(getconnections) ~= "function" then return false end
    local fired = false
    for _, sig in ipairs({btn.Activated, btn.MouseButton1Click}) do
        local ok, conns = pcall(getconnections, sig)
        if ok then
            for _, c in ipairs(conns) do
                if pcall(function() c:Fire() end) then fired = true end
            end
        end
    end
    return fired
end

-- Respaldo si el toque automático no funciona: abrir la ventana y avisar.
local function openRebirthWindow()
    pcall(function()
        local g = guiParent:FindFirstChild("Rebirth")
        if g and g:IsA("ScreenGui") then g.Enabled = true end
        local f = g and g:FindFirstChild("Rebirth")
        if f and f:IsA("GuiObject") then f.Visible = true end
    end)
end

local function alertSound()
    pcall(function()
        local snd = Instance.new("Sound")
        snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
        snd.Volume = 1
        snd.Parent = workspace
        snd:Play()
        task.delay(3, function() snd:Destroy() end)
    end)
end

-- ══════════════════ INTERFAZ ══════════════════
-- colores de KIWI
local NAVY  = Color3.fromRGB(11, 26, 17)     -- fondo (Panel)
local PANEL = Color3.fromRGB(18, 42, 27)     -- barra / botones (PanelSoft)
local GOLD  = Color3.fromRGB(160, 230, 90)   -- acento verde lima (Cyan de Kiwi)
local WHITE = Color3.fromRGB(235, 250, 235)  -- texto
local MUTED = Color3.fromRGB(155, 190, 165)  -- texto suave
local GREEN = Color3.fromRGB(60, 175, 110)   -- botón encendido (Teal)
local RED   = Color3.fromRGB(32, 55, 40)     -- botón apagado (ToggleOff)
local OKC   = Color3.fromRGB(110, 230, 150)  -- mensajes bien
local BADC  = Color3.fromRGB(255, 110, 120)  -- mensajes mal

local gui = Instance.new("ScreenGui")
gui.Name = "CapitanAutoRebirth"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(280, 398)
frame.Position = UDim2.new(0, 20, 0.5, -199)
frame.BackgroundColor3 = NAVY
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
local st = Instance.new("UIStroke", frame) st.Color = GOLD st.Thickness = 1.2

local function label(text, y, h, color, size, bold)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Position = UDim2.fromOffset(12, y)
    l.Size = UDim2.new(1, -24, 0, h)
    l.Text = text
    l.TextColor3 = color or WHITE
    l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
    l.TextSize = size or 11
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.TextWrapped = true
    l.Parent = frame
    return l
end

local function button(text, y, h, bg, size)
    local b = Instance.new("TextButton")
    b.Position = UDim2.fromOffset(10, y)
    b.Size = UDim2.new(1, -20, 0, h)
    b.BackgroundColor3 = bg
    b.TextColor3 = WHITE
    b.Font = Enum.Font.GothamBold
    b.TextSize = size or 12
    b.Text = text
    b.BorderSizePixel = 0
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    return b
end

local top = Instance.new("Frame")
top.Size = UDim2.new(1, 0, 0, 34)
top.BackgroundColor3 = PANEL
top.BorderSizePixel = 0
top.Parent = frame
Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12)
local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(1, -50, 1, 0)
title.Text = "KIWI · AUTO REBIRTH"
title.TextColor3 = GOLD
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = top
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.Position = UDim2.new(1, -32, 0, 3)
closeBtn.BackgroundTransparency = 1
closeBtn.Text = "×"
closeBtn.TextColor3 = WHITE
closeBtn.TextSize = 22
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = top

local infoLbl   = label("", 42, 18, WHITE, 12, true)
local reqLbl    = label("", 62, 78, MUTED, 10)
local toggle    = button("AUTO REBIRTH: OFF", 146, 34, RED, 14)
local buyToggle = button("Comprar requeridos: OFF", 186, 28, PANEL)
local cashToggle = button("Recoger dinero: OFF", 220, 28, PANEL)
local afkToggle = button("Anti-AFK: ON", 254, 28, GREEN)
local climbBtn = button("🪜 Grabar subida", 288, 28, PANEL)
climbBtn.Size = UDim2.new(1, -60, 0, 28)
local climbClear = button("🗑", 288, 28, BADC)
climbClear.Position = UDim2.new(1, -46, 0, 288)
climbClear.Size = UDim2.fromOffset(36, 28)
local statusLbl = label("Apagado.", 324, 66, MUTED, 10)

local function setStatus(t, c) statusLbl.Text = t statusLbl.TextColor3 = c or MUTED end

do -- arrastrar
    local dragging, dragStart, startPos
    top.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

-- ══════════════════ ACCIONES ══════════════════
local enabled, buyEnabled, cashEnabled = false, false, false
local busy = false                -- caminando a comprar o a recoger
local busyKind = nil              -- "buy" / "collect"
local interruptFor = nil          -- brainrot requerido que apareció mientras recogía
local done = 0
local alertedFor = nil            -- rebirth del que ya avisé
local pressAfter = 0              -- siguiente intento de toque automático
local lastRebirths = nil
local lastCollect = 0

local function humanoid()
    local char = player.Character
    return char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
end

-- caminar hasta un punto (máx. `timeout` s). true si llegó.
local function walkTo(pos, radius, timeout)
    local hum, hrp = humanoid()
    if not (hum and hrp) then return false end
    local t0 = os.clock()
    while os.clock() - t0 < timeout and gui.Parent do
        if ((pos - hrp.Position) * Vector3.new(1, 0, 1)).Magnitude <= radius then return true end
        hum:MoveTo(pos)
        task.wait(0.2)
    end
    return false
end

-- Rutas de verdad (rodea paredes, sube escaleras). Solo si el juego YA tiene el servicio:
-- crear servicios nuevos (como pasó con VirtualUser) puede delatar al script.
local PFS = game:FindService("PathfindingService")

local function flatDist(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude end

-- ¿Está parado encima de ese punto (contando la altura)?
local function standingOn(hrp, top)
    local dy = hrp.Position.Y - top.Y
    return flatDist(hrp.Position, top) <= 2.5 and dy > -1 and dy < 6
end

-- Caminar hasta `top` (la superficie de una placa) por una ruta real.
-- Brinco automático: si justo enfrente de los pies hay un escalón que no se sube caminando
-- (pero sí brincando), brincar ya. Sirve para escaleras de bloques grandes.
local jumpParams = RaycastParams.new()
jumpParams.FilterType = Enum.RaycastFilterType.Exclude
local lastAutoJump = 0
local function autoJump(hum, hrp, toward)
    if not (hum and hrp and toward) then return end
    local dir = Vector3.new(toward.X - hrp.Position.X, 0, toward.Z - hrp.Position.Z)
    if dir.Magnitude < 0.5 or os.clock() - lastAutoJump < 0.3 then return end
    dir = dir.Unit
    jumpParams.FilterDescendantsInstances = player.Character and {player.Character} or {}
    local feet = hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
    local reach = hrp.Size.X / 2 + 2.6
    local hit = workspace:Raycast(Vector3.new(hrp.Position.X, feet + 0.5, hrp.Position.Z), dir * reach, jumpParams)
        or workspace:Raycast(Vector3.new(hrp.Position.X, feet + 1.5, hrp.Position.Z), dir * reach, jumpParams)
    if hit and hit.Instance.CanCollide then
        -- ¿qué tan alto es lo que hay enfrente? (rayo hacia abajo justo encima del obstáculo)
        local above = hit.Position + dir * 0.3 + Vector3.new(0, 8, 0)
        local down = workspace:Raycast(above, Vector3.new(0, -9, 0), jumpParams)
        local rise = down and (down.Position.Y - feet) or 0
        if rise > 0.6 and rise < 7.5 then
            hum.Jump = true
            lastAutoJump = os.clock()
        end
    end
end

local lastWalkInfo = ""   -- por qué falló la última caminata (para el reporte)
local function walkPath(top, timeout, stopFn)
    local hum, hrp = humanoid()
    if not (hum and hrp) then return false end
    local tStart = os.clock()
    local function done() return standingOn(hrp, top) or (stopFn and stopFn()) end
    for attempt = 1, 4 do
        if done() then return true end
        if interruptFor and busyKind == "collect" then return false end
        local wps = nil
        if PFS then
            -- con el tamaño REAL de tu personaje (los avatares grandes no caben por donde uno normal)
            local ext = Vector3.new(4, 5, 4)
            pcall(function() ext = player.Character:GetExtentsSize() end)
            local realR = math.clamp(math.max(ext.X, ext.Z) / 2 + 0.5, 2, 6)
            local realH = math.clamp(ext.Y, 5, 14)
            local radii = {realR}
            if realR - 1 > 2 then table.insert(radii, realR - 1) end
            table.insert(radii, 2)
            for _, radius in ipairs(radii) do
                local okP, pth = pcall(function()
                    return PFS:CreatePath({AgentRadius = radius, AgentHeight = realH, AgentCanJump = true,
                        AgentCanClimb = true, WaypointSpacing = 4})
                end)
                if okP and pth then
                    local okC = pcall(function() pth:ComputeAsync(hrp.Position, top) end)
                    if okC and pth.Status == Enum.PathStatus.Success then
                        wps = pth:GetWaypoints()
                        lastWalkInfo = string.format("ruta ok (%d pasos, ancho %.1f)", #wps, radius)
                        break
                    else
                        lastWalkInfo = "sin ruta: " .. (okC and tostring(pth.Status) or "error al calcular")
                    end
                end
            end
        else
            lastWalkInfo = "sin PathfindingService"
        end
        if not wps then
            -- sin ruta: en línea recta (como antes), pero midiendo la altura
            local t0 = os.clock()
            while os.clock() - t0 < 4 and gui.Parent do
                if done() then return true end
                hum:MoveTo(top)
                autoJump(hum, hrp, top)
                task.wait(0.1)
            end
            return done()
        end
        local stuck, stuckDir = false, nil
        for i, wp in ipairs(wps) do
            if i > 1 then
                if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
                if wp.Label == "Climb" or (Enum.PathWaypointAction.Custom and wp.Action == Enum.PathWaypointAction.Custom) then
                    hum:ChangeState(Enum.HumanoidStateType.Climbing)
                end
                hum:MoveTo(wp.Position)
                local t0 = os.clock()
                while flatDist(hrp.Position, wp.Position) > 2 and gui.Parent do
                    autoJump(hum, hrp, wp.Position)
                    if os.clock() - t0 > 3.5 then
                        stuck = true
                        stuckDir = Vector3.new(wp.Position.X - hrp.Position.X, 0, wp.Position.Z - hrp.Position.Z)
                        break
                    end
                    if stopFn and stopFn() then return true end
                    if interruptFor and busyKind == "collect" then return false end
                    task.wait(0.05)
                end
                if stuck or os.clock() - tStart > timeout then break end
            end
        end
        if os.clock() - tStart > timeout then break end
        if not stuck then
            -- último paso: subirse bien a la placa
            hum:MoveTo(top)
            task.wait(0.4)
        else
            -- ¿contra qué se atoró? (para el reporte)
            local blockTxt = "nada al frente"
            if stuckDir and stuckDir.Magnitude > 0.1 then
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = player.Character and {player.Character} or {}
                local feet = hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
                for _, h in ipairs({0.5, 2, 4}) do
                    local from = Vector3.new(hrp.Position.X, feet + h, hrp.Position.Z)
                    local hit = workspace:Raycast(from, stuckDir.Unit * 5, params)
                    if hit then
                        local part = hit.Instance
                        local topY = part.Position.Y + part.Size.Y / 2
                        blockTxt = string.format("bloquea \"%s\" a %.1f del piso (alto +%.1f, %s%s)",
                            part:GetFullName():gsub("^Workspace%.Plots%.[^%.]+%.", "base."), h, topY - feet,
                            part.CanCollide and "sólido" or "no sólido",
                            part.Transparency >= 0.95 and ", invisible" or "")
                        break
                    end
                end
            end
            lastWalkInfo = lastWalkInfo .. string.format(" · se atoró en (%.0f, %.0f, %.0f): %s",
                hrp.Position.X, hrp.Position.Y, hrp.Position.Z, blockTxt)
            -- destrabarse: rodeo cada vez más grande, alternando lados, y recalcular desde ahí
            local back = (stuckDir and stuckDir.Magnitude > 0.1) and stuckDir.Unit or hrp.CFrame.LookVector
            back = Vector3.new(back.X, 0, back.Z)
            if back.Magnitude > 0.01 then
                back = back.Unit
                local side = back:Cross(Vector3.new(0, 1, 0)) * (attempt % 2 == 0 and -1 or 1)
                local goal = hrp.Position - back * 3 + side * (4 * attempt)
                local t1 = os.clock()
                while os.clock() - t1 < 0.6 + 0.4 * attempt and gui.Parent do
                    hum:MoveTo(goal)
                    task.wait(0.05)
                end
            end
            hum.Jump = true
            task.wait(0.3)
        end
    end
    return done()
end

-- ── Subidas grabadas (escaleras que el calculador de rutas no entiende) ──
local HttpService = game:GetService("HttpService")
local CLIMB_FILE = "CapitanAutoRebirth_subidas.json"
local climbs = {}   -- cada una: lista de puntos {x,y,z} relativos a la base
pcall(function()
    if type(isfile) == "function" and isfile(CLIMB_FILE) then
        local d = HttpService:JSONDecode(readfile(CLIMB_FILE))
        if type(d) == "table" then climbs = d end
    end
end)
local function saveClimbs()
    pcall(function()
        if type(writefile) == "function" then writefile(CLIMB_FILE, HttpService:JSONEncode(climbs)) end
    end)
end
local function plotCF()
    local plot = myPlot()
    return plot and plot:GetPivot()
end
local function climbWorld(c, i)
    local cf = plotCF()
    local q = c[i]
    return cf and cf:PointToWorldSpace(Vector3.new(q.x, q.y, q.z))
end

-- ¿Está tu personaje dentro de la zona de una placa? (la zona invisible es más alta que lo verde)
local function onPad(pad)
    local _, hrp = humanoid()
    if not (hrp and pad and pad.Parent) then return false end
    local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
    local h = pad.Size / 2
    return math.abs(rel.X) <= h.X + 0.8 and math.abs(rel.Z) <= h.Z + 0.8 and rel.Y > -h.Y - 3 and rel.Y < h.Y + 6
end

-- Trepar: caminar SIEMPRE un poco más allá de la escalera (MoveTo renovado), así se agarra y sube.
-- (Humanoid:Move no sirve: el control del juego lo pone en "quieto" en cada cuadro.)
local lastClimbInfo = ""
local function pushClimb(dir, topY, timeout, aim, quitNoRise)
    local hum, hrp = humanoid()
    if not (hum and hrp) then return false end
    dir = Vector3.new(dir.X, 0, dir.Z)
    if dir.Magnitude < 0.01 then return false end
    dir = dir.Unit
    local startY = hrp.Position.Y
    local maxY, sawClimb = startY, false
    local t0, lastY, lastRise = os.clock(), startY, os.clock()
    local ok = false
    while gui.Parent and os.clock() - t0 < timeout do
        if interruptFor and busyKind == "collect" then break end
        -- empujar hacia el centro de la escalera (alineado con los travesaños) o hacia adelante
        if aim then
            hum:MoveTo(Vector3.new(aim.X, hrp.Position.Y, aim.Z))
        else
            hum:MoveTo(hrp.Position + dir * 3)
        end
        if hum:GetState() == Enum.HumanoidStateType.Climbing then sawClimb = true end
        -- no empezó a subir nada: rendirse rápido para probar el otro lado
        if quitNoRise and not sawClimb and maxY < startY + 0.8 and os.clock() - t0 > quitNoRise then break end
        local y = hrp.Position.Y
        maxY = math.max(maxY, y)
        if y > lastY + 0.3 then lastY, lastRise = y, os.clock() end
        if y - 3 >= topY - 0.5 then
            -- ya arriba: unos pasos más para pararse en el piso
            local t1 = os.clock()
            while os.clock() - t1 < 0.8 do hum:MoveTo(hrp.Position + dir * 3) task.wait(0.05) end
            ok = true
            break
        end
        if os.clock() - lastRise > 1.2 then
            hum.Jump = true            -- para agarrarse de la escalera
            lastRise = os.clock()
        end
        task.wait(0.05)
    end
    hum:MoveTo(hrp.Position)
    lastClimbInfo = string.format("subió de Y=%.0f a Y=%.0f (meta %.0f)%s", startY - 3, maxY - 3, topY,
        sawClimb and ", sí se agarró" or ", nunca se agarró de la escalera")
    return ok or hrp.Position.Y - 3 >= topY - 1
end

-- ── Escaleras automáticas: travesaños iguales, apilados y con poca separación ──
local ladderCache = {plot = nil, list = {}}
local function findLadders()
    local plot = myPlot()
    if not plot then return {} end
    if ladderCache.plot == plot then return ladderCache.list end
    local groups = {}
    for _, d in ipairs(plot:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency < 0.9 then
            local sz = d.Size
            local long, short = math.max(sz.X, sz.Z), math.min(sz.X, sz.Z)
            if sz.Y <= 1.5 and long >= 1.2 and long <= 10 and short <= 3 then
                local key = string.format("%d_%d_%.1f_%.1f", math.floor(d.Position.X + 0.5),
                    math.floor(d.Position.Z + 0.5), long, short)
                groups[key] = groups[key] or {}
                table.insert(groups[key], d)
            end
        end
    end
    local list = {}
    for _, g in pairs(groups) do
        if #g >= 5 then
            table.sort(g, function(a, b) return a.Position.Y < b.Position.Y end)
            -- la tira más larga con separaciones de escalera
            local bestS, bestE, s0 = 1, 1, 1
            for i = 2, #g do
                local gap = g[i].Position.Y - g[i-1].Position.Y
                if gap < 0.4 or gap > 3.2 then s0 = i end
                if i - s0 > bestE - bestS then bestS, bestE = s0, i end
            end
            if bestE - bestS + 1 >= 5 then
                local rung = g[bestS]
                local axis = rung.Size.X >= rung.Size.Z and rung.CFrame.RightVector or rung.CFrame.LookVector
                local perp = Vector3.new(axis.X, 0, axis.Z):Cross(Vector3.new(0, 1, 0))
                if perp.Magnitude > 0.01 then
                    local parts = {}
                    for i = bestS, bestE do table.insert(parts, g[i]) end
                    table.insert(list, {bottom = g[bestS], top = g[bestE], perp = perp.Unit, parts = parts})
                end
            end
        end
    end
    ladderCache = {plot = plot, list = list}
    return list
end

-- Lado libre de la escalera (sin pared) para pararse y empujar hacia ella
local function ladderSide(ld)
    local _, hrp = humanoid()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local filter = {}
    for _, p in ipairs(ld.parts) do table.insert(filter, p) end
    if player.Character then table.insert(filter, player.Character) end
    params.FilterDescendantsInstances = filter
    local mid = ld.parts[math.max(1, math.floor(#ld.parts / 2))].Position
    local free = {}
    for _, sgn in ipairs({1, -1}) do
        local hit = workspace:Raycast(mid, ld.perp * sgn * 3, params)
        if not hit then table.insert(free, sgn) end
    end
    if #free == 1 then return free[1] end
    if #free == 2 and hrp then
        local a = (ld.bottom.Position + ld.perp * 2.5 - hrp.Position).Magnitude
        local b = (ld.bottom.Position - ld.perp * 2.5 - hrp.Position).Magnitude
        return a <= b and 1 or -1
    end
    return 1
end

local function floorBelow(pos)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = player.Character and {player.Character} or {}
    local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), params)
    return hit and hit.Position or pos
end

-- Escalera que sube desde el piso donde estás hacia `targetY`
local function bestLadder(targetY)
    local _, hrp = humanoid()
    if not hrp then return nil end
    local feet = hrp.Position.Y - 3
    local best, bestScore = nil, math.huge
    for _, ld in ipairs(findLadders()) do
        local by, ty = ld.bottom.Position.Y, ld.top.Position.Y
        if by > feet - 2 and by < feet + 6 and ty > feet + 4 then
            local score = math.abs(ty - targetY)
            if score < bestScore then best, bestScore = ld, score end
        end
    end
    return best
end

local function climbLadder(ld)
    local first = ladderSide(ld)
    local info = {}
    for _, sgn in ipairs({first, -first}) do
        local stand = floorBelow(ld.bottom.Position + ld.perp * sgn * 1.8)
        walkPath(stand, 12)
        -- apuntar a un punto del otro lado de la escalera, a la altura del centro de los travesaños
        local aim = ld.bottom.Position - ld.perp * sgn * 1.5
        local ok = pushClimb(-ld.perp * sgn, ld.top.Position.Y, 12, aim, 3.5)
        table.insert(info, (sgn == first and "lado 1: " or "lado 2: ") .. lastClimbInfo)
        if ok then return true end
        if interruptFor and busyKind == "collect" then break end
    end
    lastClimbInfo = table.concat(info, " | ")
    return false
end

-- Repetir una ruta grabada paso por paso (escaleras normales, vueltas y escaleras de mano)
local function doClimb(c)
    local hum, hrp = humanoid()
    if not (hum and hrp) or #c < 3 then return false end
    local pts = {}
    for i = 1, #c do
        local w = climbWorld(c, i)
        if not w then return false end
        pts[i] = w
    end
    walkPath(pts[1] - Vector3.new(0, 3, 0), 15)
    local function steep(a, b)
        local v = b.Y - a.Y
        return v > 0.6 and flatDist(a, b) < v * 0.8
    end
    local i = 2
    while i <= #pts do
        if not gui.Parent or (interruptFor and busyKind == "collect") then return false end
        local prev, pt = pts[i - 1], pts[i]
        if steep(prev, pt) then
            -- tramo de escalera de mano: juntar todo lo que sube casi en vertical y trepar empujando
            local j = i
            while j < #pts and steep(pts[j], pts[j + 1]) do j += 1 end
            local before = pts[math.max(1, i - 3)]
            local dir = Vector3.new(pts[j].X - before.X, 0, pts[j].Z - before.Z)
            if dir.Magnitude < 0.3 then dir = hrp.CFrame.LookVector end
            if not pushClimb(dir, pts[j].Y - 3, 12) then return false end
            i = j + 1
        else
            local t0 = os.clock()
            local lastPos, lastMove = hrp.Position, os.clock()
            while gui.Parent and os.clock() - t0 < 4 do
                if flatDist(hrp.Position, pt) < 1.5 and math.abs(hrp.Position.Y - pt.Y) < 3.5 then break end
                hum:MoveTo(pt)
                autoJump(hum, hrp, pt)
                if (hrp.Position - lastPos).Magnitude > 0.3 then lastPos, lastMove = hrp.Position, os.clock() end
                if os.clock() - lastMove > 0.8 then hum.Jump = true lastMove = os.clock() end
                task.wait(0.05)
            end
            i += 1
        end
    end
    local last = pts[#pts]
    lastClimbInfo = string.format("ruta grabada: terminó en Y=%.0f (meta %.0f)", hrp.Position.Y - 3, last.Y - 3)
    return hrp.Position.Y > last.Y - 4
end

-- La subida que te lleva más cerca de la altura `targetY` desde donde estás
local function bestClimb(targetY)
    local _, hrp = humanoid()
    if not hrp then return nil end
    local best, bestScore = nil, math.huge
    for _, c in ipairs(climbs) do
        local a, b = climbWorld(c, 1), climbWorld(c, #c)
        if a and b and math.abs(a.Y - hrp.Position.Y) < 6 and b.Y > hrp.Position.Y + 5 then
            local score = math.abs(b.Y - (targetY + 3))
            if score < bestScore then best, bestScore = c, score end
        end
    end
    return best
end

-- Morir para reaparecer en tu base (cerca de las placas del primer piso)
local function respawnHome()
    local hum = humanoid()
    if not hum then return end
    local oldChar = player.Character
    pcall(function() hum.Health = 0 end)
    local t0 = os.clock()
    repeat task.wait(0.25)
    until (player.Character ~= oldChar and player.Character and player.Character:FindFirstChild("HumanoidRootPart"))
        or os.clock() - t0 > 20 or not gui.Parent
    task.wait(1)
end

-- ── Comprar en la pasarela ──
local promptList = setmetatable({}, {__mode = "k"})
local function reg(d) if d:IsA("ProximityPrompt") then promptList[d] = true end end
for _, d in ipairs(workspace:GetDescendants()) do reg(d) end
workspace.DescendantAdded:Connect(reg)

local function promptPos(pr)
    local par = pr.Parent
    if par and par:IsA("Attachment") then return par.WorldPosition end
    if par and par:IsA("BasePart") then return par.Position end
    return nil
end

local function findBuyPrompt(m)
    for _, d in ipairs(m:GetDescendants()) do
        if d:IsA("ProximityPrompt") then return d end
    end
    local ok, pv = pcall(function() return m:GetPivot().Position end)
    if not ok then return nil end
    local best, bd = nil, 15
    for pr in pairs(promptList) do
        if pr.Parent and pr.Enabled and ((pr.ObjectText or "") .. " " .. (pr.ActionText or "")):find(m.Name, 1, true) then
            local pp = promptPos(pr)
            local d = pp and ((pp - pv) * Vector3.new(1, 0, 1)).Magnitude
            if d and d < bd then best, bd = pr, d end
        end
    end
    return best
end

local function buyBrainrot(m, cost)
    busy = true
    busyKind = "buy"
    local name = m.Name
    local price = tonumber((AnimalsData[name] or {}).Price) or 0
    local cash = currentCash()
    if cash and cash < price then
        setStatus("Pasó " .. name .. " pero no te alcanza ($" .. fmt(price) .. ").", BADC)
        busy = false busyKind = nil return
    end
    local pr = findBuyPrompt(m)
    if not pr then busy = false busyKind = nil return end
    setStatus("🛒 Yendo a comprar " .. name .. " ($" .. fmt(price) .. ")...", GOLD)
    local hum, hrp = humanoid()
    -- primero por una ruta real hasta acercarse (sale bien desde el segundo piso)
    if hum and hrp and m.Parent and pr.Parent then
        local reach = math.max(4, pr.MaxActivationDistance - 2)
        local pp = promptPos(pr) or m:GetPivot().Position
        if (pp - hrp.Position).Magnitude > 25 then
            walkPath(pp, 10, function()
                local q = promptPos(pr) or (m.Parent and m:GetPivot().Position)
                return not (m.Parent and pr.Parent) or (q and (q - hrp.Position).Magnitude <= reach + 6)
            end)
        end
    end
    local t0 = os.clock()
    while hum and hrp and m.Parent and pr.Parent and os.clock() - t0 < 8 do
        local pp = promptPos(pr) or m:GetPivot().Position
        if (pp - hrp.Position).Magnitude <= math.max(4, pr.MaxActivationDistance - 2) then break end
        hum:MoveTo(pp)
        task.wait(0.2)
    end
    local before = currentCash()
    local hadBefore = ownedMap()[name] or 0
    if m.Parent and pr.Parent then
        if type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, pr)
        else
            pcall(function()
                pr:InputHoldBegin()
                task.wait((pr.HoldDuration or 0) + 0.1)
                pr:InputHoldEnd()
            end)
        end
    end
    task.wait(1)
    local after = currentCash()
    if before and after and after < before then
        pending = {name = name, had = hadBefore, untilT = os.clock() + 40}
        setStatus("✅ Compré " .. name .. ". Espero a que llegue a tu base.", OKC)
    else
        setStatus("No pude comprar " .. name .. " (se lo llevó otro o estaba lejos).", BADC)
    end
    busy = false
    busyKind = nil
end

local function considerWalkway(m)
    if not (enabled and buyEnabled) or not m:IsA("Model") or not AnimalsData[m.Name] then return end
    if busy and busyKind ~= "collect" then return end
    if animalOnTheWay() then return end   -- primero que llegue el que ya compré
    local data, _, cost = nextRebirth()
    if not data then return end
    local miss = missingMap((data.Requirements or {}).RequiredCharacters)
    if not miss[m.Name] then return end
    local price = tonumber((AnimalsData[m.Name] or {}).Price) or 0
    local cash = currentCash()
    if cash and cash < price then return end
    if busy then
        -- está recogiendo dinero: comprar va primero
        if not interruptFor then interruptFor = m end
        return
    end
    task.spawn(buyBrainrot, m, cost)
end

-- ── Recoger dinero de tu base (pisar las placas Claim) ──
local function claimPads()
    local list = {}
    local plot = myPlot()
    local pods = plot and plot:FindFirstChild("AnimalPodiums")
    if not pods then return list end
    for _, pod in ipairs(pods:GetChildren()) do
        local claim = pod:FindFirstChild("Claim")
        if claim then
            for _, d in ipairs(claim:GetDescendants()) do
                if d:IsA("BasePart") and d:FindFirstChildOfClass("TouchTransmitter") then
                    table.insert(list, d)
                    break
                end
            end
        end
    end
    return list
end

local function padTop(pad)
    return pad.Position + Vector3.new(0, pad.Size.Y / 2, 0)
end

-- placas ordenadas: primer piso primero, y dentro de cada piso de la más cercana a la siguiente
local function orderedPads(pads, from)
    local floors = {}
    for _, p in ipairs(pads) do
        local key = math.floor(padTop(p).Y / 8 + 0.5)
        floors[key] = floors[key] or {}
        table.insert(floors[key], p)
    end
    local keys = {}
    for k in pairs(floors) do table.insert(keys, k) end
    table.sort(keys)
    local out, cur = {}, from
    for _, k in ipairs(keys) do
        local left = floors[k]
        while #left > 0 do
            local bi, bd = 1, math.huge
            for i, p in ipairs(left) do
                local d = (padTop(p) - cur).Magnitude
                if d < bd then bi, bd = i, d end
            end
            local p = table.remove(left, bi)
            table.insert(out, p)
            cur = padTop(p)
        end
    end
    return out
end

local function collectCash()
    busy = true
    busyKind = "collect"
    interruptFor = nil
    lastCollect = os.clock()
    local pads = claimPads()
    if #pads == 0 then
        setStatus("No encontré las placas para cobrar en tu base.", BADC)
        busy = false busyKind = nil return
    end
    -- lejos de la base (p. ej. después de comprar en la pasarela): reaparecer en ella
    local plot = myPlot()
    local _, hrp = humanoid()
    local spawnPart = plot and plot:FindFirstChild("Spawn")
    local home = spawnPart and spawnPart.Position or (plot and plot:GetPivot().Position)
    local lowestTop = math.huge
    for _, p in ipairs(pads) do lowestTop = math.min(lowestTop, padTop(p).Y) end
    if hrp and home and (flatDist(hrp.Position, home) > 60 or hrp.Position.Y > lowestTop + 9) then
        setStatus("💀 Lejos o en un piso alto: me reinicio para empezar desde abajo...", GOLD)
        respawnHome()
        _, hrp = humanoid()
    end
    if not hrp then busy = false busyKind = nil return end

    local before = currentCash()
    local list = orderedPads(pads, hrp.Position)
    local okCount = 0
    local report, failed = {}, 0
    local climbFailed = false
    local floorStuck = {}
    local collectStart = os.clock()
    local baseY = home and home.Y or list[1] and padTop(list[1]).Y or 0
    for i, pad in ipairs(list) do
        if not (enabled and cashEnabled) or not gui.Parent or interruptFor then break end
        if os.clock() - collectStart > 180 then
            table.insert(report, "  (me detuve: más de 3 min recogiendo)")
            break
        end
        local floorKey = math.floor(padTop(pad).Y / 8 + 0.5)
        if pad.Parent and floorStuck[floorKey] then
            failed += 1
            table.insert(report, string.format("  NO  placa %s Y=%.0f: me salté este piso (me atoré antes en él)",
                pad:GetFullName():match("AnimalPodiums%.([^%.]+)") or "?", padTop(pad).Y))
        elseif pad.Parent then
            setStatus(string.format("💰 Recogiendo dinero: placa %d/%d...", i, #list), GOLD)
            lastWalkInfo = ""
            local top = padTop(pad)
            local function there() return onPad(pad) end
            -- placa más arriba y hay una ruta tuya que sube hacia allá: usar esa primero
            do
                local _, h0 = humanoid()
                if h0 and top.Y > h0.Position.Y - 1 and not climbFailed then
                    local c = bestClimb(top.Y)
                    if c then
                        setStatus(string.format("🪜 Subiendo por tu ruta grabada (placa %d/%d)...", i, #list), GOLD)
                        if not doClimb(c) then
                            climbFailed = true
                            lastWalkInfo = "no terminó tu ruta grabada: " .. lastClimbInfo
                        end
                    end
                end
            end
            local _, hNow = humanoid()
            local padTimeout = (hNow and top.Y > hNow.Position.Y + 4) and 35 or 20
            local ok = walkPath(top, padTimeout, there)
            -- placa más arriba y sin ruta: subir por una escalera (sola o grabada), hasta 2 seguidas
            local _, h2 = humanoid()
            local tries = 0
            while not ok and h2 and top.Y > h2.Position.Y - 1 and tries < 2 and not interruptFor do
                if climbFailed then
                    lastWalkInfo = lastWalkInfo .. " · me salté este piso (la escalera ya falló en esta vuelta)"
                    break
                end
                tries += 1
                local ld = bestLadder(top.Y)
                if ld then
                    setStatus(string.format("🪜 Subiendo por la escalera (placa %d/%d)...", i, #list), GOLD)
                    if not climbLadder(ld) then
                        climbFailed = true
                        lastWalkInfo = lastWalkInfo .. " · no logró trepar: " .. lastClimbInfo
                        break
                    end
                else
                    local c = bestClimb(top.Y)
                    if not c then
                        lastWalkInfo = lastWalkInfo .. " · no encontré escalera (" .. #findLadders() .. " en tu base) ni subida grabada"
                        break
                    end
                    setStatus(string.format("🪜 Subiendo por tu subida grabada (placa %d/%d)...", i, #list), GOLD)
                    if not doClimb(c) then
                        climbFailed = true
                        lastWalkInfo = lastWalkInfo .. " · no logró trepar: " .. lastClimbInfo
                        break
                    end
                end
                ok = walkPath(top, 35, there)
                _, h2 = humanoid()
            end
            if ok then okCount += 1 else
                failed += 1
                if lastWalkInfo:find("se atoró", 1, true) then floorStuck[floorKey] = true end
            end
            table.insert(report, string.format("  %s placa %s Y=%.0f (+%.0f): %s",
                ok and "OK " or "NO ", pad:GetFullName():match("AnimalPodiums%.([^%.]+)") or "?",
                padTop(pad).Y, padTop(pad).Y - baseY, ok and "pisada" or lastWalkInfo))
            task.wait(0.3)
        end
    end
    if failed > 0 then
        local lads = {}
        for _, ld in ipairs(findLadders()) do
            table.insert(lads, string.format("Y %.0f→%.0f (%d travesaños)", ld.bottom.Position.Y, ld.top.Position.Y, #ld.parts))
        end
        local txt = string.format("===== PLACAS (%d de %d sin pisar) =====\nPathfinding: %s · Escaleras: %s\n%s\n==========",
            failed, #list, PFS and "sí" or "no", #lads > 0 and table.concat(lads, ", ") or "ninguna",
            table.concat(report, "\n"))
        print(txt)
        if type(setclipboard) == "function" then pcall(setclipboard, txt) end
    end
    local after = currentCash()
    if before and after and after > before then
        setStatus(string.format("💰 Recogí $%s (%d/%d placas)%s", fmt(after - before), okCount, #list,
            okCount < #list and " · reporte copiado" or "."), OKC)
    else
        setStatus(string.format("Pasé por %d/%d placas%s", okCount, #list,
            okCount < #list and " · reporte copiado: pégalo en el chat" or " (no había mucho para recoger)."), MUTED)
    end
    busy = false
    busyKind = nil
    -- apareció un requerido mientras recogía: ir por él ya
    local target = interruptFor
    interruptFor = nil
    if target and target.Parent and enabled and buyEnabled then
        setStatus("🛒 ¡Salió " .. target.Name .. "! Dejo de recoger y voy por él.", GOLD)
        local data, _, cost = nextRebirth()
        task.spawn(buyBrainrot, target, cost)
    end
end

-- ══════════════════ DECISIÓN ══════════════════
local function describe(miss, need, have)
    local parts = {}
    for name, n in pairs(need) do
        local h = math.min(have[name] or 0, n)
        table.insert(parts, string.format("%s %d/%d %s", name, h, n, (miss[name] and "❌" or "✅")))
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, "\n  ") or "ninguno"
end

local function tick()
    local data, n, cost = nextRebirth()
    local cash = currentCash()
    infoLbl.Text = string.format("Rebirths: %d   ·   Dinero: %s", currentRebirths(), cash and ("$" .. fmt(cash)) or tostring(stat("Cash")))
    if not data then
        reqLbl.Text = "Ya no hay más rebirths en los datos del juego (llegaste al máximo)."
        if enabled then setStatus("Llegaste al último rebirth. 🎉", OKC) end
        return
    end
    local miss, need, have = missingMap((data.Requirements or {}).RequiredCharacters)
    local cashOk = cash and cost and cash >= cost
    local charsOk = next(miss) == nil
    reqLbl.Text = string.format("Siguiente: %s\nDinero: $%s %s\nBrainrots (se consumen):\n  %s",
        tostring(data.Name or ("Rebirth " .. n)), cost and fmt(cost) or "?", cashOk and "✅" or "❌",
        describe(miss, need, have))
    if not myPlot() then reqLbl.Text = reqLbl.Text .. "\n(no encontré tu base)" end

    -- ¿hiciste un rebirth? (lo cuento y sigo con el siguiente)
    local rb = currentRebirths()
    if lastRebirths and rb > lastRebirths then
        done += 1
        alertedFor = nil
        setStatus(string.format("✅ Rebirth %d hecho (%d en esta sesión). Sigo con el siguiente.", rb, done), OKC)
    end
    lastRebirths = rb

    if not enabled or busy then return end

    -- 1) todo listo → toque automático al botón de Rebirth
    if cashOk and charsOk then
        if animalOnTheWay() then setStatus("Esperando a que llegue a tu base el que va en camino...", MUTED) return end
        if os.clock() >= pressAfter then
            pressAfter = os.clock() + 120   -- si no sale, no insistir seguido
            local before = currentRebirths()
            setStatus("Haciendo rebirth " .. n .. "...", GOLD)
            local fired = pressButton()
            task.wait(3)
            if currentRebirths() > before then
                pressAfter = 0
                return   -- (el contador de arriba lo anota en la siguiente vuelta)
            end
            -- no salió: abrir la ventana y avisar, por si estás ahí
            if alertedFor ~= n then
                alertedFor = n
                openRebirthWindow()
                alertSound()
            end
            setStatus((fired and "El toque automático no hizo el rebirth" or "Tu executor no pudo tocar el botón")
                .. ". Presiónalo tú; reintento solo en 2 min.", BADC)
        end
        return
    end

    -- 2) falta dinero → recoger (cada 45 s como mucho)
    if not cashOk then
        if cashEnabled and os.clock() - lastCollect > 45 then
            task.spawn(collectCash)
            return
        end
        if cash and cost then
            setStatus(string.format("Esperando dinero: faltan $%s%s", fmt(cost - cash),
                cashEnabled and "" or " (prende Recoger dinero)"), MUTED)
        end
        if charsOk then return end
    end

    -- 3) faltan brainrots → esperar a que pasen por la pasarela
    if not charsOk then
        local names = {}
        for name, m in pairs(miss) do table.insert(names, name .. (m > 1 and (" x" .. m) or "")) end
        if cashOk then
            setStatus("Faltan: " .. table.concat(names, ", ") .. (buyEnabled and ". Los compro cuando pasen." or " (prende Comprar requeridos)"), MUTED)
        end
    end
end

-- ══════════════════ BOTONES ══════════════════
local function paint(btn, on, textOn, textOff, colOn, colOff)
    btn.Text = on and textOn or textOff
    btn.BackgroundColor3 = on and colOn or colOff
end

toggle.MouseButton1Click:Connect(function()
    enabled = not enabled
    paint(toggle, enabled, "AUTO REBIRTH: ON", "AUTO REBIRTH: OFF", GREEN, RED)
    alertedFor = nil
    pressAfter = 0
    setStatus(enabled and "Encendido: junta lo necesario y hace el rebirth solo." or "Apagado.", enabled and GOLD or MUTED)
end)
buyToggle.MouseButton1Click:Connect(function()
    buyEnabled = not buyEnabled
    paint(buyToggle, buyEnabled, "Comprar requeridos: ON", "Comprar requeridos: OFF", GREEN, PANEL)
end)
cashToggle.MouseButton1Click:Connect(function()
    cashEnabled = not cashEnabled
    paint(cashToggle, cashEnabled, "Recoger dinero: ON", "Recoger dinero: OFF", GREEN, PANEL)
end)
-- ── Anti-AFK ──
-- Roblox te saca por inactividad escuchando player.Idled (cuenta TUS teclas/clics, no lo que hace
-- el personaje). Aquí solo se apagan esas conexiones. NADA de VirtualUser / VirtualInputManager:
-- el juego te saca si se usan.
local afkEnabled = true
local afkCount = 0
local disabledIdle = setmetatable({}, {__mode = "k"})

local function disableIdleKick()
    if type(getconnections) ~= "function" then return 0 end
    local n = 0
    local ok, conns = pcall(getconnections, player.Idled)
    if ok then
        for _, c in ipairs(conns) do
            if not disabledIdle[c] then
                local done = pcall(function() c:Disable() end)
                if done then disabledIdle[c] = true n += 1 end
            end
        end
    end
    return n
end
local function enableIdleKick()
    for c in pairs(disabledIdle) do pcall(function() c:Enable() end) end
    table.clear(disabledIdle)
end
local function afkText()
    local n = 0
    for _ in pairs(disabledIdle) do n += 1 end
    if not afkEnabled then return "Anti-AFK: OFF" end
    if type(getconnections) ~= "function" then return "Anti-AFK: ON (sin getconnections)" end
    return string.format("Anti-AFK: ON (%d apagados)", n)
end
task.spawn(function()
    while gui.Parent do
        if afkEnabled then disableIdleKick() end
        afkToggle.Text = afkText()
        task.wait(30)   -- por si el juego vuelve a conectar algo
    end
end)

-- Tu método (el de CapitanAntiAFK, que sí funciona): pasitos con el control del jugador
-- (moveVector, como mover el joystick) cada 4-7 s y un brinco cada ~30 s.
-- Solo cuando el script NO está caminando a comprar o a cobrar.
local RunService = game:GetService("RunService")
local afkControls, afkAc = nil, nil
local function grabControls()
    pcall(function()
        local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
        afkControls = pm:GetControls()
        afkAc = afkControls.activeController
    end)
end
grabControls()
player.CharacterAdded:Connect(function()
    task.wait(1)
    grabControls()
end)
local AFK_DIRS = {Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0)}
local lastBusyT = 0
RunService.Heartbeat:Connect(function()
    if busy then lastBusyT = os.clock() end
end)
local function scriptIdle() return not busy and os.clock() - lastBusyT > 5 end
task.spawn(function()
    local nextJump = os.clock() + 28 + math.random(0, 4)
    while gui.Parent do
        task.wait(4 + math.random(0, 3))
        if afkEnabled and scriptIdle() and gui.Parent then
            -- refrescar el control activo (cambia si pasas de teclado a táctil, etc.)
            pcall(function() if afkControls then afkAc = afkControls.activeController or afkAc end end)
            local dir = AFK_DIRS[math.random(1, #AFK_DIRS)]
            local t0 = os.clock()
            local conn
            conn = RunService.RenderStepped:Connect(function()
                if os.clock() - t0 >= 0.4 or not scriptIdle() or not afkEnabled then
                    conn:Disconnect()
                    pcall(function() afkAc.moveVector = Vector3.zero end)
                    return
                end
                pcall(function()
                    afkAc.moveVector = dir
                    afkAc.moveVectorIsCameraRelative = false
                end)
            end)
            if os.clock() >= nextJump then
                nextJump = os.clock() + 28 + math.random(0, 4)
                local hum = humanoid()
                if hum and hum.Health > 0 then
                    hum.Jump = true
                    task.delay(0.1, function() if afkEnabled then hum.Jump = false end end)
                end
            end
        end
    end
end)
afkToggle.MouseButton1Click:Connect(function()
    afkEnabled = not afkEnabled
    if afkEnabled then disableIdleKick() else enableIdleKick() end
    afkToggle.Text = afkText()
    afkToggle.BackgroundColor3 = afkEnabled and GREEN or PANEL
end)

-- ── Grabar una subida: tú subes, el script anota el camino ──
local recordingClimb = nil
local function refreshClimbBtn()
    if recordingClimb then
        climbBtn.Text = "⏺ Grabando... toca al llegar arriba"
        climbBtn.BackgroundColor3 = RED
    else
        climbBtn.Text = "🪜 Grabar ruta arriba" .. (#climbs > 0 and (" (" .. #climbs .. ")") or "")
        climbBtn.BackgroundColor3 = PANEL
    end
end
refreshClimbBtn()
climbBtn.MouseButton1Click:Connect(function()
    if not recordingClimb then
        local cf = plotCF()
        if not cf then setStatus("No encontré tu base: entra a ella para grabar.", BADC) return end
        recordingClimb = {}
        refreshClimbBtn()
        setStatus("⏺ Grabando: camina como siempre al piso de arriba (escaleras, escalera de mano...) y toca otra vez al llegar.", GOLD)
        task.spawn(function()
            local last = nil
            while recordingClimb and gui.Parent do
                local _, hrp = humanoid()
                local pcf = plotCF()
                if hrp and pcf then
                    local pos = hrp.Position
                    if not last or (pos - last).Magnitude > 0.8 then
                        local rel = pcf:PointToObjectSpace(pos)
                        table.insert(recordingClimb, {x = rel.X, y = rel.Y, z = rel.Z})
                        last = pos
                    end
                end
                task.wait(0.1)
            end
        end)
    else
        local pts = recordingClimb
        recordingClimb = nil
        -- quedarse solo con el tramo desde el punto más bajo hasta el más alto
        local lo, hi = 1, 1
        for i, q in ipairs(pts) do
            if q.y < pts[lo].y then lo = i end
        end
        for i = lo, #pts do
            if pts[i].y > pts[hi].y or hi < lo then hi = i end
        end
        local seg = {}
        for i = math.max(1, lo), #pts do
            table.insert(seg, pts[i])
            if i >= hi then
                -- un par de pasos más para quedar bien arriba del piso
                for j = i + 1, math.min(#pts, i + 4) do table.insert(seg, pts[j]) end
                break
            end
        end
        if #seg >= 3 and seg[#seg].y - seg[1].y > 5 then
            table.insert(climbs, seg)
            saveClimbs()
            setStatus(string.format("✅ Ruta guardada (sube %.0f studs, %d pasos). Ya la usa para las placas de arriba.",
                seg[#seg].y - seg[1].y, #seg), OKC)
        else
            setStatus("No se grabó una subida (no subiste lo suficiente). Intenta otra vez.", BADC)
        end
        refreshClimbBtn()
    end
end)
climbClear.MouseButton1Click:Connect(function()
    climbs = {}
    recordingClimb = nil
    saveClimbs()
    refreshClimbBtn()
    setStatus("Borré las subidas grabadas.", MUTED)
end)

closeBtn.MouseButton1Click:Connect(function()
    enabled = false
    enableIdleKick()
    gui:Destroy()
end)

-- pasarela: los que aparecen y los que ya van caminando
do
    local function hook(rendered)
        rendered.ChildAdded:Connect(function(m) task.delay(0.3, considerWalkway, m) end)
    end
    local r0 = workspace:FindFirstChild("RenderedMovingAnimals")
    if r0 then hook(r0) else
        workspace.ChildAdded:Connect(function(c) if c.Name == "RenderedMovingAnimals" then hook(c) end end)
    end
    task.spawn(function()
        while gui.Parent do
            task.wait(1.5)
            local r = workspace:FindFirstChild("RenderedMovingAnimals")
            if r and enabled and buyEnabled and (not busy or (busyKind == "collect" and not interruptFor)) then
                for _, m in ipairs(r:GetChildren()) do
                    considerWalkway(m)
                    if (busy and busyKind ~= "collect") or interruptFor then break end
                end
            end
        end
    end)
end

task.spawn(function()
    while gui.Parent do
        pcall(tick)
        task.wait(2)
    end
end)

if next(RebirthData) == nil then
    setStatus("No pude leer Datas.Rebirth (¿estás en Steal a Brainrot?).", BADC)
end
