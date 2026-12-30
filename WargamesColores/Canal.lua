--[[ Canal común de los addons de la Comunidad Wargames (WoW 3.3.5a)
     Solo hay TRES canales ocultos para todos: «Wargames» (addons Wargames...), «Pathwatch» (addons Pathwatch...)
     y «ComunidadWargames» para los demás (el juego no admite espacios en el nombre de un canal).
     Cada addon lleva este mismo archivo, el primero de su .toc. El primero que carga monta el canal y los demás se suman:
       · se entra una sola vez y no se sale mientras lo use algún addon
       · una sola cola de envío para todos (un mensaje cada 1,1 s), para no saltar el antispam
       · no se ve en ninguna ventana de chat, ni sus mensajes ni quién entra o sale
     Cada mensaje empieza por el código de su addon (WGS7;, WGG1;, WGB1;...), así que nadie lee lo de otro.
     Lo único que manda por su cuenta: CNL1;V;addon=versión,...   para avisar si alguien lleva una versión más nueva.
       WargamesCanal / PathwatchCanal / ComunidadWargamesCanal:  Usar(quien)  Soltar(quien)  Enviar(msg)  Indice()  EsSuCanal(nombre)
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local ADDON = ...
if select(4, GetBuildInfo()) ~= 30300 then return end      -- en los demás clientes no se usa
local LIB = 2
local bajo = ADDON:lower()
local NOMBRE = bajo:find("^pathwatch") and "Pathwatch" or (bajo:find("^wargames") or bajo:find("^wgroster")) and "Wargames" or "ComunidadWargames"
local CLAVE = "comunidadwg"      -- para que nadie entre por casualidad con /unirse
local GLOBAL = NOMBRE .. "Canal"

local C = _G[GLOBAL]
if type(C) ~= "table" then C = { lib = 0, quieren = {}, addons = {}, cola = {}, marco = CreateFrame("Frame") }; _G[GLOBAL] = C end
C.addons[ADDON] = (GetAddOnMetadata(ADDON, "Version") or ""):match("^[%d%.]+")
C.quieren[ADDON] = true
if C.lib >= LIB then return end
C.lib, C.nombre = LIB, NOMBRE

local yo = UnitName("player")
local cola, espera, reloj, listo, intentos, siguiente = C.cola, 0, 0, false, 0, 0

function C:EsSuCanal(nombre) return type(nombre) == "string" and nombre:lower() == NOMBRE:lower() end
function C:Indice() local i = GetChannelName(NOMBRE); return (i or 0) > 0 and i or nil end

local function Ocultar()
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		local cf = _G["ChatFrame" .. i]
		if cf then ChatFrame_RemoveChannel(cf, NOMBRE) end
	end
end
local ocultarEn
local function Entrar()
	if not listo or not next(C.quieren) then return end
	if C:Indice() then intentos = 0 return end
	-- si no se puede (diez canales, contraseña de otro), se insiste cada vez menos
	if GetTime() < siguiente then return end
	intentos = intentos + 1
	siguiente = GetTime() + math.min(600, 20 * intentos)
	JoinTemporaryChannel(NOMBRE, CLAVE)
	ocultarEn = GetTime() + 2
end
function C:Usar(quien) self.quieren[quien] = true; Entrar() end
function C:Soltar(quien)
	self.quieren[quien] = nil
	if not next(self.quieren) then
		wipe(cola)
		if self:Indice() then LeaveChannelByName(NOMBRE) end
	end
end

function C:Enviar(msg)
	if not self:Indice() then Entrar() return false end
	msg = msg:sub(1, 255)
	for _, m in ipairs(cola) do if m == msg then return true end end      -- el mismo mensaje no va dos veces
	cola[#cola + 1] = msg
	return true
end

-- ---------------------------------------------------------------- no se ve en el chat

-- Este filtro oculta los tres canales, porque los addons Pathwatch cargan antes que los Wargames
if _G.ComunidadCanalFiltro ~= 2 then
	_G.ComunidadCanalFiltro = 2
	local OCULTO = { wargames = true, pathwatch = true, comunidadwargames = true }
	local function Filtro(_, _, _, _, _, _, _, _, _, _, nombre) return type(nombre) == "string" and OCULTO[nombre:lower()] or false end
	for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL_LIST" }) do
		ChatFrame_AddMessageEventFilter(e, Filtro)
	end
end

-- ---------------------------------------------------------------- versiones

local avisadas = {}
local function MasNueva(a, b)      -- ¿a es más nueva que b?
	local x, y = {}, {}
	for n in a:gmatch("%d+") do x[#x + 1] = tonumber(n) end
	for n in b:gmatch("%d+") do y[#y + 1] = tonumber(n) end
	for i = 1, math.max(#x, #y) do
		local p, q = x[i] or 0, y[i] or 0
		if p ~= q then return p > q end
	end
	return false
end
local function DecirVersiones()
	if not next(C.quieren) then return end
	local linea = "CNL1;V;"
	for a, v in pairs(C.addons) do
		if v ~= "" then
			local t = a .. "=" .. v
			if #linea + #t > 240 then C:Enviar(linea); linea = "CNL1;V;" end
			linea = linea .. t .. ","
		end
	end
	if #linea > 7 then C:Enviar(linea) end
end
local function AlOir(msg, autor)
	if type(msg) ~= "string" or msg:sub(1, 7) ~= "CNL1;V;" or autor == yo then return end
	if WGS then return end      -- la Wargames Suite ya lo hace con su Vigía de versiones
	for a, v in msg:sub(8):gmatch("([%w ]+)=([%d%.]+)") do
		local mia = C.addons[a]
		if mia and #v <= 10 and not avisadas[a .. v] and MasNueva(v, mia) then
			avisadas[a .. v] = true
			DEFAULT_CHAT_FRAME:AddMessage(("|cffffd152%s|r: hay una versión más nueva, la %s (tú llevas la %s)."):format(a, v, mia))
		end
	end
end

-- ---------------------------------------------------------------- canales viejos

-- Las versiones anteriores abrían un canal por addon, y el juego recuerda algunos: se sale de ellos una vez al entrar
local VIEJOS = { campanasguerra = true, centinelagrupos = true, raiderpoints = true, wargamesred = true, wgguias = true, wgbuscador = true }
local function DejarViejos()
	if _G.ComunidadCanalLimpio then return end
	_G.ComunidadCanalLimpio = true
	for _, n in ipairs({ GetChannelList() }) do
		if type(n) == "string" and (VIEJOS[n:lower()] or n:lower():find("^rrxsync%d+$")) then LeaveChannelByName(n) end
	end
end

-- ---------------------------------------------------------------- reloj

local primero, otra
C.marco:RegisterEvent("PLAYER_LOGIN")
C.marco:RegisterEvent("CHAT_MSG_CHANNEL")
C.marco:SetScript("OnEvent", function(_, e, msg, autor, _, _, _, _, _, _, nombre)
	if e == "PLAYER_LOGIN" then
		yo = UnitName("player")
		-- se deja que el juego entre antes en General y Comercio, para no quitarles el número
		primero, otra = GetTime() + 9, GetTime() + 40 + math.random(30)
	elseif C:EsSuCanal(nombre) then AlOir(msg, autor and autor:gsub("%-.*$", "")) end
end)
C.marco:SetScript("OnUpdate", function(_, el)
	espera, reloj = espera - el, reloj + el
	if #cola > 0 and espera <= 0 then
		local i = C:Indice()
		if i then SendChatMessage(table.remove(cola, 1), "CHANNEL", nil, i) else wipe(cola) end
		espera = 1.1
	end
	if reloj < 1 then return end
	reloj = 0
	local t = GetTime()
	if primero and t >= primero then primero, listo = nil, true; DejarViejos() end
	if ocultarEn and t >= ocultarEn then ocultarEn = nil; Ocultar() end
	if listo and not C:Indice() then Entrar() end
	if otra and t >= otra then otra = t + 1800; DecirVersiones() end
end)
