-- Ajustes regionales para español (esES y esMX)
local _, ns = ...
local locale = GetLocale()
if locale ~= "esES" and locale ~= "esMX" then
    return
end

-- Las cadenas principales en español ya están definidas en ns.L_ES.
-- Aquí se pueden añadir matices específicos entre esMX y esES si fuera necesario.
if locale == "esMX" then
    ns.L.TT_STARTS_QUEST = "Inicia misión: %s (Clic derecho para aceptar)"
end
