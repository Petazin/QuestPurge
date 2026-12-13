# Historial de Cambios — QuestPurge

## [1.1.3] - 2026-12-12

### Corregido
- **Claridad visual entre venta a mercader vs. objeto comerciable (`Las instrucciones del Paria` y `Cristal de poder rojo`):**
  - `BagOverlay.lua`: La insignia de moneda dorada se muestra únicamente cuando el huérfano tiene valor real de venta en mercader (`isSellable == true`), manteniendo la `X` en objetos sin precio de venta como `Las instrucciones del Paria` (`17781`).
  - `Locales/enUS.lua`: El tooltip aclara `"Sin venta a mercader • No ligado (Comerciable / Subasta)"` cuando `isTradeable` es verdadero sin valor de NPC.
  - `Data/StaticQuestItems.lua`: Añadidos los cristales de poder de Un'Goro (`11184`, `11185`, `11186`, `11188` -> `4284`) y `17781` (`7067` *Las instrucciones del paria*) para detección autónoma aunque no tengan `classID == 12`.

## [1.1.2] - 2026-12-12

### Corregido
- **Falso positivo de comerciable en objetos ligados de misión (ej. `Las instrucciones del paria`):**
  - `BagScanner.lua`: Restringido `isTradeable` únicamente a objetos no ligados cuyo `bindType` sea `0` (Sin ligado), `2` (BoE) o `3` (BoU), excluyendo explícitamente `bindType == 4` (Objeto de misión) aunque `C_Item.IsBound` devuelva `false`.

## [1.1.1] - 2026-12-12

### Corregido
- **Detección de objetos de misión comerciables / vendibles en AH (ej. `Cristal de poder rojo`):**
  - `BagScanner.lua`: Ahora consulta `C_Item.GetItemInfo(itemInfo.hyperlink or itemID)` y verifica el estado real de ligado mediante `C_Item.IsBound(ItemLocation:CreateFromBagAndSlot(bag, slot))` cuando `itemInfo.isBound` llega `nil` en Classic/Forever.
  - `BagOverlay.lua`: Muestra también el icono de moneda dorada para huérfanos no ligados (`isTradeable`) que pueden venderse en la Casa de Subastas o comerciarse.
  - `InspectorFrame.lua` e `Init.lua`: Añadido aviso en chat al recoger un objeto comerciable y ampliado `/qp debug` para mostrar `sellPrice`, `hasNoValue`, `isBound`, `bindType`, `isSellable` e `isTradeable`.

## [1.1.0] - 2026-12-12

### Añadido
- **Detección y Avisos de Ítems de Misión Vendibles y Comerciables:**
  - `BagScanner.lua` y `Classifier.lua` ahora evalúan `vendorPrice` (`C_Item.GetItemInfo`), `hasNoValue` e `isBound` (`C_Container.GetContainerItemInfo`), calculando el valor total vendible por objeto y el oro total recuperable de huérfanos en bolsas.
  - `TooltipHook.lua`: Avisa explícitamente en el tooltip cuando un objeto de misión se puede vender al mercader (destacando *"¡No lo destruyas! Vendible al mercader por X"* en huérfanos) o cuando no está ligado (*Comerciable / Subastable*).
  - `BagOverlay.lua`: Los huérfanos que se pueden vender muestran un icono de **moneda dorada** (`UI-GoldIcon`) directamente en la bolsa para distinguirlos de la `X` de destruir.
  - `InspectorFrame.lua` y `MinimapButton.lua`: Muestran etiquetas `[Vendible: X]`, `[Comerciable/AH]`, resumen de valor vendible recuperable y advertencia en chat si se recoge un ítem vendible con `Alt + Clic`.

## [1.0.1] - 2026-12-12

### Corregido
- **Detección de herramientas y entregables sin contador (`Espada de entrenamiento de Linken` / `Un secreto bien guardado`):**
  - Corregida la firma de consulta opcional en `Data/StaticQuestItems.lua` hacia `QuestDB.Get(questID, campo)` e `ItemDB.Get(itemID, campo)` (sin pasar `self` como primer argumento), añadiendo también lectura de `objectives[3]`.
  - Corregida la lectura de textos en `Core/QuestScanner.lua` usando `GetQuestLogQuestText(logIndex)` directamente en WoW Forever (`16001`).
  - Añadido normalizador UTF-8 de tildes/ñ (`ns.NormalizeText`) y fallback léxico por palabras significativas en `Core/Classifier.lua` para reforzar la detección 100% independiente de Questie.
  - Añadido el comando `/qp debug <nombre|id>` para diagnóstico en chat.

## [1.0.0] - 2026-12-12

### Añadido
- Estructura inicial del addon para WoW Forever (`## Interface: 16001`) con localización en español (`esES`/`esMX`) e inglés (`enUS`).
- `QuestScanner.lua`: Indexación reactiva mediante `C_QuestLog` (`GetInfo`, `GetQuestObjectives`, `IsComplete`), soporte de ítems especiales del registro y caché de textos de misión con guarda anti-reentrada.
- `BagScanner.lua`: Escaneo prioritario de bolsas equipadas (`0..4`, Llavero `-2`) y captura secundaria de instantánea del banco (`-1`, `5..11`) en `QuestPurgeCharDB`.
- `Classifier.lua`: Clasificación determinista en 6 estados (`COMPLETED_ORPHAN`, `INACTIVE_ORPHAN`, `STARTS_QUEST`, `ACTIVE_OBJECTIVE`, `ACTIVE_TOOL`, `PROTECTED`) con tolerancia a caché fría de ítems.
- `Data/ProtectedItems.lua` y `Data/StaticQuestItems.lua`: Whitelist de reliquias/llaves permanentes, tabla estática propia, aprendizaje automático local y puente opcional sin dependencias hacia `QuestieDB`.
- `UI/TooltipHook.lua`: Integración mediante `TooltipDataProcessor.AddTooltipPostCall` con guardas para valores secretos (`issecretvalue`).
- `UI/BagOverlay.lua`: Adaptadores duales libres de *taint* para bolsas nativas de Blizzard (`ContainerFrame1..13`, `ContainerFrameCombinedBags`) y `Bagnon`.
- `UI/InspectorFrame.lua` y `UI/MinimapButton.lua`: Ventana flotante `/qp` con 5 pestañas, buscador, pool de filas reutilizable, acciones seguras (`Clic`, `Shift+Clic`, `Alt+Clic`) y botón de minimapa LDB.
