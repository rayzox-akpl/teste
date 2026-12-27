-- CASTLE OF HORRORS : ARME (DUALS) + ELEMENT TIME + POINTS
-- Adapte de farm_castle_werewolf_minigun.lua (deplacements, cle / porte,
-- esquive, secours, Retry, points) avec les attaques et les soins de
-- farm_halloween_protect.lua :
--   Slot 1 = arme (Type "Weapons", la meme que pour Halloween protect) :
--     F / R / C / V + clic gauche entre deux attaques.
--   Slot 2 = element Time (Type "Elements", mode Support) : R = Time
--     Dilation toutes les 15 s (recharges -23 %), F = Phase Rewind (+20 %
--     PV), clic gauche = Temporal Seam (+4 % PV).
-- Pas de ramassage de potions : l'arme remplit sa jauge (ScytheBlood) en
-- frappant et donne les potions (attribut VampyricPotions, 3 max), bues
-- avec HealingService.RF.UseHeal.
-- Changement d'arme automatique (InventoryService.Equip) : salles de mobs
-- = faux Crimson Calamity ; boss = minigun, tir continu en orbite au-dessus
-- du boss avec l'esquive du farm Werewolf. Si le minigun n'est pas trouve,
-- la faux reste sur le boss : on joue au centre, sur le boss, on sort juste
-- avant chaque attaque qui touche le centre (TP si pas le temps) et on
-- revient tout de suite.
-- Points de skill : mis en DEFENSE (pas en puissance des elements).
-- F8 ou ARRETER : arret complet. F7 : arret des points uniquement.
-- Hub : interrupteur "Castle Time" (exclusif avec "Castle Werewolf"). Ne
-- fait rien hors de workspace.Map.CastleOfHorrors (barre d'etat cachee).
local CONFIG = {
    MAP = "CastleOfHorrors", AUTO_START = true, AUTO_RETRY = true,
    AUTO_POINTS = true, AUTO_POTION = true,
    POTION_ATTRIBUTE = "VampyricPotions", POTION_MAX = 3,
    -- Appels serveur sans reponse : verrou libere apres ce delai (s).
    USEHEAL_TIMEOUT = 8, CALL_TIMEOUT = 15,
    FLY_SPEED = 100, NOCLIP = true, -- vitesse BodyVelocity, independante de WalkSpeed
    WALK_SPEED = 150,               -- Humanoid.WalkSpeed tenu pendant le farm
    -- Distances des mobs comptees depuis leur BORD (moitie de leur taille,
    -- au plus 8) : ecart de frappe au corps a corps.
    MOB_DISTANCE = 4, BOSS_REACH_MAX = 14,
    -- BOSS : on joue AU CENTRE, sur la position du boss (HumanoidRootPart,
    -- + BOSS_HEIGHT). On ne sort que si une attaque touche le centre dans
    -- CENTER_LOOKAHEAD s, vers le point sur le plus proche du centre
    -- (BOSS_DODGE_RADII studs du centre, hauteurs BOSS_DODGE_HEIGHTS), et on
    -- revient des que le centre est libre pendant RETURN_LOOKAHEAD s.
    BOSS_HEIGHT = 0, CENTER_LOOKAHEAD = 0.9, RETURN_LOOKAHEAD = 1.2,
    BOSS_DODGE_RADII = {6, 10, 15, 22, 30, 40, 55},
    BOSS_DODGE_HEIGHTS = {0, 5}, BOSS_MAX_HEIGHT = 10,
    -- Retour au centre en TP si on est a plus de RETURN_TP_DISTANCE studs,
    -- si le trajet traverse une attaque ou si on etait sorti en TP.
    RETURN_TP_DISTANCE = 15,
    -- V (Frenesie) : ruee ~0.5 s ; le vol est coupe pendant FRENZY_TIME s.
    FRENZY_TIME = 0.6,
    -- CHANGEMENT D'ARME : salles de mobs = faux (Crimson Calamity), boss =
    -- minigun, tenu en tir continu comme dans le farm Werewolf. Les UUID
    -- sont trouves seuls (inventaire du jeu, ou arme tenue en main) ; sinon
    -- colle-les ici, ex. MINIGUN_UUID = "xxxx-xxxx".
    -- L'attribut UUID de l'outil en main EST celui de l'arme (inchange
    -- quand le cosmetique "[Top 3] Clan Sword" est retire, 27/12).
    -- UUID lus avec outils/dump_armes.lua (27/12).
    -- Debut de chaque donjon : touche appuyee UNE fois des que l'arme
    -- (slot 1) est en main. nil pour couper.
    START_KEY = Enum.KeyCode.H,
    SWITCH_WEAPONS = true,
    MINIGUN_UUID = "837cc44d-59a5-494f-8b44-5d9f55c6795e", -- WaterMinigun (HydroMaxx MINI)
    SCYTHE_UUID = "90081eb7-21d4-4348-957e-d1b65c5168ce",  -- Crimson Calamity
    -- Apres une capacite de la Crimson Calamity (C/F/R/V, pas le clic
    -- gauche), le jeu bloque le changement d'arme un moment : on attend
    -- SWITCH_AFTER_ABILITY s depuis la derniere capacite, et pendant ce
    -- temps on ne lance plus que des clics gauches. A monter si le
    -- changement echoue encore juste apres une capacite.
    SWITCH_AFTER_ABILITY = 2.5,
    SWITCH_RETRY = 6,                -- s d'attente apres un Equip accepte
    SWITCH_FAIL_RETRY = 1,           -- s avant un nouvel essai si refuse
    SWITCH_CONFIRM = 15,             -- s pour voir arriver l'arme acceptee
    -- Boss au minigun (reglages du farm Werewolf) : orbite, hauteur, esquive.
    MINI_BOSS_RADIUS = 55, MINI_BOSS_HEIGHT = 18, BOSS_ORBIT_SPEED = 0.45,
    MINI_DODGE_RADII = {55, 40, 70, 30, 90}, MINI_DODGE_HEIGHTS = {18, 8, 28},
    MINI_MAX_HEIGHT = 30, MOB_MINIGUN_DISTANCE = 24,
    MINIGUN_RANGE = 350, MINIGUN_BURST = 60, MINIGUN_PAUSE = 2,
    MINIGUN_FIRST_HIT_GRACE = 10, MINIGUN_NO_DAMAGE = 3,
    -- Portees des attaques (hitbox serveur de l'arme, centrees sur le perso) :
    -- F Fleau 140x75x140, C Coup fantome 65x20x65, R Cyclone vers la souris
    -- sur 200 studs, V Frenesie = ruee de ~75 studs droit devant.
    BLIGHT_RANGE = 60, BLIGHT_HEIGHT = 30,
    CLEAVE_RANGE = 28, CLEAVE_HEIGHT = 9,
    -- MELEE_RANGE : ecart max au bord de la cible pour le clic gauche.
    CYCLONE_RANGE = 180, FRENZY_RANGE = 40, MELEE_RANGE = 9,
    TAP_TIME = 0.1, CD_MARGIN = 0.2, CAST_RETRY = 0.3, CAST_CONFIRM = 0.3,
    MOUSE_INTERVAL = 0.25, EQUIP_WAIT = 0.35,
    TIME_EVERY = 15,                -- Time Dilation (buff 15 s, recharge 10 s)
    REWIND_HP = 0.50, REWIND_CD = 8, -- Phase Rewind (F de Time) sous 50 % PV
    POTION_HP = 0.50, RESCUE_HP = 0.20, RESCUE_NO_POTION_HP = 0.50, RESCUE_HEIGHT = 2000,
    -- Secours : une potion a l'abri sous RESCUE_POTION_HP, puis Time jusqu'a
    -- RESCUE_RETURN_HP ; retour force apres RESCUE_TIMEOUT s.
    RESCUE_POTION_HP = 0.65, RESCUE_RETURN_HP = 0.95, RESCUE_TIMEOUT = 90,
    DODGE_MARGIN = 5, DODGE_LOOKAHEAD = 2, DODGE_LINGER = 0.3,
    -- Pas le temps de voler jusqu'au point sur avant l'impact (temps de vol
    -- + EMERGENCY_MARGIN s) : TP hors de l'attaque, puis TP retour au centre.
    EMERGENCY_DODGE = true, EMERGENCY_MARGIN = 0.15,
    -- Retry : attente apres l'apparition du bouton, puis 1 essai toutes les
    -- RETRY_INTERVAL s (clic, puis declenchement direct a partir du 2e).
    RETRY_DELAY = 1, RETRY_INTERVAL = 2,
    -- Sous POTION_HP depuis LOW_HP_RESCUE_AFTER s sans potion qui passe :
    -- secours, meme avec des potions en stock et meme pendant le delai.
    LOW_HP_RESCUE_AFTER = 5,
    -- Journal logs/castle_time.txt (workspace de l'executor), reecrit toutes
    -- les 5 s. Coupe tout seul si writefile echoue.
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
if type(_G.StopCastleTimeFarm) == "function" then pcall(_G.StopCastleTimeFarm, "remplacement") end
-- Meme donjon que le farm Werewolf / minigun : les deux se battraient pour
-- le perso, on coupe l'autre.
if type(_G.StopCastleFarm) == "function" then pcall(_G.StopCastleFarm, "farm Castle Time lance") end
if type(_G.StopCastleAutoPoints) == "function" then pcall(_G.StopCastleAutoPoints, "integration Castle") end
local F = {}
local S = { running = true, connections = {}, charConnections = {},
    keys = {}, collisions = {}, hazards = {}, warnings = {}, logs = {},
    readyAt = {}, frenzyUntil = 0, tpOut = false,
    mini = {}, weaponUUID = {minigun = CONFIG.MINIGUN_UUID, scythe = CONFIG.SCYTHE_UUID}, switching = false, nextSwitch = 0, nextScan = 0,
    lastAbility = 0, switchPending = false, equipAccepted = nil,
    reachCache = setmetatable({}, {__mode="k"}), nextTime = 0, nextRewind = 0, nextClick = 0, nextModeWarn = 0,
    nextPotion = 0, nextRescue = 0, nextPrompt = 0,
    potionInfo = "attente", potionFallbackUntil = 0,
    nextLog = 0, nextStart = 0, nextRetry = 0,
    decoys = setmetatable({}, {__mode="k"}),
    state = "Chargement",
    pointsStarted = false }
-- Les appels deja envoyes survivent a une relance ; aucun doublon concurrent
-- (table partagee avec le farm Werewolf : StartDungeon jamais en double).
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
-- Rayon de la cible (moitie de sa taille au sol, moins 2 studs de marge),
-- plafonne : les effets / accessoires peuvent gonfler GetExtentsSize.
function F.reach(target)
    local cached = target and S.reachCache[target]
    if cached then return cached end
    if not target then return 0 end
    local ok, size = pcall(function() return target:GetExtentsSize() end)
    local r = ok and math.max(size.X, size.Z) / 2 - 2 or 0
    r = math.clamp(r, 0, F.bossKind(target) and CONFIG.BOSS_REACH_MAX or 8)
    S.reachCache[target] = r
    return r
end
function F.tool() return S.char and S.char:FindFirstChildOfClass("Tool") end
-- Type "Weapons" = slot 1 (arme), "Elements" = slot 2 (Time)
function F.heldType()
    local tool = F.tool()
    return tool and tool:GetAttribute("Type") or nil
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
-- 1 et 2 sont des bascules : on n'appuie que si le bon outil n'est pas en
-- main. Bloquant (fil de combat seulement) : 3 essais au plus.
function F.equip(slot)
    local want = slot == 1 and "Weapons" or "Elements"
    for _ = 1, 3 do
        if F.heldType() == want then return true end
        if not S.running or not F.live() then return false end
        F.release()
        F.tap(slot == 1 and Enum.KeyCode.One or Enum.KeyCode.Two, CONFIG.TAP_TIME)
        task.wait(CONFIG.EQUIP_WAIT)
    end
    return F.heldType() == want
end
-- ARMES : outil de Type "Weapons", en main ou dans le sac.
function F.weaponTool()
    local tool = F.tool()
    if tool and tool:GetAttribute("Type") == "Weapons" then return tool end
    local bag = player:FindFirstChildOfClass("Backpack")
    if not bag then return nil end
    for _, t in ipairs(bag:GetChildren()) do
        if t:IsA("Tool") and t:GetAttribute("Type") == "Weapons" then return t end
    end
    return nil
end
-- "minigun" (dont "HydroMaxx MINI"), "scythe" (Crimson Calamity) ou nil
function F.kindOfName(name)
    name = tostring(name or ""):lower()
    if name:find("minigun", 1, true) or name:find("hydromaxx", 1, true)
        or name:find("%f[%a]mini%f[%A]") then return "minigun" end
    if name:find("scythe", 1, true) or name:find("calamity", 1, true) then return "scythe" end
    return nil
end
-- WeaponBase d'abord : le nom de l'outil est celui du cosmetique
-- (ex. "[Top 3] Clan Sword" sur la Crimson Calamity).
function F.weaponKind(tool)
    if not tool then return nil end
    return F.kindOfName(tool:GetAttribute("WeaponBase")) or F.kindOfName(tool.Name)
end
function F.gunInHand() return F.weaponKind(F.weaponTool()) == "minigun" end
-- UUID de l'arme tenue (attribut UUID de l'outil = UUID de l'arme), si
-- rien ne l'a deja donne : la faux est apprise des le lancement.
function F.learnWeapon()
    local tool = F.weaponTool()
    local kind = F.weaponKind(tool)
    local uuid = tool and tool:GetAttribute("UUID")
    if kind and not S.weaponUUID[kind] and type(uuid) == "string" and uuid:find("^%x+%-%x+%-%x+%-%x+%-%x+$") then
        S.weaponUUID[kind] = uuid
        F.log("UUID " .. kind .. " appris depuis l'arme en main")
    end
end
-- Inventaire du jeu (Replica du DataController) : Items.Weapons[UUID].Base.
-- Faux : celle equipee en priorite ; minigun : le plus amelioree (Exp).
function F.scanWeapons()
    if os.clock() < S.nextScan then return end
    S.nextScan = os.clock() + 30
    local ok, err = pcall(function()
        local knit = require(RS.ReplicatedStorage.Packages.Knit)
        local main = knit.GetController("DataController"):GetReplica().Data.Main
        S.dataMain = main
        local names = {}
        pcall(function() names = require(RS.ReplicatedStorage.SharedModules.WeaponsModule).Weapons end)
        local best = {}
        for uuid, item in pairs(main.Items.Weapons) do
            local base = type(item) == "table" and item.Base
            local info = base and names[base]
            local kind = F.kindOfName(base) or F.kindOfName(info and info.Name)
            if kind then
                local score = (tonumber(item.Exp) or 0) + (item.Equipped and 1e12 or 0)
                if not best[kind] or score > best[kind].score then
                    best[kind] = {uuid = uuid, score = score, name = info and info.Name or base}
                end
            end
        end
        for kind, b in pairs(best) do
            local forced = kind == "minigun" and CONFIG.MINIGUN_UUID or kind == "scythe" and CONFIG.SCYTHE_UUID
            if not forced and S.weaponUUID[kind] ~= b.uuid then
                S.weaponUUID[kind] = b.uuid
                F.log("Arme trouvee : " .. kind .. " = " .. tostring(b.name))
            end
        end
    end)
    if not ok then F.warnOnce("scanWeapons", "Inventaire du jeu illisible (" .. tostring(err) .. ") : UUID a mettre dans CONFIG (outils/dump_armes.lua)") end
end
-- true / false si l'inventaire du jeu est lisible, nil sinon
function F.uuidEquipped(uuid)
    local list = S.dataMain and S.dataMain.EquippedItems and S.dataMain.EquippedItems.Weapons
    if type(list) ~= "table" then return nil end
    for _, v in pairs(list) do if v == uuid then return true end end
    return false
end
-- Met l'arme voulue (InventoryService.Equip, comme le bouton Equip de
-- l'inventaire). Equip est une BASCULE : jamais appele sur l'arme deja
-- equipee. Si le serveur repond "Limit" (une seule arme), on retire
-- l'actuelle, on equipe la nouvelle, et on remet l'ancienne en cas d'echec.
function F.wantWeapon(kind)
    S.switchPending = false
    if not CONFIG.SWITCH_WEAPONS or not kind or not F.live() then return end
    if S.switching then
        if os.clock() - S.switching < CONFIG.CALL_TIMEOUT then return end
        S.switching = false F.log("Equip sans reponse : nouvel essai")
    end
    F.learnWeapon() F.scanWeapons()
    local current = F.weaponKind(F.weaponTool())
    if current == kind then S.equipAccepted = nil return end
    local uuid = S.weaponUUID[kind]
    if not uuid then
        F.warnOnce("uuid" .. kind, (kind == "minigun" and "Minigun" or "Faux")
            .. " : UUID inconnu, equipe-la une fois a la main ou mets son UUID dans CONFIG")
        return
    end
    -- changement voulu : combatTick ne lance plus de capacite (clic seul)
    S.switchPending = true
    if os.clock() < S.nextSwitch then return end
    -- Equip deja accepte pour cette arme : l'outil arrive, ne pas
    -- rebasculer (Equip retirerait l'arme) avant SWITCH_CONFIRM s
    local accepted = S.equipAccepted
    if accepted and accepted.kind == kind and os.clock() - accepted.at < CONFIG.SWITCH_CONFIRM then return end
    -- blocage du jeu apres une capacite de la faux
    local since = os.clock() - S.lastAbility
    if current == "scythe" and since < CONFIG.SWITCH_AFTER_ABILITY then return end
    -- deja equipee cote serveur, l'outil arrive : surtout ne pas rebasculer
    if F.uuidEquipped(uuid) then return end
    local remote = F.remote("InventoryService", "RF", "Equip")
    if not remote then F.warnOnce("equipRemote", "InventoryService.RF.Equip introuvable") return end
    local old = current and S.weaponUUID[current]
    S.switching, S.nextSwitch = os.clock(), os.clock() + CONFIG.SWITCH_RETRY
    F.resetMini()
    F.log("Changement d'arme -> " .. kind)
    task.spawn(function()
        local function equip(id)
            local okCall, res, msg = pcall(remote.InvokeServer, remote, "Weapons", id)
            if okCall then return res, msg end
            return false, res
        end
        local done, msg = equip(uuid)
        if not done and msg == "Limit" and old and F.uuidEquipped(old) ~= false then
            if equip(old) then
                done, msg = equip(uuid)
                if not done then equip(old) end
            end
        end
        if S.running then F.log("Equip " .. kind .. " : " .. (done and "ok" or tostring(msg))) end
        if done then
            S.equipAccepted = {kind = kind, at = os.clock()}
        else
            -- refus (encore bloque ?) : nouvel essai rapide
            S.nextSwitch = os.clock() + CONFIG.SWITCH_FAIL_RETRY
        end
        S.switching = false
    end)
end
-- MINIGUN (repris du farm Werewolf) : clic gauche tenu, camera sur la
-- cible ; pause apres MINIGUN_BURST s, reprise si les degats s'arretent.
function F.resetMini(delay)
    F.release()
    S.mini = {restart = os.clock() + (delay or 0)}
end
function F.watchMini()
    local tool = F.tool()
    if tool == S.miniTool then return end
    if S.miniConnection then S.miniConnection:Disconnect() end
    S.miniTool = tool
    if tool then
        S.miniConnection = F.connect(tool.Deactivated, function()
            if S.mouse then F.resetMini(0.20) end
        end)
    end
end
function F.miniTick(target, aim)
    F.watchMini()
    local now, mini = os.clock(), S.mini
    if now < (mini.restart or 0) then return end
    if mini.target ~= target then F.resetMini() mini = S.mini mini.target = target end
    local hum = target:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if S.mouse then
        if mini.hp and hum.Health < mini.hp - 0.1 then mini.lastDamage = now mini.armed = true end
        mini.hp = hum.Health
        if now >= (mini.untilT or math.huge) then
            F.resetMini(CONFIG.MINIGUN_PAUSE) F.log("Minigun : pause apres 60 s") return
        end
        if (mini.armed and now - (mini.lastDamage or now) > CONFIG.MINIGUN_NO_DAMAGE)
            or (not mini.armed and now - (mini.started or now) > CONFIG.MINIGUN_FIRST_HIT_GRACE) then
            F.resetMini(0.35) F.log("Minigun : reprise du tir, degats interrompus") return
        end
    else
        mini.started, mini.untilT, mini.hp = now, now + CONFIG.MINIGUN_BURST, hum.Health
        mini.lastDamage, mini.armed = now, false
    end
    F.hold(aim)
end
-- clic gauche au centre de l'ecran, sans tourner la camera (Temporal Seam)
function F.clickCenter()
    local cam = workspace.CurrentCamera
    local size = cam and cam.ViewportSize or Vector2.new(800, 600)
    F.release()
    pcall(function()
        VIM:SendMouseButtonEvent(size.X / 2, size.Y / 2, 0, true, game, 0)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(size.X / 2, size.Y / 2, 0, false, game, 0)
    end)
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
    S.velocity.MaxForce = Vector3.new(1e6, 1e6, 1e6) -- remis apres une ruee V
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
    S.running = false F.release()
    for key in pairs(S.keys) do pcall(function() VIM:SendKeyEvent(false, key, false, game) end) end
    F.disconnect(S.connections) F.disconnect(S.charConnections) F.restoreMovement()
    if S.stopPoints then pcall(S.stopPoints, "arret farm") end
    if S.gui then S.gui:Destroy() end
    if _G.StopCastleTimeFarm == F.stop then _G.StopCastleTimeFarm = nil end
    F.log("Arret complet : " .. tostring(reason or "manuel"))
end
-- Pas de _G.StopCurrentFarm : Kronax / Lunos l'utilisent pour leur farm.
_G.StopCastleTimeFarm = F.stop
function F.bindCharacter(char)
    F.release() F.restoreMovement() F.disconnect(S.charConnections)
    S.char, S.hum, S.root = char, nil, nil
    S.target, S.goal, S.rescue = nil, nil, nil
    S.readyAt, S.nextTime, S.nextRewind, S.nextClick = {}, 0, 0, 0
    S.mini, S.nextSwitch = {}, 0
    S.savedSpeed, S.savedRotate = nil, nil
    local hum = char:WaitForChild("Humanoid", 10)
    local root = char:WaitForChild("HumanoidRootPart", 10)
    if not S.running or player.Character ~= char or not hum or not root then return end
    S.hum, S.root = hum, root
    local last = hum.Health
    F.connect(hum.HealthChanged, function(h)
        if h < last and last - h >= hum.MaxHealth * 0.08 then
            F.log(string.format("Coup recu : -%.0f PV ; reste %.0f %%", last-h, h / math.max(hum.MaxHealth,1)*100))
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
    if boss then return boss end -- le boss d'abord, meme pendant ses invocations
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
-- Temps (s) avant le prochain impact sur pos ; math.huge si aucun.
function F.impactIn(pos, lookahead)
    local now=os.clock() local soon=math.huge
    for _,h in ipairs(S.hazards) do
        if h.expires>=now and h.at<=now+lookahead and F.hazardDistance(pos,h)<0 then
            soon=math.min(soon,math.max(0,h.at-now))
        end
    end
    return soon
end
-- TP sec (sans relacher les touches : une attaque tenue continue).
function F.snap(pos)
    if not F.live() or F.blocked() then return end
    S.root.CFrame=CFrame.new(pos)*S.root.CFrame.Rotation
    S.root.AssemblyLinearVelocity=Vector3.zero
end
-- BOSS AU MINIGUN (esquive du farm Werewolf) : points sur des anneaux
-- autour du boss (MINI_DODGE_RADII), a MINI_DODGE_HEIGHTS au-dessus de lui
-- (jamais plus de MINI_MAX_HEIGHT : sinon le minigun ne touche plus) ; on
-- prefere la hauteur de tir, un trajet sans danger et le point le plus
-- proche. TP si l'impact arrive avant qu'on puisse y voler.
function F.miniSafeGoal(preferred, bossPos)
    local here=S.root.Position
    if F.safe(here) and F.safe(preferred) and F.pathSafe(here,preferred) then
        S.dodging=false return preferred
    end
    S.dodging=true
    local best,score=nil,math.huge
    for _,radius in ipairs(CONFIG.MINI_DODGE_RADII) do
        for i=0,15 do
            local a=i*math.pi/8
            for _,height in ipairs(CONFIG.MINI_DODGE_HEIGHTS) do
                local h=math.min(height,CONFIG.MINI_MAX_HEIGHT)
                local p=bossPos+Vector3.new(math.cos(a)*radius,h,math.sin(a)*radius)
                if F.safe(p) and F.ground(p).Y<p.Y then
                    local cost=(p-here).Magnitude+(p-preferred).Magnitude*0.2
                        +math.abs(p.Y-(bossPos.Y+CONFIG.MINI_BOSS_HEIGHT))*1.5
                    if not F.pathSafe(here,p) then cost=cost+150 end
                    if cost<score then best,score=p,cost end
                end
            end
        end
    end
    if not best then
        F.warnOnce("noEscapeGun","Aucun point d'esquive confirme ; maintien de la position")
        if here.Y>bossPos.Y+CONFIG.MINI_MAX_HEIGHT then
            return Vector3.new(here.X,bossPos.Y+CONFIG.MINI_BOSS_HEIGHT,here.Z)
        end
        return here
    end
    if CONFIG.EMERGENCY_DODGE then
        local hit=F.impactIn(here,CONFIG.DODGE_LOOKAHEAD)
        if hit<=(best-here).Magnitude/CONFIG.FLY_SPEED+CONFIG.EMERGENCY_MARGIN then F.snap(best) end
    end
    return best
end
-- BOSS : on joue AU CENTRE (preferred = position du boss). Tant que le
-- centre n'est touche par aucune attaque dans CENTER_LOOKAHEAD s, on y
-- reste. Sinon point sur le plus proche du centre (anneaux
-- BOSS_DODGE_RADII) ; si l'impact arrive avant qu'on puisse y voler : TP.
-- Des que le centre est libre (RETURN_LOOKAHEAD s) : retour immediat, en TP
-- si on est loin, si le trajet est dangereux ou si on etait sorti en TP.
-- Contre les mobs : sorties autour du perso, a la hauteur visee.
function F.safeGoal(preferred, target)
    F.pruneHazards()
    local here=S.root.Position
    local now=os.clock()
    local bossPart=target and F.bossKind(target) and F.part(target) or nil
    if bossPart and F.gunInHand() then return F.miniSafeGoal(preferred,bossPart.Position) end
    if bossPart then
        local atCenter=(preferred-here).Magnitude<3
        if F.safe(preferred,atCenter and CONFIG.CENTER_LOOKAHEAD or CONFIG.RETURN_LOOKAHEAD) then
            local far=(preferred-here).Magnitude
            -- pendant la ruee V on la laisse finir, puis TP retour
            if far>1 and now>=S.frenzyUntil and (S.tpOut or far>CONFIG.RETURN_TP_DISTANCE
                or not F.pathSafe(here,preferred)) then
                F.snap(preferred)
            end
            S.tpOut=false S.dodging=false
            return preferred
        end
        S.dodging=true
        local radii=CONFIG.BOSS_DODGE_RADII
        local best,score=nil,math.huge
        for index,radius in ipairs(radii) do
            for i=0,15 do
                local a=i*math.pi/8
                for _,height in ipairs(CONFIG.BOSS_DODGE_HEIGHTS) do
                    local h=math.min(height,CONFIG.BOSS_MAX_HEIGHT)
                    local p=preferred+Vector3.new(math.cos(a)*radius,h,math.sin(a)*radius)
                    -- F.safe d'abord (pas de raycast) ; puis sol sous le point
                    if F.safe(p) and F.ground(p).Y<p.Y then
                        -- au plus pres du centre d'abord, puis du perso
                        local cost=radius*2+(p-here).Magnitude*0.5+h*1.5
                        if not F.pathSafe(here,p) then cost=cost+40 end
                        if cost<score then best,score=p,cost end
                    end
                end
            end
            -- un anneau plus large coute au moins 2x son rayon : inutile
            local nextRadius=radii[index+1]
            if best and (not nextRadius or score<=nextRadius*2) then break end
        end
        if not best then
            F.warnOnce("noEscape","Aucun point d'esquive confirme ; maintien de la position")
            -- jamais au-dessus du plafond : sinon plus aucune attaque ne touche
            if here.Y>preferred.Y+CONFIG.BOSS_MAX_HEIGHT then
                return Vector3.new(here.X,preferred.Y,here.Z)
            end
            return here
        end
        -- invincible pendant la ruee V : pas de TP
        if CONFIG.EMERGENCY_DODGE and now>=S.frenzyUntil then
            local hit=F.impactIn(here,CONFIG.DODGE_LOOKAHEAD)
            local travel=(best-here).Magnitude/CONFIG.FLY_SPEED
            if hit<=travel+CONFIG.EMERGENCY_MARGIN or not F.pathSafe(here,best) and hit<math.huge then
                F.snap(best) S.tpOut=true
            end
        end
        return best
    end
    if F.safe(here) and F.safe(preferred) and F.pathSafe(here,preferred) then
        S.dodging=false return preferred
    end
    S.dodging=true
    local best,score=nil,math.huge
    for _,radius in ipairs({12,25,45,75}) do
        for i=0,11 do
            local a=i*math.pi/6
            for _,h in ipairs({0,10}) do
                local p=Vector3.new(here.X+math.cos(a)*radius,preferred.Y+h,here.Z+math.sin(a)*radius)
                if F.safe(p) and F.ground(p).Y<p.Y then
                    local cost=(p-here).Magnitude+(p-preferred).Magnitude*0.2
                    if not F.pathSafe(here,p) then cost=cost+150 end
                    if cost<score then best,score=p,cost end
                end
            end
        end
    end
    if not best then
        F.warnOnce("noEscape","Aucun point d'esquive confirme ; maintien de la position")
        return here
    end
    if CONFIG.EMERGENCY_DODGE then
        local hit=F.impactIn(here,CONFIG.DODGE_LOOKAHEAD)
        if hit<=(best-here).Magnitude/CONFIG.FLY_SPEED+CONFIG.EMERGENCY_MARGIN then F.snap(best) end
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
-- POTIONS DE L'ARME : attribut joueur VampyricPotions (0 a 3), rempli par
-- la jauge ScytheBlood quand on frappe (aucun drop a ramasser). Si le HUD
-- du donjon affiche aussi un stock (Main.PlayerBar...PotionBar.Amount), on
-- garde le plus grand ; le texte initial "2/2" du HUD est ignore (il ne
-- correspond a aucun stock reel, vu dans les logs du farm minigun).
function F.potionCount()
    local best, source = nil, "introuvable"
    local value=tonumber(player:GetAttribute(CONFIG.POTION_ATTRIBUTE))
    if value and value>=0 and value%1==0 then best, source = value, "attribut" end
    local label=F.path(player:FindFirstChild("PlayerGui"),"Main","PlayerBar","Main","PotionBar","Amount")
    if label and (label:IsA("TextLabel") or label:IsA("TextButton")) then
        local n,max=label.Text:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
        n,max=tonumber(n),tonumber(max)
        if n and max and max~=2 and (not best or n>best) then best, source = n, "HUD" end
    end
    S.potionSource=source
    return best
end
function F.potionDisplay()
    return tostring(F.potionCount() or "?").."/"..CONFIG.POTION_MAX
end
-- Suivi de la potion envoyee : confirmee par la baisse du stock (ou un gros
-- gain de PV). UseHeal peut ne jamais revenir (deja vu a plus de 10 s).
function F.updatePotion()
    local call=calls.UseHeal
    if not call or not call.potion then return end
    if not call.done and os.clock()-(call.sent or 0)>=CONFIG.USEHEAL_TIMEOUT then
        if calls.UseHeal==call then calls.UseHeal=nil end
        if call.confirmed then
            S.nextPotion=math.max(S.nextPotion,os.clock()+2)
        else
            S.potionFallbackUntil=os.clock()+10 S.nextPotion=S.potionFallbackUntil
        end
        S.potionInfo="UseHeal sans reponse : verrou libere"
        F.log("UseHeal sans reponse apres "..CONFIG.USEHEAL_TIMEOUT.." s : verrou libere"
            ..(call.confirmed and "" or ", potions ignorees 10 s (Time / secours)"))
        return
    end
    local count=F.potionCount()
    if call.char==S.char and not call.confirmed and ((count and call.before and count<call.before)
        or (S.hum and S.hum.Health-(call.health or math.huge)>=S.hum.MaxHealth*0.25)) then
        call.confirmed=true S.potionInfo="potion confirmee"
        F.log("Potion bue : "..tostring(call.before).." -> "..tostring(count).."/"..CONFIG.POTION_MAX)
    end
    if call.done then
        if call.confirmed then
            if calls.UseHeal==call then calls.UseHeal=nil end
            S.nextPotion=math.max(S.nextPotion,os.clock()+2)
        elseif os.clock()-(call.returned or os.clock())>=3 then
            if calls.UseHeal==call then calls.UseHeal=nil end
            S.potionFallbackUntil=os.clock()+10 S.nextPotion=S.potionFallbackUntil
            S.potionInfo="potion sans effet"
            F.log("UseHeal sans baisse du stock (reponse "..tostring(call.ok).." "..tostring(call.result)
                ..") ; potions ignorees 10 s (Time / secours)")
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
    elseif not count then why="stock illisible"
    elseif count<=0 then why="aucune potion (jauge de l'arme pas encore pleine)"
    elseif calls.UseHeal then why="potion deja en cours"
    elseif now<S.nextPotion then why="delai entre deux potions"
    elseif now<S.potionFallbackUntil then why="potion sans effet recemment" end
    S.potionBlock=why
    if why then return false end
    local remote=F.remote("HealingService","RF","UseHeal")
    if not remote or not remote:IsA("RemoteFunction") then
        S.potionFallbackUntil=now+10 S.potionInfo="UseHeal absent"
        F.warnOnce("healMissing","UseHeal absent : soins avec Time seulement")
        return false
    end
    local token={potion=true,char=S.char,before=count,health=S.hum and S.hum.Health,sent=now}
    calls.UseHeal=token S.nextPotion=now+3 S.potionInfo="potion demandee"
    F.log("UseHeal demande | potions "..count.."/"..CONFIG.POTION_MAX)
    task.spawn(function()
        if not S.running then if calls.UseHeal==token then calls.UseHeal=nil end return end
        token.ok,token.result=pcall(function() return remote:InvokeServer() end)
        token.returned,token.done=os.clock(),true
    end)
    return true
end
function F.healthTick()
    local now=os.clock()
    local hp=S.hum.Health/math.max(1,S.hum.MaxHealth)
    F.updatePotion()
    local potions=F.potionCount()
    if potions~=S.lastPotionCount then
        S.lastPotionCount=potions
        F.log("Potions : "..F.potionDisplay().." ("..tostring(S.potionSource)..")")
    end
    if hp<CONFIG.POTION_HP then
        S.lowSince=S.lowSince or now
        if not S.rescue and not F.usePotion() and now>=(S.nextLowLog or 0) then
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
    if not S.rescue and (hp<CONFIG.RESCUE_HP or stuckLow
        or (now>=S.nextRescue and noPotion and hp<CONFIG.RESCUE_NO_POTION_HP)) then
        local why=hp<CONFIG.RESCUE_HP and "PV sous "..(CONFIG.RESCUE_HP*100).." %"
            or stuckLow and ("bloque sous le seuil depuis "..CONFIG.LOW_HP_RESCUE_AFTER.." s ("..tostring(S.potionBlock)..")")
            or "plus de potion"
        F.log(string.format("PROTECT declenche a %.0f %% PV : %s", hp*100, why))
        local back=S.root.Position
        S.rescue={back=back,goal=back+Vector3.new(0,CONFIG.RESCUE_HEIGHT,0),
            char=S.char,map=F.map(),floor=workspace:GetAttribute("CurrentFloor"),
            since=now,potionTried=false}
        S.rescue.teleported=F.teleport(S.rescue.goal)
        F.release() F.log("PROTECT : TP +2000 studs ; une potion puis soin Time (clic + F)")
    end
    if S.rescue then
        if not F.tripValid(S.rescue) then S.rescue=nil return end
        local timeout=now-S.rescue.since>=CONFIG.RESCUE_TIMEOUT
        if hp>=CONFIG.RESCUE_RETURN_HP or timeout then
            if not F.teleport(S.rescue.back) then return S.rescue.goal end
            S.rescue=nil S.nextRescue=now+20 S.lowSince=nil
            F.log(string.format("PROTECT : %s, TP de retour en bas",
                timeout and "delai de "..CONFIG.RESCUE_TIMEOUT.." s depasse" or string.format("PV %.0f %%",hp*100)))
        else
            if not S.rescue.teleported then S.rescue.teleported=F.teleport(S.rescue.goal) end
            return S.rescue.goal
        end
    end
end
-- SECOURS (comme Halloween protect) : en l'air, UNE potion (arme en main)
-- si PV < RESCUE_POTION_HP, puis Time : clic gauche (Temporal Seam, +4 %)
-- en continu et F (Phase Rewind, +20 %) des qu'il est pret. Le mode Support
-- de Time soigne aussi 3.5 % PV/s tant qu'il est en main.
-- (journal Halloween du 25/10 : potions en boucle, jamais Time -> mort)
function F.protectTick()
    F.release()
    if not S.rescue or F.blocked() then return end
    local now=os.clock()
    local hp=S.hum.Health/math.max(1,S.hum.MaxHealth)
    local potions=F.potionCount()
    if CONFIG.AUTO_POTION and not S.rescue.potionTried and potions and potions>0
        and hp<CONFIG.RESCUE_POTION_HP and not calls.UseHeal and now>=S.potionFallbackUntil then
        S.rescue.potionTried=true
        S.nextPotion=0
        if F.equip(1) and F.usePotion() then F.log("PROTECT : potion a l'abri") end
        return
    end
    if not F.equip(2) then S.potionInfo="equipement de Time pour le soin" return end
    S.potionInfo="soin Time (clic + F)"
    F.clickCenter()
    if now>=S.nextRewind then
        S.nextRewind=now+1
        F.tap(Enum.KeyCode.F,CONFIG.TAP_TIME)
    end
end
-- ATTAQUES (protect Halloween) : C aspire et immobilise, F frappe tout
-- autour 3 fois, R part vers la souris (camera tournee vers la cible,
-- souris au centre), V fonce droit devant (invincible ~0.8 s : le vol est
-- coupe pendant la ruee, puis TP retour au centre). Toutes servent aussi
-- pendant une esquive ; le clic gauche continue des que la cible est a portee.
F.MOVES = {
    { key = Enum.KeyCode.C, cd = 8, name = "C", range = "cleave", dodge = true },
    { key = Enum.KeyCode.F, cd = 5, name = "F", range = "blight", dodge = true },
    { key = Enum.KeyCode.R, cd = 7, name = "R", range = "cyclone", dodge = true },
    { key = Enum.KeyCode.V, cd = 4, name = "V", range = "frenzy", dodge = true, rush = true },
}
-- Time Dilation ajoute +0.23 a ElementCooldownMultiplier pendant 15 s :
-- recharge reelle = recharge de base x (1 - multiplicateur).
function F.cdFactor()
    local m=tonumber(player:GetAttribute("ElementCooldownMultiplier")) or 0
    return math.clamp(1-m,0.3,1)
end
-- Appuie et regarde si le jeu a lance l'attaque (LastAbilityCast change).
function F.cast(key)
    local before=player:GetAttribute("LastAbilityCast")
    if not F.tap(key,CONFIG.TAP_TIME) then return false end
    local t=os.clock()
    while os.clock()-t<CONFIG.CAST_CONFIRM do
        if player:GetAttribute("LastAbilityCast")~=before then return true end
        task.wait(0.03)
    end
    return before==nil and player:GetAttribute("LastAbilityCast")==nil
end
-- reach = rayon de la cible : distances comptees depuis son bord
function F.inRange(kind, aim, reach)
    local d=aim-S.root.Position
    local flat=math.max(0,F.flat(d).Magnitude-(reach or 0))
    if kind=="blight" then return flat<=CONFIG.BLIGHT_RANGE and math.abs(d.Y)<=CONFIG.BLIGHT_HEIGHT end
    if kind=="cleave" then return flat<=CONFIG.CLEAVE_RANGE and math.abs(d.Y)<=CONFIG.CLEAVE_HEIGHT end
    if kind=="cyclone" then return d.Magnitude<=CONFIG.CYCLONE_RANGE end
    if kind=="frenzy" then return flat<=CONFIG.FRENZY_RANGE and math.abs(d.Y)<=CONFIG.CLEAVE_HEIGHT end
    return flat<=CONFIG.MELEE_RANGE and math.abs(d.Y)<=CONFIG.CLEAVE_HEIGHT
end
-- Time en mode Damage = -2.5 % PV/s : alerte toutes les 30 s
function F.checkTimeMode()
    if S.char:GetAttribute("TimeMode")~="Damage" or os.clock()<S.nextModeWarn then return end
    S.nextModeWarn=os.clock()+30
    F.log("Time en mode DAMAGE : il retire 2.5 % PV/s, repasse-le en Support")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title="Castle Time", Text="Time en mode DAMAGE (-2.5 % PV/s) : repasse en Support !", Duration=8})
    end)
end
function F.combatTick()
    if not F.live() or not F.active() or S.uiBusy or F.completed() then
        F.release() return
    end
    if S.rescue then F.protectTick() return end
    -- pas d'attaque pendant la cle / la porte (V ferait devier)
    if S.objective then F.release() return end
    local target=S.target
    if not F.targetValid(target) or F.blocked() then F.release() return end
    F.checkTimeMode()
    -- boss = minigun, mobs = faux ; pendant le changement on ne tire pas
    F.wantWeapon(F.bossKind(target) and "minigun" or "scythe")
    if S.switching then F.release() return end
    -- on se bat avec l'arme reellement en main (si le changement echoue)
    local gun=F.gunInHand()
    local aim=F.part(target).Position
    local reach=F.reach(target)
    local now=os.clock()
    if (aim-S.root.Position).Magnitude>(gun and CONFIG.MINIGUN_RANGE or CONFIG.CYCLONE_RANGE) then
        F.release() return
    end
    local hp=S.hum.Health/math.max(1,S.hum.MaxHealth)
    -- PV bas : Phase Rewind (F de Time, +20 % d'un coup), en plus de la potion
    if hp<CONFIG.REWIND_HP and now>=S.nextRewind then
        S.nextRewind=now+CONFIG.REWIND_CD*F.cdFactor()+CONFIG.CD_MARGIN
        if F.equip(2) then
            F.tap(Enum.KeyCode.F,CONFIG.TAP_TIME)
            F.log(string.format("Time : Phase Rewind (F) a %.0f %% PV",hp*100))
            task.wait(0.2)
        end
        F.equip(1) return
    end
    -- Time Dilation toutes les TIME_EVERY s quand on est au contact
    if not gun and not S.switchPending and now>=S.nextTime and not S.dodging and F.inRange("blight",aim,reach) then
        S.nextTime=now+CONFIG.TIME_EVERY
        if F.equip(2) then
            F.tap(Enum.KeyCode.R,CONFIG.TAP_TIME) F.log("Time : Time Dilation (2 + R)")
            task.wait(0.5)
        end
        F.equip(1) return
    end
    if not F.equip(1) then S.state="Equipement de l'arme (1)" return end
    if gun then F.miniTick(target,aim) return end
    for _,move in ipairs(F.MOVES) do
        -- changement d'arme en attente : aucune capacite (elles bloquent
        -- le changement), clic gauche seulement
        if not S.switchPending and now>=(S.readyAt[move.key] or 0) and (move.dodge or not S.dodging)
            and F.inRange(move.range,aim,reach) then
            F.aim(aim)
            -- V : vol coupe des l'appui (la ruee part au relachement)
            if move.rush then S.frenzyUntil=os.clock()+CONFIG.TAP_TIME+CONFIG.FRENZY_TIME end
            if F.cast(move.key) then
                S.readyAt[move.key]=os.clock()+move.cd*F.cdFactor()+CONFIG.CD_MARGIN
                if move.rush then S.frenzyUntil=os.clock()+CONFIG.FRENZY_TIME end
            else
                S.readyAt[move.key]=os.clock()+CONFIG.CAST_RETRY
                if move.rush then S.frenzyUntil=0 end
            end
            return
        end
    end
    -- aucune attaque prete : clic gauche (attaque de base) au contact,
    -- aussi pendant une esquive
    if F.inRange("melee",aim,reach) and now>=S.nextClick then
        S.nextClick=now+CONFIG.MOUSE_INTERVAL F.click(aim)
    end
end
function F.preferredGoal(target)
    local p=F.part(target).Position
    local gun=F.gunInHand()
    if F.bossKind(target) then
        -- minigun : orbite au-dessus du boss, comme le farm Werewolf
        if gun then
            local angle=os.clock()*CONFIG.BOSS_ORBIT_SPEED
            return p+Vector3.new(math.cos(angle)*CONFIG.MINI_BOSS_RADIUS,CONFIG.MINI_BOSS_HEIGHT,
                math.sin(angle)*CONFIG.MINI_BOSS_RADIUS)
        end
        -- faux : au centre, literalement sur sa position
        return p+Vector3.new(0,CONFIG.BOSS_HEIGHT,0)
    end
    local d=F.flat(S.root.Position-p)
    if d.Magnitude<0.1 then d=Vector3.new(1,0,0) end
    return p+d.Unit*(gun and CONFIG.MOB_MINIGUN_DISTANCE or F.reach(target)+CONFIG.MOB_DISTANCE)
end
function F.moveTick(dt)
    if not S.running or not F.active() or not F.live() or F.completed() or S.uiBusy or not S.goal then
        F.restoreMovement() return
    end
    if F.blocked() then
        if S.velocity then S.velocity.Velocity=Vector3.zero end return
    end
    -- ruee V en cours : on lache le perso (le BodyVelocity l'annulerait)
    if os.clock()<S.frenzyUntil then
        if S.velocity then S.velocity.MaxForce=Vector3.zero end return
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
    S.goal,S.target,S.objective=nil,nil,nil F.release() F.restoreMovement()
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
    -- ecran de fin : le prochain donjon (Retry) aura de nouveau son H
    if F.completed() then S.startKeyDone=false end
    -- Retry AVANT la garde de carte : la carte du chateau peut disparaitre a
    -- la fin du donjon. S.map = chateau deja vu sur ce serveur.
    if S.map and F.retryTick() then return end
    if not map then
        S.goal,S.target,S.objective=nil,nil,nil F.release() F.restoreMovement()
        S.state="Attente de CastleOfHorrors" return
    end
    if S.map~=map then
        S.map=map S.hazards={} S.keyCollected=false S.startKeyDone=false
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
        S.goal,S.target,S.objective=nil,nil,nil F.release() S.startKeyDone=false
        S.state="Attente du depart" return
    end
    if not F.live() then S.state="Attente du personnage" S.goal=nil return end
    local inventory=F.path(player:FindFirstChild("PlayerGui"),"Inventory","Main")
    if inventory and inventory:IsA("GuiObject") and inventory.Visible then inventory.Visible=false end
    S.pointsActiveSince=S.pointsActiveSince or os.clock()
    if CONFIG.AUTO_POINTS and not S.pointsStarted and os.clock()-S.pointsActiveSince>=3 then
        S.pointsStarted=true F.startPoints() S.stopPoints=_G.StopCastleAutoPoints
    end
    -- debut du donjon : START_KEY (H) une fois, arme en main
    if CONFIG.START_KEY and not S.startKeyDone and F.heldType()=="Weapons" and not F.blocked() then
        S.startKeyDone=true
        task.spawn(function()
            if F.tap(CONFIG.START_KEY,CONFIG.TAP_TIME) then
                F.log("Debut du donjon : "..CONFIG.START_KEY.Name.." appuye (arme en main)")
            end
        end)
    end
    local rescue=F.healthTick()
    if rescue then S.state="PROTECTION : soin Time en l'air" S.goal=rescue S.objective=nil return end
    local obj=F.objective()
    S.objective=obj
    if obj then
        S.target=nil S.goal=obj.part.Position
        S.state="Objectif : "..obj.kind
        F.release() F.promptTick(obj) return
    elseif obj==false then S.goal=nil S.target=nil F.release() return end
    local target=F.chooseTarget()
    if target~=S.target then
        S.target=target F.release()
        if target then F.log("Cible : "..target.Name.." | "..(F.bossKind(target) or "mob")) end
    end
    if target then
        S.goal=F.safeGoal(F.preferredGoal(target),target)
        S.state=(S.dodging and "ESQUIVE | " or "")..(F.bossKind(target) or "Mobs")
            ..(S.switching and " | changement d'arme" or " | "..(F.gunInHand() and "minigun" or "faux"))
    else S.goal=nil S.state="Attente des mobs de la salle" F.release() end
end
function F.status()
    if not S.label then return end
    -- Hub : le script tourne dans tous les serveurs ; barre visible
    -- seulement dans le chateau
    if S.gui then S.gui.Enabled = F.map() ~= nil end
    local hp=F.live() and math.floor(S.hum.Health/math.max(1,S.hum.MaxHealth)*100) or 0
    local held=F.heldType()
    S.label.Text=string.format("CASTLE TIME | %s\nEtage %s | salle %s | PV %d %% | en main %s | jauge %s",
        S.state,tostring(workspace:GetAttribute("CurrentFloor") or "-"),
        tostring(workspace:GetAttribute("SpiritServiceRoom") or "-"),hp,
        held=="Weapons" and "arme" or held=="Elements" and "Time" or "-",
        tostring(player:GetAttribute("ScytheBlood") or "?"))
    S.label.Text=S.label.Text.."\nPotions : "..F.potionDisplay().." | "..S.potionInfo
    if CONFIG.LOG_FILE and os.clock()>=S.nextLog and type(writefile)=="function" then
        S.nextLog=os.clock()+5
        local ok,err=pcall(function()
            if type(makefolder)=="function" then pcall(makefolder,"logs") end
            writefile("logs/castle_time.txt",table.concat(S.logs,"\n"))
        end)
        if not ok then CONFIG.LOG_FILE=false F.log("Log fichier desactive : "..tostring(err)) end
    end
end
-- POINTS_INTEGRATION

function F.startPoints()
-- AUTO POINTS : CastleOfHorrors / DEFENSE (farm Castle Time)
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
    label.Text = "POINTS -> DEFENSE\n" .. text
    if text ~= lastStatus then F.log("POINTS : " .. text) lastStatus = text end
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
-- Competence choisie : la DEFENSE. Nom de la ligne du menu ou texte d'un de
-- ses libelles, en minuscules sans accents ni espaces.
local elementNames = { defense = true, defence = true, defensepower = true,
    defencepower = true, puissancededefense = true, def = true }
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
    local rowNames = {}
    for _, row in ipairs(tab:GetChildren()) do
        if row:FindFirstChild("LevelUpBtn") then
            local level = levelOf(row)
            if not level then return nil, "Niveaux du menu incomplets : attente" end
            rows, used = rows + 1, used + level - 1
            rowNames[#rowNames + 1] = row.Name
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
    -- nom inconnu : on affiche les lignes du menu pour corriger la liste
    if matches ~= 1 then
        return nil, "Defense non identifiee (" .. matches .. " trouvee(s)) ; lignes : " .. table.concat(rowNames, ", ")
    end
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
            status("Confirme : +" .. gained .. " en defense ; reste " .. s.available)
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
    status("Attribution de " .. call.amount .. " points en defense")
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
S.gui=Instance.new("ScreenGui") S.gui.Name="CastleTimeDuals" S.gui.ResetOnSpawn=false
S.label=Instance.new("TextLabel") S.label.Size=UDim2.new(0,600,0,70)
S.label.Position=UDim2.new(0.5,-300,0,6) S.label.BackgroundColor3=Color3.fromRGB(20,18,30)
S.label.BackgroundTransparency=0.15 S.label.TextColor3=Color3.fromRGB(210,235,255)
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
-- heure de la derniere capacite (bloque le changement d'arme un moment)
F.connect(player:GetAttributeChangedSignal("LastAbilityCast"),function() S.lastAbility=os.clock() end)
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
-- Placement boss toutes les 0.05 s (la boucle principale tourne a 0.2 s) :
-- sortie du centre juste avant l'impact et retour des qu'il est libre.
task.spawn(function()
    while S.running do
        local ok,err=pcall(function()
            local target=S.target
            -- minigun : boucle principale (0.2 s), comme le farm Werewolf
            if target and F.bossKind(target) and F.targetValid(target) and F.live() and F.active()
                and not F.gunInHand()
                and not S.objective and not S.rescue and not S.uiBusy and not F.completed() then
                S.goal=F.safeGoal(F.preferredGoal(target),target)
            end
        end)
        if not ok then F.warnOnce(tostring(err),"Placement : "..tostring(err)) end
        task.wait(0.05)
    end
end)
F.log("Farm Castle Time lance | arme 1 | Time 2 | F8 arret | F7 points")
