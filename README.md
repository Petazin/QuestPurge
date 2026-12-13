# QuestPurge (`/qp`)

Addon independiente para **World of Warcraft Forever (`Interface: 16001`)** diseñado para auditar tus bolsas y banco e identificar al instante qué objetos de misión pertenecen a tus misiones activas y cuáles están ocupando espacio sin uso.

---

## Características Principales

- **100% Standalone (Sin dependencias):** Funciona de forma autónoma sin necesitar Questie ni ningún otro addon de misiones, integrando detección nativa con `C_QuestLog`, búsqueda léxica en textos de misión, lista blanca de reliquias y aprendizaje automático en caché local (además de puente opcional pasivo si `QuestieDB` está presente).
- **Prioridad Bolsas + Auditoría Secundaria de Banco:** Los contadores principales y el botón del minimapa reflejan únicamente tus bolsas activas y llavero; al visitar un banquero guarda una instantánea ligera para consultar también tus ítems de misión almacenados.
- **Radar en Tooltips:** Al pasar el cursor sobre cualquier objeto en bolsas o banco indica en el tooltip si corresponde a una misión activa (con progreso), si inicia una misión nueva, si es un huérfano seguro de limpiar y si **se puede vender al mercader o comerciar/subastar** (con su precio).
- **Insignias Duales en Bolsas:** Soporte automático y libre de *taint* tanto para las **bolsas nativas de Blizzard** (incluyendo bolsa unificada) como para **Bagnon**, distinguiendo con una moneda dorada los huérfanos vendibles de los que solo sirven para destruir.
- **Panel Inspector (`/qp`):** Ventana arrastrable y redimensionable con buscador en tiempo real y 5 pestañas (`Limpiar`, `En Misión`, `Inician (!)`, `Banco`, `Protegidos`).
- **Interacciones Seguras:**
  - `Clic Izquierdo`: Abre la misión activa asociada en el registro de misiones.
  - `Shift + Clic Izquierdo`: Marca/desmarca un ítem como `* Protegido` para conservarlo siempre.
  - `Alt + Clic Izquierdo` (fuera de combate): Recoge el objeto al cursor desde su casilla exacta para destruirlo o depositarlo en el banco sin errores de protección.

## Comandos de Chat

- `/qp` o `/questpurge`: Abre o cierra la ventana del auditor.
- `/qp scan`: Fuerza un reescaneo completo y abre la ventana.
- `/qp overlays`: Activa o desactiva las insignias visuales sobre las casillas de las bolsas.
- `/qp reset`: Centra y restaura el tamaño predeterminado de la ventana.
