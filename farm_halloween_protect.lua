-- ==========================================================
-- FARM HALLOWEEN + PROTECT (Spooky Castle, workspace.Map.HalloweenDungeon)
-- ==========================================================
-- Base : farm_infinite (deplacement, retry).
-- En plus : va chercher la cle (Rooms.X.Key, E) puis ouvre la porte
-- (Rooms.X.KeyHole, E) avant de farmer les mobs.
-- Attaque (patch oct. 2026, 5 vies) : Crimson Scythe F / R / C / V,
-- element Time (2 puis R), potion (UseHeal) si PV bas, et PROTECT :
-- secours a 2000 studs (soin avec Time) sous 50 % de PV sans potion, ou
-- sous 20 % de PV dans tous les cas.
-- = l'ancienne v2 avec le secours (retire de la v2 le 26/10, remis ici).
-- ESQUIVE (31/10) : sort a pied des zones annoncees par le jeu (stamp et
-- lament du Mourner, hammer / backhand / graves de Pallmaw, mark du
-- Gullet, gutter du Vigil), avec un petit TP de secours si on est encore
-- dedans juste avant l'impact, puis revient au contact. Journal :
-- attaques des minibosses / boss, gros coups recus et morts.
-- En moins : pas de compteur 10 min + kills.
-- Hub : interrupteur "Halloween + protect", incompatible avec FarmInfinite,
-- Halloween v2 et Halloween v3 TP. Lance partout, il attend la carte
-- HalloweenDungeon. Meme garde que la v2 (_G.FarmHalloweenInstance).
-- v2 : sans la boucle TeleportPortal de farm_infinite (elle tuait le perso
-- en boucle : avec 5 vies, elle viderait toutes les vies).

-- ==========================================================
-- SECURITE : REJET DE TOUTE NOUVELLE EXECUTION
-- ==========================================================
if _G.FarmHalloweenInstance then
    warn("[X] Farm Halloween deja actif - seconde instance annulee")
    return
end
_G.FarmHalloweenInstance = true
print("[OK] Farm Halloween : initialisation...")

--====================================================
-- SERVICES
--====================================================

repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
repeat task.wait() until player

--====================================================
-- ATTENTE DU CHATEAU D'HALLOWEEN
--====================================================
-- Le script n'agit que dans workspace.Map.HalloweenDungeon
local function inHalloween()
local map = workspace:FindFirstChild("Map")
return map ~= nil and map:FindFirstChild("HalloweenDungeon") ~= nil
end

if not inHalloween() then
print("[HALLOWEEN] pas dans le chateau -> attente de la carte HalloweenDungeon")
repeat task.wait(1) until inHalloween()
end
print("[HALLOWEEN] carte HalloweenDungeon detectee -> demarrage")

-- Objectif du moment (cle ou porte), rempli par le SCRIPT 7.
-- pos = nil : pas d'objectif, le SCRIPT 6 farme les mobs.
local Objective = { name = nil, pos = nil }

-- Mob suivi par le SCRIPT 6, vise par le SCRIPT 1.
local Combat = { target = nil }

-- Secours en cours (SCRIPT 1) : le SCRIPT 6 ne deplace plus le perso.
-- info = dernier resultat de potion, affiche dans la barre d'etat.
local Rescue = { active = false, info = "" }

-- Esquive en cours (section ESQUIVE) : jusqu'a untilT, le SCRIPT 6 va a
-- pos au lieu du mob, et le SCRIPT 1 ne lance pas V (le dash ferait
-- revenir dans la zone).
-- prev = esquive plus longue (lament) interrompue par une plus courte
-- (stamp) : elle reprend a la fin de la courte.
local Dodge = { pos = nil, untilT = 0, name = nil, id = 0, prev = nil }
local function dodgeGoal()
    if Dodge.pos and os.clock() < Dodge.untilT then return Dodge.pos end
    local p = Dodge.prev
    if p and os.clock() < p.untilT then
        Dodge.pos, Dodge.untilT, Dodge.name, Dodge.prev = p.pos, p.untilT, p.name, nil
        return Dodge.pos
    end
    return nil
end

--====================================================
-- VIE DU JOUEUR (methode de h_kronax : Humanoid.HealthChanged)
--====================================================
-- ratio = vie / vie max, lastHit = moment du dernier coup recu,
-- lastDamage = PV perdus a ce coup. Suivi refait a chaque respawn.
local Life = { health = 0, max = 1, ratio = 1, lastHit = 0, lastDamage = 0 }

local function watchLife(char)
    local hum = char:WaitForChild("Humanoid", 10)
    if not hum then return end
    Life.health, Life.max = hum.Health, hum.MaxHealth
    Life.ratio = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 0
    hum.HealthChanged:Connect(function(newHealth)
        if newHealth < Life.health then
            Life.lastHit = os.clock()
            Life.lastDamage = Life.health - newHealth
        end
        Life.health, Life.max = newHealth, hum.MaxHealth
        Life.ratio = hum.MaxHealth > 0 and newHealth / hum.MaxHealth or 0
    end)
end

if player.Character then task.spawn(watchLife, player.Character) end
player.CharacterAdded:Connect(watchLife)

--====================================================
-- JOURNAL (logs/halloween/farm_protect_log.txt, reecrit toutes les 3 s)
--====================================================
-- Sert a comprendre ce que fait le farm sans regarder la console :
-- potions, secours, et un etat complet toutes les 5 s.
local LOG_FILE = "logs/halloween/farm_protect_log.txt"
local logLines, logDirty, logT0 = {}, false, os.clock()

local function flog(msg)
    local line = string.format("[%7.1f] %s", os.clock() - logT0, msg)
    print("[FARM] " .. line)
    table.insert(logLines, line)
    if #logLines > 3000 then table.remove(logLines, 1) end
    logDirty = true
end

task.spawn(function()
    while true do
        task.wait(3)
        if logDirty and typeof(writefile) == "function" then
            logDirty = false
            pcall(function() makefolder("logs") end)
            pcall(function() makefolder("logs/halloween") end)
            pcall(function() writefile(LOG_FILE, table.concat(logLines, "\n")) end)
        end
    end
end)

flog("farm Halloween + protect lance | PlaceId " .. game.PlaceId .. " | " .. os.date("%Y-%m-%d %H:%M:%S"))

--====================================================
-- VOEUX DU MODE JJK (JJKMode.Vows)
--====================================================
-- Au debut de chaque etage, le jeu propose 3 voeux pendant 15 s. Pendant
-- ce temps les touches 1 / 2 / 3 CHOISISSENT un voeu et R le REFUSE : le
-- farm (1 = faux, 2 = Time, R = attaques) en prenait un au hasard (Glass
-- Vessel = +40 % de degats subis, Blood Price = -1 % PV/s...).
-- Desormais : des l'offre, 1 / 2 / 3 / R sont bloques pour le farm, puis
-- on repond comme un joueur (touche du voeu prefere, sinon R = refuser).
-- VOW_PREFER : voeux acceptes, par ordre de preference (vide = refuser).
-- Noms : GlassVessel, Fasting, HeavyChains, BloodPrice, ElementBound,
-- LastStand, Greed, Restless.
local VOW_PREFER = {}
local Vow = { pending = false, untilT = 0 }

local VOW_KEYS = { [Enum.KeyCode.One] = true, [Enum.KeyCode.Two] = true,
    [Enum.KeyCode.Three] = true, [Enum.KeyCode.R] = true }

local function vowScreen()
    local pg = player:FindFirstChild("PlayerGui")
    return pg and pg:FindFirstChild("VowScreen", true)
end

task.spawn(function()
    local remote = nil
    pcall(function()
        remote = ReplicatedStorage.ReplicatedStorage.SharedModules.Dungeons.MiscData
            .HalloweenDungeon.JJKMode.Vows:WaitForChild("VowRemote", 60)
    end)
    if not remote then
        flog("VOEUX : VowRemote introuvable (pas de mode JJK ?)")
        return
    end
    remote.OnClientEvent:Connect(function(action, data)
        if action ~= "offer" or type(data) ~= "table" or type(data.Keys) ~= "table" then
            if action then flog("VOEUX : message " .. tostring(action)) end
            return
        end
        Vow.pending = true
        Vow.untilT = os.clock() + (data.Time or 15) + 2
        flog("VOEUX proposes (etage " .. tostring(data.Floor) .. ") : " .. table.concat(data.Keys, ", "))

        -- choix : premier voeu de VOW_PREFER propose, sinon refus (R)
        local key, choice = Enum.KeyCode.R, "refus"
        for _, want in ipairs(VOW_PREFER) do
            for i, k in ipairs(data.Keys) do
                if k == want and i <= 3 then
                    key = ({ Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three })[i]
                    choice = k
                end
            end
            if choice ~= "refus" then break end
        end

        task.spawn(function()
            -- on laisse l'ecran s'ouvrir, puis on appuie comme un joueur
            local t = os.clock()
            repeat task.wait(0.2) until vowScreen() or os.clock() - t > 4
            task.wait(0.6)
            VirtualInputManager:SendKeyEvent(true, key, false, game)
            task.wait(0.1)
            VirtualInputManager:SendKeyEvent(false, key, false, game)
            task.wait(1)
            -- l'ecran ne s'est pas ferme : reponse directe par le remote
            if vowScreen() then
                pcall(function()
                    if choice == "refus" then remote:FireServer("refuse")
                    else remote:FireServer("pick", choice) end
                end)
                flog("VOEUX : reponse envoyee par le remote (" .. choice .. ")")
            end
            flog("VOEUX : " .. (choice == "refus" and "refuse" or ("choisi " .. choice)))
            -- touches rendues quand l'ecran est ferme
            local t2 = os.clock()
            repeat task.wait(0.3) until not vowScreen() or os.clock() - t2 > 20
            Vow.pending = false
        end)
    end)
    flog("VOEUX : ecoute du VowRemote (choix : " .. (#VOW_PREFER > 0 and table.concat(VOW_PREFER, " > ") or "refuser") .. ")")
end)

--====================================================
-- ESQUIVE DES ATTAQUES ANNONCEES + JOURNAL DES COUPS
--====================================================
-- AttackService.RE.AbilityFired annonce les attaques des mobs avant
-- l'impact (dump_mobs du 25/10). On sort de la zone EN MARCHANT :
--  * Mourner "stamp" : cercle rouge de rayon 11 sous toi, frappe 0.62 s
--    apres -> on sort du cercle ;
--  * Mourner "lament" : 3 anneaux qui partent de lui (41 studs/s, jusqu'a
--    95 studs) avec 4 trous fixes -> on se place dans le trou le plus
--    proche jusqu'a la fin des anneaux ;
--  * Pallmaw "hammer" / "backhand" : coup devant lui 0.6-0.75 s apres,
--    avec une onde de choc (quake) : journal du 31/10, 90 % a 17 studs de
--    l'impact, 28 % a 23, rien a 46 -> recul a PALLMAW_SAFE studs de lui ;
--  * Pallmaw "graves" : tombes (rayon 7.5) qui sortent 1.1 s apres
--    (Rise), 74 % en un coup le 31/10 -> on sort de toutes les tombes ;
--  * Gullet "mark" : cercle de rayon 22, eruption 1.05 s apres ;
--  * Vigil "gutter" : bougie sous toi, comboHit (rayon 9.4) 1.05 s apres.
-- SAUT DE SECOURS : un coup recu pendant la fuite bloque le perso (journal
-- du 31/10 : 5 studs en 0.6 s au lieu de 35). Si HOP_BEFORE s avant
-- l'impact on est encore dans la zone, petit TP direct au point d'esquive.
-- Le journal note aussi les attaques des minibosses / boss (pas celles
-- des mobs normaux), chaque gros coup recu avec les attaques des 2 s
-- d'avant, et les morts : pour savoir ce qui tue.
local DODGE_MARGIN = 5        -- studs en plus du rayon de l'attaque
local DODGE_EXTRA = 0.35      -- secondes gardees apres l'impact prevu
local HOP_BEFORE = 0.22       -- saut de secours a ce temps avant l'impact
local PALLMAW_SAFE = 55       -- distance a Pallmaw pendant hammer / backhand
local PALLMAW_DANGER = 45     -- en dessous : saut de secours
local BIG_HIT = 0.08          -- coup note a partir de 8 % des PV max
local LOG_CUE_RANGE = 150     -- attaques notees jusqu'a cette distance

-- mobs normaux : leurs attaques ne sont pas notees (trop nombreuses)
local COMMON_KINDS = { Gawker = true, Drownmouth = true, Gullet = true,
    Gargoyle = true, Wraith = true, Slicer = true, Vampire = true,
    Double = true, Zombie = true, Witch = true, Archer = true }
-- attaques repetees en boucle, jamais notees
local SPAM_CUES = { flame = true, flameAdd = true, candles = true,
    candlesBurn = true, domainStrike = true, domainWarn = true, speak = true }

local recentCues = {}   -- { t = os.clock(), text } des 3 dernieres secondes

local function myRoot()
    local c = player.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- Nouvelle esquive vers pos pendant duration s. hopIn (s) + inDanger(p) :
-- a ce moment, si inDanger(position du perso), saut direct a pos.
local function setDodge(pos, duration, name, hopIn, inDanger)
    local now = os.clock()
    -- une esquive plus longue en cours reprendra apres celle-ci
    if dodgeGoal() and Dodge.untilT > now + duration then
        Dodge.prev = { pos = Dodge.pos, untilT = Dodge.untilT, name = Dodge.name }
    else
        Dodge.prev = nil
    end
    local root = myRoot()
    Dodge.id = Dodge.id + 1
    Dodge.pos, Dodge.untilT, Dodge.name = pos, now + duration, name
    flog(string.format("ESQUIVE %s -> point a %.0f studs, %.1f s", name,
        root and (pos - root.Position).Magnitude or -1, duration))

    if not (hopIn and inDanger) then return end
    local id = Dodge.id
    task.delay(math.max(hopIn, 0), function()
        if Dodge.id ~= id or Rescue.active or not dodgeGoal() then return end
        local r = myRoot()
        if not r or not inDanger(r.Position) then return end
        local from = r.Position
        r.CFrame = CFrame.new(pos) * r.CFrame.Rotation
        r.AssemblyLinearVelocity = Vector3.zero
        flog(string.format("SAUT %s : encore dans la zone -> TP de %.0f studs", name, (pos - from).Magnitude))
    end)
end

-- sortir d'un cercle (centre, rayon) en s'eloignant du centre.
-- hopIn : temps avant le saut de secours (nil = pas de saut) ;
-- danger : rayon en dessous duquel on saute (defaut rayon + 1.5).
local function leaveCircle(center, radius, duration, name, awayFrom, hopIn, danger)
    local root = myRoot()
    if not root then return end
    local d = flat(root.Position - center)
    local need = radius + DODGE_MARGIN
    if d.Magnitude >= need then return end
    if d.Magnitude < 0.5 then
        -- pile au centre : on s'eloigne du mob, sinon vers l'arriere
        d = typeof(awayFrom) == "Vector3" and flat(root.Position - awayFrom) or Vector3.zero
        if d.Magnitude < 0.5 then d = -flat(root.CFrame.LookVector) end
        if d.Magnitude < 0.01 then d = Vector3.new(1, 0, 0) end
    end
    local p = flat(center) + d.Unit * (need + 2)
    local limit = danger or (radius + 1.5)
    setDodge(Vector3.new(p.X, root.Position.Y, p.Z), duration, name, hopIn,
        function(pp) return flat(pp - center).Magnitude < limit end)
end

-- position d'une tombe de Pallmaw (format exact pas encore vu : on
-- accepte Vector3, CFrame, piece ou table avec Position / CFrame / X Z)
local function markPos(m)
    if typeof(m) == "Vector3" then return m end
    if typeof(m) == "CFrame" then return m.Position end
    if typeof(m) == "Instance" and m:IsA("BasePart") then return m.Position end
    if type(m) == "table" then
        for _, k in ipairs({ "Position", "Pos", "P", "Center", "At", "Point", "CFrame" }) do
            local v = m[k]
            if typeof(v) == "Vector3" then return v end
            if typeof(v) == "CFrame" then return v.Position end
        end
        if tonumber(m.X) and tonumber(m.Z) then return Vector3.new(m.X, tonumber(m.Y) or 0, m.Z) end
        for _, v in pairs(m) do
            if typeof(v) == "Vector3" then return v end
        end
    end
    return nil
end

local function describe(v)
    if type(v) ~= "table" then return typeof(v) .. " " .. tostring(v) end
    local parts = {}
    for k, x in pairs(v) do
        table.insert(parts, tostring(k) .. "=" .. typeof(x))
        if #parts >= 8 then break end
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

-- sortir de plusieurs cercles { pos, r } : point le plus proche hors de tous
local function escapeCircles(circles, duration, name, hopIn)
    local root = myRoot()
    if not root or #circles == 0 then return end
    local here = root.Position
    local function inside(p, extra)
        for _, c in ipairs(circles) do
            if flat(p - c.pos).Magnitude < c.r + extra then return true end
        end
        return false
    end
    if not inside(here, DODGE_MARGIN) then return end
    local best = nil
    for _, dist in ipairs({ 8, 12, 16, 22, 30, 40 }) do
        for i = 0, 15 do
            local a = i / 16 * math.pi * 2
            local p = here + Vector3.new(math.cos(a), 0, math.sin(a)) * dist
            if not inside(p, DODGE_MARGIN + 2) then best = p break end
        end
        if best then break end
    end
    if not best then return end
    setDodge(best, duration, name, hopIn, function(p) return inside(p, 1.5) end)
end

local gravesLogged = false
local function dodgeGraves(data)
    local rise = tonumber(data.Rise) or 1.1
    local radius = tonumber(data.Radius) or 7.5
    local circles = {}
    if type(data.Marks) == "table" then
        for _, m in pairs(data.Marks) do
            local p = markPos(m)
            if p then
                local r = type(m) == "table" and tonumber(m.Radius) or radius
                table.insert(circles, { pos = p, r = r })
            end
        end
        if not gravesLogged then
            gravesLogged = true
            local first = nil
            for _, m in pairs(data.Marks) do first = m break end
            flog("GRAVES format : Marks[1] = " .. describe(first) .. " | " .. #circles .. " tombe(s) lue(s)")
        end
    end
    escapeCircles(circles, rise + DODGE_EXTRA, "Pallmaw graves", rise - HOP_BEFORE)
end

-- Lament : anneaux depuis Center, trou i a l'angle Gaps[i]
-- (position = Center + (sin a, 0, cos a) * rayon, code CursedFX.Bosses)
local function dodgeLament(data)
    local root = myRoot()
    if not root or typeof(data.Center) ~= "Vector3" then return end
    local center = data.Center
    local speed = tonumber(data.Speed) or 41
    local max = tonumber(data.Max) or 95
    local first, last = math.huge, 1
    if type(data.Rings) == "table" then
        for _, r in pairs(data.Rings) do
            last = math.max(last, tonumber(r) or 0)
            first = math.min(first, tonumber(r) or math.huge)
        end
    end
    if first == math.huge then first = 1 end
    local startIn = tonumber(data.StartAt) and data.StartAt - workspace:GetServerTimeNow() or 0
    local endIn = tonumber(data.StartAt) and startIn + last + max / speed or 3
    endIn = math.max(endIn, 0.5) + DODGE_EXTRA

    local d = flat(root.Position - center)
    local dist = d.Magnitude
    if dist > max + 4 then return end           -- deja hors de portee
    -- saut de secours juste avant que le 1er anneau arrive a notre distance
    local hopIn = startIn + first + dist / speed - HOP_BEFORE

    local gaps = {}
    if type(data.Gaps) == "table" then
        for _, g in pairs(data.Gaps) do
            if tonumber(g) then table.insert(gaps, tonumber(g)) end
        end
    end
    local turn = tonumber(data.Turn) or 0
    if #gaps == 0 or turn ~= 0 or max - dist < 10 then
        -- pas de trou fixe (ou deja pres du bord) : on sort de la portee
        local dir = dist > 0.5 and d.Unit or Vector3.new(1, 0, 0)
        local p = flat(center) + dir * (max + 8)
        setDodge(Vector3.new(p.X, root.Position.Y, p.Z), endIn, "Mourner lament (sortie)", hopIn,
            function(pp) return flat(pp - center).Magnitude < max + 2 end)
        return
    end
    -- trou le plus proche de notre angle actuel
    local myA = math.atan2(d.X, d.Z)
    local best, bestDiff = gaps[1], math.huge
    for _, g in ipairs(gaps) do
        local diff = math.abs((g - myA + math.pi) % (2 * math.pi) - math.pi)
        if diff < bestDiff then best, bestDiff = g, diff end
    end
    local r = math.clamp(dist, 15, max - 6)
    local p = flat(center) + Vector3.new(math.sin(best), 0, math.cos(best)) * r
    local goal = Vector3.new(p.X, root.Position.Y, p.Z)
    -- saut si on n'est pas dans le trou (a plus de 3 studs du point)
    setDodge(goal, endIn, "Mourner lament (trou)", hopIn,
        function(pp) return flat(pp - goal).Magnitude > 3 end)
end

task.spawn(function()
    local re = nil
    pcall(function()
        re = ReplicatedStorage.ReplicatedStorage.Packages.Knit.Services.AttackService.RE:WaitForChild("AbilityFired", 30)
    end)
    if not re then
        flog("ESQUIVE : AbilityFired introuvable -> pas d'esquive")
        return
    end
    flog("ESQUIVE : ecoute de AbilityFired")
    re.OnClientEvent:Connect(function(data)
        if type(data) ~= "table" then return end
        local kind = data.Kind
        local model = typeof(data.Model) == "Instance" and data.Model or nil
        local cue = data.Cue or data.Move
        local name = tostring(kind or (model and model.Name) or "?")
        local root = myRoot()
        if not root or not cue then return end

        local at = data.Position or data.Center or data.ModelPosition
        local dist = typeof(at) == "Vector3" and (at - root.Position).Magnitude or nil

        -- memoire des attaques proches (pour les gros coups recus)
        if not dist or dist <= LOG_CUE_RANGE then
            local now = os.clock()
            table.insert(recentCues, { t = now, text = name .. " " .. tostring(cue) })
            while recentCues[1] and now - recentCues[1].t > 3 do table.remove(recentCues, 1) end
        end

        -- journal : attaques des minibosses / boss
        if not SPAM_CUES[cue] and not COMMON_KINDS[kind] and (not dist or dist <= LOG_CUE_RANGE) then
            flog(string.format("ATTAQUE %s %s | a %s studs | rayon %s | windup %s",
                name, tostring(cue), dist and string.format("%.0f", dist) or "?",
                tostring(data.Radius or data.Range or data.Width or "?"),
                tostring(data.Windup or data.Warn or data.Duration or "-")))
        end

        if Rescue.active then return end

        if kind == "Mourner" and cue == "stamp" and typeof(data.Position) == "Vector3" then
            local w = tonumber(data.Windup) or 0.62
            leaveCircle(data.Position, tonumber(data.Radius) or 11.25,
                w + DODGE_EXTRA, "Mourner stamp", data.ModelPosition, w - HOP_BEFORE)
        elseif kind == "Mourner" and cue == "lament" then
            dodgeLament(data)
        elseif kind == "Pallmaw" and (cue == "hammer" or cue == "backhand") then
            local m = typeof(data.ModelPosition) == "Vector3" and data.ModelPosition
                or (model and model:GetPivot().Position)
            if m then
                local w = tonumber(data.Windup) or 0.75
                leaveCircle(m, PALLMAW_SAFE - DODGE_MARGIN, w + DODGE_EXTRA,
                    "Pallmaw " .. cue, nil, w - HOP_BEFORE, PALLMAW_DANGER)
            end
        elseif kind == "Pallmaw" and cue == "graves" then
            dodgeGraves(data)
        elseif kind == "Gullet" and cue == "mark" and typeof(data.Position) == "Vector3" then
            local w = tonumber(data.Duration) or 1.05
            leaveCircle(data.Position, tonumber(data.Radius) or 22.5,
                w + DODGE_EXTRA, "Gullet mark", data.ModelPosition, w - HOP_BEFORE)
        elseif kind == "Vigil" and cue == "gutter" and typeof(data.Position) == "Vector3" then
            local w = (tonumber(data.Warn) or 0.8) + 0.25
            leaveCircle(data.Position, 10, w + DODGE_EXTRA,
                "Vigil gutter", data.ModelPosition, w - HOP_BEFORE)
        end
    end)
end)

-- gros coups recus et morts, avec les attaques des 2 s d'avant
local function watchHits(char)
    local hum = char:WaitForChild("Humanoid", 10)
    if not hum then return end
    local last = hum.Health
    hum.HealthChanged:Connect(function(h)
        local lost = last - h
        last = h
        if hum.MaxHealth <= 0 or (lost < hum.MaxHealth * BIG_HIT and h > 0) then return end
        local now, causes = os.clock(), {}
        for i = #recentCues, 1, -1 do
            local c = recentCues[i]
            if now - c.t <= 2 then
                table.insert(causes, string.format("%s (%.1f s)", c.text, now - c.t))
            end
            if #causes >= 4 then break end
        end
        flog(string.format("%s -%d (%.0f %% PV max) -> PV %.0f %% | attaques juste avant : %s%s",
            h <= 0 and "MORT | coup" or "COUP RECU", math.floor(lost),
            lost / hum.MaxHealth * 100, h / hum.MaxHealth * 100,
            #causes > 0 and table.concat(causes, " ; ") or "aucune",
            dodgeGoal() and (" | pendant esquive " .. tostring(Dodge.name)) or ""))
    end)
end

if player.Character then task.spawn(watchHits, player.Character) end
player.CharacterAdded:Connect(watchHits)

--====================================================
-- CLICK BUTTON
--====================================================

local function clickButton(btn)
local inset = GuiService:GetGuiInset()
local pos = btn.AbsolutePosition
local size = btn.AbsoluteSize

local x = pos.X + size.X / 2
local y = pos.Y + size.Y / 2 + inset.Y

VirtualInputManager:SendMouseMoveEvent(x, y, game)
task.wait(0.01)

VirtualInputManager:SendMouseButtonEvent(
    x, y, 0, true, game, 0
)

task.wait(0.01)

VirtualInputManager:SendMouseButtonEvent(
    x, y, 0, false, game, 0
)


end

-- ==========================================================
-- SCRIPT 1 - ATTAQUES : CRIMSON SCYTHE + ELEMENT TIME + SOINS
-- ==========================================================
-- Slot 1 = Crimson Scythe : F Fleau, R Cyclone d'ombres, C Coup tranchant
-- fantome, V Frenesie des faucilles. Un simple appui suffit. Entre deux
-- attaques, clic gauche en continu (attaque de base). Les recharges sont
-- reduites de ElementCooldownMultiplier (buff Time Dilation, ~-23 %) et
-- chaque attaque est confirmee par l'attribut joueur LastAbilityCast.
-- Slot 2 = element Time (mode Support) : R = Time Dilation (buff 15 s,
-- recharge 10 s), F = Phase Rewind (+20 % PV), clic gauche = Temporal
-- Seam (+4 % PV). Le mode Support soigne aussi 3.5 % PV/s en continu ; le
-- mode Damage retire 2.5 % PV/s -> alerte si le perso est en Damage.
-- Soins (seulement 5 vies dans le donjon) :
--   * PV < POTION_HP et au moins une potion (player.VampyricPotions, 3 max)
--     -> HealingService.RF.UseHeal, comme le jeu (+35 % PV). Le W simule
--     est ignore par le jeu (journaux du 25/10 : 16 essais, 0 potion).
--   * PV < RESCUE_NOPOTION_HP (50 %) et plus aucune potion -> SECOURS ;
--   * PV < RESCUE_HP (20 %) -> SECOURS meme avec des potions (on perd 40 %
--     en 5 s contre le Headless Horseman, une potion est trop lente).
--   Secours : TP a SAFE_HEIGHT studs au-dessus, flottement, une potion a
--   l'abri s'il en reste, puis Time (clic gauche + F) jusqu'aux PV max, et
--   retour a la position de depart.
task.spawn(function()

local TAP_TIME = 0.1           -- duree d'un appui
local ATTACK_RANGE = 60        -- Fleau touche jusqu'a ~70 studs autour
local TIME_EVERY = 15          -- duree du buff Time Dilation (recharge 10 s)
local POTION_HP = 0.5          -- W sous 50 % de PV
local POTION_DELAY = 2         -- secondes mini entre deux W
local RESCUE_NOPOTION_HP = 0.5 -- secours sous 50 % de PV s'il n'y a plus de potion
local RESCUE_HP = 0.2          -- secours sous 20 % de PV, meme avec des potions
local SAFE_HEIGHT = 2000       -- hauteur du secours (comme h_kronax)
local RESCUE_FULL = 0.99       -- PV a atteindre avant de redescendre
local RESCUE_TIMEOUT = 90      -- secondes max en l'air

local CD_MARGIN = 0.2          -- marge ajoutee aux recharges
local RETRY_DELAY = 0.3        -- attaque refusee (encore en recharge) : on
                               -- reessaie apres ce delai
local CAST_CONFIRM = 0.3       -- temps max pour voir LastAbilityCast changer

-- ordre de priorite : C aspire et immobilise, F frappe tout autour 3 fois,
-- R part vers la souris (on vise le mob), V fonce droit devant (invincible)
local MOVES = {
    { key = Enum.KeyCode.C, cd = 8, name = "Coup tranchant fantome" },
    { key = Enum.KeyCode.F, cd = 5, name = "Fleau" },
    { key = Enum.KeyCode.R, cd = 7, name = "Cyclone d'ombres", aim = true },
    { key = Enum.KeyCode.V, cd = 4, name = "Frenesie des faucilles" },
}
local readyAt = {}

local function pressKey(keyCode, duration)
    -- offre de voeux en cours : 1 / 2 / 3 / R choisiraient ou refuseraient
    if VOW_KEYS[keyCode] and (Vow.pending or vowScreen()) then
        if os.clock() < Vow.untilT or vowScreen() then
            task.wait(duration or 0.05)
            return
        end
        Vow.pending = false
    end
    VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
    task.wait(duration or 0.05)
    VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
end

-- clic gauche au centre de l'ecran (Temporal Seam avec Time en main)
local function clickCenter()
    local cam = workspace.CurrentCamera
    local size = cam and cam.ViewportSize or Vector2.new(800, 600)
    VirtualInputManager:SendMouseButtonEvent(size.X / 2, size.Y / 2, 0, true, game, 0)
    task.wait(0.03)
    VirtualInputManager:SendMouseButtonEvent(size.X / 2, size.Y / 2, 0, false, game, 0)
end

-- souris sur la cible : le Cyclone d'ombres part vers la souris
local function aimAt(pos)
    local cam = workspace.CurrentCamera
    if not cam or not pos then return end
    local screen, onScreen = cam:WorldToViewportPoint(pos)
    if onScreen then
        VirtualInputManager:SendMouseMoveEvent(screen.X, screen.Y, game)
    end
end

-- outil en main : Type "Weapons" = slot 1 (faux), "Elements" = slot 2 (Time)
local function heldType()
    local char = player.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    return tool and tool:GetAttribute("Type") or nil
end

-- 1 et 2 sont des bascules : on n'appuie que si le bon outil n'est pas en main
local function equip(slot)
    local want = slot == 1 and "Weapons" or "Elements"
    for _ = 1, 3 do
        if heldType() == want then return true end
        pressKey(slot == 1 and Enum.KeyCode.One or Enum.KeyCode.Two, TAP_TIME)
        task.wait(0.35)
    end
    return heldType() == want
end

local function targetPos()
    local mob = Combat.target
    local hrp = mob and mob.Parent and mob:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position or nil
end

local function potions()
    return player:GetAttribute("VampyricPotions") or 0
end

local lastPotion, lastTime, lastModeWarn = 0, -math.huge, 0
local lastState = 0

-- Time Dilation (R de Time) ajoute 3/13 = +0.23 a l'attribut joueur
-- ElementCooldownMultiplier pendant 15 s (code serveur). Recharge reelle
-- = recharge de base x (1 - multiplicateur), lue en direct : ~-23 %.
local function cdFactor()
    local m = player:GetAttribute("ElementCooldownMultiplier") or 0
    return math.clamp(1 - m, 0.3, 1)
end

-- Appuie sur une attaque et regarde si le jeu l'a lancee : l'attribut
-- joueur LastAbilityCast change a chaque attaque (dump_potion du 25/10).
-- Sans cet attribut, on considere l'attaque lancee.
local function castAbility(key)
    local before = player:GetAttribute("LastAbilityCast")
    pressKey(key, TAP_TIME)
    local t = os.clock()
    while os.clock() - t < CAST_CONFIRM do
        if player:GetAttribute("LastAbilityCast") ~= before then return true end
        task.wait(0.03)
    end
    return before == nil and player:GetAttribute("LastAbilityCast") == nil
end

-- Le jeu boit la potion avec HealingService.RF.UseHeal (W simule = ignore,
-- journaux du 25/10). On l'appelle une fois, comme le jeu, puis on verifie
-- le compteur ; sinon on retente avec W maintenu.
local UseHeal = nil
pcall(function()
    UseHeal = ReplicatedStorage.ReplicatedStorage.Packages.Knit.Services.HealingService.RF.UseHeal
end)

-- UseHeal:InvokeServer() peut mettre plus de 10 s a revenir (journal du
-- 25/10 22:33, contre le Vigil : boucle du farm bloquee, 2 morts). On
-- l'appelle donc dans une tache a part, sans jamais attendre : le farm
-- continue d'attaquer pendant ce temps.
local potionCall = { busy = false, since = 0 }

-- Lance une potion. Renvoie true si l'appel est parti.
local function drinkPotion()
    if not UseHeal then
        Rescue.info = "UseHeal introuvable"
        flog("UseHeal introuvable : pas de potion possible")
        return false
    end
    if potionCall.busy and os.clock() - potionCall.since < 6 then
        return false
    end
    local before = potions()
    potionCall.busy, potionCall.since = true, os.clock()
    flog(string.format("UseHeal envoye | PV %.1f %% | potions %d", Life.ratio * 100, before))
    task.spawn(function()
        local t = os.clock()
        local okCall, res = pcall(function() return UseHeal:InvokeServer() end)
        -- le compteur peut baisser un peu apres la reponse
        local t2 = os.clock()
        while os.clock() - t2 < 2 and potions() >= before do task.wait(0.1) end
        local ok = potions() < before
        Rescue.info = ok and string.format("potion bue (%d -> %d)", before, potions()) or "UseHeal sans effet"
        flog(string.format("  UseHeal revenu en %.1f s | PV %.1f %% | potions %d -> %d | reponse %s %s | %s",
            t2 - t, Life.ratio * 100, before, potions(), tostring(okCall), tostring(res), Rescue.info))
        potionCall.busy = false
    end)
    return true
end

-- Time en mode Damage = -2.5 % PV/s : alerte a l'ecran toutes les 30 s
local function checkTimeMode(char)
    if char:GetAttribute("TimeMode") ~= "Damage" or os.clock() - lastModeWarn < 30 then return end
    lastModeWarn = os.clock()
    warn("[TIME] element Time en mode DAMAGE : il retire 2.5 % PV/s, repasse en Support")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Farm Halloween",
            Text = "Time en mode DAMAGE (-2.5 % PV/s) : repasse en Support !",
            Duration = 8,
        })
    end)
end

--====================================================
-- SECOURS (methode h_kronax : TP en l'air + flottement)
--====================================================
local function stabilize(root)
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
end

local function startFloat(root)
    if root:FindFirstChild("SafeFloat") then return end
    local bv = Instance.new("BodyVelocity")
    bv.Name = "SafeFloat"
    bv.Velocity = Vector3.zero
    bv.MaxForce = Vector3.new(0, math.huge, 0)
    bv.Parent = root
end

local function stopFloat(root)
    local bv = root and root:FindFirstChild("SafeFloat")
    if bv then bv:Destroy() end
end

local function rescue(char, hum, root)
    flog(string.format("SECOURS debut | PV %.1f %% | potions %d", Life.ratio * 100, potions()))
    Rescue.active = true
    local back = root.CFrame
    local high = back + Vector3.new(0, SAFE_HEIGHT, 0)
    print(string.format("[SECOURS] PV %d %% -> TP a %d studs, potions puis soin avec Time",
        math.floor(Life.ratio * 100), SAFE_HEIGHT))

    root.CFrame = high
    stabilize(root)
    startFloat(root)
    hum:ChangeState(Enum.HumanoidStateType.Physics)

    local deadline = os.clock() + RESCUE_TIMEOUT
    local lastF, lastAlt = -math.huge, 0
    -- une seule tentative de potion par secours : si elle rate, Time
    -- (journal du 25/10 21:39 : potions en boucle, jamais de Time -> mort)
    local potionTried = false
    while hum.Parent and hum.Health > 0 and Life.ratio < RESCUE_FULL and os.clock() < deadline do
        -- on reste en haut (le flottement ne bloque que la chute)
        if (root.Position - high.Position).Magnitude > 50 then
            flog(string.format("SECOURS repositionne : perso a %.0f studs du point haut", (root.Position - high.Position).Magnitude))
            root.CFrame = high
            stabilize(root)
        end
        if os.clock() - lastAlt > 1 then
            lastAlt = os.clock()
            flog(string.format("SECOURS | altitude %.0f (depart %.0f) | PV %.1f %% | outil %s",
                root.Position.Y, back.Position.Y, Life.ratio * 100, tostring(heldType())))
        end
        if potions() > 0 and not potionTried and Life.ratio < 0.65 then
            -- a l'abri : un essai de potion (faux en main) avant Time
            potionTried = true
            if equip(1) then drinkPotion() end
        elseif equip(2) then
            clickCenter()                        -- Temporal Seam : +4 % PV
            if os.clock() - lastF > 1 then       -- Phase Rewind : +20 % PV
                lastF = os.clock()
                pressKey(Enum.KeyCode.F, TAP_TIME)
            end
        end
        task.wait(0.2)
    end

    -- retour sur le terrain
    if hum.Parent and hum.Health > 0 then
        stopFloat(root)
        stabilize(root)
        root.CFrame = back
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        task.wait(0.1)
        equip(1)
        print(string.format("[SECOURS] fini (PV %d %%) -> retour sur le terrain", math.floor(Life.ratio * 100)))
    else
        print("[SECOURS] perso mort pendant le secours")
    end
    flog(string.format("SECOURS fin | PV %.1f %%", Life.ratio * 100))
    Rescue.active = false
end

-- Demarrage apres 3 secondes
task.wait(3)
equip(1)

while true do
    task.wait(0.1)

    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")

    if os.clock() - lastState > 5 then
        lastState = os.clock()
        flog(string.format("etat | PV %.1f %% (Life) / %s (Humanoid) | potions %d | ScytheBlood %s | outil %s | recharges x%.2f | objectif %s | cible %s | secours %s",
            Life.ratio * 100,
            hum and string.format("%.0f/%.0f", hum.Health, hum.MaxHealth) or "?",
            potions(), tostring(player:GetAttribute("ScytheBlood")), tostring(heldType()),
            cdFactor(), tostring(Objective.name), Combat.target and Combat.target.Name or "-", tostring(Rescue.active)))
    end

    if hum and root and hum.Health > 0 then

        checkTimeMode(char)

        -- soins : secours sous 50 % sans potion (ou sous 20 % dans tous les
        -- cas), sinon potion sous POTION_HP
        if Life.ratio < RESCUE_HP
            or (Life.ratio < RESCUE_NOPOTION_HP and potions() == 0) then
            local ok, err = pcall(rescue, char, hum, root)
            if not ok then
                warn("[SECOURS] erreur : " .. tostring(err))
                flog("SECOURS erreur : " .. tostring(err))
                stopFloat(root)
                Rescue.active = false
            end
        elseif Life.ratio < POTION_HP and potions() > 0
            and os.clock() - lastPotion > POTION_DELAY and equip(1) then
            lastPotion = os.clock()
            drinkPotion()
        end

        -- pas d'attaque pendant la cle / la porte (la Frenesie ferait devier)
        local pos = not Objective.pos and targetPos() or nil

        if not Rescue.active and pos and (pos - root.Position).Magnitude <= ATTACK_RANGE then

            if os.clock() - lastTime >= TIME_EVERY then
                -- element Time : 2 puis R (Time Dilation), puis retour sur la faux
                lastTime = os.clock()
                print("[TIME] 2 + R (Time Dilation)")
                if equip(2) then
                    pressKey(Enum.KeyCode.R, TAP_TIME)
                    task.wait(0.5)
                end
                equip(1)
            elseif equip(1) then
                -- une attaque prete ? sinon clic gauche (attaque de base)
                local cast = false
                for _, move in ipairs(MOVES) do
                    if os.clock() >= (readyAt[move.key] or 0)
                        and not (move.key == Enum.KeyCode.V and dodgeGoal()) then
                        if move.aim then aimAt(targetPos()) end
                        if castAbility(move.key) then
                            readyAt[move.key] = os.clock() + move.cd * cdFactor() + CD_MARGIN
                        else
                            readyAt[move.key] = os.clock() + RETRY_DELAY
                        end
                        cast = true
                        break
                    end
                end
                if not cast then
                    clickCenter()
                end
            end

        end
    end
end

end)

task.wait(1)

-- ==========================================================
-- SCRIPT 2 - DETECTION MORT + RELANCE DE LA BOUCLE
-- ==========================================================
task.spawn(function()

local function onCharacterDied()

    print("[KILL] Personnage mort - attente du respawn...")

    player.CharacterAdded:Wait()

    task.wait(1)

    print(" Personnage respawne.")

end

local function setupDeathDetection(character)

    local humanoid =
        character:FindFirstChildOfClass("Humanoid")

    if humanoid then

        humanoid.Died:Connect(
            onCharacterDied
        )

    end

end

player.CharacterAdded:Connect(function(character)

    setupDeathDetection(character)

end)

if player.Character then

    setupDeathDetection(
        player.Character
    )

end


end)

task.wait(1)

-- ==========================================================
-- SCRIPT 3 - AUTO RETRY / PROCEED
-- ==========================================================
task.spawn(function()

local retryClicked = false

while true do

    local playerGui =
        player:FindFirstChild("PlayerGui")

    if playerGui then

        pcall(function()

            local dungeonComplete =
                playerGui:FindFirstChild(
                    "DungeonComplete"
                )

            local retryBtn =
                dungeonComplete
                and dungeonComplete:FindFirstChild("Main")
                and dungeonComplete.Main:FindFirstChild(
                    "EndGameButtons"
                )
                and dungeonComplete.Main.EndGameButtons:FindFirstChild(
                    "RetryBtn"
                )

            if retryBtn and not retryClicked then

                retryClicked = true

                print(
                    "... RetryBtn detecte - attente 1 seconde..."
                )

                task.wait(1)

                print(
                    "[OK] Clic sur RetryBtn !"
                )

                clickButton(retryBtn)

                task.wait(1)

                pcall(function()

                    ReplicatedStorage
                        :WaitForChild("ReplicatedStorage")
                        :WaitForChild("Packages")
                        :WaitForChild("Knit")
                        :WaitForChild("Services")
                        :WaitForChild("DungeonService")
                        :WaitForChild("RF")
                        :WaitForChild("StartDungeon")
                        :InvokeServer()

                end)

                task.wait(1)

                retryClicked = false

            end

            local prompts =
                playerGui:FindFirstChild(
                    "Prompts"
                )

            local proceedBtn =
                prompts
                and prompts:FindFirstChild(
                    "PromptFrame"
                )
                and prompts.PromptFrame:FindFirstChild(
                    "Buttons"
                )
                and prompts.PromptFrame.Buttons:FindFirstChild(
                    "Proceed"
                )

            if proceedBtn then

                clickButton(proceedBtn)

            end

        end)

    end

    task.wait(0.5)

end


end)

task.wait(1)

-- ==========================================================
-- SCRIPT 4 - START DONJON
-- ==========================================================
task.spawn(function()

task.wait(5)

pcall(function()

    ReplicatedStorage
        :WaitForChild("ReplicatedStorage")
        :WaitForChild("Packages")
        :WaitForChild("Knit")
        :WaitForChild("Services")
        :WaitForChild("DungeonService")
        :WaitForChild("RF")
        :WaitForChild("StartDungeon")
        :InvokeServer()

end)


end)

task.wait(1)

-- ==========================================================
-- SCRIPT 6 - FARM MOBS
-- ==========================================================
task.spawn(function()

local character =
    player.Character
    or player.CharacterAdded:Wait()

local humanoid =
    character:WaitForChild(
        "Humanoid"
    )

local rootPart =
    character:WaitForChild(
        "HumanoidRootPart"
    )

local mobToFollow = nil

local TARGET_SPEED = 80         -- vitesse de marche
local FLY_SPEED = 100           -- vitesse en vol

local flyVelocity = nil

local SWITCH_DISTANCE_THRESHOLD = 5

local mainLoopConnection

RunService.RenderStepped:Connect(
    function()

        if humanoid
            and humanoid.WalkSpeed
                ~= TARGET_SPEED then

            humanoid.WalkSpeed =
                TARGET_SPEED

        end

    end
)

RunService.Stepped:Connect(
    function()

        if character then

            for _, part in pairs(
                character:GetDescendants()
            ) do

                if part:IsA("BasePart") then

                    part.CanCollide = false

                end

            end

        end

    end
)

local function getClosestMob()

    local mobsFolder =
        workspace:FindFirstChild(
            "Mobs"
        )

    if not mobsFolder then
        return nil
    end

    local closestMob = nil
    local closestDistance =
        math.huge

    for _, mob in pairs(
        mobsFolder:GetChildren()
    ) do

        local hum =
            mob:FindFirstChild(
                "Humanoid"
            )

        local hrp =
            mob:FindFirstChild(
                "HumanoidRootPart"
            )

        if hum
            and hrp
            and hum.Health > 0 then

            local dist =
                (
                    rootPart.Position
                    - hrp.Position
                ).Magnitude

            if dist <
                closestDistance then

                closestDistance = dist
                closestMob = mob

            end

        end

    end

    return closestMob

end

local function moveTowardsMob()

    -- l'esquive passe avant tout, puis la cle ou la porte, puis les mobs
    local goal = dodgeGoal() or Objective.pos

    if not goal then

        if not mobToFollow
            or not mobToFollow.Parent
            or not mobToFollow:FindFirstChild(
                "HumanoidRootPart"
            )
            or mobToFollow.Humanoid.Health <= 0 then

            mobToFollow = nil

            humanoid:Move(
                Vector3.zero
            )

            return

        end

        goal =
            mobToFollow
                .HumanoidRootPart
                .Position

    end

    local direction =
        goal
        - rootPart.Position

    if direction.Magnitude < 2 then

        humanoid:Move(
            Vector3.zero
        )

        return

    end

    humanoid:Move(
        direction.Unit,
        false
    )

end

local function updateFly()

    local goal = dodgeGoal() or Objective.pos

    if not goal then

        if not mobToFollow
            or not mobToFollow:FindFirstChild(
                "HumanoidRootPart"
            ) then

            return

        end

        goal =
            mobToFollow
                .HumanoidRootPart
                .Position

    end

    local directionToMob =
        goal
        - rootPart.Position

    local distanceToMob =
        directionToMob.Magnitude

    local heightDifference =
        goal.Y
        - rootPart.Position.Y

    if distanceToMob <= 1 then

        if flyVelocity then

            flyVelocity:Destroy()
            flyVelocity = nil

        end

        rootPart.Velocity =
            Vector3.zero

        return

    end

    local rayOrigin =
        rootPart.Position

    local rayDirection =
        Vector3.new(
            0,
            -100,
            0
        )

    local rayParams =
        RaycastParams.new()

    rayParams.FilterDescendantsInstances =
        {character}

    rayParams.FilterType =
        Enum.RaycastFilterType.Blacklist

    local rayResult =
        workspace:Raycast(
            rayOrigin,
            rayDirection,
            rayParams
        )

    if not rayResult
        or heightDifference > 50 then

        if not flyVelocity then

            flyVelocity =
                Instance.new(
                    "BodyVelocity"
                )

            flyVelocity.MaxForce =
                Vector3.new(
                    1e5,
                    1e5,
                    1e5
                )

            flyVelocity.P =
                10000

            flyVelocity.Parent =
                rootPart

        end

        flyVelocity.Velocity =
            directionToMob.Unit
            * FLY_SPEED

    else

        if flyVelocity then

            flyVelocity:Destroy()
            flyVelocity = nil

        end

    end

end

local function startFarming()

    if mainLoopConnection then

        mainLoopConnection:Disconnect()

    end

    mainLoopConnection =
        RunService.RenderStepped:Connect(
            function()

                -- secours en l'air : on ne deplace pas le perso
                if Rescue.active then

                    if flyVelocity then

                        flyVelocity:Destroy()
                        flyVelocity = nil

                    end

                    return

                end

                local closestMob =
                    not Objective.pos
                    and getClosestMob()
                    or nil

                if Objective.pos then

                    mobToFollow = nil

                elseif closestMob then

                    if not mobToFollow
                        or not mobToFollow.Parent
                        or mobToFollow.Humanoid.Health <= 0 then

                        mobToFollow =
                            closestMob

                    else

                        local currentDist =
                            (
                                rootPart.Position
                                - mobToFollow
                                    .HumanoidRootPart
                                    .Position
                            ).Magnitude

                        local newDist =
                            (
                                rootPart.Position
                                - closestMob
                                    .HumanoidRootPart
                                    .Position
                            ).Magnitude

                        if newDist
                            + SWITCH_DISTANCE_THRESHOLD
                            < currentDist then

                            mobToFollow =
                                closestMob

                        end

                    end

                else

                    mobToFollow = nil

                end

                Combat.target = mobToFollow

                moveTowardsMob()
                updateFly()

            end
        )

end

startFarming()

player.CharacterAdded:Connect(
    function(char)

        character = char

        humanoid =
            character:WaitForChild(
                "Humanoid"
            )

        rootPart =
            character:WaitForChild(
                "HumanoidRootPart"
            )

        startFarming()

    end
)

end)

task.wait(1)

-- ==========================================================
-- SCRIPT 7 - CLE ET PORTE DU CHATEAU
-- ==========================================================
-- La cle (Rooms.X.Key) change de place au DungeonStarted : on lit sa
-- position en direct. workspace.CastleKeyFound vaut nil avant le debut,
-- false tant que la cle est au sol, true quand elle est prise. La porte
-- (Rooms.X.KeyHole) est ouverte quand workspace.CurrentFloor augmente.
task.spawn(function()

local E_RANGE = 8           -- portee des prompts : 10 studs
local E_DELAY = 0.4
local DOOR_GIVE_UP = 45     -- secondes a appuyer sur la porte sans effet

-- telephone (Delta) : sans clavier, le E simule ne declenche pas toujours
-- le prompt -> fireproximityprompt des le premier essai
local UserInputService = game:GetService("UserInputService")
local MOBILE = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local FIRE_AFTER = MOBILE and 1 or 3

local function pressE()
    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    task.wait(0.05)
    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
end

local function getRooms()
    local map = workspace:FindFirstChild("Map")
    local hd = map and map:FindFirstChild("HalloweenDungeon")
    local inner = hd and hd:FindFirstChild("Map")
    return inner and inner:FindFirstChild("Rooms")
end

-- premier objet `name` des salles qui a un prompt actif
local function findInRooms(name)
    local rooms = getRooms()
    if not rooms then return nil end
    for _, room in ipairs(rooms:GetChildren()) do
        local obj = room:FindFirstChild(name)
        if obj then
            local prompt = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt and prompt.Enabled then
                return obj, prompt
            end
        end
    end
    return nil
end

local function partOf(obj)
    if obj:IsA("BasePart") then return obj end
    return obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart", true)
end

-- Il y a DEUX Rooms.1.Key, meme nom, meme prompt actif :
--  * un leurre, la des le chargement, toujours au meme endroit, jamais pris ;
--  * la vraie cle, ajoutee au DungeonStarted sur un des points KeySpawns.
-- On ecarte les cles presentes avant le debut et celle a la place du leurre.
local DECOY_POS = Vector3.new(3599.4, 62.1, 197.9)
local DECOY_RADIUS = 6
local decoys = setmetatable({}, { __mode = "k" })

local function allKeys()
    local list = {}
    local rooms = getRooms()
    if not rooms then return list end
    for _, room in ipairs(rooms:GetChildren()) do
        for _, obj in ipairs(room:GetChildren()) do
            if obj.Name == "Key" then
                local prompt = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
                local part = partOf(obj)
                if prompt and prompt.Enabled and part then
                    table.insert(list, { obj = obj, part = part, prompt = prompt })
                end
            end
        end
    end
    return list
end

-- lance avant le debut du donjon : tout ce qui s'appelle Key est un leurre
if workspace:GetAttribute("CastleKeyFound") == nil then
    for _, k in ipairs(allKeys()) do
        decoys[k.obj] = true
    end
end

-- la vraie cle la plus proche, sinon nil
local function findRealKey()
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local best, bestDist = nil, math.huge
    for _, k in ipairs(allKeys()) do
        local pos = k.part.Position
        if not decoys[k.obj] and (pos - DECOY_POS).Magnitude > DECOY_RADIUS then
            local d = root and (pos - root.Position).Magnitude or 0
            if d < bestDist then
                best, bestDist = k, d
            end
        end
    end
    return best
end

local function floorNow()
    return workspace:GetAttribute("CurrentFloor") or 0
end

-- etage au moment ou la cle a ete prise : la porte est ouverte quand
-- CurrentFloor depasse cette valeur. nil = pas de porte a ouvrir.
local doorFloor = nil
local doorSince = nil

-- lance en cours de partie avec la cle deja prise mais porte fermee
if workspace:GetAttribute("CastleKeyFound") == true and floorNow() == 0 then
    doorFloor = 0
end

workspace:GetAttributeChangedSignal("CastleKeyFound"):Connect(function()
    if workspace:GetAttribute("CastleKeyFound") == true then
        doorFloor = floorNow()
        print("[CLE] cle prise -> direction la porte")
    else
        doorFloor = nil
    end
    doorSince = nil
end)

-- etat a l'ecran
local statusGui = Instance.new("ScreenGui")
statusGui.Name = "HalloweenFarm"
statusGui.ResetOnSpawn = false
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(0, 560, 0, 20)
statusLabel.Position = UDim2.new(0.5, -280, 0, 4)
statusLabel.BackgroundColor3 = Color3.fromRGB(28, 14, 6)
statusLabel.BackgroundTransparency = 0.3
statusLabel.TextColor3 = Color3.fromRGB(255, 170, 60)
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextSize = 11
statusLabel.Text = "HALLOWEEN : demarrage..."
statusLabel.Parent = statusGui
pcall(function() statusGui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not statusGui.Parent then statusGui.Parent = player:WaitForChild("PlayerGui") end

local lastName = nil
local tries = 0

while true do

    local name, part, prompt = nil, nil, nil
    local keyFound = workspace:GetAttribute("CastleKeyFound")

    if keyFound == false then
        local key = findRealKey()
        if key then
            name, part, prompt = "cle", key.part, key.prompt
        end
    elseif keyFound == true and doorFloor ~= nil then
        if floorNow() > doorFloor
            or (doorSince and os.clock() - doorSince > DOOR_GIVE_UP) then
            print("[CLE] porte ouverte -> farm des mobs")
            doorFloor = nil
            doorSince = nil
        else
            local hole, p = findInRooms("KeyHole")
            if hole then
                name, part, prompt = "porte", partOf(hole), p
            end
        end
    end

    Objective.name = name
    Objective.pos = part and part.Position or nil

    if name ~= lastName then
        tries = 0
        lastName = name
        if name then print("[CLE] objectif : " .. name) end
    end

    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local dist = (root and Objective.pos) and (Objective.pos - root.Position).Magnitude or nil

    if name and dist and dist <= E_RANGE then
        if name == "porte" and not doorSince then
            doorSince = os.clock()
        end
        tries = tries + 1
        pressE()
        -- secours si le E clavier ne declenche pas le prompt
        if tries >= FIRE_AFTER and prompt and typeof(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, prompt)
        end
    end

    local text
    if name then
        text = string.format("HALLOWEEN : %s a %s studs", name, dist and tostring(math.floor(dist)) or "?")
    elseif keyFound == false then
        text = "HALLOWEEN : vraie cle pas encore chargee"
    elseif keyFound == nil then
        text = "HALLOWEEN : attente du debut du donjon"
    else
        text = "HALLOWEEN : farm des mobs"
    end
    if dodgeGoal() then text = "HALLOWEEN : ESQUIVE " .. tostring(Dodge.name) end
    if Rescue.active then text = "HALLOWEEN : SECOURS en l'air (soin Time)" end
    statusLabel.Text = string.format("%s | PV %d %% | potions %d%s", text,
        math.floor(Life.ratio * 100 + 0.5), player:GetAttribute("VampyricPotions") or 0,
        Rescue.info ~= "" and (" | " .. Rescue.info) or "")

    task.wait(E_DELAY)

end

end)


game:GetService("Players").LocalPlayer.AncestryChanged:Connect(function(_, parent)
    if not parent then
        _G.FarmHalloweenInstance = nil
    end
end)
