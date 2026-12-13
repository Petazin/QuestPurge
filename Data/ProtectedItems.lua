-- Lista blanca de objetos marcados como "Protegidos" por defecto.
-- Se trata de reliquias útiles, llaves permanentes de mazmorra/banda o disfraces
-- que WoW marca como objeto de misión o de evento pero que NO deben destruirse.
local _, ns = ...

ns.DefaultProtectedItems = {
    -- Disfraces y utilidades permanentes
    [5462]  = true, -- Vara de transformación de Dartol (Disfraz de fúrbolg)
    [10699] = true, -- Zarza de Yeh'kinya (Invocación de espíritu / Zul'Gurub)
    [13544] = true, -- Esencia espectral (Hablar con fantasmas en Caer Darrow)
    [21986] = true, -- Estandarte de provocación (Tier 0.5 / UBRS-LBRS-BRD-Scholo-Strat)

    -- Amuletos, sellos y quintasencias de bandas (Attunements Classic/Forever)
    [12344] = true, -- Sello de ascensión (Llave de UBRS)
    [12846] = true, -- Comisión del Alba Argenta (Piedras de la Plaga)
    [16309] = true, -- Amuleto de dracofuego (Acceso a Guarida de Onyxia)
    [17333] = true, -- Quintaesencia ácuea (Runas de Núcleo de Magma)
    [22754] = true, -- Quintaesencia eterna (Runas permanentes de Núcleo de Magma)

    -- Llaves permanentes de mazmorras y eventos
    [6893]  = true, -- Llave del taller (Gnomeregan)
    [7146]  = true, -- Llave Escarlata (Monasterio Escarlata)
    [9240]  = true, -- Maza de Zul'Farrak (Invocar a Gahz'rilla)
    [11000] = true, -- Llave de Forjatiniebla (Profundidades de Roca Negra)
    [12382] = true, -- Llave de la ciudad (Stratholme)
    [13704] = true, -- Llave esqueleto (Scholomance)
    [17191] = true, -- Cetro de Celebras (Atajo de Maraudon)
    [18249] = true, -- Llave creciente (La Masacre)
}
