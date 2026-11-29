if getgenv().BlitzCleanup then pcall(getgenv().BlitzCleanup) end

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local StarterGui  = game:GetService("StarterGui")
local LP          = Players.LocalPlayer

repeat task.wait() until workspace.CurrentCamera
local cam = workspace.CurrentCamera

local CFG = {
    aimTeam    = true,
    aimFFA     = true,
    esp        = true,
    hard       = false,
    aimPct     = 0.30,
    smooth     = 0.18,
    red        = Color3.fromRGB(255, 45, 45),
    blue       = Color3.fromRGB(60, 160, 255),
    green      = Color3.fromRGB(0, 255, 130),
    bg         = Color3.fromRGB(9, 20, 14),
}

local conns, espData = {}, {}
local aimData = {part = nil, dt = 1 / 60}
local lastTarget, lastCamWrite, hookOK, espCount, filterFell = "—", 0, false, 0, false
local hasTeams = false
local hookedMT, oldNewIndex

local function bind(c) table.insert(conns, c) end
local function notify(t)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title = "BLITZ", Text = t, Duration = 3})
    end)
end

local function fovRadius()
    return math.clamp(cam.ViewportSize.Y * CFG.aimPct, 60, 600)
end

-- ============================ DETECCIÓN DE EQUIPOS ============================
local TEAM_ATTRS = {"Team", "team", "TeamId", "teamId", "TeamName", "teamName"}

local function sameTeam(a, b)
    if a.Team and b.Team and a.Team == b.Team then return true end
    if a.TeamColor and b.TeamColor and a.TeamColor == b.TeamColor
        and a.TeamColor ~= Enum.TeamColor.White then return true end
    for _, k in ipairs(TEAM_ATTRS) do
        local av, bv = a:GetAttribute(k), b:GetAttribute(k)
        if av ~= nil and bv ~= nil and av == bv then return true end
    end
    return false
end

local _ht, _htTime = false, 0
local function detectTeams()
    if tick() - _htTime < 1.5 then return _ht end
    _htTime = tick()
    local seen, n = {}, 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then
            if p.Team then seen["t:" .. tostring(p.Team)] = true; n = n + 1 end
            if p.TeamColor and p.TeamColor ~= Enum.TeamColor.White then
                seen["c:" .. tostring(p.TeamColor)] = true; n = n + 1
            end
            for _, k in ipairs(TEAM_ATTRS) do
                local v = p:GetAttribute(k)
                if v ~= nil then seen["a:" .. k .. tostring(v)] = true; n = n + 1 end
            end
        end
    end
    local c = 0
    for _ in pairs(seen) do c = c + 1 end
    _ht = (n >= 2 and c >= 2)
    return _ht
end

local function isEnemy(p, ignoreTeams)
    if p == LP then return false end
    if ignoreTeams then return true end
    return not sameTeam(p, LP)
end

-- Resuelve qué botón manda: el de equipo solo si hay equipos
local function resolveTargeting(teams)
    if teams and CFG.aimTeam then return true, false end
    if CFG.aimFFA then return true, true end
    return false, true
end

-- ============================ AIMBOT ============================
local rp = RaycastParams.new()
if not pcall(function() rp.FilterType = Enum.RaycastFilterType.Exclude end) then
    rp.FilterType = Enum.RaycastFilterType.Blacklist
end

local function visible(char, part)
    local ignore = {char}
    if LP.Character then table.insert(ignore, LP.Character) end
    rp.FilterDescendantsInstances = ignore
    local origin = cam.CFrame.Position
    local hit = workspace:Raycast(origin, part.Position - origin, rp)
    return hit == nil or hit.Instance:IsDescendantOf(char)
end

local function aimPart(p)
    local char = p.Character
    if not char then return nil end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local function bestTarget(ignoreTeams)
    local center, bestD, bestP, bestPart = cam.ViewportSize / 2, math.huge
    local fov = fovRadius()
    for _, p in ipairs(Players:GetPlayers()) do
        if isEnemy(p, ignoreTeams) then
            local char = p.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local part = aimPart(p)
                if part then
                    local sp, on = cam:WorldToViewportPoint(part.Position)
                    if on then
                        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if d < fov and d < bestD and visible(char, part) then
                            bestD, bestP, bestPart = d, p, part
                        end
                    end
                end
            end
        end
    end
    return bestP, bestPart
end

local function applyAim(cf)
    local part = aimData.part
    if not part then return cf end
    local goal = CFrame.lookAt(cf.Position, part.Position)
    local a = CFG.hard and 1 or math.clamp(CFG.smooth * (aimData.dt * 60), 0.02, 1)
    return cf:Lerp(goal, a)
end

RunService:BindToRenderStep("BlitzAim", Enum.RenderPriority.Camera.Value - 1, function(dt)
    aimData.dt = dt
    cam = workspace.CurrentCamera
    if not cam then aimData.part = nil; return end

    if fovRing then
        local r = fovRadius()
        fovRing.Size = UDim2.fromOffset(r * 2, r * 2)
        fovRing.Visible = CFG.aimTeam or CFG.aimFFA
    end

    hasTeams = detectTeams()
    local active, ignore = resolveTargeting(hasTeams)
    filterFell = false

    if not active then
        aimData.part = nil
        lastTarget = "—"
        return
    end

    local target, part = bestTarget(ignore)
    if not target and not ignore then
        target, part = bestTarget(true)
        filterFell = target ~= nil
    end

    aimData.part = part
    lastTarget = target and (target.Name .. " [HEAD]") or "—"
end)

pcall(function()
    hookedMT = getrawmetatable(game)
    oldNewIndex = hookedMT.__newindex
    setreadonly(hookedMT, false)
    hookedMT.__newindex = newcclosure(function(self, k, v)
        if k == "CFrame" and aimData.part and self == workspace.CurrentCamera then
            lastCamWrite = tick()
            v = applyAim(v)
        end
        return oldNewIndex(self, k, v)
    end)
    setreadonly(hookedMT, true)
    hookOK = true
end)

RunService:BindToRenderStep("BlitzAimApply", Enum.RenderPriority.Camera.Value + 1000, function()
    cam = workspace.CurrentCamera
    if not cam or not aimData.part then return end
    if tick() - lastCamWrite < 0.05 then return end
    cam.CFrame = applyAim(cam.CFrame)
end)

-- ============================ INTERFAZ ============================
local sg = Instance.new("ScreenGui")
sg.Name, sg.ResetOnSpawn, sg.DisplayOrder = "BlitzMenu", false, 999
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
sg.Parent = LP:WaitForChild("PlayerGui")
getgenv().BlitzGui = sg

local function corner(obj, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = obj
end

local function stroke(obj, color, th)
    local s = Instance.new("UIStroke")
    s.Color, s.Thickness, s.Transparency = color, th or 1, 0.15
    s.Parent = obj
    return s
end

local fovRing = Instance.new("Frame")
fovRing.AnchorPoint = Vector2.new(0.5, 0.5)
fovRing.Position = UDim2.fromScale(0.5, 0.5)
fovRing.Size = UDim2.fromOffset(200, 200)
fovRing.BackgroundTransparency = 1
fovRing.ZIndex = 0
fovRing.Parent = sg
corner(fovRing, 500)
stroke(fovRing, CFG.red, 1)

-- ============================ ESP (marcos de GUI) ============================
local function buildESP(p)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.ZIndex = 1
    holder.Parent = sg

    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.Parent = holder
    stroke(box, CFG.blue, 1)

    local nm = Instance.new("TextLabel")
    nm.BackgroundTransparency = 1
    nm.Font = Enum.Font.GothamBold
    nm.TextSize = 13
    nm.TextColor3 = CFG.blue
    nm.TextStrokeColor3 = Color3.new(0, 0, 0)
    nm.TextStrokeTransparency = 0
    nm.Text = p.Name
    nm.Parent = holder

    local ds = Instance.new("TextLabel")
    ds.BackgroundTransparency = 1
    ds.Font = Enum.Font.Code
    ds.TextSize = 12
    ds.TextColor3 = CFG.blue
    ds.TextStrokeColor3 = Color3.new(0, 0, 0)
    ds.TextStrokeTransparency = 0
    ds.Parent = holder

    espData[p] = {holder = holder, box = box, name = nm, dist = ds}
end

local function clearESP(p)
    local d = espData[p]
    if not d then return end
    pcall(function() d.holder:Destroy() end)
    espData[p] = nil
end

bind(RunService.RenderStepped:Connect(function()
    espCount = 0
    if not cam then return end

    local active, ignore = resolveTargeting(hasTeams)
    local anyFiltered = false
    if CFG.esp and active and not ignore then
        for _, p in ipairs(Players:GetPlayers()) do
            if isEnemy(p, false) then anyFiltered = true; break end
        end
        if not anyFiltered then ignore = true end
    end

    for _, p in ipairs(Players:GetPlayers()) do
        local char = p.Character
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        local show = CFG.esp and isEnemy(p, ignore) and char and hum and hum.Health > 0
        local d = espData[p]

        if not show then
            if d then d.holder.Visible = false end
        else
            local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
            local root = char:FindFirstChild("HumanoidRootPart")
            if head and root then
                local top = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.7, 0))
                local bot = cam:WorldToViewportPoint(root.Position - Vector3.new(0, 2.3, 0))
                if top.Z > 0 and bot.Z > 0 then
                    if not d then buildESP(p); d = espData[p] end
                    espCount = espCount + 1
                    local h = math.max(math.abs(bot.Y - top.Y), 18)
                    local w = h * 0.5
                    local x, y = top.X - w / 2, top.Y

                    d.holder.Visible = true
                    d.holder.Position = UDim2.fromOffset(x, y)
                    d.holder.Size = UDim2.fromOffset(w, h + 32)

                    d.box.Position = UDim2.fromOffset(0, 0)
                    d.box.Size = UDim2.fromOffset(w, h)

                    d.name.Position = UDim2.fromOffset(0, -16)
                    d.name.Size = UDim2.fromOffset(w, 16)

                    d.dist.Position = UDim2.fromOffset(0, h + 2)
                    d.dist.Size = UDim2.fromOffset(w, 14)
                    d.dist.Text = math.floor((cam.CFrame.Position - root.Position).Magnitude) .. "m"
                elseif d then
                    d.holder.Visible = false
                end
            end
        end
    end
end))

-- ============================ MENÚ ============================
local scale = Instance.new("UIScale")
local function fitScale()
    scale.Scale = math.clamp(cam.ViewportSize.X / 390, 0.82, 1.12)
end
fitScale()
bind(cam:GetPropertyChangedSignal("ViewportSize"):Connect(fitScale))

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(158, 340)
main.Position = UDim2.fromOffset(12, 54)
main.BackgroundColor3 = CFG.bg
main.BackgroundTransparency = 0.12
main.BorderSizePixel = 0
main.ZIndex = 2
main.Parent = sg
scale.Parent = main
corner(main, 12)
stroke(main, CFG.green, 1.4)

local bar = Instance.new("Frame")
bar.Size = UDim2.new(1, 0, 0, 30)
bar.BackgroundTransparency = 1
bar.ZIndex = 3
bar.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -34, 1, 0)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = CFG.green
title.Text = "BLITZ // MOBILE"
title.ZIndex = 4
title.Parent = bar

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -30, 0, 3)
minBtn.BackgroundColor3 = Color3.fromRGB(16, 40, 28)
minBtn.Text = "–"
minBtn.TextColor3 = CFG.green
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.AutoButtonColor = false
minBtn.BorderSizePixel = 0
minBtn.ZIndex = 4
minBtn.Parent = bar
corner(minBtn, 7)

local circle = Instance.new("TextButton")
circle.Size = UDim2.fromOffset(46, 46)
circle.Position = main.Position
circle.BackgroundColor3 = CFG.bg
circle.BackgroundTransparency = 0.1
circle.Text = "B"
circle.TextColor3 = CFG.green
circle.Font = Enum.Font.GothamBold
circle.TextSize = 16
circle.AutoButtonColor = false
circle.BorderSizePixel = 0
circle.Visible = false
circle.ZIndex = 2
circle.Parent = sg
corner(circle, 500)
stroke(circle, CFG.green, 1.6)

local function setMin(v)
    if v then circle.Position = main.Position end
    main.Visible = not v
    circle.Visible = v
    if not v then main.Position = circle.Position end
end

local function makeToggle(text, key, order, onColor)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 34)
    b.Position = UDim2.new(0, 8, 0, 34 + order * 38)
    b.BackgroundColor3 = Color3.fromRGB(15, 36, 25)
    b.Text = ""
    b.AutoButtonColor = false
    b.BorderSizePixel = 0
    b.ZIndex = 3
    b.Parent = main
    corner(b, 8)
    local s = stroke(b, Color3.fromRGB(45, 80, 62), 1)

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -56, 1, 0)
    l.Position = UDim2.fromOffset(10, 0)
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamBold
    l.TextSize = 12
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextColor3 = Color3.fromRGB(150, 190, 170)
    l.Text = text
    l.ZIndex = 4
    l.Parent = b

    local st = Instance.new("TextLabel")
    st.Size = UDim2.fromOffset(42, 34)
    st.Position = UDim2.new(1, -46, 0, 0)
    st.BackgroundTransparency = 1
    st.Font = Enum.Font.GothamBold
    st.TextSize = 11
    st.TextColor3 = Color3.fromRGB(110, 140, 125)
    st.Text = "OFF"
    st.ZIndex = 4
    st.Parent = b

    local function refresh()
        local on = CFG[key]
        local col = onColor or CFG.green
        s.Color = on and col or Color3.fromRGB(45, 80, 62)
        s.Transparency = on and 0.05 or 0.15
        l.TextColor3 = on and col or Color3.fromRGB(150, 190, 170)
        st.TextColor3 = on and col or Color3.fromRGB(110, 140, 125)
        st.Text = on and "ON" or "OFF"
    end
    refresh()
    b.MouseButton1Click:Connect(function()
        CFG[key] = not CFG[key]
        refresh()
    end)
    return b, refresh, l, st, s
end

local aimTeamBtn, refreshAimTeam, aimTeamLabel, aimTeamState, aimTeamStroke =
    makeToggle("AIM EQUIPO", "aimTeam", 0, Color3.fromRGB(80, 200, 255))
makeToggle("AIM FFA", "aimFFA", 1)
makeToggle("ESP", "esp", 2, Color3.fromRGB(60, 160, 255))
makeToggle("HARD LOCK", "hard", 3, Color3.fromRGB(255, 190, 90))

local function makeStepRow(labelText, y, get, set, minV, maxV, step, isPct)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -16, 0, 30)
    row.Position = UDim2.new(0, 8, 0, y)
    row.BackgroundColor3 = Color3.fromRGB(15, 36, 25)
    row.BorderSizePixel = 0
    row.ZIndex = 3
    row.Parent = main
    corner(row, 8)
    stroke(row, Color3.fromRGB(45, 80, 62), 1)

    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -76, 1, 0)
    l.Position = UDim2.fromOffset(10, 0)
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.GothamBold
    l.TextSize = 12
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextColor3 = Color3.fromRGB(150, 190, 170)
    l.Text = labelText
    l.ZIndex = 4
    l.Parent = row

    local val = Instance.new("TextLabel")
    val.Size = UDim2.fromOffset(38, 30)
    val.Position = UDim2.new(1, -72, 0, 0)
    val.BackgroundTransparency = 1
    val.Font = Enum.Font.Code
    val.TextSize = 12
    val.TextColor3 = CFG.green
    val.Text = isPct and tostring(math.floor(get() * 100)) or tostring(get())
    val.ZIndex = 4
    val.Parent = row

    local function stepBtn(sym, dx)
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(28, 30)
        b.Position = UDim2.new(1, dx, 0, 0)
        b.BackgroundTransparency = 1
        b.Text = sym
        b.Font = Enum.Font.GothamBold
        b.TextSize = 16
        b.TextColor3 = CFG.green
        b.AutoButtonColor = false
        b.ZIndex = 4
        b.Parent = row
        return b
    end

    stepBtn("−", -34).MouseButton1Click:Connect(function()
        set(math.clamp(get() - step, minV, maxV))
        val.Text = isPct and tostring(math.floor(get() * 100)) or tostring(get())
    end)
    stepBtn("+", -6).MouseButton1Click:Connect(function()
        set(math.clamp(get() + step, minV, maxV))
        val.Text = isPct and tostring(math.floor(get() * 100)) or tostring(get())
    end)
end

makeStepRow("FOV", 190,
    function() return CFG.aimPct end,
    function(v) CFG.aimPct = v end,
    0.12, 0.60, 0.05, true)

makeStepRow("SUAVIDAD", 228,
    function() return CFG.smooth end,
    function(v) CFG.smooth = v end,
    0.10, 1.00, 0.10, false)

local modeLabel = Instance.new("TextLabel")
modeLabel.Size = UDim2.new(1, -16, 0, 14)
modeLabel.Position = UDim2.new(0, 8, 1, -34)
modeLabel.BackgroundTransparency = 1
modeLabel.Font = Enum.Font.GothamBold
modeLabel.TextSize = 9
modeLabel.TextColor3 = Color3.fromRGB(90, 150, 120)
modeLabel.Text = "EQUIPOS: --"
modeLabel.ZIndex = 3
modeLabel.Parent = main

local dbgLabel = Instance.new("TextLabel")
dbgLabel.Size = UDim2.new(1, -16, 0, 14)
dbgLabel.Position = UDim2.new(0, 8, 1, -19)
dbgLabel.BackgroundTransparency = 1
dbgLabel.Font = Enum.Font.Code
dbgLabel.TextSize = 9
dbgLabel.TextXAlignment = Enum.TextXAlignment.Left
dbgLabel.TextColor3 = Color3.fromRGB(120, 200, 160)
dbgLabel.Text = "TARGET: —"
dbgLabel.ZIndex = 3
dbgLabel.Parent = main

task.spawn(function()
    while sg.Parent do
        -- el botón de equipo se apaga solo si no hay equipos
        if hasTeams then
            aimTeamLabel.TextColor3 = CFG.aimTeam and Color3.fromRGB(80, 200, 255) or Color3.fromRGB(150, 190, 170)
            aimTeamStroke.Color = CFG.aimTeam and Color3.fromRGB(80, 200, 255) or Color3.fromRGB(45, 80, 62)
            modeLabel.Text = filterFell and "EQUIPOS: SÍ · respaldo" or "EQUIPOS: SÍ · solo enemigos"
            modeLabel.TextColor3 = filterFell and Color3.fromRGB(255, 190, 90) or CFG.green
        else
            aimTeamLabel.TextColor3 = Color3.fromRGB(95, 110, 100)
            aimTeamStroke.Color = Color3.fromRGB(45, 80, 62)
            aimTeamState.Text = "N/A"
            aimTeamState.TextColor3 = Color3.fromRGB(95, 110, 100)
            modeLabel.Text = "EQUIPOS: NO · AIM FFA"
            modeLabel.TextColor3 = Color3.fromRGB(255, 190, 90)
        end
        dbgLabel.Text = "T:" .. lastTarget .. " | ESP:" .. espCount .. " | HOOK:" .. (hookOK and "OK" or "NO")
        task.wait(0.2)
    end
end)

local function draggable(handle, target, onTap)
    local dragging, startInput, startPos, moved = false, nil, nil, false

    bind(handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging, moved, startInput, startPos = true, false, input.Position, target.Position
        end
    end))

    bind(UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseMovement then
            local d = input.Position - startInput
            if d.Magnitude > 7 then moved = true end
            target.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))

    bind(UIS.InputEnded:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
            if onTap and not moved then onTap() end
        end
    end))
end

draggable(bar, main)
draggable(circle, circle, function() setMin(false) end)
bind(minBtn.MouseButton1Click:Connect(function() setMin(true) end))

-- ============================ LIMPIEZA ============================
local function cleanup()
    pcall(function() RunService:UnbindFromRenderStep("BlitzAim") end)
    pcall(function() RunService:UnbindFromRenderStep("BlitzAimApply") end)
    if hookedMT and oldNewIndex then
        pcall(function()
            setreadonly(hookedMT, false)
            hookedMT.__newindex = oldNewIndex
            setreadonly(hookedMT, true)
        end)
    end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for p in pairs(espData) do clearESP(p) end
    pcall(function() sg:Destroy() end)
    getGenv().BlitzCleanup = nil
end
getGenv().BlitzCleanup = cleanup

bind(Players.PlayerRemoving:Connect(clearESP))
notify("BLITZ v7 · AIM EQUIPO / AIM FFA · ESP por GUI")
