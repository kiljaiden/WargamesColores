--[[ Letra.lua - pieza común de los addons de la Comunidad Wargames (WoW 3.3.5a)
     Fuente, tamaño de letra, textura de las barras y escala de ventana para todo un addon, sin tocar cómo los crea.

     Recorre las ventanas que el addon registra y aplica la fuente y el tamaño elegidos a cada texto (FontString,
     EditBox, ScrollingMessageFrame). Recuerda la letra original de cada texto para poder volver atrás, y si el addon
     cambia la letra de un texto por su cuenta, la toma como nueva original. Las ventanas se revisan al abrirse y,
     mientras están abiertas y hay algo personalizado, una vez por segundo (para los textos nuevos). Con los valores
     de serie no hace nada.

     Uso:
       local L = ns.Letra
       L:Init(function() return MiAddonDB.letra end)          -- tabla { font = "", letra = 1, escala = 1, barra = "" }
       L:Add("MiVentana")                  -- ventana por nombre global, o el frame; { escala = true } añade la escala
       L:Add(function() return algo.frame end, { escala = true })
       L.FontList() -> { { "", "La del addon" }, { ruta, nombre }, ... }   (las del juego + SharedMedia)
       L:Set("font" | "letra" | "escala" | "barra", valor)   -- cambia y aplica
       L.escalaPropia = { leer = f, poner = f }             -- si el addon ya guarda la escala de su ventana en otro sitio
       L:Barra(textura)                    -- barra hecha con una textura suelta (las StatusBar se encuentran solas)
       L:Controls(parent, x, y, colores)                      -- controles listos si el addon no tiene los suyos

     Al hacer Init, el addon se apunta en WargamesEstilo.addons[su nombre] = { claves(), leer(), poner(cambios) }:
     por ahí JaidenUI+ administra el estilo de todos. Los ajustes se guardan siempre en la base de cada addon.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local ADDON, ns = ...
local L = { roots = {}, opts = {} }
ns.Letra = L

local GAME_FONTS = {
	{ "Fonts\\FRIZQT__.TTF", "Friz Quadrata" }, { "Fonts\\ARIALN.TTF", "Arial Narrow" },
	{ "Fonts\\skurri.ttf", "Skurri" }, { "Fonts\\MORPHEUS.ttf", "Morpheus" },
}

local function DB()
	local d = L.getdb and L.getdb()
	if type(d) ~= "table" then return nil end
	if d.font == nil then d.font = "" end
	if d.letra == nil then d.letra = 1 end
	if d.escala == nil then d.escala = 1 end
	if d.barra == nil then d.barra = "" end
	return d
end
L.DB = DB

function L:Init(getdb) self.getdb = getdb; self:Registrar() end

--- Se apunta en el registro común. Si el addon ya se apuntó con su propia entrada, manda la suya.
function L:Registrar()
	local E = _G.WargamesEstilo or {}; _G.WargamesEstilo = E; E.addons = E.addons or {}
	if type(ADDON) ~= "string" or E.addons[ADDON] then return end
	E.addons[ADDON] = {
		claves = function()
			local esc = L.escalaPropia; for _, o in ipairs(L.opts) do esc = esc or o.escala end
			return { font = true, letra = true, escala = esc and true or nil, barra = L.hayBarras and true or nil }
		end,
		leer = function() local d = DB(); return d and { font = d.font, letra = d.letra, escala = L.escalaPropia and L.escalaPropia.leer() or d.escala, barra = d.barra } or nil end,
		poner = function(t)
			local d = DB(); if not d then return end
			for _, k in ipairs({ "font", "letra", "escala", "barra" }) do if t[k] ~= nil then d[k] = t[k] end end
			if t.escala and L.escalaPropia then d.escala = 1; pcall(L.escalaPropia.poner, t.escala) end
			L:Apply(false)
			if L.onChange then for k, v in pairs(t) do pcall(L.onChange, k, v) end end
		end,
	}
end

--- Fuentes que se pueden elegir. withDefault: primera entrada «La del addon» ("").
function L.FontList(noDefault)
	local list, seen = {}, {}
	if not noDefault then list[1] = { "", "La del addon" } end
	for _, f in ipairs(GAME_FONTS) do list[#list + 1] = f; seen[f[1]:lower()] = true end
	local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
	if LSM then
		for _, n in ipairs(LSM:List("font") or {}) do
			local p = LSM:Fetch("font", n)
			if p and not seen[p:lower()] then seen[p:lower()] = true; list[#list + 1] = { p, n } end
		end
	end
	return list
end
function L.FontName(path)
	if not path or path == "" then return "La del addon" end
	for _, f in ipairs(L.FontList(true)) do if f[1] == path then return f[2] end end
	return (path:match("([^\\/]+)%.[tT][tT][fF]$")) or path
end

--- Texturas de barra que se pueden elegir (SharedMedia). La primera, «La del addon» ("").
function L.BarList()
	local list = { { "", "La del addon" } }
	local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
	for _, n in ipairs(LSM and LSM:List("statusbar") or {}) do local p = LSM:Fetch("statusbar", n); if p then list[#list + 1] = { p, n } end end
	return list
end
function L.BarName(path)
	for _, f in ipairs(L.BarList()) do if f[1] == (path or "") then return f[2] end end
	return path:match("([^\\/]+)$") or path
end

local function Custom(d) return d and ((d.font or "") ~= "" or (d.barra or "") ~= "" or math.abs((d.letra or 1) - 1) > 0.001) end

-------------------------------------------------------------------------------
-- Textos
-------------------------------------------------------------------------------
local orig = setmetatable({}, { __mode = "k" })   -- texto -> { face, size, flags, sf, ss }

local function Touch(fs, d)
	if fs.letraPropia then return end   -- el addon ya le pone la letra y el tamaño de Letra
	local face, size, flags = fs:GetFont()
	if not face or not size then return end
	local o = orig[fs]
	if not o then
		if not Custom(d) then return end            -- nada que cambiar: ni se apunta
		o = { face = face, size = size, flags = flags }
		orig[fs] = o
	elseif face ~= o.sf or math.abs(size - (o.ss or 0)) > 0.05 or flags ~= o.sfl then
		o.face, o.size, o.flags = face, size, flags  -- el addon la cambió por su cuenta: nueva original
	end
	local nf = (d.font ~= "" and d.font) or o.face
	local nsz = math.max(6, o.size * (d.letra or 1))
	if nf ~= face or math.abs(nsz - size) > 0.05 then
		fs:SetFont(nf, nsz, o.flags or "")
		if not fs:GetFont() then fs:SetFont(o.face, nsz, o.flags or "") end   -- fuente que no existe
	end
	o.sf, o.ss, o.sfl = fs:GetFont()
end

-------------------------------------------------------------------------------
-- Barras
-------------------------------------------------------------------------------
local origBar = setmetatable({}, { __mode = "k" })   -- StatusBar o textura -> { path, sp }
local sueltas = setmetatable({}, { __mode = "k" })   -- texturas que hacen de barra
local function TouchBar(b, d, suelta)
	if b.barraPropia then return end
	local t = suelta and b or b:GetStatusBarTexture()
	local p = t and t.GetTexture and t:GetTexture()
	if type(p) ~= "string" or p:find("^Solid") or p:find("^Portrait") then return end
	local o, quiero = origBar[b], d.barra or ""
	if not o then
		if quiero == "" then return end
		o = { path = p }; origBar[b] = o
	elseif p ~= o.sp then o.path = p end               -- el addon la cambió por su cuenta: nueva original
	local pon = quiero ~= "" and quiero or o.path
	if p == o.sp and o.pon == pon then return end
	if suelta then
		local r, g, bl, a = t:GetVertexColor(); t:SetTexture(pon); if r then t:SetVertexColor(r, g, bl, a) end
	else
		local r, g, bl, a = b:GetStatusBarColor(); b:SetStatusBarTexture(pon); if r then b:SetStatusBarColor(r, g, bl, a) end
		t = b:GetStatusBarTexture()
	end
	o.pon, o.sp = pon, t and t:GetTexture()
end
--- Una textura suelta que hace de barra (se estira con SetWidth). Devuelve la misma textura.
function L:Barra(t)
	sueltas[t] = true; self.hayBarras = true
	local d = DB(); if d then TouchBar(t, d, true) end
	return t
end

local TEXTUAL = { EditBox = true, ScrollingMessageFrame = true, MessageFrame = true }
local function Walk(f, d, depth)
	if depth > 40 then return end
	local kind = f:GetObjectType()
	if TEXTUAL[kind] and f.GetFont then Touch(f, d) end
	if kind == "StatusBar" then if not f.barraPropia then L.hayBarras = true end TouchBar(f, d) end
	if f.GetRegions then
		local n = select("#", f:GetRegions())
		if n > 0 then
			local r = { f:GetRegions() }
			for i = 1, n do local x = r[i]; if x and x:GetObjectType() == "FontString" then Touch(x, d) end end
		end
	end
	if f.GetChildren then
		local n = select("#", f:GetChildren())
		if n > 0 then
			local c = { f:GetChildren() }
			for i = 1, n do Walk(c[i], d, depth + 1) end
		end
	end
end

-------------------------------------------------------------------------------
-- Ventanas
-------------------------------------------------------------------------------
local function Resolve(r)
	local f = r
	if type(r) == "string" then f = _G[r] elseif type(r) == "function" then local ok, v = pcall(r); f = ok and v or nil end
	-- solo marcos: puede haber una tabla global con el mismo nombre que una ventana aún sin crear
	if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

local pending
local function Hook(i, f)
	local o = L.opts[i]
	if o.hooked == f then return end
	o.hooked = f
	if f.HookScript then f:HookScript("OnShow", function() pending = 0.05 end) end
	if o.escala then
		local d = DB()
		if d then f:SetScale((o.base or 1) * d.escala) end
	end
end

--- Registra una ventana (nombre global, frame o función que la devuelve).
function L:Add(root, opts)
	self.roots[#self.roots + 1] = root
	self.opts[#self.roots] = opts or {}
	local f = Resolve(root)
	if f then Hook(#self.roots, f) end
end

--- Aplica a todas las ventanas (onlyShown: solo las abiertas).
function L:Apply(onlyShown)
	local d = DB()
	if not d then return end
	for i, r in ipairs(self.roots) do
		local f = Resolve(r)
		if f then
			Hook(i, f)
			if self.opts[i].escala and not onlyShown then f:SetScale((self.opts[i].base or 1) * d.escala) end
			if not onlyShown or f:IsShown() then Walk(f, d, 0) end
		end
	end
	for t in pairs(sueltas) do TouchBar(t, d, true) end
end

function L:Set(key, value)
	local d = DB()
	if not d then return end
	d[key] = value
	self:Apply(false)
	if self.onChange then pcall(self.onChange, key, value) end
end

local clock = CreateFrame("Frame")
local acc = 0
clock:SetScript("OnUpdate", function(_, el)
	if pending then
		pending = pending - el
		if pending <= 0 then pending = nil; L:Apply(true) end
		return
	end
	acc = acc + el
	if acc < 1 then return end
	acc = 0
	-- ventanas creadas después: se enganchan (y toman su escala) aunque no haya letra personalizada
	for i, r in ipairs(L.roots) do
		if not L.opts[i].hooked then local f = Resolve(r); if f then Hook(i, f); pending = pending or 0.05 end end
	end
	if Custom(DB()) then L:Apply(true) end
end)
clock:RegisterEvent("PLAYER_LOGIN")
clock:SetScript("OnEvent", function() pending = 1 end)

-------------------------------------------------------------------------------
-- Controles listos (para los addons sin piezas propias de opciones)
--   colores = { texto = {r,g,b}, tenue = {r,g,b}, acento = {r,g,b}, fondo = {r,g,b} }
-------------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function Box(f, c, a) local t = f:CreateTexture(nil, "BACKGROUND"); t:SetTexture(WHITE); t:SetAllPoints(); t:SetVertexColor(c[1], c[2], c[3], a or 1); return t end
local function Label(p, txt, c, size)
	local s = p:CreateFontString(nil, "OVERLAY"); s:SetFont("Fonts\\FRIZQT__.TTF", size or 11, ""); s:SetTextColor(c[1], c[2], c[3]); s:SetText(txt); return s
end

local function Stepper(p, w, c, get, set, fmt, min, max, step)
	local f = CreateFrame("Frame", nil, p); f:SetSize(w, 22)
	Box(f, c.fondo, 0.9)
	local v = Label(f, "", c.texto); v:SetPoint("CENTER")
	local function Paint() v:SetText(fmt(get())) end
	local function Btn(txt, side, delta)
		local b = CreateFrame("Button", nil, f); b:SetSize(22, 22); b:SetPoint(side)
		local t = Label(b, txt, c.acento, 13); t:SetPoint("CENTER")
		b:SetScript("OnClick", function()
			local x = get()
			if type(delta) == "number" then x = math.max(min, math.min(max, math.floor((x + delta) / step + 0.5) * step)) else x = delta(x) end
			set(x); Paint()
		end)
		b:SetScript("OnEnter", function() t:SetTextColor(1, 1, 1) end)
		b:SetScript("OnLeave", function() t:SetTextColor(c.acento[1], c.acento[2], c.acento[3]) end)
		return b
	end
	f.minus = Btn("<", "LEFT", step and -step or nil)
	f.plus = Btn(">", "RIGHT", step)
	f.Paint = Paint
	Paint()
	return f
end

--- Crea «Fuente», «Tamaño de letra» y (si escala) «Escala de la ventana». Devuelve el alto usado.
function L:Controls(parent, x, y, c, conEscala, ancho)
	c = c or {}
	c.texto = c.texto or { 0.92, 0.92, 0.92 }; c.tenue = c.tenue or { 0.6, 0.6, 0.6 }
	c.acento = c.acento or { 1, 0.82, 0 }; c.fondo = c.fondo or { 0.06, 0.06, 0.07 }
	ancho = ancho or 200
	local yy = y
	local t1 = Label(parent, "Fuente", c.tenue, 10); t1:SetPoint("TOPLEFT", x, yy)
	local fonts = function() return L.FontList() end
	local s1 = Stepper(parent, ancho, c, function() return (DB() or {}).font or "" end, function(v) L:Set("font", v) end, L.FontName)
	local function Cycle(dir, lista) return function(cur)
		local list = (lista or fonts)(); local idx = 1
		for i, f in ipairs(list) do if f[1] == cur then idx = i end end
		idx = (idx - 1 + dir) % #list + 1
		return list[idx][1]
	end end
	s1.minus:SetScript("OnClick", function() L:Set("font", Cycle(-1)((DB() or {}).font or "")); s1.Paint() end)
	s1.plus:SetScript("OnClick", function() L:Set("font", Cycle(1)((DB() or {}).font or "")); s1.Paint() end)
	s1:SetPoint("TOPLEFT", x, yy - 14)
	yy = yy - 46
	local t2 = Label(parent, "Tamaño de letra", c.tenue, 10); t2:SetPoint("TOPLEFT", x, yy)
	local s2 = Stepper(parent, ancho, c, function() return (DB() or {}).letra or 1 end, function(v) L:Set("letra", v) end,
		function(v) return ("%d%%"):format(v * 100 + 0.5) end, 0.8, 1.6, 0.05)
	s2:SetPoint("TOPLEFT", x, yy - 14)
	yy = yy - 46
	if L.hayBarras then
		local t4 = Label(parent, "Barras", c.tenue, 10); t4:SetPoint("TOPLEFT", x, yy)
		local s4 = Stepper(parent, ancho, c, function() return (DB() or {}).barra or "" end, function(v) L:Set("barra", v) end, L.BarName)
		s4.minus:SetScript("OnClick", function() L:Set("barra", Cycle(-1, L.BarList)((DB() or {}).barra or "")); s4.Paint() end)
		s4.plus:SetScript("OnClick", function() L:Set("barra", Cycle(1, L.BarList)((DB() or {}).barra or "")); s4.Paint() end)
		s4:SetPoint("TOPLEFT", x, yy - 14)
		yy = yy - 46
	end
	if conEscala then
		local t3 = Label(parent, "Escala de la ventana", c.tenue, 10); t3:SetPoint("TOPLEFT", x, yy)
		local s3 = Stepper(parent, ancho, c, function() return (DB() or {}).escala or 1 end, function(v) L:Set("escala", v) end,
			function(v) return ("%d%%"):format(v * 100 + 0.5) end, 0.6, 1.6, 0.05)
		s3:SetPoint("TOPLEFT", x, yy - 14)
		yy = yy - 46
	end
	local n = Label(parent, "Con letras grandes, /reload recoloca mejor las ventanas.", c.tenue, 9); n:SetPoint("TOPLEFT", x, yy)
	return y - yy + 14
end

-------------------------------------------------------------------------------
-- Ventanita de letra (para addons sin página de ajustes): L:Popup(anclaje, colores, conEscala, titulo)
-- L:Button(padre, colores, conEscala) crea el botón «Aa» que la abre.
-------------------------------------------------------------------------------
function L:Popup(anchor, c, conEscala, titulo)
	c = c or {}
	local acento = c.acento or { 1, 0.82, 0 }
	local p = self.pop
	if not p then
		p = CreateFrame("Frame", nil, UIParent)
		p:SetFrameStrata("DIALOG"); p:SetToplevel(true); p:SetClampedToScreen(true)
		p:EnableMouse(true); p:SetMovable(true); p:RegisterForDrag("LeftButton")
		p:SetScript("OnDragStart", p.StartMoving); p:SetScript("OnDragStop", p.StopMovingOrSizing)
		Box(p, c.panel or { 0.03, 0.03, 0.04 }, 0.96)
		local function Edge(a, b, w, h)
			local t = p:CreateTexture(nil, "BORDER"); t:SetTexture(WHITE); t:SetVertexColor(acento[1], acento[2], acento[3], 0.7)
			t:SetPoint(a); t:SetPoint(b); if w then t:SetWidth(w) else t:SetHeight(h) end
		end
		Edge("TOPLEFT", "TOPRIGHT", nil, 1); Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
		Edge("TOPLEFT", "BOTTOMLEFT", 1); Edge("TOPRIGHT", "BOTTOMRIGHT", 1)
		local t = Label(p, titulo or "Letra y tamaño", acento, 12); t:SetPoint("TOPLEFT", 12, -10)
		local x = CreateFrame("Button", nil, p); x:SetSize(20, 20); x:SetPoint("TOPRIGHT", -4, -4)
		local xt = Label(x, "x", c.tenue or { 0.6, 0.6, 0.6 }, 13); xt:SetPoint("CENTER")
		x:SetScript("OnClick", function() p:Hide() end)
		local h = self:Controls(p, 12, -34, c, conEscala, 216)
		p:SetSize(240, 34 + h + 12)
		tinsert(UISpecialFrames, (function() local n = "WargamesLetra" .. tostring(p):sub(-6); _G[n] = p; return n end)())
		p:Hide()
		self.pop = p
	end
	if p:IsShown() then p:Hide() return end
	p:ClearAllPoints()
	if anchor then p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) else p:SetPoint("CENTER") end
	p:Show()
end

function L:Button(parent, c, conEscala, titulo)
	c = c or {}
	local b = CreateFrame("Button", nil, parent); b:SetSize(26, 22)
	Box(b, c.fondo or { 0.06, 0.06, 0.07 }, 0.9)
	local t = Label(b, "Aa", c.acento or { 1, 0.82, 0 }, 12); t:SetPoint("CENTER")
	b:SetScript("OnClick", function() L:Popup(b, c, conEscala, titulo) end)
	b:SetScript("OnEnter", function()
		t:SetTextColor(1, 1, 1)
		GameTooltip:SetOwner(b, "ANCHOR_BOTTOM"); GameTooltip:AddLine(titulo or "Letra y tamaño")
		GameTooltip:AddLine("Fuente, tamaño de letra" .. (L.hayBarras and ", barras" or "") .. (conEscala and " y escala de la ventana." or "."), 1, 1, 1, true); GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() local a = c.acento or { 1, 0.82, 0 }; t:SetTextColor(a[1], a[2], a[3]); GameTooltip:Hide() end)
	return b
end
