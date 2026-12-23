-- CASTLE OF HORRORS : WEREWOLF + MINIGUN + POINTS
-- Fichier autonome assemble a partir de farm_halloween_protect.lua,
-- kronax_minigun.lua, des dumps CastleOfHorrors et du module points valide.
-- Slot 1 : WaterMinigun ; slot 2 : Werewolf. F/G/clic ; R = transformation.
-- F8 ou ARRETER : arret complet. F7 : arret des points uniquement.
-- Hub : interrupteur "Castle Werewolf". Lance partout, il ne fait rien hors
-- de workspace.Map.CastleOfHorrors (barre d'etat cachee). Retry automatique
-- integre (AUTO_RETRY) : le hub n'a pas a le relancer apres un Retry.
-- Modifs du 23/12 :
--  * potion deja prise : plus de blocage (prompt disparu, compteur qui
--    monte, ou plus rien sur place -> drop oublie, retour au combat) ;
--  * UseHeal / StartDungeon sans reponse : verrou libere apres un delai ;
--  * esquive du boss : points autour du boss, altitude limitee (avant, sur
--    certains patternes du Cavalier il montait trop haut et ne touchait plus) ;
--  * vitesse de marche (WalkSpeed) a 150 ; le vol reste a 100.
--  * Retry : le clic tombait a cote (inset retire a tort) et l'ecran de fin
--    n'etait lu que si la carte etait encore la ; essais toutes les 2 s,
--    declenchement direct du bouton a partir du 2e.
--  * soins : boire passe avant le ramassage ; sous le seuil depuis 5 s sans
--    potion -> secours, meme avec du stock ou pendant le delai de 20 s.
--  * journal logs/castle_farm.txt active (raisons des refus de potion,
--    declenchement du protect, essais de Retry).
local CONFIG = {
    MAP = "CastleOfHorrors", AUTO_START = true, AUTO_RETRY = true,
    AUTO_POINTS = true, AUTO_POTION = true, AUTO_COLLECT_POTIONS = true,
    POTION_SEARCH_RANGE = 1500, POTION_HEIGHT_RANGE = 40,
    POTION_DROP_TTL = 180, POTION_PICKUP_ATTEMPTS = 3,
    POTION_PICKUP_CONFIRM = 5, POTION_APPROACH_TIMEOUT = 12,
    POTION_ATTRIBUTE = "VampyricPotions", POTION_MAX = 3,
    MINIGUN_HEAL_KEY = Enum.KeyCode.C, MINIGUN_HEAL_RETRY = 8,
    -- Potion deja prise : drop oublie s'il n'y a plus de prompt a moins de
    -- POTION_GONE_RADIUS studs pendant POTION_GONE_DELAY s.
    POTION_GONE_RADIUS = 12, POTION_GONE_DELAY = 1.5,
    -- Appels serveur sans reponse : verrou libere apres ce delai (s).
    USEHEAL_TIMEOUT = 8, CALL_TIMEOUT = 15,
    FLY_SPEED = 100, NOCLIP = true, -- vitesse BodyVelocity, independante de WalkSpeed
    -- Vitesse de marche (Humanoid.WalkSpeed) tenue pendant que le farm pilote
    -- le perso ; l'ancienne valeur est remise a l'arret / hors du donjon.
    WALK_SPEED = 150,
    MOB_DISTANCE = 7, MOB_MINIGUN_DISTANCE = 24, MOB_ATTACK_RANGE = 38,
    BOSS_RADIUS = 55, BOSS_HEIGHT = 18, BOSS_ORBIT_SPEED = 0.45,
    -- Esquive du boss : hauteurs essayees (au-dessus du boss), par ordre de
    -- preference, et hauteur maximale. Au-dela, le minigun ne touche plus.
    BOSS_DODGE_HEIGHTS = {18, 8, 28}, BOSS_MAX_HEIGHT = 30,
    BOSS_DODGE_RADII = {55, 40, 70, 30, 90},
    MINIGUN_RANGE = 350, MINIGUN_BURST = 60, MINIGUN_PAUSE = 2,
    MINIGUN_FIRST_HIT_GRACE = 10, MINIGUN_NO_DAMAGE = 3,
    RAGE_REQUIRED = 30, TRANSFORM_RETRY = 6, EQUIP_RETRY = 1.2,
    -- Cadences maximales de tentatives, pas des recharges serveur supposees.
    F_INTERVAL = 1.1, G_INTERVAL = 1.3, MOUSE_INTERVAL = 0.38,
    POTION_HP = 0.50, RESCUE_HP = 0.20, RESCUE_NO_POTION_HP = 0.50, RESCUE_HEIGHT = 2000,
    RESCUE_RETURN_HP = 0.80,
    DODGE_MARGIN = 5, DODGE_LOOKAHEAD = 2, DODGE_LINGER = 0.5,
    EMERGENCY_DODGE = true, EMERGENCY_BEFORE = 0.20,
    -- Retry : attente apres l'apparition du bouton, puis 1 essai toutes les
    -- RETRY_INTERVAL s (clic, puis declenchement direct a partir du 2e).
    RETRY_DELAY = 1, RETRY_INTERVAL = 2,
    -- Sous POTION_HP depuis LOW_HP_RESCUE_AFTER s sans potion qui passe :
    -- secours, meme avec des potions en stock et meme pendant le delai.
    LOW_HP_RESCUE_AFTER = 5,
    -- Journal logs/castle_farm.txt (workspace de l'executor), reecrit toutes
    -- les 5 s : Retry, potions, secours. Coupe tout seul si writefile echoue.
    LOG_FILE = true,
}
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local VIM = game:GetService("VirtualInputManager")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local player = Players.LocalPlayer
if not player then warn("[CASTLE] Joueur local absent") return end
if type(_G.StopCastleFarm) == "function" then pcall(_G.StopCastleFarm, "remplacement") end
-- Hub : plusieurs interrupteurs peuvent etre allumes. Les farms Halloween,
-- Kronax et Lunos attendent leur propre carte (HalloweenDungeon,
-- TimeRaidDungeon, LunosRaid) : on ne les coupe plus et on ne refuse plus
-- de demarrer (avant, lance depuis le hub, ce fichier arretait Kronax /
-- Lunos dans leur raid, ou refusait de tourner si Halloween etait allume).
if type(_G.StopCastleAutoPoints) == "function" then pcall(_G.StopCastleAutoPoints, "integration Castle") end
local F = {}
local S = { running = true, connections = {}, charConnections = {},
    keys = {}, collisions = {}, hazards = {}, warnings = {}, logs = {},
    nextEquip = 0, nextTransform = 0, nextF = 0, nextG = 0, nextClick = 0,
    nextPotion = 0, nextRescue = 0, nextPrompt = 0, nextMiniHeal = 0,
    potionInfo = "attente", potionFallbackUntil = 0,
    nextLog = 0, nextStart = 0, nextRetry = 0,
    mini = {}, decoys = setmetatable({}, {__mode="k"}),
    potionIgnored = {}, potionAttempts = {}, potionDrops = {},
    state = "Chargement",
    pointsStarted = false }
-- Les appels deja envoyes survivent a une relance ; aucun doublon concurrent.
local calls = _G.CastleFarmCalls
if type(calls) ~= "table" then calls = {} _G.CastleFarmCalls = calls end
function F.path(root, ...)
    for _, name in ipairs({...}) do root = root and root:FindFirstChild(name) end
    return root
end
function F.remote(service, kind, name)
    return F.path(RS, "ReplicatedStorage", "Packages", "Knit", "Services", service, kind, name)
end
function F.log(text)
    local line = os.date("%H:%M:%S") .. " " .. text
    print("[CASTLE] " .. line)
    S.logs[#S.logs + 1] = line
    if #S.logs > 350 then table.remove(S.logs, 1) end
end
function F.warnOnce(key, text)
    if S.warnings[key] then return end
    S.warnings[key] = true F.log(text)
end
function F.connect(signal, fn, list)
    local c = signal:Connect(function(...)
        if S.running then
            local ok, err = pcall(fn, ...)
            if not ok then F.warnOnce(tostring(err), "Erreur evenement : " .. tostring(err)) end
        end
    end)
    table.insert(list or S.connections, c)
    return c
end
function F.disconnect(list)
    for _, c in ipairs(list) do pcall(function() c:Disconnect() end) end
    for k in pairs(list) do list[k] = nil end
end
function F.map() return F.path(workspace, "Map", CONFIG.MAP) end
function F.active()
    return F.map() ~= nil and workspace:GetAttribute("PlaceMode") == "Dungeon"
        and type(workspace:GetAttribute("CurrentFloor")) == "number"
end
function F.rooms() return F.path(F.map(), "Map", "Rooms") end
function F.live()
    return S.char and S.char == player.Character and S.char.Parent
        and S.hum and S.root and S.root.Parent and S.hum.Health > 0
end
function F.flat(v) return Vector3.new(v.X, 0, v.Z) end
function F.part(o)
    if not o then return nil end
    if o:IsA("BasePart") then return o end
    return o:FindFirstChild("HumanoidRootPart") or o:FindFirstChild("Handle")
        or o:FindFirstChildWhichIsA("BasePart", true)
end
function F.bossKind(m)
    if not m then return nil end
    local n = m.Name:lower()
    local base = m:GetAttribute("Base")
    if base == "BossOne" or n:find("headless horseman", 1, true) then return "Headless Horseman" end
    if base == "BossTwo" or n:find("phantom king", 1, true) then return "Phantom King" end
    if m:GetAttribute("Boss") == true then return "Boss inconnu" end
end
function F.transformed()
    return S.char and (S.char:GetAttribute("Wolf") == true
        or S.char:GetAttribute("Transformed") == true
        or S.char:GetAttribute("ServerTransform") == true)
end
function F.transformBusy()
    return S.char and S.char:GetAttribute("ClientTransform") == true and not F.transformed()
end
function F.tool() return S.char and S.char:FindFirstChildOfClass("Tool") end
function F.isMini(tool)
    if not tool then return false end
    local name = (tool.Name .. " " .. tostring(tool:GetAttribute("WeaponBase") or "")):lower()
    return name:find("minigun", 1, true) ~= nil
end
function F.isWolf(tool)
    if not tool or tool:GetAttribute("Type") ~= "Elements" then return false end
    return tool:GetAttribute("UUID") == "Werewolf"
        or tool.Name:lower():find("werewolf", 1, true) ~= nil
end
function F.blocked()
    if not F.live() then return true end
    if S.root.Anchored or UIS:GetFocusedTextBox() then return true end
    for _, o in ipairs({S.char, S.hum}) do
        for _, name in ipairs({"Stunned", "Status_Stunned", "Status_Stun"}) do
            local value = o:FindFirstChild(name)
            if o:GetAttribute(name) == true or (value and value:IsA("BoolValue") and value.Value) then return true end
        end
    end
    return false
end
function F.release()
    if S.mouse then
        local m = S.mouse S.mouse = nil
        pcall(function() VIM:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0) end)
    end
    S.lastAssert = nil
end
function F.resetMini(delay)
    F.release()
    S.mini = {restart = os.clock() + (delay or 0)}
end
function F.tap(key, duration)
    if not S.running or S.uiBusy or not F.live() then return false end
    S.keys[key] = true
    local ok = pcall(function() VIM:SendKeyEvent(true, key, false, game) end)
    task.wait(duration or 0.08)
    pcall(function() VIM:SendKeyEvent(false, key, false, game) end)
    S.keys[key] = nil
    return ok and S.running
end
function F.aim(pos)
    local cam = workspace.CurrentCamera
    if not cam or not pos then return nil end
    -- Comme le minigun Kronax : camera orientee vers la cible, souris au centre.
    if (pos - cam.CFrame.Position).Magnitude > 0.1 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, pos)
    end
    local xy = cam.ViewportSize / 2
    VIM:SendMouseMoveEvent(xy.X, xy.Y, game)
    return xy
end
function F.hold(pos)
    if not S.running then return false end
    local xy = F.aim(pos)
    if not xy then return false end
    if S.mouse and os.clock() - (S.lastAssert or 0) < 0.45 then return true end
    VIM:SendMouseButtonEvent(xy.X, xy.Y, 0, true, game, 0)
    S.mouse, S.lastAssert = xy, os.clock()
    return true
end
function F.click(pos)
    F.release()
    if not F.hold(pos) then return end
    task.wait(0.04)
    F.release()
end
function F.equip(slot)
    local tool = F.tool()
    local good = slot == 1 and F.isMini(tool) or slot == 2 and F.isWolf(tool)
    if good and not tool:GetAttribute("Disabled") then return true end
    if os.clock() < S.nextEquip then return false end
    if slot == 1 and (F.transformed() or F.transformBusy()) then return false end
    S.nextEquip = os.clock() + CONFIG.EQUIP_RETRY
    F.resetMini()
    F.tap(slot == 1 and Enum.KeyCode.One or Enum.KeyCode.Two)
    return false -- attendre la confirmation de l'outil au prochain passage
end
function F.float(velocity)
    if not F.live() then return end
    if not S.velocity or S.velocity.Parent ~= S.root then
        if S.velocity then S.velocity:Destroy() end
        S.velocity = Instance.new("BodyVelocity")
        S.velocity.Name = "CastleFarmFloat"
        S.velocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
        S.velocity.P = 10000 S.velocity.Parent = S.root
    end
    S.velocity.Velocity = velocity
end
function F.teleport(position)
    if not S.running or not F.live() or F.blocked() then return false end
    F.release() F.float(Vector3.zero)
    S.root.CFrame=CFrame.new(position)*S.root.CFrame.Rotation
    S.root.AssemblyLinearVelocity=Vector3.zero
    S.goal=position
    return true
end
function F.tripValid(trip)
    return trip and trip.char==S.char and trip.map==F.map()
        and trip.floor==workspace:GetAttribute("CurrentFloor") and F.live()
end
function F.returnPotion(nearest)
    local trip=S.potionTrip
    if not trip then return end
    S.potionTrip=nil S.pickupTarget=nil S.nextPickup=os.clock()+0.8
    if not F.tripValid(trip) then return end
    local target,distance=nil,math.huge
    local mobs=workspace:FindFirstChild("Mobs")
    if nearest and mobs then
        for _,mob in ipairs(mobs:GetChildren()) do
            if F.targetValid(mob) then
                local d=(F.part(mob).Position-S.root.Position).Magnitude
                if d<distance then target,distance=mob,d end
            end
        end
    end
    local position=target and F.safeGoal(F.preferredGoal(target),target) or trip.back
    if F.teleport(position) then
        S.target=target S.objective=nil
        F.log(target and ("Retour TP pres du mob : "..target.Name) or "Retour TP au point avant potion")
    end
end
function F.restoreMovement()
    if S.velocity then S.velocity:Destroy() S.velocity = nil end
    for p, value in pairs(S.collisions) do
        if p.Parent then pcall(function() p.CanCollide = value end) end
        S.collisions[p] = nil
    end
    if S.movementOwned and S.hum and S.hum.Parent then
        if S.root and S.root.Parent then S.root.AssemblyLinearVelocity = Vector3.zero end
        if S.savedSpeed then S.hum.WalkSpeed = S.savedSpeed end
        if S.savedRotate ~= nil then S.hum.AutoRotate = S.savedRotate end
        S.hum:Move(Vector3.zero)
    end
    S.movementOwned, S.savedSpeed, S.savedRotate = false, nil, nil
end
function F.stop(reason)
    if not S.running then return end
    if F.tripValid(S.rescue) then F.teleport(S.rescue.back) end
    F.returnPotion(false)
    S.running = false F.release()
    for key in pairs(S.keys) do pcall(function() VIM:SendKeyEvent(false, key, false, game) end) end
    F.disconnect(S.connections) F.disconnect(S.charConnections) F.restoreMovement()
    if S.stopPoints then pcall(S.stopPoints, "arret farm") end
    if S.gui then S.gui:Destroy() end
    if _G.StopCastleFarm == F.stop then _G.StopCastleFarm = nil end
    if _G.StopCurrentFarm == F.stop then _G.StopCurrentFarm = nil end
    F.log("Arret complet : " .. tostring(reason or "manuel"))
end
-- Pas de _G.StopCurrentFarm : Kronax / Lunos l'utilisent pour leur farm,
-- et leur controleur couperait ce farm-ci a chaque Retry.
_G.StopCastleFarm = F.stop
function F.bindCharacter(char)
    F.release() F.restoreMovement() F.disconnect(S.charConnections)
    S.char, S.hum, S.root = char, nil, nil
    S.target, S.goal, S.rescue, S.potionTrip = nil, nil, nil, nil
    S.mini, S.nextTransform, S.nextEquip = {}, 0, 0
    S.nextF, S.nextG, S.nextClick, S.nextMiniHeal = 0, 0, 0, 0
    S.miniHeal = nil
    S.savedSpeed, S.savedRotate = nil, nil
    local hum = char:WaitForChild("Humanoid", 10)
    local root = char:WaitForChild("HumanoidRootPart", 10)
    if not S.running or player.Character ~= char or not hum or not root then return end
    S.hum, S.root = hum, root
    local last = hum.Health
    F.connect(hum.HealthChanged, function(h)
        if h < last then
            F.resetMini(0.20)
            if last - h >= hum.MaxHealth * 0.08 then
                F.log(string.format("Coup recu : -%.0f PV ; reste %.0f %%", last-h, h / math.max(hum.MaxHealth,1)*100))
            end
        end
        last = h
        if h <= 0 then S.goal = nil F.restoreMovement() F.log("Mort : attente de la reapparition") end
    end, S.charConnections)
    F.log("Personnage pret")
end
-- Interfaces : ne cliquer que sur les boutons connus et reellement visibles.
function F.visible(o)
    if not o then return false end
    -- StartBtn / RetryBtn restent dans PlayerGui meme caches : taille reelle
    if o:IsA("GuiObject") and (o.AbsoluteSize.X <= 2 or o.AbsoluteSize.Y <= 2) then return false end
    local p = o
    while p and p ~= player:FindFirstChild("PlayerGui") do
        if p:IsA("GuiObject") and not p.Visible then return false end
        if p:IsA("ScreenGui") and not p.Enabled then return false end
        p = p.Parent
    end
    return p ~= nil
end
function F.button(...)
    local o = F.path(player:FindFirstChild("PlayerGui"), ...)
    return o and o:IsA("GuiButton") and F.visible(o) and o or nil
end
function F.retryButton()
    local b = F.button("DungeonComplete", "Main", "EndGameButtons", "RetryBtn")
        or F.button("DungeonComplete", "Main", "Frame", "RetryBtn")
    if b then return b end
    -- chemin different : recherche par nom (comme Kronax), toutes les 3 s
    if os.clock() < (S.nextRetryScan or 0) then return nil end
    S.nextRetryScan = os.clock() + 3
    local pg = player:FindFirstChild("PlayerGui")
    for _, o in ipairs(pg and pg:GetDescendants() or {}) do
        if o.Name == "RetryBtn" and o:IsA("GuiButton") and F.visible(o) then return o end
    end
    return nil
end
function F.completed()
    local main = F.path(player:FindFirstChild("PlayerGui"), "DungeonComplete", "Main")
    return main and F.visible(main)
end
-- RETRY (23/12) : le clic tombait a cote du bouton. L'ancien code retirait
-- le decalage de la barre du haut quand l'ecran ignore l'inset, mais
-- AbsolutePosition est toujours compte SOUS la barre : il faut toujours
-- ajouter inset.Y (comme Kronax, h_kronax et Halloween, qui retry bien).
-- force = true : en plus du clic, declenche directement le bouton
-- (getconnections / firesignal de l'executor, comme h_kronax).
function F.clickUI(btn, force)
    if not S.running or not F.visible(btn) then return end
    S.uiBusy = true F.release()
    local inset = GuiService:GetGuiInset()
    local p = btn.AbsolutePosition + btn.AbsoluteSize / 2
    local y = p.Y + inset.Y
    local ok, err = pcall(function()
        VIM:SendMouseMoveEvent(p.X, y, game)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(p.X, y, 0, true, game, 0)
        task.wait(0.08)
    end)
    pcall(function() VIM:SendMouseButtonEvent(p.X, y, 0, false, game, 0) end)
    if force then
        for _, signal in ipairs({"Activated", "MouseButton1Click", "MouseButton1Down"}) do
            pcall(function()
                if type(getconnections) == "function" then
                    for _, c in ipairs(getconnections(btn[signal])) do c:Fire() end
                end
            end)
            pcall(function()
                if type(firesignal) == "function" then firesignal(btn[signal]) end
            end)
        end
    end
    S.uiBusy = false
    if not ok then F.log("Clic interface : " .. tostring(err)) end
end
function F.invokeOnce(name, remote)
    if not remote or not remote:IsA("RemoteFunction") then return false end
    -- Appel deja en vol : on attend, mais pas plus de CALL_TIMEOUT s (un
    -- appel qui ne revient jamais bloquait le depart pour tout le serveur,
    -- car calls survit aux relances).
    local old = calls[name]
    if old and os.clock() - (old.sent or 0) < CONFIG.CALL_TIMEOUT then return false end
    if old then F.log(name .. " sans reponse depuis " .. CONFIG.CALL_TIMEOUT .. " s : nouvel essai") end
    local token = {sent = os.clock()} calls[name] = token
    task.spawn(function()
        if not S.running then if calls[name] == token then calls[name] = nil end return end
        local ok, result = pcall(function() return remote:InvokeServer() end)
        if calls[name] == token then calls[name] = nil end
        if S.running then F.log(name .. " : " .. tostring(ok and result or ("erreur " .. tostring(result)))) end
    end)
    return true
end
-- CLE / PORTE : reprise de Halloween, avec secours par disparition du prompt
-- quand CastleKeyFound n'est pas expose (cas des dumps CastleOfHorrors).
function F.keyEntries()
    local list, rooms = {}, F.rooms()
    if not rooms then return list end
    for _, room in ipairs(rooms:GetChildren()) do
        for _, o in ipairs(room:GetChildren()) do
            if o.Name == "Key" then
                local prompt = o:FindFirstChildWhichIsA("ProximityPrompt", true)
                local part = F.part(o)
                if prompt and prompt.Enabled and part then
                    list[#list+1] = {object=o, part=part, prompt=prompt, room=room}
                end
            end
        end
    end
    return list
end
function F.roomMatches(room)
    local active = tonumber(workspace:GetAttribute("SpiritServiceRoom"))
    return not active or tonumber(room.Name) == active
end
function F.realKey()
    local best, distance = nil, math.huge
    for _, k in ipairs(F.keyEntries()) do
        local d = (k.part.Position - S.root.Position).Magnitude
        local decoy = (k.part.Position - Vector3.new(3599.4,62.1,197.9)).Magnitude < 6
        if not decoy and not S.decoys[k.object] 
            and F.roomMatches(k.room) and d < distance then best, distance = k, d end
    end
    return best
end
function F.door()
    local rooms = F.rooms()
    if not rooms then return nil end
    local best, dist = nil, math.huge
    for _, room in ipairs(rooms:GetChildren()) do
        if F.roomMatches(room) then
            for _, o in ipairs(room:GetChildren()) do
                if o.Name == "KeyHole" then
                    local prompt = o:FindFirstChildWhichIsA("ProximityPrompt", true)
                    local part = F.part(o)
                    if prompt and prompt.Enabled and part then
                        local d = (part.Position-S.root.Position).Magnitude
                        if d < dist then best, dist = {object=o,part=part,prompt=prompt,room=room},d end
                    end
                end
            end
        end
    end
    return best
end
function F.objective()
    local floor = workspace:GetAttribute("CurrentFloor")
    local room = workspace:GetAttribute("SpiritServiceRoom")
    local keyFound = workspace:GetAttribute("CastleKeyFound")
    if S.room ~= room or S.floor ~= floor then
        S.room, S.floor = room, floor
        S.keyTarget, S.doorSince, S.doorDone, S.keyTries = nil, nil, false, 0
        S.hazards = {} S.target = nil
        F.log("Etage " .. tostring(floor) .. " | salle " .. tostring(room))
    end
    if S.keyTarget and (not S.keyTarget.object.Parent or not S.keyTarget.prompt.Parent
        or not S.keyTarget.prompt.Enabled) then
        S.keyCollected = true S.keyTarget = nil
    end
    if keyFound == true then S.keyCollected = true end
    if keyFound == false then S.keyCollected = false end
    if not S.keyCollected then
        local key = F.realKey()
        if key then
            S.keyTarget = key key.kind = "cle" return key
        end
        if keyFound == false then S.state = "Attente de la vraie cle" return false end
    end
    local door = not S.doorDone and F.door()
    if door then
        -- Avec un attribut absent, essayer le prompt de porte : le serveur
        -- valide la possession de la cle ; ne jamais declarer l'ouverture.
        if S.doorSince and os.clock()-S.doorSince > 18 then
            S.doorDone = true
            F.log("Porte sans progression apres 18 s : reprise des mobs de la salle")
        else door.kind = "porte" return door end
    end
    return nil
end
function F.promptTick(obj)
    if os.clock() < S.nextPrompt or not F.live() then return end
    local range = math.max(1, math.min(8, obj.prompt.MaxActivationDistance - 1))
    if (obj.part.Position - S.root.Position).Magnitude > range then return end
    S.nextPrompt = os.clock() + 0.9
    if obj.kind == "porte" then S.doorSince = S.doorSince or os.clock() end
    S.keyTries = (S.keyTries or 0)+1
    F.tap(Enum.KeyCode.E, math.max(0.08, obj.prompt.HoldDuration + 0.05))
    if S.running and S.keyTries >= 3 and type(fireproximityprompt) == "function" then
        pcall(fireproximityprompt, obj.prompt)
    end
end
-- Cibles : meme dossier Mobs que Halloween ; Room correspond a SpiritServiceRoom.
function F.targetValid(m)
    if not m or not m.Parent then return false end
    local h, p = m:FindFirstChildOfClass("Humanoid"), F.part(m)
    if not h or h.Health <= 0 or not p then return false end
    local dungeon = m:GetAttribute("Dungeon")
    if dungeon and dungeon ~= CONFIG.MAP then return false end
    local room, active = tonumber(m:GetAttribute("Room")), tonumber(workspace:GetAttribute("SpiritServiceRoom"))
    if room and active and room ~= active then return false end
    return true
end
function F.chooseTarget()
    local mobs, best, dist = workspace:FindFirstChild("Mobs"), nil, math.huge
    local boss, bossDist = nil, math.huge
    if not mobs then return nil end
    for _, m in ipairs(mobs:GetChildren()) do
        if F.targetValid(m) then
            local d = (F.part(m).Position-S.root.Position).Magnitude
            if d < dist then best,dist = m,d end
            if F.bossKind(m) and d < bossDist then boss,bossDist = m,d end
        end
    end
    if boss then return boss end -- conserver le minigun pendant les invocations
    if F.targetValid(S.target) then
        local oldDist = (F.part(S.target).Position-S.root.Position).Magnitude
        if oldDist < dist+5 then return S.target end
    end
    return best
end
-- Geometrie reelle des attaques : aucune execution/decompilation de module.
-- On transforme les CFrame/Size des enfants Damage du modele de l'attaque.
function F.ground(pos)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = {F.map()}
    local hit = workspace:Raycast(pos + Vector3.new(0,5,0), Vector3.new(0,-505,0), params)
    return hit and hit.Position or pos
end
function F.addBox(part, cf, impact, source, name)
    if not part or not part:IsA("BasePart") then return end
    S.hazards[#S.hazards+1] = {cf=cf, size=part.Size, at=impact,
        expires=impact+CONFIG.DODGE_LINGER, source=source, name=name}
    if #S.hazards > 500 then table.remove(S.hazards,1) end
end
function F.geometry(container, destination, impact, source, name, direct)
    if not container then return false end
    local pivot = container:IsA("BasePart") and container.CFrame or container:GetPivot()
    local found = false
    if direct and container:IsA("BasePart") then
        F.addBox(container,destination,impact,source,name) found=true
    else
        for _, part in ipairs(container:GetDescendants()) do
            if part:IsA("BasePart") and part.Name == "Damage" then
                F.addBox(part,destination*pivot:ToObjectSpace(part.CFrame),impact,source,name)
                found = true
            end
        end
    end
    return found
end
function F.attack(data, serverTime)
    if not F.active() or type(data) ~= "table" or not F.live() then return end
    local model = data.Model
    if typeof(model) ~= "Instance" or not F.bossKind(model) then return end
    local p = F.part(model)
    if not p or (p.Position-S.root.Position).Magnitude > 700 then return end
    local module = data.AbilityName
    if typeof(module) ~= "Instance" then
        module = F.path(RS,"ReplicatedStorage","Abilities","Boss","Halloween",tostring(module))
    end
    if not module then return end
    local name = module.Name
    local now = os.clock()
    if type(serverTime) == "number" then
        now = now - math.clamp(workspace:GetServerTimeNow()-serverTime,0,3)
    end
    local pre = tonumber(data.PreStateDelay) or 0
    local has = false
    if name == "CirclePattern" and typeof(data.Position) == "Vector3" then
        local template = module:FindFirstChild("Circle")
        if template and template:IsA("BasePart") then
            local damage=template:FindFirstChild("Damage")
            if damage and damage:IsA("BasePart") then
                -- CirclePattern.ServerFunction remet Damage.Position sur le
                -- centre du cercle : ne pas conserver l'offset de l'asset.
                F.addBox(damage,CFrame.new(data.Position)*damage.CFrame.Rotation,
                    now+(tonumber(data._Delay) or 1),model,name)
                has=true
            end
        end
    elseif name == "InfernoExplosion" and typeof(data.Position) == "Vector3" then
        local template = module:FindFirstChild("Damage")
        if template and template:IsA("BasePart") then
            has=F.geometry(template,CFrame.new(data.Position)*template.CFrame.Rotation,now+pre,model,name,true)
        end
    elseif name == "FireSlash" then
        local template = module:FindFirstChild("Trap")
        if template and template:IsA("BasePart") then
            local cf = model:GetPivot()*CFrame.Angles(0,-math.pi/2,0)*CFrame.new(-template.Size.X/2,0,0)
            local ground = F.ground(model:GetPivot().Position)
            cf = CFrame.new(cf.Position.X,ground.Y,cf.Position.Z)*cf.Rotation
            has=F.geometry(template,cf,now+pre,model,name)
        end
    elseif name == "FlameStar" then
        local template = module:FindFirstChild("RedLines")
        if template and tonumber(data.Degree) then
            local cf = CFrame.new(F.ground(model:GetPivot().Position))
                *CFrame.Angles(0,math.rad(data.Degree),0)*CFrame.new(-10.5,0,-5.5)
            has=F.geometry(template,cf,now+pre+0.25,model,name)
        end
    elseif (name == "LinePattern" or name == "SquarePattern") and typeof(data.Origin)=="Vector3"
        and type(data.Pattern)=="table" then
        local lines = module:FindFirstChild("Lines")
        if lines then
            local pivot = lines:GetPivot()
            local elapsed = 0
            for _, entry in ipairs(data.Pattern) do
                local entryName = typeof(entry)=="Instance" and entry.Name
                    or type(entry)=="table" and entry.Name or tostring(entry)
                local line = lines:FindFirstChild(entryName)
                if line then
                    elapsed = elapsed + pre
                    local linePivot = line:IsA("BasePart") and line.CFrame or line:GetPivot()
                    local destination = CFrame.new(data.Origin)*pivot:ToObjectSpace(linePivot)
                    local found=F.geometry(line,destination,now+elapsed,model,name)
                    has=found or has
                    if name=="LinePattern" or line:FindFirstChild("Damage") then
                        elapsed=elapsed+(tonumber(data.DelayPerShot) or 0)
                    end
                end
            end
        end
    elseif name == "Summon" then
        F.log(F.bossKind(model).." : invocation") return
    end
    local away = module:FindFirstChild("GoAwayDamage")
    if away and away:IsA("BasePart") then
        local cf=model:GetPivot()*CFrame.new(0,model:GetExtentsSize().Y/2,0)
        F.geometry(away,cf,now+pre+(name=="FlameStar" and 0.25 or 0),model,name.." proximite",true)
    end
    if not has then F.warnOnce("geometry"..name,"Geometrie non lue : "..name.." ; surveillance des effets") end
    if name ~= "CirclePattern" then F.log(F.bossKind(model).." : "..name) end
end
function F.hazardDistance(pos, h)
    -- Boite englobante orientee : conservatrice pour les cylindres/Unions.
    local q = h.cf:PointToObjectSpace(pos)
    local half = h.size/2 + Vector3.new(CONFIG.DODGE_MARGIN,CONFIG.DODGE_MARGIN,CONFIG.DODGE_MARGIN)
    return math.max(math.abs(q.X)-half.X,math.abs(q.Y)-half.Y,math.abs(q.Z)-half.Z)
end
function F.pruneHazards()
    local now=os.clock()
    for i=#S.hazards,1,-1 do
        local h=S.hazards[i]
        if h.expires < now or (h.source and not F.targetValid(h.source)) then table.remove(S.hazards,i) end
    end
end
function F.safe(pos, lookahead)
    local now=os.clock()
    for _,h in ipairs(S.hazards) do
        if h.expires>=now and h.at<=now+(lookahead or CONFIG.DODGE_LOOKAHEAD)
            and F.hazardDistance(pos,h)<0 then return false end
    end
    return true
end
-- Trajet sur : on traverse vite (vol), donc seuls les impacts proches comptent.
function F.pathSafe(a, b)
    for _,t in ipairs({0.33,0.66}) do
        if not F.safe(a:Lerp(b,t),0.6) then return false end
    end
    return true
end
-- ESQUIVE (23/12) : l'ancienne version cherchait des points a +22 et +45
-- studs AU-DESSUS DE LA POSITION ACTUELLE. Contre les attaques hautes du
-- Cavalier (colonnes, GoAwayDamage), chaque esquive repartait de plus haut :
-- le perso montait sans fin, hors de portee du minigun.
-- Desormais, contre un boss : points sur des anneaux AUTOUR DU BOSS
-- (BOSS_DODGE_RADII), a une hauteur fixe au-dessus de lui
-- (BOSS_DODGE_HEIGHTS, jamais plus de BOSS_MAX_HEIGHT) ; on prefere la
-- hauteur de tir normale, un trajet sans danger et le point le plus proche.
-- Contre les mobs : sorties autour du perso, a la hauteur du point vise.
function F.safeGoal(preferred, target)
    F.pruneHazards()
    local here=S.root.Position
    if F.safe(here) and F.safe(preferred) and F.pathSafe(here,preferred) then
        S.dodging=false return preferred
    end
    S.dodging=true
    local bossPart=target and F.bossKind(target) and F.part(target) or nil
    local bossPos=bossPart and bossPart.Position or nil
    local candidates={}
    if bossPos then
        for _,radius in ipairs(CONFIG.BOSS_DODGE_RADII) do
            for i=0,15 do
                local a=i*math.pi/8
                for _,height in ipairs(CONFIG.BOSS_DODGE_HEIGHTS) do
                    local h=math.min(height,CONFIG.BOSS_MAX_HEIGHT)
                    candidates[#candidates+1]=bossPos+Vector3.new(math.cos(a)*radius,h,math.sin(a)*radius)
                end
            end
        end
    else
        for _,radius in ipairs({12,25,45,75}) do
            for i=0,11 do
                local a=i*math.pi/6
                for _,h in ipairs({0,10}) do
                    candidates[#candidates+1]=Vector3.new(here.X+math.cos(a)*radius,
                        preferred.Y+h,here.Z+math.sin(a)*radius)
                end
            end
        end
    end
    local best, score=nil,math.huge
    for _,p in ipairs(candidates) do
        -- F.safe d'abord (pas de raycast) ; puis sol de la salle sous le
        -- point : pas de destination dans le vide.
        if F.safe(p) then
            local ground=F.ground(p)
            if ground.Y < p.Y then
                local cost=(p-here).Magnitude + (p-preferred).Magnitude*0.2
                if bossPos then
                    -- rester a la hauteur de tir et a portee du minigun
                    cost=cost+math.abs(p.Y-(bossPos.Y+CONFIG.BOSS_HEIGHT))*1.5
                end
                if not F.pathSafe(here,p) then cost=cost+150 end
                if cost<score then best,score=p,cost end
            end
        end
    end
    if not best then
        F.warnOnce("noEscape","Aucun point d'esquive confirme ; maintien de la position")
        -- jamais au-dessus du plafond : sinon le minigun ne touche plus
        if bossPos and here.Y>bossPos.Y+CONFIG.BOSS_MAX_HEIGHT then
            return Vector3.new(here.X,bossPos.Y+CONFIG.BOSS_HEIGHT,here.Z)
        end
        return here
    end
    if CONFIG.EMERGENCY_DODGE then
        for _,h in ipairs(S.hazards) do
            if h.at-os.clock()<=CONFIG.EMERGENCY_BEFORE and F.hazardDistance(S.root.Position,h)<0 then
                S.root.CFrame=CFrame.new(best)*S.root.CFrame.Rotation
                S.root.AssemblyLinearVelocity=Vector3.zero break
            end
        end
    end
    return best
end
-- Effets de secours lorsque le module de l'attaque n'est pas disponible.
function F.watchEffect(o)
    if not F.active() or not F.live() or not o:IsA("BasePart") then return end
    if not S.target or not F.bossKind(S.target) then return end
    if (o.Position-S.root.Position).Magnitude>180 then return end
    if o.Name=="Warning" or o.Name=="GoAwayDamage" or o.Name=="Damage" then
        local model=S.target
        F.addBox(o,o.CFrame,os.clock()+0.5,model,"effet "..o.Name)
        S.hazards[#S.hazards].expires=os.clock()+2
    end
end
-- Compteur constate dans les logs : Main.PlayerBar.Main.PotionBar.Amount.
-- 2/2 precede le premier ramassage puis devient 1/3 : ce texte initial
-- ne confirme pas le stock du donjon (capacite connue : 3).
function F.potionCount()
    local label=F.path(player:FindFirstChild("PlayerGui"),"Main","PlayerBar","Main","PotionBar","Amount")
    if label then
        S.potionSource="HUD" S.potionCapacity=nil
        if not (label:IsA("TextLabel") or label:IsA("TextButton")) then return nil end
        local n,max=label.Text:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
        n,max=tonumber(n),tonumber(max)
        if n==2 and max==2 and F.active() then
            S.potionSource="HUD initial 2/2" S.potionCapacity=CONFIG.POTION_MAX
            F.warnOnce("initialPotionHUD","HUD initial 2/2 : stock donjon inconnu, premier ramassage autorise")
            return nil
        end
        if n and max==CONFIG.POTION_MAX and n>=0 and n<=max then
            S.potionCapacity=max return n
        end
        return nil -- HUD present mais ambigu : aucun ancien compteur substitue
    end
    S.potionSource="attribut historique" S.potionCapacity=CONFIG.POTION_MAX
    local value=tonumber(player:GetAttribute(CONFIG.POTION_ATTRIBUTE))
    if value and value>=0 and value<=CONFIG.POTION_MAX and value%1==0 then return value end
    return nil
end
function F.canPickupPotions(count)
    return (S.potionSource=="HUD" and count~=nil and count<CONFIG.POTION_MAX)
        or (S.potionSource=="HUD initial 2/2" and F.active())
end
function F.potionDisplay()
    local n=F.potionCount()
    return tostring(n or "?").."/"..tostring(S.potionCapacity or CONFIG.POTION_MAX)
end
-- Format observe : UUID, "GamePotions", "Health", Vector3, donnees.
function F.potionDrop(uuid, category, item, position)
    if not F.active() or category~="GamePotions" or item~="Health"
        or type(uuid)~="string" or typeof(position)~="Vector3" then return end
    if S.potionDrops[uuid] then return end
    S.potionDrops[uuid]={key=uuid,position=position,map=F.map(),
        room=workspace:GetAttribute("SpiritServiceRoom"),floor=workspace:GetAttribute("CurrentFloor"),
        expires=os.clock()+CONFIG.POTION_DROP_TTL}
    F.log(string.format("Drop Health detecte : %.1f, %.1f, %.1f",position.X,position.Y,position.Z))
end
-- POTION DEJA PRISE (23/12) : le farm restait colle a un drop deja ramasse.
-- Causes : le TP sur la potion la ramassait au contact AVANT l'interaction
-- (le compteur avait deja monte, il n'augmentait donc plus jamais apres),
-- ou le drop du DropCreatedSignal restait en memoire alors que l'objet et
-- son prompt avaient disparu. Desormais un drop est oublie (lui et tous les
-- drops au meme endroit) des que :
--   * le stock de potions augmente, a n'importe quel moment ;
--   * le prompt utilise disparait ou se desactive apres l'interaction ;
--   * on est sur place et il n'y a plus aucun prompt depuis POTION_GONE_DELAY s.
function F.forgetPotion(key, near, why)
    local now=os.clock()
    if key~=nil then
        S.potionIgnored[key]=now+CONFIG.POTION_DROP_TTL
        S.potionDrops[key]=nil S.potionAttempts[key]=nil
    end
    if typeof(near)=="Vector3" then
        for k,drop in pairs(S.potionDrops) do
            if (drop.position-near).Magnitude<=CONFIG.POTION_GONE_RADIUS then
                S.potionDrops[k]=nil S.potionIgnored[k]=now+CONFIG.POTION_DROP_TTL
                S.potionAttempts[k]=nil
            end
        end
    end
    if S.pickupTarget and (key==nil or S.pickupTarget.key==key) then S.pickupTarget=nil end
    S.ghost=nil
    if why then F.log("Potion oubliee : "..why) end
end
function F.finishPickup(key, near, why)
    calls.PickupPotion=nil
    F.forgetPotion(key, near, why)
    S.nextPickup=os.clock()+0.5
    if S.potionTrip and not S.rescue then F.returnPotion(true) end
end
-- Stock en hausse = la potion visee (ou celle sous nos pieds) est prise.
function F.checkPotionGain()
    local prevSource=S.potionSeenSource
    local count=F.potionCount()
    local last=S.potionSeen
    S.potionSeen, S.potionSeenSource = count, S.potionSource
    if count==nil then return end
    local gained=(last~=nil and count>last)
        or (last==nil and prevSource=="HUD initial 2/2" and S.potionSource=="HUD" and count>0)
    if not gained then return end
    local call=calls.PickupPotion
    local key=call and (call.key or call.prompt) or (S.pickupTarget and S.pickupTarget.key) or nil
    S.potionInfo="ramassage confirme par le compteur"
    F.log("Stock de potions "..tostring(last or "?").." -> "..F.potionDisplay().." : potion prise")
    F.finishPickup(key, S.root and S.root.Position, nil)
end
function F.updatePickup()
    -- Ancien verrou sans delai : ne plus suspendre toutes les potions.
    calls.PickupBlocked=nil
    local call=calls.PickupPotion
    if not call then return end
    local count=F.potionCount()
    if call.char~=S.char or call.map~=F.map() then calls.PickupPotion=nil return end
    local key=call.key or call.prompt
    local where=call.objective and call.objective.position or (S.root and S.root.Position)
    if count and S.potionSource=="HUD" and S.potionCapacity==call.capacity and
        ((call.before~=nil and count>call.before) or
         (call.initialHUD and count>0)) then
        S.potionInfo="ramassage confirme par le compteur"
        F.log("Potions apres ramassage : "..tostring(call.before or "?").." -> "..F.potionDisplay())
        if call.prompt then S.potionIgnored[call.prompt]=os.clock()+30 end
        F.finishPickup(key, where, nil)
    elseif call.prompt and os.clock()-call.sent>=0.3
        and (not call.prompt.Parent or not call.prompt.Enabled) then
        -- Le prompt a disparu : la potion est prise (par nous, au contact,
        -- ou par un autre joueur). Inutile d'attendre le compteur.
        S.potionInfo="prompt disparu : potion prise"
        F.finishPickup(key, where, "prompt disparu apres l'interaction")
    elseif os.clock()-call.sent>=CONFIG.POTION_PICKUP_CONFIRM then
        calls.PickupPotion=nil
        if key then
            S.potionAttempts[key]=call.attempt or 1
            S.potionIgnored[key]=os.clock()+((call.attempt or 1)>=CONFIG.POTION_PICKUP_ATTEMPTS and 30 or 0)
        end
        S.potionInfo="ramassage non confirme : nouvelle tentative"
        F.log("Potion non confirmee ; nouvelle tentative bornee, sans bloquer les autres drops")
        if (call.attempt or 1)>=CONFIG.POTION_PICKUP_ATTEMPTS and not S.rescue then F.returnPotion(true) end
    end
end
function F.pickupObjective()
    if not CONFIG.AUTO_COLLECT_POTIONS or calls.UseHeal or S.rescue or F.blocked() then
        S.pickupTarget=nil return nil
    end
    -- PV bas et potions en stock : on boit d'abord, on ramassera apres.
    -- (sans potion en stock, ramasser reste utile : c'est le soin suivant)
    local stock=F.potionCount()
    if S.hum and S.hum.Health/math.max(1,S.hum.MaxHealth)<CONFIG.POTION_HP
        and stock and stock>0 and CONFIG.AUTO_POTION then
        S.pickupTarget=nil return nil
    end
    if calls.PickupPotion then
        local call=calls.PickupPotion
        if call.objective then
            if not S.potionTrip and F.tripValid(call.trip) then S.potionTrip=call.trip end
            return call.objective
        end
        local part=call.prompt and F.part(call.prompt.Parent)
        if part then return {kind="potion",position=part.Position,part=part,prompt=call.prompt} end
        return nil
    end
    if os.clock()<(S.nextPickup or 0) then return nil end
    local count=F.potionCount()
    if not F.canPickupPotions(count) then
        S.pickupTarget=nil
        if count==nil then S.potionInfo="compteur illisible : collecte en attente" end
        return nil
    end
    local now=os.clock()
    local candidates={}
    local ground=F.ground(S.root.Position)
    for key,drop in pairs(S.potionDrops) do
        if drop.map~=F.map() or drop.floor~=workspace:GetAttribute("CurrentFloor")
            or drop.room~=workspace:GetAttribute("SpiritServiceRoom") or now>=drop.expires then
            S.potionDrops[key]=nil
        else candidates[#candidates+1]={kind="potion",key=key,position=drop.position} end
    end
    local camera=workspace.CurrentCamera or workspace:FindFirstChild("Camera")
    local drops=camera and camera:FindFirstChild("Drops")
    for _,prompt in ipairs(drops and drops:GetDescendants() or {}) do
        if prompt:IsA("ProximityPrompt") and prompt.Enabled then
            local part=F.part(prompt.Parent)
            if not part and prompt.Parent then part=F.part(prompt.Parent.Parent) end
            if part then
                local match,nearest=nil,8
                for _,obj in ipairs(candidates) do
                    local d=(obj.position-part.Position).Magnitude
                    if type(obj.key)=="string" and not obj.prompt and d<=nearest then
                        match,nearest=obj,d
                    end
                end
                local text=tostring(prompt.ObjectText or ""):lower()
                if match or text:find("health potion",1,true) or text:find("potion de soin",1,true) then
                    if not match then
                        match={kind="potion",key=prompt} candidates[#candidates+1]=match
                    end
                    match.position=part.Position match.part=part match.prompt=prompt
                end
            end
        end
    end
    local best,distance=nil,math.huge
    for _,obj in ipairs(candidates) do
        local delta=obj.position-S.root.Position
        if now>=(S.potionIgnored[obj.key] or 0) and
            (not obj.prompt or now>=(S.potionIgnored[obj.prompt] or 0)) and
            delta.Magnitude<=CONFIG.POTION_SEARCH_RANGE and
            math.abs(obj.position.Y-ground.Y)<=CONFIG.POTION_HEIGHT_RANGE and F.safe(obj.position) then
            -- Garder le meme drop pendant l'approche, meme si un autre apparait.
            local d=(S.pickupTarget and S.pickupTarget.key==obj.key) and -1 or delta.Magnitude
            if d<distance then best,distance=obj,d end
        end
    end
    if not best then S.pickupTarget=nil return nil end
    if not S.pickupTarget or S.pickupTarget.key~=best.key then
        S.pickupTarget={key=best.key,since=now}
        F.log(string.format("Potion ciblee a %.0f studs | stock %s",(best.position-S.root.Position).Magnitude,F.potionDisplay()))
    elseif now-S.pickupTarget.since>CONFIG.POTION_APPROACH_TIMEOUT+(best.position-S.root.Position).Magnitude/CONFIG.FLY_SPEED then
        S.potionIgnored[best.key]=now+30 S.pickupTarget=nil
        F.log("Potion inaccessible ou prompt absent : essai reporte") return nil
    end
    return best
end
function F.pickupTick(obj)
    if not S.running or not F.live() or S.uiBusy or S.dodging or F.blocked()
        or calls.PickupPotion or calls.UseHeal then return end
    if not obj.prompt or not obj.prompt.Parent or not obj.prompt.Enabled then
        -- Sur place et toujours aucun prompt : la potion a deja ete prise
        -- (souvent au contact pendant le TP). Avant : attente jusqu'au
        -- delai d'approche, puis retour sur le meme drop 30 s plus tard.
        if (obj.position-S.root.Position).Magnitude<=CONFIG.POTION_GONE_RADIUS then
            if not S.ghost or S.ghost.key~=obj.key then S.ghost={key=obj.key,since=os.clock()} end
            if os.clock()-S.ghost.since>=CONFIG.POTION_GONE_DELAY then
                S.potionInfo="potion deja prise : retour au combat"
                F.finishPickup(obj.key, obj.position, "plus de prompt sur place (deja prise)")
                return
            end
        end
        S.potionInfo="approche du drop ; attente du prompt" return
    end
    local count=F.potionCount()
    if not F.canPickupPotions(count) then return end
    local range=math.max(0,math.min(5,(tonumber(obj.prompt.MaxActivationDistance) or 0)-1))
    if range<=0 or (obj.position-S.root.Position).Magnitude>range then return end
    local key=obj.key or obj.prompt
    local attempt=(S.potionAttempts[key] or 0)+1
    if attempt>CONFIG.POTION_PICKUP_ATTEMPTS then attempt=1 end
    local call={char=S.char,map=F.map(),key=key,prompt=obj.prompt,objective=obj,
        before=count,capacity=S.potionCapacity,trip=S.potionTrip,initialHUD=S.potionSource=="HUD initial 2/2",
        sent=os.clock(),attempt=attempt}
    calls.PickupPotion=call S.pickupTarget=nil F.release()
    S.potionInfo="ramassage : tentative "..attempt
    F.aim(obj.position)
    -- Secours clavier si le helper de l'executor n'a pas confirme le ramassage.
    if attempt==1 and type(fireproximityprompt)=="function" then
        local ok,err=pcall(fireproximityprompt,obj.prompt)
        if not ok then F.log("Prompt potion : "..tostring(err)) call.sent=os.clock()-CONFIG.POTION_PICKUP_CONFIRM end
    else
        F.tap(obj.prompt.KeyboardKeyCode or Enum.KeyCode.E,
            math.max(0.1,tonumber(obj.prompt.HoldDuration) or 0)+0.15)
    end
    F.log("Interaction Health Potion ; maintien sur place jusqu'a confirmation du compteur")
end
-- Protection : potion prioritaire ; sinon R -> 1 -> C.
function F.updatePotion()
    local call=calls.UseHeal
    if not call or not call.potion then return end
    -- UseHeal peut ne jamais revenir (deja vu a plus de 10 s) : sans ce
    -- delai, plus de potion, plus de ramassage, et en secours le soin C du
    -- minigun n'etait jamais lance.
    if not call.done and os.clock()-(call.sent or 0)>=CONFIG.USEHEAL_TIMEOUT then
        if calls.UseHeal==call then calls.UseHeal=nil end
        if call.confirmed then
            S.nextPotion=math.max(S.nextPotion,os.clock()+2)
        else
            S.potionFallbackUntil=os.clock()+10 S.nextPotion=S.potionFallbackUntil
        end
        S.potionInfo="UseHeal sans reponse : verrou libere"
        F.log("UseHeal sans reponse apres "..CONFIG.USEHEAL_TIMEOUT.." s : verrou libere"
            ..(call.confirmed and "" or ", recours au C du minigun"))
        return
    end
    local count=F.potionCount()
    if call.char==S.char and count and call.before and count<call.before and not call.confirmed
        and (not call.source or call.source==S.potionSource)
        and (not call.capacity or call.capacity==S.potionCapacity) then
        call.confirmed=true S.potionInfo="potion confirmee"
        F.log("Potion consommee : "..call.before.." -> "..count.."/"..CONFIG.POTION_MAX)
    end
    if call.done then
        if call.confirmed then
            if calls.UseHeal==call then calls.UseHeal=nil end
            S.nextPotion=math.max(S.nextPotion,os.clock()+2)
        elseif os.clock()-(call.returned or os.clock())>=3 then
            if calls.UseHeal==call then calls.UseHeal=nil end
            S.potionFallbackUntil=os.clock()+10 S.nextPotion=S.potionFallbackUntil
            S.potionInfo="potion non confirmee -> C"
            F.log("UseHeal sans baisse confirmee du compteur ; recours au C du minigun")
        end
    else
        S.potionInfo=call.confirmed and "potion confirmee, serveur en attente" or "potion en attente"
    end
end
function F.usePotion()
    local count=F.potionCount() local now=os.clock()
    -- raison du refus, notee dans le journal quand les PV sont bas
    local why=nil
    if not CONFIG.AUTO_POTION then why="AUTO_POTION coupe"
    elseif not count then why="compteur illisible ("..tostring(S.potionSource)..")"
    elseif count<=0 then why="aucune potion"
    elseif calls.UseHeal then why="potion deja en cours"
    elseif now<S.nextPotion then why="delai entre deux potions"
    elseif now<S.potionFallbackUntil then why="potion sans effet recemment (recours au C)" end
    S.potionBlock=why
    if why then return false end
    -- 23/12 : le soin passe AVANT le ramassage. Avant, un ramassage en cours
    -- empechait de boire, et avec du stock le secours n'arrivait que sous
    -- 20 % : PV bas, potions en poche, ni soin ni secours.
    if calls.PickupPotion then
        calls.PickupPotion=nil S.pickupTarget=nil
        F.log("Ramassage interrompu : potion a boire d'abord")
    end
    local remote=F.remote("HealingService","RF","UseHeal")
    if not remote or not remote:IsA("RemoteFunction") then
        S.potionFallbackUntil=now+10 S.potionInfo="UseHeal absent -> C"
        F.warnOnce("healMissing","UseHeal absent : recours au soin C du minigun")
        return false
    end
    local token={potion=true,char=S.char,before=count,sent=now,source=S.potionSource,capacity=S.potionCapacity}
    calls.UseHeal=token S.nextPotion=now+3 S.potionInfo="potion demandee"
    F.log("UseHeal demande | potions "..count.."/"..CONFIG.POTION_MAX)
    task.spawn(function()
        if not S.running then if calls.UseHeal==token then calls.UseHeal=nil end return end
        token.ok,token.result=pcall(function() return remote:InvokeServer() end)
        token.returned,token.done=os.clock(),true
        -- Le suivi confirme le compteur. Une reponse true seule ne suffit pas.
    end)
    return true
end
function F.healthTick()
    local now=os.clock()
    local hp=S.hum.Health/math.max(1,S.hum.MaxHealth)
    F.checkPotionGain()
    F.updatePickup()
    F.updatePotion()
    local potions=F.potionCount()
    if potions~=S.lastPotionCount then
        S.lastPotionCount=potions
        F.log("Compteur potions : "..F.potionDisplay())
    end
    if S.miniHeal then
        if S.miniHeal.char~=S.char then S.miniHeal=nil
        elseif S.hum.Health>S.miniHeal.health then
            local gain=S.hum.Health-S.miniHeal.health
            F.log(string.format("PV +%.0f apres C (cause non prouvee)",gain))
            S.potionInfo="PV en hausse apres C" S.miniHeal=nil
        elseif now-S.miniHeal.sent>=3 then
            S.potionInfo="C envoye, soin non observe" S.miniHeal=nil
        end
    end
    if hp<CONFIG.POTION_HP then
        S.lowSince=S.lowSince or now
        if not F.usePotion() and not S.rescue and now>=(S.nextLowLog or 0) then
            S.nextLowLog=now+3
            F.log(string.format("PV %.0f %% sous le seuil, pas de potion : %s",
                hp*100, tostring(S.potionBlock)))
        end
    else
        S.lowSince=nil
    end
    local noPotion=not potions or potions==0 or now<S.potionFallbackUntil
    -- Filet de securite : sous le seuil depuis LOW_HP_RESCUE_AFTER s sans
    -- potion en cours -> secours, quelle que soit la raison.
    local stuckLow=S.lowSince and now-S.lowSince>=CONFIG.LOW_HP_RESCUE_AFTER and not calls.UseHeal
    -- Sous RESCUE_HP, ou bloque sous le seuil : secours meme pendant le
    -- delai de 20 s apres le secours precedent (avant : ni potion ni secours).
    if not S.rescue and (hp<CONFIG.RESCUE_HP or stuckLow
        or (now>=S.nextRescue and noPotion and hp<CONFIG.RESCUE_NO_POTION_HP)) then
        local why=hp<CONFIG.RESCUE_HP and "PV sous "..(CONFIG.RESCUE_HP*100).." %"
            or stuckLow and ("bloque sous le seuil depuis "..CONFIG.LOW_HP_RESCUE_AFTER.." s ("..tostring(S.potionBlock)..")")
            or "plus de potion"
        F.log(string.format("PROTECT declenche a %.0f %% PV : %s", hp*100, why))
        if calls.PickupPotion then calls.PickupPotion=nil S.pickupTarget=nil end
        local back=F.tripValid(S.potionTrip) and S.potionTrip.back or S.root.Position
        S.potionTrip=nil
        S.rescue={back=back,goal=back+Vector3.new(0,CONFIG.RESCUE_HEIGHT,0),
            char=S.char,map=F.map(),floor=workspace:GetAttribute("CurrentFloor")}
        S.rescue.teleported=F.teleport(S.rescue.goal)
        F.resetMini() F.log("PROTECT : TP +2000 studs ; potion en priorite, sinon minigun C")
    end
    if S.rescue then
        if not F.tripValid(S.rescue) then S.rescue=nil return end
        if hp>=CONFIG.RESCUE_RETURN_HP then
            if not F.teleport(S.rescue.back) then return S.rescue.goal end
            S.rescue=nil S.nextRescue=now+20
            F.log("PROTECT : PV >= 80 %, TP de retour en bas")
        else
            if not S.rescue.teleported then S.rescue.teleported=F.teleport(S.rescue.goal) end
            return S.rescue.goal
        end
    end
end
function F.protectTick()
    F.release()
    if not S.rescue or F.blocked() then return end
    local potions=F.potionCount()
    if calls.PickupPotion then S.potionInfo="attente de confirmation du ramassage" return end
    if calls.UseHeal then S.potionInfo="attente potion, aucun doublon" return end
    if CONFIG.AUTO_POTION and potions and potions>0 and os.clock()>=S.potionFallbackUntil then
        F.usePotion() return
    end
    if F.transformed() or F.transformBusy() then
        S.potionInfo="sortie Werewolf pour soin C"
        if F.transformed() and F.equip(2) and os.clock()>=S.nextTransform then
            S.nextTransform=os.clock()+CONFIG.TRANSFORM_RETRY
            F.tap(Enum.KeyCode.R) F.log("PROTECT : R pour quitter Werewolf")
        end
        return
    end
    if not F.equip(1) then S.potionInfo="equipement minigun pour C" return end
    if os.clock()<S.nextMiniHeal then return end
    local char,health=S.char,S.hum.Health
    S.nextMiniHeal=os.clock()+CONFIG.MINIGUN_HEAL_RETRY
    if F.tap(CONFIG.MINIGUN_HEAL_KEY,0.12) then
        S.miniHeal={char=char,health=health,sent=os.clock()}
        S.potionInfo="C soin demande"
        F.log("PROTECT : minigun equipe, C soin envoye")
    end
end
function F.watchMini()
    local tool=F.tool()
    if tool==S.miniTool then return end
    if S.miniConnection then S.miniConnection:Disconnect() end
    S.miniTool=tool
    if tool then
        S.miniConnection=F.connect(tool.Deactivated,function()
            if S.mouse then F.resetMini(0.20) end
        end)
    end
end
function F.miniTick(target, aim)
    F.watchMini()
    local now, mini=os.clock(),S.mini
    if now<(mini.restart or 0) then return end
    if mini.target~=target then F.resetMini() mini=S.mini mini.target=target end
    local hum=target:FindFirstChildOfClass("Humanoid")
    if S.mouse then
        if mini.hp and hum.Health<mini.hp-0.1 then mini.lastDamage=now mini.armed=true end
        mini.hp=hum.Health
        if now >= (mini.untilT or math.huge) then
            F.resetMini(CONFIG.MINIGUN_PAUSE) F.log("Minigun : pause apres 60 s") return
        end
        if (mini.armed and now-(mini.lastDamage or now)>CONFIG.MINIGUN_NO_DAMAGE)
            or (not mini.armed and now-(mini.started or now)>CONFIG.MINIGUN_FIRST_HIT_GRACE) then
            F.resetMini(0.35) F.log("Minigun : reprise du tir, degats interrompus") return
        end
    else
        mini.started,mini.untilT,mini.hp=now,now+CONFIG.MINIGUN_BURST,hum.Health
        mini.lastDamage,mini.armed=now,false
    end
    F.hold(aim)
end
function F.combatTick()
    if not F.live() or not F.active() or S.uiBusy or F.completed() then
        F.release() return
    end
    if S.rescue then F.protectTick() return end
    if S.objective then F.release() return end
    local target=S.target
    if not F.targetValid(target) or F.blocked() then F.release() return end
    local aim=F.part(target).Position
    local boss=F.bossKind(target)
    local now=os.clock()
    if boss then
        if F.transformed() or F.transformBusy() then
            F.resetMini()
            S.state="Sortie de transformation -> "..boss
            if F.transformed() and F.equip(2) and now>=S.nextTransform then
                S.nextTransform=now+CONFIG.TRANSFORM_RETRY
                F.tap(Enum.KeyCode.R) F.log("R : quitter Werewolf avant minigun")
            end
            return
        end
        if not F.equip(1) then S.state="Equipement minigun (1)" return end
        if (aim-S.root.Position).Magnitude<=CONFIG.MINIGUN_RANGE then F.miniTick(target,aim)
        else F.release() end
        return
    end
    if F.transformBusy() then F.release() return end
    local rage=tonumber(S.char:GetAttribute("RageProgress"))
    if not F.transformed() then
        if rage and rage>=CONFIG.RAGE_REQUIRED then
            F.resetMini()
            if not F.equip(2) then S.state="Equipement Werewolf (2)" return end
            if now>=S.nextTransform then
                S.nextTransform=now+CONFIG.TRANSFORM_RETRY
                F.tap(Enum.KeyCode.R) F.log(string.format("R : transformation demandee a %.1f %%",rage))
            end
        else
            if not rage then F.warnOnce("rage","RageProgress absent : attente de la jauge, minigun actif") end
            if not F.equip(1) then S.state="Equipement minigun (1)" return end
            if (aim-S.root.Position).Magnitude<=CONFIG.MINIGUN_RANGE then F.miniTick(target,aim)
            else F.release() end
        end
        return
    end
    F.resetMini()
    if not F.equip(2) then S.state="Equipement Werewolf (2)" return end
    if (aim-S.root.Position).Magnitude>CONFIG.MOB_ATTACK_RANGE then return end
    if S.dodging then return end
    F.aim(aim)
    -- R n'est jamais utilise comme attaque. Aucune touche C/V/3/4/5.
    if now>=S.nextF then S.nextF=now+CONFIG.F_INTERVAL F.tap(Enum.KeyCode.F)
    elseif now>=S.nextG then S.nextG=now+CONFIG.G_INTERVAL F.tap(Enum.KeyCode.G)
    elseif now>=S.nextClick then S.nextClick=now+CONFIG.MOUSE_INTERVAL F.click(aim) end
end
function F.preferredGoal(target)
    local p=F.part(target).Position
    if F.bossKind(target) then
        local angle=os.clock()*CONFIG.BOSS_ORBIT_SPEED
        return p+Vector3.new(math.cos(angle)*CONFIG.BOSS_RADIUS,CONFIG.BOSS_HEIGHT,math.sin(angle)*CONFIG.BOSS_RADIUS)
    end
    local d=F.flat(S.root.Position-p)
    if d.Magnitude<0.1 then d=Vector3.new(1,0,0) end
    local rage=tonumber(S.char:GetAttribute("RageProgress")) or 0
    local distance=not F.transformed() and rage<CONFIG.RAGE_REQUIRED
        and CONFIG.MOB_MINIGUN_DISTANCE or CONFIG.MOB_DISTANCE
    return p+d.Unit*distance
end
function F.moveTick(dt)
    if not S.running or not F.active() or not F.live() or F.completed() or S.uiBusy or not S.goal then
        F.restoreMovement() return
    end
    if F.blocked() or F.transformBusy() then
        if S.velocity then S.velocity.Velocity=Vector3.zero end return
    end
    if not S.movementOwned then
        S.savedSpeed, S.savedRotate = S.hum.WalkSpeed, S.hum.AutoRotate
        S.movementOwned = true
    end
    S.hum.AutoRotate=false
    if S.hum.WalkSpeed~=CONFIG.WALK_SPEED then S.hum.WalkSpeed=CONFIG.WALK_SPEED end
    if CONFIG.NOCLIP then
        for _,p in ipairs(S.char:GetDescendants()) do
            if p:IsA("BasePart") then
                if S.collisions[p]==nil then S.collisions[p]=p.CanCollide end
                p.CanCollide=false
            end
        end
    end
    local d=S.goal-S.root.Position
    local speed=math.min(CONFIG.FLY_SPEED,d.Magnitude/math.max(tonumber(dt) or 1/60,1/240))
    F.float(d.Magnitude>0.5 and d.Unit*speed or Vector3.zero)
    local aim=S.target and F.targetValid(S.target) and F.part(S.target).Position or S.goal
    local horizontal=Vector3.new(aim.X,S.root.Position.Y,aim.Z)
    if (horizontal-S.root.Position).Magnitude>0.1 then S.root.CFrame=CFrame.lookAt(S.root.Position,horizontal) end
end
-- Ecran de fin : Retry (puis Proceed s'il demande confirmation).
-- Renvoie true tant que l'ecran de fin est la.
function F.retryTick()
    local now=os.clock()
    local proceed = S.retryConfirmUntil and now<S.retryConfirmUntil
        and F.button("Prompts","PromptFrame","Buttons","Proceed")
    if proceed and now>=(S.nextProceed or 0) then
        S.nextProceed=now+2 F.log("Confirmation de Retry") F.clickUI(proceed, true)
    end
    local retry=F.retryButton()
    if not (retry or F.completed()) then
        if S.retryAttempts and S.retryAttempts>0 then
            F.log("Ecran de fin ferme apres "..S.retryAttempts.." clic(s) Retry")
        end
        S.retryAttempts, S.retrySeenAt = 0, nil
        return false
    end
    S.goal,S.target,S.objective=nil,nil,nil F.resetMini() F.restoreMovement()
    S.state="Donjon termine"
    if not CONFIG.AUTO_RETRY then return true end
    if not retry then
        if now>=(S.nextRetryWarn or 0) then
            S.nextRetryWarn=now+10
            F.log("Ecran de fin visible mais RetryBtn introuvable / cache")
        end
        return true
    end
    S.retrySeenAt=S.retrySeenAt or now
    if now-S.retrySeenAt>=CONFIG.RETRY_DELAY and now>=S.nextRetry then
        S.retryAttempts=(S.retryAttempts or 0)+1
        S.nextRetry=now+CONFIG.RETRY_INTERVAL
        S.retryConfirmUntil=now+8
        F.log(string.format("Relance : Retry #%d (%s a %.0f, %.0f)", S.retryAttempts,
            retry:GetFullName(), retry.AbsolutePosition.X, retry.AbsolutePosition.Y))
        -- a partir du 2e essai : clic + declenchement direct du bouton
        F.clickUI(retry, S.retryAttempts>=2)
        S.nextStart=now+1
        S.keyCollected=false S.keyTarget=nil S.doorDone=false S.doorSince=nil
        S.pointsActiveSince=nil
    end
    return true
end
function F.lifecycle()
    local map=F.map()
    -- Retry AVANT la garde de carte : la carte du chateau peut disparaitre a
    -- la fin du donjon, et l'ancien code ne voyait alors jamais l'ecran de
    -- fin. S.map = chateau deja vu sur ce serveur (pas de Retry ailleurs).
    if S.map and F.retryTick() then return end
    if not map then
        S.goal,S.target,S.objective=nil,nil,nil F.release() F.restoreMovement()
        S.state="Attente de CastleOfHorrors" return
    end
    if S.map~=map then
        S.map=map S.hazards={} S.keyCollected=false
        S.keyTarget,S.doorSince,S.room,S.floor=nil,nil,nil,nil S.doorDone=false
        if not F.active() then for _,k in ipairs(F.keyEntries()) do S.decoys[k.object]=true end end
        F.log("Carte CastleOfHorrors detectee")
    end
    local start=F.button("Main","StartBtn")
    if CONFIG.AUTO_START and (start or not F.active()) and os.clock()>=S.nextStart then
        S.nextStart=os.clock()+8
        if F.invokeOnce("StartDungeon",F.remote("DungeonService","RF","StartDungeon")) then
            F.log("Demarrage du donjon")
        elseif start and not calls.StartDungeon then F.clickUI(start) end
    end
    if not F.active() or start then
        S.goal,S.target,S.objective=nil,nil,nil F.release()
        S.state="Attente du depart" return
    end
    if not F.live() then S.state="Attente du personnage" S.goal=nil return end
    local inventory=F.path(player:FindFirstChild("PlayerGui"),"Inventory","Main")
    if inventory and inventory:IsA("GuiObject") and inventory.Visible then inventory.Visible=false end
    S.pointsActiveSince=S.pointsActiveSince or os.clock()
    if CONFIG.AUTO_POINTS and not S.pointsStarted and os.clock()-S.pointsActiveSince>=3 then
        S.pointsStarted=true F.startPoints() S.stopPoints=_G.StopCastleAutoPoints
    end
    local rescue=F.healthTick()
    if rescue then S.state="PROTECTION : repli" S.goal=rescue return end
    local pickup=F.pickupObjective()
    if pickup then
        local position=pickup.position+Vector3.new(0,2,0)
        S.objective=pickup S.target=nil
        if not S.potionTrip then
            S.potionTrip={back=S.root.Position,char=S.char,map=F.map(),
                floor=workspace:GetAttribute("CurrentFloor"),key=pickup.key}
        end
        if not calls.PickupPotion and (position-S.root.Position).Magnitude>1 and
            os.clock()>=(S.nextPotionTP or 0) and F.safe(position) then
            S.nextPotionTP=os.clock()+1
            F.teleport(position)
            F.log("TP sur la potion ; attente du ramassage")
        end
        S.goal=F.safeGoal(position)
        S.state="Ramassage potion | "..F.potionDisplay()
        F.release() F.pickupTick(pickup) return
    end
    if S.potionTrip then F.returnPotion(true) end
    local obj=F.objective()
    S.objective=obj
    if obj then
        S.target=nil S.goal=obj.part.Position
        S.state="Objectif : "..obj.kind
        F.release() F.promptTick(obj) return
    elseif obj==false then S.goal=nil S.target=nil F.release() return end
    local target=F.chooseTarget()
    if target~=S.target then
        S.target=target F.resetMini()
        if target then F.log("Cible : "..target.Name.." | "..(F.bossKind(target) or "mob / Werewolf")) end
    end
    if target then
        S.goal=F.safeGoal(F.preferredGoal(target),target)
        S.state=(S.dodging and "ESQUIVE | " or "")..(F.bossKind(target)
            or (F.transformed() and "Mobs / Werewolf" or "Mobs / minigun ou transformation"))
    else S.goal=nil S.state="Attente des mobs de la salle" F.release() end
end
function F.status()
    if not S.label then return end
    -- Hub : le script tourne dans tous les serveurs ; barre visible
    -- seulement dans le chateau
    if S.gui then S.gui.Enabled = F.map() ~= nil end
    local hp=F.live() and math.floor(S.hum.Health/math.max(1,S.hum.MaxHealth)*100) or 0
    local rage=S.char and tonumber(S.char:GetAttribute("RageProgress"))
    S.label.Text=string.format("CASTLE | %s\nEtage %s | salle %s | PV %d %% | rage %s | loup %s",
        S.state,tostring(workspace:GetAttribute("CurrentFloor") or "-"),
        tostring(workspace:GetAttribute("SpiritServiceRoom") or "-"),hp,
        rage and string.format("%.0f %%",rage) or "?",F.transformed() and "OUI" or "non")
    S.label.Text=S.label.Text.."\nPotions : "..F.potionDisplay().." | "..S.potionInfo
    if CONFIG.LOG_FILE and os.clock()>=S.nextLog and type(writefile)=="function" then
        S.nextLog=os.clock()+5
        local ok,err=pcall(function()
            if type(makefolder)=="function" then pcall(makefolder,"logs") end
            writefile("logs/castle_farm.txt",table.concat(S.logs,"\n"))
        end)
        if not ok then CONFIG.LOG_FILE=false F.log("Log fichier desactive : "..tostring(err)) end
    end
end
-- POINTS_INTEGRATION

function F.startPoints()
-- AUTO POINTS : CastleOfHorrors / Puissance des elements
-- Lance ce fichier une fois : il attend le donjon et depense les points
-- disponibles au depart, puis ceux recus aux etages suivants.
-- Aucun clic dans l'inventaire, aucun fichier de logs a creer.
-- F7 ou le bouton ARRETER : stop. Relancer remplace l'instance precedente.
-- Base : Skills.UpdateCounter / CalculateUsedSkillPoints / doUpgrade fournis.
-- Lecture du menu actif ; appel du RemoteFunction deja expose par Knit.
-- Aucun require(Knit), GetController ou Knit.Start.

local CONFIG = {
    MAP_NAME = "CastleOfHorrors",
    CHECK_EVERY = 0.5,
    STABLE_FOR = 0.75,
    RESPONSE_WARNING = 10,
    INIT_TIMEOUT = 30,
}

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer
if not player then warn("[POINTS] joueur local absent") return end

if type(_G.StopCastleAutoPoints) == "function" then pcall(_G.StopCastleAutoPoints, "remplacement") end
-- Une requete deja envoyee ne peut pas etre annulee. Son verrou survit
-- au remplacement du script : jamais deux achats simultanes.
local shared = _G.CastleAutoPointsState
if type(shared) ~= "table" or shared.version ~= 1 then
    shared = { version = 1 }
    _G.CastleAutoPointsState = shared
end
local running, conns = true, {}
local upgradeRemote
local stableSignature, stableSince = nil, 0
local lastStatus, lastKey = nil, nil

local gui = Instance.new("ScreenGui")
gui.Name = "CastleAutoPoints"
gui.ResetOnSpawn = false
local frame = Instance.new("Frame")
frame.Position = UDim2.new(0, 10, 0, 110)
frame.Size = UDim2.new(0, 340, 0, 80)
frame.BackgroundColor3 = Color3.fromRGB(25, 28, 38)
frame.Parent = gui
local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -12, 0, 46)
label.Position = UDim2.new(0, 6, 0, 2)
label.BackgroundTransparency = 1
label.TextColor3 = Color3.fromRGB(235, 190, 255)
label.TextSize = 13
label.TextWrapped = true
label.Parent = frame
local button = Instance.new("TextButton")
button.Size = UDim2.new(1, -12, 0, 25)
button.Position = UDim2.new(0, 6, 0, 50)
button.Text = "ARRETER LES POINTS (F7)"
button.TextSize = 13
button.Parent = frame
pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = player:WaitForChild("PlayerGui", 10) end

local function status(text)
    if not running then return end
    label.Text = "POINTS -> PUISSANCE DES ELEMENTS\n" .. text
    if text ~= lastStatus then print("[POINTS] " .. text) lastStatus = text end
end
local function connect(sig, fn)
    local c = sig:Connect(function(...) if running then fn(...) end end)
    conns[#conns + 1] = c
end
local stop
stop = function(reason)
    if not running then return end
    running = false
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    pcall(function() gui:Destroy() end)
    if _G.StopCastleAutoPoints == stop then _G.StopCastleAutoPoints = nil end
    print("[POINTS] arret : " .. tostring(reason or "manuel"))
    if shared.pending then print("[POINTS] une demande deja envoyee reste en attente ; aucun nouvel achat") end
end
_G.StopCastleAutoPoints = stop
connect(button.MouseButton1Click, function() stop("bouton") end)
connect(UIS.InputBegan, function(input, processed)
    if not processed and input.KeyCode == Enum.KeyCode.F7 then stop("F7") end
end)

local function finiteInteger(n, minimum)
    return type(n) == "number" and n == n and n < math.huge and n >= minimum and n % 1 == 0
end
local function normalize(s)
    return (tostring(s):lower():gsub("é", "e"):gsub("è", "e"):gsub("[^%w]", ""))
end
local elementNames = { element = true, elements = true, elementpower = true,
    elementalpower = true, puissancedeselements = true }
local function skillsTab()
    local pg = player:FindFirstChild("PlayerGui")
    local inv = pg and pg:FindFirstChild("Inventory")
    local main = inv and inv:FindFirstChild("Main")
    local sp = main and main:FindFirstChild("SkillPointsFrame")
    return sp and sp:FindFirstChild("SkillsTab")
end
local function textObject(o)
    return o and (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox"))
end
local function integerText(text)
    -- Refuse les badges 99+, les decimales et les textes ambigus.
    local cleaned = text:gsub("%s", "")
    if not cleaned:match("^%d+$") then return nil end
    local n = tonumber(cleaned)
    if finiteInteger(n, 0) then return n end
end
local function levelOf(row)
    local label = row:FindFirstChild("Level")
    if not textObject(label) then return nil end
    local text = label.Text:lower()
    local number = text:match("^%s*level%s+(.+)$") or text:match("^%s*niveau%s+(.+)$")
    local n = number and integerText(number)
    if n and n >= 1 then return n end
end
local function snapshot()
    local map = workspace:FindFirstChild("Map")
    local dungeon = map and map:FindFirstChild(CONFIG.MAP_NAME)
    if not dungeon then return nil, "Attente de CastleOfHorrors", true end
    if workspace:GetAttribute("PlaceMode") ~= "Dungeon"
        or not finiteInteger(workspace:GetAttribute("CurrentFloor"), 0) then
        return nil, "Attente du demarrage du donjon", true
    end
    local tab = skillsTab()
    if not tab then return nil, "Attente du menu de competences du jeu" end
    local available, counterCount = nil, 0
    -- Plusieurs objets portent le nom PointsCounter : celui de la quantite
    -- a depenser n'est PAS le solde. Verifier le texte complet du libelle.
    for _, o in ipairs(tab:GetChildren()) do
        if o.Name == "PointsCounter" and textObject(o) then
            local text = o.Text:lower()
            local number = text:match("^%s*available points%s*:%s*(.-)%s*$")
                or text:match("^%s*points disponibles%s*:%s*(.-)%s*$")
            if number then
                counterCount = counterCount + 1
                available = integerText(number)
            end
        end
    end
    if counterCount ~= 1 or available == nil then
        return nil, "Solde du menu absent ou ambigu : attente"
    end
    local key, selectedLevel, matches, used, rows = nil, nil, 0, 0, 0
    for _, row in ipairs(tab:GetChildren()) do
        if row:FindFirstChild("LevelUpBtn") then
            local level = levelOf(row)
            if not level then return nil, "Niveaux du menu incomplets : attente" end
            rows, used = rows + 1, used + level - 1
            local selected = elementNames[normalize(row.Name)] == true
            for _, o in ipairs(row:GetDescendants()) do
                if textObject(o) and elementNames[normalize(o.Text)] then selected = true end
            end
            if selected then
                key, selectedLevel, matches = row.Name, level, matches + 1
            end
        end
    end
    if rows < 3 then return nil, "Chargement des trois competences : attente" end
    if matches ~= 1 then return nil, "Puissance des elements non identifiee sans ambiguite" end
    local s = { map = dungeon, total = available + used, used = used,
        key = key, level = selectedLevel, available = available }
    s.signature = tostring(dungeon) .. "|" .. key .. "|"
        .. s.total .. "|" .. used .. "|" .. s.level
    return s
end

local function step()
    local s, why, outside = snapshot()
    local pending = shared.pending
    if pending then
        if not pending.done then
            if os.clock() - pending.sent >= CONFIG.RESPONSE_WARNING then
                status("Serveur lent : demande en cours, aucun renvoi")
            else status("Attribution de " .. pending.amount .. " points en cours") end
            return
        end
        if not pending.ok or not pending.accepted then
            shared.blockedSignature = pending.signature
            shared.pending = nil
            warn("[POINTS] demande refusee ou erreur : " .. tostring(pending.message))
            status("Attribution non confirmee ; attente d'un changement des points")
            return
        end
        if outside or (s and (s.map ~= pending.map or s.total < pending.total or s.level < pending.level)) then
            shared.pending = nil
            stableSignature = nil
            status("Contexte du donjon change ; relecture des points")
            return
        end
        -- La reponse seule ne suffit pas : attendre une progression du niveau.
        if s and s.key == pending.key and s.level > pending.level then
            local gained = s.level - pending.level
            shared.pending, shared.blockedSignature = nil, nil
            stableSignature = nil
            status("Confirme : +" .. gained .. " en elements ; reste " .. s.available)
        else status("Serveur a repondu ; attente de la mise a jour du niveau") end
        return
    end
    if not s then stableSignature = nil status(why) return end
    if s.key ~= lastKey then
        lastKey = s.key
        print("[POINTS] competence detectee : " .. s.key)
    end
    if player:GetAttribute("DisableEditingSP") then
        stableSignature = nil
        status("Modification temporairement bloquee par le jeu")
        return
    end
    if s.available <= 0 then
        stableSignature = nil
        status("Tous les points sont attribues ; attente des suivants")
        return
    end
    if shared.blockedSignature == s.signature then
        status("Demande refusee : attente de nouveaux points ou d'un changement")
        return
    end
    if stableSignature ~= s.signature then
        stableSignature, stableSince = s.signature, os.clock()
        status(s.available .. " points disponibles ; verification")
        return
    end
    if os.clock() - stableSince < CONFIG.STABLE_FOR then return end

    local call = { amount = s.available, key = s.key, level = s.level, total = s.total,
        map = s.map, signature = s.signature, sent = os.clock(), done = false }
    shared.pending = call
    stableSignature = nil
    status("Attribution de " .. call.amount .. " points en elements")
    task.spawn(function()
        -- Verification finale avant envoi. Aucun remboursement ni achat annexe.
        if not running or player:GetAttribute("DisableEditingSP") then
            if shared.pending == call then shared.pending = nil end
            return
        end
        local okSnapshot, latest = pcall(snapshot)
        if not okSnapshot or not latest or latest.signature ~= call.signature then
            if shared.pending == call then shared.pending = nil end
            return
        end
        local ok, accepted, message = pcall(function()
            return upgradeRemote:InvokeServer(call.key, call.amount)
        end)
        call.ok, call.accepted = ok, accepted == true
        call.message = ok and message or accepted
        call.done = true
    end)
end

status("Chargement des donnees du jeu")
task.spawn(function()
    local deadline, lastError = os.clock() + CONFIG.INIT_TIMEOUT, nil
    repeat
        local ok, err = pcall(function()
            local root = RS:FindFirstChild("ReplicatedStorage")
            local packages = root and root:FindFirstChild("Packages")
            local knit = packages and packages:FindFirstChild("Knit")
            local services = knit and knit:FindFirstChild("Services")
            local inventory = services and services:FindFirstChild("InventoryService")
            local rf = inventory and inventory:FindFirstChild("RF")
            local remote = rf and rf:FindFirstChild("UpgradeSkill")
            if not remote or not remote:IsA("RemoteFunction") then
                error("Knit.Services.InventoryService.RF.UpgradeSkill absent")
            end
            upgradeRemote = remote
        end)
        if ok then break end
        lastError = err
        task.wait(1)
    until not running or os.clock() >= deadline
    if not running then return end
    if not upgradeRemote then
        status("UpgradeSkill inaccessible : voir la console [POINTS]")
        warn("[POINTS] initialisation impossible : " .. tostring(lastError))
        return
    end
    while running do
        local ok, err = pcall(step)
        if not ok then
            stableSignature = nil
            status("Lecture temporairement impossible : " .. tostring(err))
        end
        task.wait(CONFIG.CHECK_EVERY)
    end
end)

end

-- BOOT : toutes les connexions appartiennent a cette instance et sont nettoyees.
S.gui=Instance.new("ScreenGui") S.gui.Name="CastleWerewolfMinigun" S.gui.ResetOnSpawn=false
S.label=Instance.new("TextLabel") S.label.Size=UDim2.new(0,600,0,70)
S.label.Position=UDim2.new(0.5,-300,0,6) S.label.BackgroundColor3=Color3.fromRGB(20,18,30)
S.label.BackgroundTransparency=0.15 S.label.TextColor3=Color3.fromRGB(235,210,255)
S.label.TextSize=13 S.label.TextWrapped=true S.label.Parent=S.gui
local stopButton=Instance.new("TextButton") stopButton.Size=UDim2.new(0,180,0,26)
stopButton.Position=UDim2.new(0.5,-90,0,80) stopButton.Text="ARRETER TOUT (F8)" stopButton.Parent=S.gui
pcall(function() S.gui.Parent=(gethui and gethui()) or game:GetService("CoreGui") end)
if not S.gui.Parent then S.gui.Parent=player:WaitForChild("PlayerGui",10) end
F.connect(stopButton.MouseButton1Click,function() F.stop("bouton") end)
F.connect(UIS.InputBegan,function(input,processed)
    if not processed and input.KeyCode==Enum.KeyCode.F8 then F.stop("F8") end
end)
F.connect(player.CharacterAdded,function(char) task.spawn(F.bindCharacter,char) end)
if player.Character then task.spawn(F.bindCharacter,player.Character) end
F.connect(player.AncestryChanged,function(_,parent) if not parent then F.stop("joueur retire") end end)
F.connect(RunService.RenderStepped,F.moveTick)
task.spawn(function()
    while S.running do
        local ok,err=pcall(function()
            local remote=F.remote("AttackService","RE","AbilityFired")
            if remote and remote~=S.attackRemote then
                if S.attackConnection then S.attackConnection:Disconnect() end
                S.attackRemote=remote S.attackConnection=F.connect(remote.OnClientEvent,F.attack)
                F.log("Ecoute des attaques des deux boss active")
            end
            local dropRemote=F.remote("DropsService","RE","DropCreatedSignal")
            if dropRemote and dropRemote~=S.dropRemote then
                if S.dropConnection then S.dropConnection:Disconnect() end
                S.dropRemote=dropRemote S.dropConnection=F.connect(dropRemote.OnClientEvent,F.potionDrop)
                F.log("Ecoute des drops Health active")
            end
            local effects=workspace:FindFirstChild("Effects")
            if effects and effects~=S.effects then
                if S.effectConnection then S.effectConnection:Disconnect() end
                S.effects=effects S.effectConnection=F.connect(effects.DescendantAdded,F.watchEffect)
            end
            F.lifecycle() F.status()
        end)
        if not ok then
            S.goal=nil F.release() F.restoreMovement()
            S.state="Erreur : voir [CASTLE]"
            F.warnOnce(tostring(err),"Boucle : "..tostring(err))
        end
        task.wait(0.2)
    end
end)
task.spawn(function()
    while S.running do
        local ok,err=pcall(F.combatTick)
        if not ok then F.release() F.warnOnce(tostring(err),"Combat : "..tostring(err)) end
        task.wait(0.08)
    end
end)
F.log("Farm complet lance | Werewolf 2 | minigun 1 | F8 arret | F7 points")
