--[[ Wargames Colores - selector de color ampliado (WoW 3.3.5 a 8.3.7, un solo código)
     Se monta sobre el selector de color del juego (ColorPickerFrame), así que vale para cualquier addon que lo use
     (WeakAuras, ElvUI, opciones de Ace...). El selector del juego queda fuera de la pantalla y en su lugar se ve
     esta ventana: barras RGBA y HSB con casillas, hexadecimal, color original y nuevo, copiar y pegar, 20 favoritos,
     20 recientes y muestras (clases, facciones, calidad, recursos, arcoíris y grises).
     Idea tomada de Color Picker Advanced (Feyawen-Llane); código y diseño propios.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local ADDON, ns = ...
local Letra = ns.Letra

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = "Fonts\\FRIZQT__.TTF"
local NFAV, NREC = 20, 20

-- Colores de la ventana (estilo Wargames: negro azulado con acento dorado)
local C = {
	panel = { 0.04, 0.045, 0.06 }, caja = { 0.08, 0.085, 0.11 }, borde = { 0.85, 0.66, 0.22 },
	texto = { 0.92, 0.92, 0.92 }, tenue = { 0.58, 0.6, 0.65 }, acento = { 1, 0.78, 0.25 }, fondo = { 0.07, 0.075, 0.1 },
}

-------------------------------------------------------------------------------
-- Datos guardados
-------------------------------------------------------------------------------
local DB
local DEFAULTS = {
	secciones = { hsb = true, fav = true, rec = true, mue = true },
	ayudas = true,
	favoritos = {}, recientes = {},
	portapapeles = nil,
	pos = nil,
	letra = { font = "", letra = 1, escala = 1 },
}
local function Defaults(dst, src)
	for k, v in pairs(src) do
		if dst[k] == nil then
			if type(v) == "table" then dst[k] = {}; Defaults(dst[k], v) else dst[k] = v end
		elseif type(v) == "table" and type(dst[k]) == "table" then
			Defaults(dst[k], v)
		end
	end
end

-------------------------------------------------------------------------------
-- Utilidades de color
-------------------------------------------------------------------------------
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local function Clamp(v) if v ~= v then return 0 end return max(0, min(1, v)) end   -- v ~= v: NaN
local function Byte(v) return floor(Clamp(v) * 255 + 0.5) end

local function RGBtoHSV(r, g, b)
	local mx, mn = max(r, g, b), min(r, g, b)
	local d = mx - mn
	local h = 0
	if d > 0 then
		if mx == r then h = ((g - b) / d) % 6
		elseif mx == g then h = (b - r) / d + 2
		else h = (r - g) / d + 4 end
		h = h / 6
	end
	return h, (mx > 0) and d / mx or 0, mx
end

local function HSVtoRGB(h, s, v)
	h = (h % 1) * 6
	local i = floor(h)
	local f = h - i
	local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
	if i == 0 then return v, t, p
	elseif i == 1 then return q, v, p
	elseif i == 2 then return p, v, t
	elseif i == 3 then return p, q, v
	elseif i == 4 then return t, p, v end
	return v, p, q
end

-- Hexadecimal: RRGGBB, o AARRGGBB (como los colores del chat |cAARRGGBB) si hay transparencia
local function ToHex(r, g, b, a, conAlfa)
	if conAlfa then return ("%02X%02X%02X%02X"):format(Byte(a), Byte(r), Byte(g), Byte(b)) end
	return ("%02X%02X%02X"):format(Byte(r), Byte(g), Byte(b))
end
local function FromHex(txt)
	txt = (txt or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^|c", ""):gsub("^#", ""):gsub("^0[xX]", "")
	if not txt:match("^%x+$") then return end
	local a, conAlfa = 1, false
	if #txt == 8 then a = tonumber(txt:sub(1, 2), 16) / 255; txt = txt:sub(3); conAlfa = true
	elseif #txt == 3 then txt = txt:gsub("(%x)", "%1%1") end
	if #txt ~= 6 then return end
	return tonumber(txt:sub(1, 2), 16) / 255, tonumber(txt:sub(3, 4), 16) / 255, tonumber(txt:sub(5, 6), 16) / 255, a, conAlfa
end

-------------------------------------------------------------------------------
-- Piezas de interfaz (válidas de 3.3.5 a 8.3.7: textura blanca + color, sin SetColorTexture ni plantillas)
-------------------------------------------------------------------------------
local function Tex(f, layer, c, a)
	local t = f:CreateTexture(nil, layer or "BACKGROUND")
	t:SetTexture(WHITE)
	if c then t:SetVertexColor(c[1], c[2], c[3], a or 1) end
	return t
end

local function Gradient(t, r1, g1, b1, a1, r2, g2, b2, a2)
	if t.SetGradientAlpha then
		t:SetGradientAlpha("HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2)
	elseif CreateColor then   -- 10.0+, por si acaso
		t:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
	end
end

local function Border(f, c, a)
	c = c or C.borde
	local function Edge(p1, p2, w, h)
		local t = Tex(f, "BORDER", c, a or 0.55)
		t:SetPoint(p1); t:SetPoint(p2)
		if w then t:SetWidth(w) else t:SetHeight(h) end
	end
	Edge("TOPLEFT", "TOPRIGHT", nil, 1); Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	Edge("TOPLEFT", "BOTTOMLEFT", 1); Edge("TOPRIGHT", "BOTTOMRIGHT", 1)
end

local function Text(p, txt, c, size, layer)
	local s = p:CreateFontString(nil, layer or "OVERLAY")
	s:SetFont(FONT, size or 11, "")
	c = c or C.texto
	s:SetTextColor(c[1], c[2], c[3])
	s:SetText(txt or "")
	return s
end

local function Tooltip(f, fn)
	f:HookScript("OnEnter", function(self)
		if not DB.ayudas and not self.siempreAyuda then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		fn(self, GameTooltip)
		GameTooltip:Show()
	end)
	f:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Botón de texto (Aceptar, Cancelar, Copiar...)
local function Button(p, txt, w, h, onClick)
	local b = CreateFrame("Button", nil, p)
	b:SetSize(w, h or 22)
	b.bg = Tex(b, "BACKGROUND", C.caja, 1)
	b.bg:SetAllPoints()
	Border(b, C.borde, 0.45)
	b.text = Text(b, txt, C.acento, 11)
	b.text:SetPoint("CENTER")
	b:SetScript("OnEnter", function(self) self.bg:SetVertexColor(0.16, 0.14, 0.09); self.text:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.bg:SetVertexColor(C.caja[1], C.caja[2], C.caja[3]); self.text:SetTextColor(C.acento[1], C.acento[2], C.acento[3]) end)
	b:SetScript("OnClick", onClick)
	return b
end

-- Muestra de color (cuadradito)
local function Swatch(p, size)
	local s = CreateFrame("Button", nil, p)
	s:SetSize(size, size)
	s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local edge = Tex(s, "BACKGROUND", { 0, 0, 0 }, 1); edge:SetAllPoints()
	s.color = Tex(s, "ARTWORK"); s.color:SetPoint("TOPLEFT", 1, -1); s.color:SetPoint("BOTTOMRIGHT", -1, 1)
	s.hl = Tex(s, "HIGHLIGHT", { 1, 1, 1 }, 0.25); s.hl:SetAllPoints()
	function s:SetColor(r, g, b)
		if r then self.color:SetVertexColor(r, g, b, 1); self.color:Show() else self.color:SetVertexColor(0.12, 0.12, 0.14, 1) end
	end
	return s
end

-------------------------------------------------------------------------------
-- Estado: el color que se edita
-------------------------------------------------------------------------------
local W = {}            -- la ventana y sus piezas
local cur = { r = 1, g = 1, b = 1, a = 1, h = 0, s = 0, v = 1 }
local orig = { r = 1, g = 1, b = 1, a = 1 }
local applying          -- true mientras escribimos en el selector del juego (para no leernos a nosotros mismos)
local hasOpacity
local closing           -- true si la ventana se cierra con Aceptar o Cancelar

local Refresh           -- se define más abajo

-- Dos formas del selector del juego:
--   hasta 9.x: ColorPickerFrame.func, y la barra de opacidad guarda la transparencia (1 - alfa)
--   Classic moderno (1.15, 3.4.3+, 4.4, 5.5): SetupColorPickerAndShow, .swatchFunc, y la barra guarda el alfa
local NUEVO = ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow ~= nil
local function GameAlpha(a) if NUEVO then return a end return 1 - a end   -- alfa -> valor del juego
local function FromGame(v) if NUEVO then return v end return 1 - v end    -- valor del juego -> alfa
local function SwatchFunc() return ColorPickerFrame.swatchFunc or ColorPickerFrame.func end
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffc640Wargames Colores|r: " .. msg) end

-- Escribe el color en el selector del juego y avisa al addon que lo abrió
local function Apply()
	if not ColorPickerFrame:IsShown() then return end
	applying = true
	ColorPickerFrame:SetColorRGB(cur.r, cur.g, cur.b)
	if hasOpacity then
		ColorPickerFrame.opacity = GameAlpha(cur.a)
		if OpacitySliderFrame then OpacitySliderFrame:SetValue(GameAlpha(cur.a)) end
	end
	applying = false
	local fn = SwatchFunc()
	if fn then xpcall(fn, geterrorhandler()) end
	if hasOpacity and ColorPickerFrame.opacityFunc then xpcall(ColorPickerFrame.opacityFunc, geterrorhandler()) end
end

-- Cambia el color actual. from: "rgb" (recalcula HSV), "hsv" (conserva el tono aunque el gris lo pierda),
-- "game" (viene del juego: no se vuelve a escribir)
local function SetColor(r, g, b, a, from)
	cur.r, cur.g, cur.b = Clamp(r), Clamp(g), Clamp(b)
	if a then cur.a = Clamp(a) end
	if from ~= "hsv" then
		local h, s, v = RGBtoHSV(cur.r, cur.g, cur.b)
		if s > 0 and v > 0 then cur.h = h end   -- en grises el tono no existe: se guarda el anterior
		if v > 0 then cur.s = s end
		cur.v = v
	end
	Refresh()
	if from ~= "game" then Apply() end
end
local function SetHSV(h, s, v)
	cur.h, cur.s, cur.v = Clamp(h), Clamp(s), Clamp(v)
	local r, g, b = HSVtoRGB(cur.h, cur.s, cur.v)
	SetColor(r, g, b, nil, "hsv")
end

local function AddRecent(r, g, b, a)
	local list = DB.recientes
	for i = #list, 1, -1 do
		local c = list[i]
		if Byte(c.r) == Byte(r) and Byte(c.g) == Byte(g) and Byte(c.b) == Byte(b) and Byte(c.a or 1) == Byte(a) then tremove(list, i) end
	end
	tinsert(list, 1, { r = r, g = g, b = b, a = a })
	while #list > NREC do tremove(list) end
end

-------------------------------------------------------------------------------
-- Barra deslizante propia (degradado + marca). Valor de 0 a 1.
-------------------------------------------------------------------------------
local function Bar(parent, w, h, onChange)
	local f = CreateFrame("Button", nil, parent)
	f:SetSize(w, h)
	f:EnableMouseWheel(true)
	local edge = Tex(f, "BACKGROUND", { 0, 0, 0 }, 1); edge:SetAllPoints()
	-- fondo a cuadros para ver la transparencia
	f.checker = {}
	local cells = floor((w - 2) / (h - 2))
	for i = 0, cells - 1 do
		for j = 0, 1 do
			local t = Tex(f, "BORDER", ((i + j) % 2 == 0) and { 0.35, 0.35, 0.38 } or { 0.2, 0.2, 0.22 }, 1)
			t:SetSize((w - 2) / cells, (h - 2) / 2)
			t:SetPoint("TOPLEFT", 1 + i * (w - 2) / cells, -1 - j * (h - 2) / 2)
			t:Hide()
			f.checker[#f.checker + 1] = t
		end
	end
	f.segs = {}
	function f:Segments(n)   -- n degradados seguidos (el tono usa 6)
		for i = 1, n do
			local t = self.segs[i] or Tex(self, "ARTWORK")
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", 1 + (i - 1) * (w - 2) / n, -1)
			t:SetSize((w - 2) / n, h - 2)
			t:Show()
			self.segs[i] = t
		end
	end
	function f:ShowChecker(on) for _, t in ipairs(self.checker) do if on then t:Show() else t:Hide() end end end
	f:Segments(1)
	-- marca: línea blanca con contorno negro, sobresale un poco
	local thumb = CreateFrame("Frame", nil, f)
	thumb:SetSize(5, h + 4)
	thumb:SetFrameLevel(f:GetFrameLevel() + 2)
	local to = Tex(thumb, "BACKGROUND", { 0, 0, 0 }, 1); to:SetAllPoints()
	local ti = Tex(thumb, "ARTWORK", { 1, 1, 1 }, 1); ti:SetPoint("TOPLEFT", 1, -1); ti:SetPoint("BOTTOMRIGHT", -1, 1)
	f.value = 0
	function f:SetValue(v, user)
		v = Clamp(v)
		self.value = v
		local x = 1 + v * (w - 2)
		thumb:ClearAllPoints(); thumb:SetPoint("CENTER", self, "LEFT", x, 0)
		if user then onChange(v) end
	end
	local function FromCursor(self)
		local x = GetCursorPosition() / self:GetEffectiveScale()
		local left = self:GetLeft()
		if left then self:SetValue((x - left - 1) / (w - 2), true) end
	end
	f:SetScript("OnMouseDown", function(self) self.drag = true; FromCursor(self) end)
	f:SetScript("OnMouseUp", function(self) self.drag = nil end)
	f:SetScript("OnHide", function(self) self.drag = nil end)
	f:SetScript("OnUpdate", function(self)
		if self.drag then
			if not IsMouseButtonDown("LeftButton") then self.drag = nil return end
			FromCursor(self)
		end
	end)
	f:SetScript("OnMouseWheel", function(self, delta)
		local step = (self.step or (1 / 255)) * (IsShiftKeyDown() and 10 or 1)
		self:SetValue(self.value + delta * step, true)
	end)
	return f
end

-- Casilla numérica. scale: valor mostrado = valor * scale (255, 100, 360)
local function NumBox(parent, w, scale, suffix, onSet)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(w, 18)
	e:SetAutoFocus(false)
	e:SetFont(FONT, 11, "")
	e:SetTextColor(C.texto[1], C.texto[2], C.texto[3])
	e:SetJustifyH("CENTER")
	e:SetMaxLetters(5)
	local bg = Tex(e, "BACKGROUND", C.caja, 1); bg:SetAllPoints()
	Border(e, C.borde, 0.3)
	if suffix then local s = Text(parent, suffix, C.tenue, 10); s:SetPoint("LEFT", e, "RIGHT", 3, 0) end
	e.scale = scale
	function e:Show01(v) if not self:HasFocus() then self:SetText(tostring(floor(v * self.scale + 0.5))) end end
	local function Commit(self)
		local n = tonumber(self:GetText())
		if n then onSet(Clamp(n / self.scale)) end
		self:ClearFocus()
	end
	e:SetScript("OnEnterPressed", Commit)
	e:SetScript("OnTabPressed", Commit)
	e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Refresh() end)
	e:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0); Refresh() end)
	e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	e:SetScript("OnMouseWheel", function(self, delta) local n = tonumber(self:GetText()) or 0; onSet(Clamp((n + delta) / self.scale)) end)
	e:EnableMouseWheel(true)
	return e
end

-------------------------------------------------------------------------------
-- La ventana
-------------------------------------------------------------------------------
local PAD = 10
local BAR_W, BAR_H = 190, 14
local ROW = 20
local LEFT_W = 18 + BAR_W + 8 + 40 + 18     -- etiqueta + barra + casilla + sufijo
local RIGHT_W = 108
local WIDTH = PAD * 2 + LEFT_W + PAD + RIGHT_W

local function Section(parent, title, height)
	local s = CreateFrame("Frame", nil, parent)
	s:SetSize(WIDTH - PAD * 2, height)
	if title then
		s.title = Text(s, title, C.tenue, 10); s.title:SetPoint("TOPLEFT", 0, 0)
		local line = Tex(s, "BORDER", C.borde, 0.25); line:SetHeight(1)
		line:SetPoint("LEFT", s.title, "RIGHT", 6, 0); line:SetPoint("RIGHT", s, "TOPRIGHT", 0, -6)
	end
	return s
end

local function ColorTip(tt, name, r, g, b, a, extra)
	if name then tt:AddLine(name, 1, 0.82, 0) end
	tt:AddLine(("R %d  G %d  B %d%s"):format(Byte(r), Byte(g), Byte(b), (a and a < 1) and ("  A %d%%"):format(floor(a * 100 + 0.5)) or ""), 1, 1, 1)
	tt:AddLine("#" .. ToHex(r, g, b), r, g, b)
	if extra then for _, l in ipairs(extra) do tt:AddLine(l, C.tenue[1], C.tenue[2], C.tenue[3]) end end
end

local function BuildRGBA(f)
	local s = Section(f, nil, ROW * 4)
	W.rgba = s
	local defs = {
		{ key = "r", label = "R", scale = 255 }, { key = "g", label = "G", scale = 255 },
		{ key = "b", label = "B", scale = 255 }, { key = "a", label = "A", scale = 100, suffix = "%" },
	}
	W.bars, W.boxes, W.rows = {}, {}, {}
	for i, d in ipairs(defs) do
		local row = CreateFrame("Frame", nil, s)
		row:SetSize(LEFT_W, ROW)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		local l = Text(row, d.label, C.acento, 11); l:SetPoint("LEFT", 2, 0)
		local function set(v)
			local c = { r = cur.r, g = cur.g, b = cur.b, a = cur.a }
			c[d.key] = v
			SetColor(c.r, c.g, c.b, c.a, "rgb")
		end
		local bar = Bar(row, BAR_W, BAR_H, set); bar:SetPoint("LEFT", 18, 0)
		local box = NumBox(row, 40, d.scale, d.suffix, set); box:SetPoint("LEFT", bar, "RIGHT", 8, 0)
		if d.key == "a" then bar:ShowChecker(true) end
		W.bars[d.key], W.boxes[d.key], W.rows[d.key] = bar, box, row
	end
end

local function BuildPreview(f)
	local p = CreateFrame("Frame", nil, f)
	W.preview = p
	p:SetSize(RIGHT_W, ROW * 4)
	-- bloque: nuevo arriba, original abajo
	local block = CreateFrame("Frame", nil, p)
	block:SetSize(RIGHT_W, 46)
	block:SetPoint("TOPLEFT", 0, -2)
	local edge = Tex(block, "BACKGROUND", { 0, 0, 0 }, 1); edge:SetAllPoints()
	W.new = CreateFrame("Button", nil, block)
	W.new:SetPoint("TOPLEFT", 1, -1); W.new:SetPoint("TOPRIGHT", -1, -1); W.new:SetHeight(22)
	W.new.tex = Tex(W.new, "ARTWORK"); W.new.tex:SetAllPoints()
	W.new.label = Text(W.new, "Nuevo", C.texto, 9); W.new.label:SetPoint("LEFT", 4, 0)
	Tooltip(W.new, function(_, tt) ColorTip(tt, "Color nuevo", cur.r, cur.g, cur.b, hasOpacity and cur.a or nil) end)
	W.old = CreateFrame("Button", nil, block)
	W.old:SetPoint("BOTTOMLEFT", 1, 1); W.old:SetPoint("BOTTOMRIGHT", -1, 1); W.old:SetHeight(22)
	W.old.tex = Tex(W.old, "ARTWORK"); W.old.tex:SetAllPoints()
	W.old.label = Text(W.old, "Original", C.texto, 9); W.old.label:SetPoint("LEFT", 4, 0)
	W.old:SetScript("OnClick", function() SetColor(orig.r, orig.g, orig.b, orig.a, "rgb") end)
	Tooltip(W.old, function(_, tt) ColorTip(tt, "Color original", orig.r, orig.g, orig.b, hasOpacity and orig.a or nil, { "Clic: volver a este color." }) end)

	-- hexadecimal
	local hl = Text(p, "#", C.acento, 12); hl:SetPoint("TOPLEFT", block, "BOTTOMLEFT", 0, -9)
	local e = CreateFrame("EditBox", nil, p)
	W.hex = e
	e:SetSize(RIGHT_W - 12, 18); e:SetPoint("LEFT", hl, "RIGHT", 4, 0)
	e:SetAutoFocus(false); e:SetFont(FONT, 11, ""); e:SetJustifyH("CENTER"); e:SetMaxLetters(10)
	e:SetTextColor(C.texto[1], C.texto[2], C.texto[3])
	local bg = Tex(e, "BACKGROUND", C.caja, 1); bg:SetAllPoints(); Border(e, C.borde, 0.3)
	local function Commit(self)
		local r, g, b, a, conAlfa = FromHex(self:GetText())
		if r then SetColor(r, g, b, conAlfa and a or nil, "rgb") end
		self:ClearFocus()
	end
	e:SetScript("OnEnterPressed", Commit)
	e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Refresh() end)
	e:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0); Refresh() end)
	e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	e.siempreAyuda = true
	Tooltip(e, function(_, tt)
		tt:AddLine("Hexadecimal", 1, 0.82, 0)
		tt:AddLine("RRGGBB, o AARRGGBB con transparencia (como |cAARRGGBB del chat).", 1, 1, 1, true)
		tt:AddLine("También vale #RGB, #RRGGBB y |cFFRRGGBB.", C.tenue[1], C.tenue[2], C.tenue[3], true)
	end)

	-- copiar y pegar (se recuerda entre sesiones y entre personajes)
	local half = (RIGHT_W - 4) / 2
	W.copy = Button(p, "Copiar", half, 18, function()
		DB.portapapeles = { r = cur.r, g = cur.g, b = cur.b, a = cur.a }
		Refresh()
	end)
	W.copy:SetPoint("TOPLEFT", block, "BOTTOMLEFT", 0, -33)
	Tooltip(W.copy, function(_, tt) tt:AddLine("Copiar el color", 1, 0.82, 0); tt:AddLine("Para pegarlo luego en cualquier otro selector, también con otro personaje.", 1, 1, 1, true) end)
	W.paste = Button(p, "Pegar", half, 18, function()
		local c = DB.portapapeles
		if c then SetColor(c.r, c.g, c.b, c.a, "rgb") end
	end)
	W.paste:SetPoint("LEFT", W.copy, "RIGHT", 4, 0)
	W.paste.siempreAyuda = true
	Tooltip(W.paste, function(_, tt)
		local c = DB.portapapeles
		if c then ColorTip(tt, "Pegar", c.r, c.g, c.b, c.a) else tt:AddLine("No hay ningún color copiado.", 1, 1, 1) end
	end)
end

local function BuildHSV(f)
	local s = Section(f, "Tono, saturación y brillo", 14 + ROW * 3)
	W.hsv = s
	local defs = {
		{ key = "h", label = "H", scale = 360, suffix = "º" },
		{ key = "s", label = "S", scale = 100, suffix = "%" },
		{ key = "v", label = "B", scale = 100, suffix = "%" },
	}
	W.hbars, W.hboxes = {}, {}
	for i, d in ipairs(defs) do
		local row = CreateFrame("Frame", nil, s)
		row:SetSize(LEFT_W, ROW)
		row:SetPoint("TOPLEFT", 0, -14 - (i - 1) * ROW)
		local l = Text(row, d.label, C.acento, 11); l:SetPoint("LEFT", 2, 0)
		local function set(v)
			local c = { h = cur.h, s = cur.s, v = cur.v }
			c[d.key] = v
			SetHSV(c.h, c.s, c.v)
		end
		local bar = Bar(row, BAR_W, BAR_H, set); bar:SetPoint("LEFT", 18, 0)
		local box = NumBox(row, 40, d.scale, d.suffix, set); box:SetPoint("LEFT", bar, "RIGHT", 8, 0)
		if d.key == "h" then
			bar.step = 1 / 360
			bar:Segments(6)
			for j = 1, 6 do
				local r1, g1, b1 = HSVtoRGB((j - 1) / 6, 1, 1)
				local r2, g2, b2 = HSVtoRGB(j / 6, 1, 1)
				Gradient(bar.segs[j], r1, g1, b1, 1, r2, g2, b2, 1)
			end
		else
			bar.step = 1 / 100
		end
		W.hbars[d.key], W.hboxes[d.key] = bar, box
	end
	-- a la derecha: resumen grande del tono puro
	local hue = CreateFrame("Frame", nil, s)
	hue:SetSize(RIGHT_W, ROW * 3 - 4); hue:SetPoint("TOPRIGHT", 0, -16)
	local edge = Tex(hue, "BACKGROUND", { 0, 0, 0 }, 1); edge:SetAllPoints()
	W.hueTex = Tex(hue, "ARTWORK"); W.hueTex:SetPoint("TOPLEFT", 1, -1); W.hueTex:SetPoint("BOTTOMRIGHT", -1, 1)
	local hlabel = Text(hue, "Tono puro", { 0, 0, 0 }, 9); hlabel:SetPoint("BOTTOMLEFT", 4, 3)
	W.hueBtn = CreateFrame("Button", nil, hue); W.hueBtn:SetAllPoints()
	W.hueBtn:SetScript("OnClick", function() SetHSV(cur.h, 1, 1) end)
	Tooltip(W.hueBtn, function(_, tt) tt:AddLine("Tono puro", 1, 0.82, 0); tt:AddLine("Clic: usar este tono con saturación y brillo al máximo.", 1, 1, 1, true) end)
end

local function SlotGrid(f, title, n, onClick, tip)
	local per = 20
	local size = floor((WIDTH - PAD * 2 - (per - 1) * 3) / per)
	local rows = math.ceil(n / per)
	local s = Section(f, title, 14 + rows * (size + 3))
	s.slots = {}
	for i = 1, n do
		local b = Swatch(s, size)
		b:SetPoint("TOPLEFT", ((i - 1) % per) * (size + 3), -14 - floor((i - 1) / per) * (size + 3))
		b.i = i
		b:SetScript("OnClick", onClick)
		Tooltip(b, tip)
		s.slots[i] = b
	end
	return s
end

local function Confirm(key, text, fn)
	StaticPopupDialogs[key] = {
		text = text, button1 = ACCEPT or "Aceptar", button2 = CANCEL or "Cancelar",
		OnAccept = fn, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
	local d = StaticPopup_Show(key)
	if d then d:SetFrameStrata("TOOLTIP") end
end

local function ClearFavorites() wipe(DB.favoritos); if Refresh then Refresh() end end
local function ClearRecent() wipe(DB.recientes); if Refresh then Refresh() end end

local function BuildFavorites(f)
	W.fav = SlotGrid(f, "Favoritos", NFAV, function(self, button)
		if button == "RightButton" then
			if IsShiftKeyDown() then DB.favoritos[self.i] = nil
			else DB.favoritos[self.i] = { r = cur.r, g = cur.g, b = cur.b, a = cur.a } end
			Refresh()
		else
			local c = DB.favoritos[self.i]
			if c then SetColor(c.r, c.g, c.b, c.a or 1, "rgb") end
		end
	end, function(self, tt)
		local c = DB.favoritos[self.i]
		if c then ColorTip(tt, "Favorito " .. self.i, c.r, c.g, c.b, c.a, { "Clic: usar.", "Clic derecho: guardar aquí el actual.", "Mayús + clic derecho: borrar." })
		else tt:AddLine("Favorito " .. self.i .. " (vacío)", 1, 0.82, 0); tt:AddLine("Clic derecho: guardar aquí el color actual.", 1, 1, 1) end
	end)
	local clear = Button(W.fav, "Vaciar", 50, 14, function() Confirm("WARGAMESCOLORES_FAV", "¿Borrar los 20 colores favoritos?", ClearFavorites) end)
	clear.text:SetFont(FONT, 9, ""); clear:SetPoint("TOPRIGHT", 0, 2)
end

local function BuildRecent(f)
	W.rec = SlotGrid(f, "Recientes", NREC, function(self)
		local c = DB.recientes[self.i]
		if c then SetColor(c.r, c.g, c.b, c.a or 1, "rgb") end
	end, function(self, tt)
		local c = DB.recientes[self.i]
		if c then ColorTip(tt, "Reciente " .. self.i, c.r, c.g, c.b, c.a, { "Clic: usar." })
		else tt:AddLine("Vacío", 1, 0.82, 0); tt:AddLine("Aquí se guardan los colores que aceptas.", 1, 1, 1, true) end
	end)
	local clear = Button(W.rec, "Vaciar", 50, 14, function() Confirm("WARGAMESCOLORES_REC", "¿Borrar los colores recientes?", ClearRecent) end)
	clear.text:SetFont(FONT, 9, ""); clear:SetPoint("TOPRIGHT", 0, 2)
end

-- Muestras: se leen del propio cliente (cada expansión tiene sus clases, calidades y recursos)
local function SwatchGroups()
	local groups = {}
	-- clases, en el orden del juego
	local classes = {}
	local order = CLASS_SORT_ORDER or { "WARRIOR", "DEATHKNIGHT", "PALADIN", "MONK", "PRIEST", "SHAMAN", "DRUID", "ROGUE", "MAGE", "WARLOCK", "HUNTER", "DEMONHUNTER" }
	local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
	local names = LOCALIZED_CLASS_NAMES_MALE or {}
	for _, k in ipairs(order) do
		local c = colors[k] or RAID_CLASS_COLORS[k]
		if c then classes[#classes + 1] = { names[k] or k, c.r, c.g, c.b } end
	end
	groups[#groups + 1] = { "Clases", classes }
	-- facciones
	local fac = {}
	local pf = PLAYER_FACTION_COLORS
	fac[1] = { FACTION_HORDE or "Horda", pf and pf[0] and pf[0].r or 0.9, pf and pf[0] and pf[0].g or 0.05, pf and pf[0] and pf[0].b or 0.07 }
	fac[2] = { FACTION_ALLIANCE or "Alianza", pf and pf[1] and pf[1].r or 0.29, pf and pf[1] and pf[1].g or 0.33, pf and pf[1] and pf[1].b or 0.91 }
	local fbc = FACTION_BAR_COLORS
	if fbc then
		for i = 1, 8 do
			local c = fbc[i]
			if c then fac[#fac + 1] = { _G["FACTION_STANDING_LABEL" .. i] or ("Reputación " .. i), c.r, c.g, c.b } end
		end
	end
	groups[#groups + 1] = { "Facciones y reputación", fac }
	-- calidad de objetos
	local q = {}
	for i = 0, 8 do
		local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[i]
		local name = _G["ITEM_QUALITY" .. i .. "_DESC"]
		if c and name then q[#q + 1] = { name, c.r, c.g, c.b } end
	end
	groups[#groups + 1] = { "Calidad de objetos", q }
	-- recursos
	local pw = {}
	local pbc = PowerBarColor
	if pbc then
		local list = { { "MANA", MANA }, { "RAGE", RAGE }, { "FOCUS", FOCUS }, { "ENERGY", ENERGY }, { "RUNIC_POWER", RUNIC_POWER },
			{ "LUNAR_POWER", LUNAR_POWER }, { "MAELSTROM", MAELSTROM_POWER or MAELSTROM }, { "INSANITY", INSANITY_POWER or INSANITY },
			{ "FURY", FURY }, { "PAIN", PAIN }, { "CHI", CHI_POWER or CHI }, { "HOLY_POWER", HOLY_POWER }, { "SOUL_SHARDS", SOUL_SHARDS_POWER or SOUL_SHARDS },
			{ "ARCANE_CHARGES", ARCANE_CHARGES_POWER }, { "COMBO_POINTS", COMBO_POINTS }, { "AMMOSLOT", AMMOSLOT } }
		for _, it in ipairs(list) do
			local c = pbc[it[1]]
			if c and c.r and type(it[2]) == "string" then pw[#pw + 1] = { it[2], c.r, c.g, c.b } end
		end
	end
	if #pw > 0 then groups[#groups + 1] = { "Recursos", pw } end
	-- arcoíris y grises
	local rb = {}
	for i = 0, 11 do
		local r, g, b = HSVtoRGB(i / 12, 1, 1)
		rb[#rb + 1] = { ("Tono %dº"):format(i * 30), r, g, b }
	end
	for i = 0, 5 do
		local v = i / 5
		rb[#rb + 1] = { ("Gris %d%%"):format(v * 100), v, v, v }
	end
	groups[#groups + 1] = { "Arcoíris y grises", rb }
	return groups
end

local function BuildSwatches(f)
	local groups = SwatchGroups()
	local per = 18
	local size = floor((WIDTH - PAD * 2 - (per - 1) * 2) / per)
	local s = Section(f, "Muestras", 10)
	W.mue = s
	local y = -14
	for _, g in ipairs(groups) do
		local t = Text(s, g[1], C.tenue, 9); t:SetPoint("TOPLEFT", 0, y)
		y = y - 12
		for i, c in ipairs(g[2]) do
			local b = Swatch(s, size)
			b:SetPoint("TOPLEFT", ((i - 1) % per) * (size + 2), y - floor((i - 1) / per) * (size + 2))
			b:SetColor(c[2], c[3], c[4])
			b.name, b.r, b.g, b.b = c[1], c[2], c[3], c[4]
			b:SetScript("OnClick", function(self) SetColor(self.r, self.g, self.b, nil, "rgb") end)
			b.siempreAyuda = true
			Tooltip(b, function(self, tt) ColorTip(tt, self.name, self.r, self.g, self.b) end)
		end
		y = y - math.ceil(#g[2] / per) * (size + 2) - 4
	end
	s:SetHeight(-y)
end

-- Barra de arriba: mostrar u ocultar secciones
local TOGGLES = {
	{ key = "hsb", label = "HSB", tip = "Tono, saturación y brillo" },
	{ key = "fav", label = "Fav", tip = "Favoritos" },
	{ key = "rec", label = "Rec", tip = "Recientes" },
	{ key = "mue", label = "Mue", tip = "Muestras" },
}
local Layout

local function BuildToolbar(f)
	W.toggles = {}
	local prev
	for i = #TOGGLES, 1, -1 do
		local t = TOGGLES[i]
		local b = Button(f, t.label, 34, 18, function()
			DB.secciones[t.key] = not DB.secciones[t.key]
			Layout()
		end)
		b.text:SetFont(FONT, 10, "")
		if prev then b:SetPoint("RIGHT", prev, "LEFT", -3, 0) else b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 50, -7) end
		b.siempreAyuda = true
		Tooltip(b, function(_, tt) tt:AddLine(t.tip, 1, 0.82, 0); tt:AddLine(DB.secciones[t.key] and "Visible. Clic: ocultar." or "Oculto. Clic: mostrar.", 1, 1, 1) end)
		b.key = t.key
		W.toggles[t.key] = b
		prev = b
	end
	-- ayudas (bocadillos) sí o no
	local help = Button(f, "?", 18, 18, function() DB.ayudas = not DB.ayudas; Refresh() end)
	help:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 28, -7)
	help.siempreAyuda = true
	Tooltip(help, function(_, tt) tt:AddLine("Ayudas", 1, 0.82, 0); tt:AddLine(DB.ayudas and "Bocadillos encendidos. Clic: apagar." or "Bocadillos apagados. Clic: encender.", 1, 1, 1) end)
	W.help = help
	-- letra y escala (pieza común)
	local aa = Letra:Button(f, { acento = C.acento, fondo = C.caja, texto = C.texto, tenue = C.tenue, panel = C.panel }, true, "Letra y escala")
	aa:SetSize(22, 18)
	aa:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -7)
	aa:HookScript("OnClick", function() if Letra.pop then Letra.pop:SetFrameStrata("TOOLTIP") end end)
end

function Layout()
	local f = W.frame
	local y = -32
	W.rgba:ClearAllPoints(); W.rgba:SetPoint("TOPLEFT", PAD, y)
	W.preview:ClearAllPoints(); W.preview:SetPoint("TOPRIGHT", -PAD, y)
	if hasOpacity then W.rows.a:Show() else W.rows.a:Hide() end
	y = y - ROW * (hasOpacity and 4 or 3) - (hasOpacity and 0 or 6)
	local blocks = { { "hsb", W.hsv }, { "fav", W.fav }, { "rec", W.rec }, { "mue", W.mue } }
	for _, b in ipairs(blocks) do
		local on = DB.secciones[b[1]]
		local tg = W.toggles[b[1]]
		if on then
			y = y - 8
			b[2]:ClearAllPoints(); b[2]:SetPoint("TOPLEFT", PAD, y); b[2]:Show()
			y = y - b[2]:GetHeight()
			tg.text:SetTextColor(C.acento[1], C.acento[2], C.acento[3]); tg.bg:SetAlpha(1)
		else
			b[2]:Hide()
			tg.text:SetTextColor(C.tenue[1], C.tenue[2], C.tenue[3]); tg.bg:SetAlpha(0.4)
		end
	end
	y = y - 12
	W.ok:ClearAllPoints(); W.ok:SetPoint("TOPLEFT", PAD, y)
	W.cancel:ClearAllPoints(); W.cancel:SetPoint("TOPRIGHT", -PAD, y)
	f:SetHeight(-y + 22 + PAD)
	Refresh()
end

function Refresh()
	if not W.frame then return end
	local r, g, b, a = cur.r, cur.g, cur.b, cur.a
	-- barras RGBA: cada una va de su canal a 0 a su canal a 1 con los otros fijos
	Gradient(W.bars.r.segs[1], 0, g, b, 1, 1, g, b, 1)
	Gradient(W.bars.g.segs[1], r, 0, b, 1, r, 1, b, 1)
	Gradient(W.bars.b.segs[1], r, g, 0, 1, r, g, 1, 1)
	Gradient(W.bars.a.segs[1], r, g, b, 0, r, g, b, 1)
	for k, bar in pairs(W.bars) do if not bar.drag then bar:SetValue(cur[k]) end end
	for k, box in pairs(W.boxes) do box:Show01(cur[k]) end
	-- HSB
	local sr, sg, sb = HSVtoRGB(cur.h, 0, cur.v)
	local er, eg, eb = HSVtoRGB(cur.h, 1, cur.v)
	Gradient(W.hbars.s.segs[1], sr, sg, sb, 1, er, eg, eb, 1)
	local br, bg2, bb = HSVtoRGB(cur.h, cur.s, 1)
	Gradient(W.hbars.v.segs[1], 0, 0, 0, 1, br, bg2, bb, 1)
	for k, bar in pairs(W.hbars) do if not bar.drag then bar:SetValue(cur[k]) end end
	for k, box in pairs(W.hboxes) do box:Show01(cur[k]) end
	local hr, hg, hb = HSVtoRGB(cur.h, 1, 1)
	W.hueTex:SetVertexColor(hr, hg, hb, 1)
	-- vista previa
	W.new.tex:SetVertexColor(r, g, b, hasOpacity and a or 1)
	W.old.tex:SetVertexColor(orig.r, orig.g, orig.b, hasOpacity and orig.a or 1)
	local function Contrast(fs, cr, cg, cb) local l = 0.299 * cr + 0.587 * cg + 0.114 * cb; if l > 0.55 then fs:SetTextColor(0, 0, 0) else fs:SetTextColor(1, 1, 1) end end
	Contrast(W.new.label, r, g, b); Contrast(W.old.label, orig.r, orig.g, orig.b)
	if not W.hex:HasFocus() then W.hex:SetText(ToHex(r, g, b, a, hasOpacity)) end
	local clip = DB.portapapeles
	W.paste.text:SetTextColor(clip and C.acento[1] or C.tenue[1], clip and C.acento[2] or C.tenue[2], clip and C.acento[3] or C.tenue[3])
	-- favoritos y recientes
	for i, s in ipairs(W.fav.slots) do local c = DB.favoritos[i]; if c then s:SetColor(c.r, c.g, c.b) else s:SetColor(nil) end end
	for i, s in ipairs(W.rec.slots) do local c = DB.recientes[i]; if c then s:SetColor(c.r, c.g, c.b) else s:SetColor(nil) end end
	W.help.text:SetTextColor(DB.ayudas and C.acento[1] or C.tenue[1], DB.ayudas and C.acento[2] or C.tenue[2], DB.ayudas and C.acento[3] or C.tenue[3])
end

local function Close(accept)
	closing = true
	if accept then
		AddRecent(cur.r, cur.g, cur.b, hasOpacity and cur.a or 1)
		Apply()
		if ColorPickerOkayButton and ColorPickerOkayButton:GetScript("OnClick") then ColorPickerOkayButton:Click() end
		if ColorPickerFrame:IsShown() then HideUIPanel(ColorPickerFrame) end
	else
		if ColorPickerCancelButton and ColorPickerCancelButton:GetScript("OnClick") then
			ColorPickerCancelButton:Click()
		elseif ColorPickerFrame.cancelFunc then
			local fn, prev = ColorPickerFrame.cancelFunc, ColorPickerFrame.previousValues
			xpcall(function() fn(prev) end, geterrorhandler())
		end
		if ColorPickerFrame:IsShown() then HideUIPanel(ColorPickerFrame) end
	end
	closing = false
end

local function Build()
	local f = CreateFrame("Frame", "WargamesColoresFrame", ColorPickerFrame)
	W.frame = f
	f:SetSize(WIDTH, 400)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local x, y = self:GetCenter()
		local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local ux, uy = UIParent:GetCenter()
		DB.pos = { x * s - ux, y * s - uy }
	end)
	local bg = Tex(f, "BACKGROUND", C.panel, 0.97); bg:SetAllPoints()
	Border(f, C.borde, 0.7)
	local head = Tex(f, "BORDER", C.caja, 1); head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(26)
	local title = Text(f, "Selector de color", C.acento, 13); title:SetPoint("TOPLEFT", PAD, -8)
	local sub = Text(f, "Wargames", C.tenue, 9); sub:SetPoint("LEFT", title, "RIGHT", 6, -1)

	BuildToolbar(f)
	BuildRGBA(f)
	BuildPreview(f)
	BuildHSV(f)
	BuildFavorites(f)
	BuildRecent(f)
	BuildSwatches(f)
	W.ok = Button(f, ACCEPT or "Aceptar", 120, 22, function() Close(true) end)
	W.cancel = Button(f, CANCEL or "Cancelar", 120, 22, function() Close(false) end)

	-- Escape: la ventana está en UISpecialFrames; si se cierra sola con el selector aún abierto, es un Cancelar
	tinsert(UISpecialFrames, "WargamesColoresFrame")
	f:SetScript("OnHide", function()
		if not closing and ColorPickerFrame:IsShown() then Close(false) end
	end)
	-- el mismo marco recoge el color que otros addons ponen justo después de abrir el selector
	f:SetScript("OnUpdate", function(self)
		if self.fresh then
			self.fresh = self.fresh - 1
			if self.fresh <= 0 then self.fresh = nil end
			-- algunos addons (y ShowUIPanel) recolocan el selector del juego al abrirlo
			ColorPickerFrame:ClearAllPoints()
			ColorPickerFrame:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -50, 50)
		end
	end)

	Letra:Add(f, { escala = true })
end

-------------------------------------------------------------------------------
-- Enganche al selector del juego
-------------------------------------------------------------------------------
local function ReadGame()
	local r, g, b = ColorPickerFrame:GetColorRGB()
	local a = 1
	if hasOpacity then
		local op = ColorPickerFrame.opacity
		if OpacitySliderFrame and OpacitySliderFrame.GetValue then op = OpacitySliderFrame:GetValue() end
		a = FromGame(op or (NUEVO and 1 or 0))
	end
	return r, g, b, a
end

local function OnPickerShow()
	if not W.frame then Build() end
	hasOpacity = ColorPickerFrame.hasOpacity and true or false
	ColorPickerFrame:EnableKeyboard(false)        -- el del juego se queda el teclado y no deja moverse
	ColorPickerFrame:SetClampedToScreen(false)
	ColorPickerFrame:ClearAllPoints()
	ColorPickerFrame:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -50, 50)
	local f = W.frame
	f:ClearAllPoints()
	if DB.pos then f:SetPoint("CENTER", UIParent, "CENTER", DB.pos[1] / (f:GetEffectiveScale() / UIParent:GetEffectiveScale()), DB.pos[2] / (f:GetEffectiveScale() / UIParent:GetEffectiveScale()))
	else f:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
	local r, g, b, a = ReadGame()
	orig.r, orig.g, orig.b, orig.a = r, g, b, a
	cur.h, cur.s = 0, 0
	SetColor(r, g, b, a, "game")
	Layout()
	f:Show()
	f.fresh = 3   -- unos fotogramas: lo que llegue ahora del addon también cuenta como «original»
end

local function OnGameColor()
	if applying or not W.frame or not ColorPickerFrame:IsShown() then return end
	local r, g, b, a = ReadGame()
	if W.frame.fresh then orig.r, orig.g, orig.b, orig.a = r, g, b, a end
	SetColor(r, g, b, a, "game")
end

local function Hook()
	if not ColorPickerFrame or W.hooked then return end
	W.hooked = true
	-- Escape: el juego cierra el selector sin cancelar (está en UISpecialFrames); se quita para que Escape cierre
	-- primero nuestra ventana y cuente como Cancelar, como hace el selector del juego con el teclado
	for i = #UISpecialFrames, 1, -1 do if UISpecialFrames[i] == "ColorPickerFrame" then tremove(UISpecialFrames, i) end end
	ColorPickerFrame:HookScript("OnShow", OnPickerShow)
	ColorPickerFrame:HookScript("OnColorSelect", OnGameColor)
	ColorPickerFrame:HookScript("OnHide", function()
		if not W.testing then return end
		W.testing = nil
		local nr, ng, nb = ColorPickerFrame:GetColorRGB()
		local na = OpacitySliderFrame and FromGame(OpacitySliderFrame:GetValue()) or 1
		Print(("color de la prueba: |cff%s%s|r (A %d%%)"):format(ToHex(nr, ng, nb), ToHex(nr, ng, nb), floor(na * 100 + 0.5)))
	end)
	if OpacitySliderFrame then OpacitySliderFrame:HookScript("OnValueChanged", OnGameColor) end
	if ColorPickerFrame:IsShown() then OnPickerShow() end
end

-------------------------------------------------------------------------------
-- Prueba y comandos
-------------------------------------------------------------------------------

local function Test()
	local r, g, b, a = 0.2, 0.6, 1, 0.8
	HideUIPanel(ColorPickerFrame)
	W.testing = true
	if NUEVO then
		ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, opacity = a, hasOpacity = true,
			swatchFunc = function() end, opacityFunc = function() end, cancelFunc = function() Print("prueba cancelada.") end })
		return
	end
	ColorPickerFrame.hasOpacity = true
	ColorPickerFrame.opacity = 1 - a
	ColorPickerFrame.previousValues = { r, g, b, a }
	ColorPickerFrame.func = function() end
	ColorPickerFrame.opacityFunc = function() end
	ColorPickerFrame.cancelFunc = function() Print("prueba cancelada.") end
	ColorPickerFrame:SetColorRGB(r, g, b)
	W.testing = true
	ShowUIPanel(ColorPickerFrame)
end

SLASH_WARGAMESCOLORES1 = "/colores"
SLASH_WARGAMESCOLORES2 = "/wgcolores"
SLASH_WARGAMESCOLORES3 = "/cpa"
SlashCmdList.WARGAMESCOLORES = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "" or msg == "probar" then
		Test()
	elseif msg == "vaciar favoritos" then
		ClearFavorites(); Print("favoritos borrados.")
	elseif msg == "vaciar recientes" then
		ClearRecent(); Print("recientes borrados.")
	elseif msg == "posicion" or msg == "posición" then
		DB.pos = nil; Print("la ventana vuelve al centro la próxima vez que se abra.")
	else
		Print("comandos:")
		Print("  /colores  — abre el selector para probarlo")
		Print("  /colores vaciar favoritos | vaciar recientes")
		Print("  /colores posicion  — devuelve la ventana al centro")
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, name)
	if name ~= ADDON then return end
	WargamesColoresDB = WargamesColoresDB or {}
	DB = WargamesColoresDB
	Defaults(DB, DEFAULTS)
	Letra.escalaPropia = { leer = function() return DB.letra.escala or 1 end, poner = function(v) DB.letra.escala = v; Letra:Apply(false) end }
	Letra:Init(function() return DB.letra end)      -- al cargar, para que JaidenUI+ lo vea sin abrir la ventana
	Hook()
	self:UnregisterEvent("ADDON_LOADED")
end)
