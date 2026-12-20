# Proporciones de Astrub (WAKFU) y sistema de escala del prototipo

**Fecha:** 2026-12-20
**Autor:** subagente de auditoría visual (artista técnico)
**Uso:** solo lectura sobre el proyecto. No se editó ningún script, no se ejecutó Godot ni git.
**Entrega:** este archivo nuevo, `notas/proporciones-astrub.md`.

> **Leyenda de confianza de cada dato**
> - **[M]** medido en píxeles sobre una imagen (indicada) con segmentación de color o rejilla de 10 px.
> - **[D]** documentado en una fuente (constante del renderizador, valor del código del prototipo).
> - **[E]** estimado por inferencia razonada (se explica el método; hay incertidumbre).
> - **[O]** opinión / recomendación de diseño, no un hecho.

---

## 1. Fuentes y método

1. **Fotogramas locales** `fotogramas/frame_001..012.png` (480×853). Los útiles para medir son
   `frame_002`, `frame_008` y `frame_010` (gameplay a pantalla completa). Los demás son mapa del
   mundo o enciclopedia con la escena en miniatura.
2. **Capturas reales de Astrub** descargadas a `C:\Users\danie\AppData\Local\Temp\opencode\astrub\`
   desde la wiki de WAKFU (`wakfu.fandom.com`, API pública) **solo para medirlas**:
   `astrub1.png` (493×322), `astrub2.png` (590×430), `astrub3.png` (493×352) son capturas in-game;
   `astrub_ciudad_mapa.png`, `astrub_completo.png` y `astrub_mapa.png` son el minimapa de Astrub.
   **No se copió ningún recurso de Ankama al proyecto.**
3. **Notas previas del proyecto**: `notas/escala-wakfu.md` y `notas/mundo-wakfu.md` (leídas).
   De ellas se reutiliza la celda de Wakfu **86×43 px** [D, renderizador MIT `jac3km4/vakfu`:
   `CELL_WIDTH=86`, `CELL_HEIGHT=43`] y la proyección **2:1**.
4. **Código del prototipo** (solo lectura): `scripts/tablero.gd`, `scripts/mapas.gd`, `project.godot`.
   Ventana **1280×800** [D], filtro nearest [D].
5. **Medición**: PowerShell + `System.Drawing` (cajas delimitadoras por máscara de color y
   recortes ampliados con rejilla), más inspección visual de los recortes.

**Método para pasar a celdas:** `valor_en_celdas = píxeles / ancho_de_celda`. Para los fotogramas uso
la estimación central de celda = **43 px** (la misma de `escala-wakfu.md`); por eso todo lo expresado
en `lx` a partir del vídeo es **[E]** y lleva rango.

---

## 2. Medidas de referencia (WAKFU / Astrub)

### 2.1 La celda

| Dato | Valor | Tipo |
|---|---|---|
| Celda del cliente WAKFU | **86 px de ancho × 43 px de alto** (2:1) | [D] |
| Celdas visibles a 1920 px de ancho | 22,3 | [D] (86 px) |
| Celdas visibles a 1280 px de ancho | **14,9** | [D] (86 px) |
| Zoom del vídeo local | celda ≈ 43 px → **≈ 2× respecto a 1:1** | [E] (rango 25–45 px) |

### 2.2 Personajes, criaturas y props (fotogramas)

Medido sobre recortes ampliados con rejilla de 10 px; la celda se estima en 43 px.

| Elemento | Píxeles | En lx (celda 43) | Tipo |
|---|---|---|---|
| Personaje jugador, alto | 52–65 | **1,2–1,5** | [M] px / [E] lx |
| Personaje jugador, ancho visible | 24–35 | **0,55–0,8** | [M] px / [E] lx |
| Relación de aspecto del personaje (ancho/alto) | ≈ 0,4–0,65 (mediana ≈ 0,55) | — | [M] |
| Oveja pequeña | 24×29 | 0,56×0,67 | [M] px / [E] lx |
| Oveja grande | 65–70 | 1,5–1,6 | [M] px / [E] lx |
| Edificio de piedra (`frame_002`, arriba a la derecha) | **≥ 206×321** (se sale por arriba) | **≥ 4,8 × 7,5** | [M] px / [E] lx |
| Altura del edificio / personaje | ≥ 321 / 55 | **≥ 5,9×** | [M] |
| Estatua de piedra (`frame_010`) | 72×147 | **1,7×3,4** | [M] px / [E] lx |
| Estatua / personaje | 147 / 63 | **2,3×** | [M] |
| Árbol (copa, `frame_002`) | ≈ 100–150 de alto | **2,3–3,5** | [E] visual |
| Camino de tierra (ancho perpendicular) | 47–54 | **1,1–1,3** | [M] px / [E] lx |
| Calzada de piedra principal | 98 | **2,3** | [M] px / [E] lx |

### 2.3 Edificios y puertas (capturas de Astrub in-game)

`astrub1.png` y `astrub2.png` muestran muros de piedra, vallas de madera, puertas y personajes.

| Elemento | Medida relativa | En lx (si personaje = 1,3) | Tipo |
|---|---|---|---|
| Altura del muro de piedra / personaje | ≥ 5× (se sale del encuadre) | **≥ 6,5** | [E] visual |
| Puerta de madera / personaje | ≈ 1,7–2,5× | **2,2–3,2** (monumental) | [E] visual |
| Puerta de casa corriente / personaje | ≈ 1,4–1,8× | **1,9–2,4** | [E] (diseño) |
| Ventana / personaje | ≈ 0,4–0,5× de alto | **0,5–0,7** | [E] (diseño) |

La incertidumbre viene de que no hay una rejilla de celdas visible en estas capturas: se mide
contra la altura del personaje, y luego se convierte a lx suponiendo personaje = 1,3 lx.
El minimapa de la ciudad (`astrub_ciudad_mapa.png`) se usó solo para confirmar la estructura
general: una retícula densa de manzanas con un río y un puerto al este, y varias plazas abiertas.

### 2.4 Síntesis del modelo de escala de WAKFU/Astrub

Lo que dicen los números, en una frase: **el personaje mide poco más del ancho de una celda
de alto (≈ 1,3 lx), pero los edificios, árboles y estatuas miden varias celdas**. El mundo está construido a
escala de arquitectura, no de sprite.

- Personaje ≈ **1,2–1,5 lx** de alto y **0,55–0,8 lx** de ancho.
- Edificio urbano ≈ **6–8 lx** de alto (2–3 plantas + tejado); puerta ≈ **2–3 lx**.
- Árbol ≈ **2,5–3,5 lx**; estatua/prop grande ≈ **3,4 lx**.
- Camino ≈ **1,2 lx** de arte (2 celdas transitables); calzada ≈ **2,3 lx**.
- Cámara ortográfica 2:1: no hay perspectiva; a 1280 px se ven ≈ 15 celdas.

---

## 3. El prototipo actual: qué hay y por qué no se parece

### 3.1 Constantes del código

| Constante | Valor | Fuente |
|---|---|---|
| `RELACION_ISO` | 0,5 (2:1) | `tablero.gd` [D] |
| `celdas_visibles` (exploración) | 18 | `tablero.gd` [D] |
| `CELDA_ANCHA_MIN/MAX` | 36 / 86 px | `tablero.gd` [D] |
| `ESCALA_JUGADOR` | 1,4 | `tablero.gd` [D] |
| `ESCALA_MONSTRUO` | 1,15 | `tablero.gd` [D] |
| `ESCALA_NPC` | 1,05 | `tablero.gd` [D] |
| Sprites de personaje | Pipoya 32×32 (visible ≈ 26×31) | [M] sobre el PNG |
| Tiles de suelo | Kenney 16×16 | [M] sobre el PNG |
| Ventana | 1280×800 | `project.godot` [D] |

Con 1280 px y 18 celdas: **lx = 71,1 px**, ly = 35,6 px.

### 3.2 Tamaño real de cada elemento dibujado (a lx = 71,1)

Fórmulas: el sprite de personaje se dibuja en un cuadrado de `round(lx × ESCALA)`; su parte visible
es 31/32 de alto y ≈ 26,5/32 de ancho. La casa agrupa celdas "C" y usa `muro = 0,45 + plantas`
(plantas = 3 si la huella supera 2×2 ⇒ **todas** las casas del mapa tienen 3 plantas) y
`tejado = clamp(0,55 + 0,14 × lado_menor, 0,7, 1,4)`. La puerta mide 0,28 de la arista de una celda;
la arista de una celda iso mide `lx × √0,3125 = 0,559 lx`.

| Elemento | Valor actual (px) | En lx | Comparación con WAKFU |
|---|---:|---:|---|
| Jugador (visible) | ≈ 97 × 83 | **1,36 × 1,16** | alto OK (1,2–1,5); **ancho 1,5–2×** (0,55–0,8) |
| NPC (visible) | ≈ 73 | 1,02 | algo bajo |
| Monstruo (visible) | ≈ 79 | 1,12 | OK para monstruo mediano |
| Árbol (atlas 16×16) | 74,7 | **1,05** | **3× más bajo** (2,5–3,5) |
| Roca / roca grande | 51 / 57 | 0,72 / 0,80 | bajo |
| Seto | ≈ 48 | ≈ 0,68 | bajo |
| Puerta | 54 × **11** | **0,76 × 0,16** | **2,5–4× más baja y 3–4× más estrecha** |
| Ventana | 33 × 16 | 0,46 × 0,22 | 65–85 % del alto objetivo, pero la mitad de ancho |
| Altura de planta | 71 | **1,00** | objetivo 1,6–2,0 (hoy `z0 = 0,24 + planta × 1,0`) |
| Casa (total: muro + tejado) | 314–334 | **4,42–4,70** | **55–70 % de la altura objetivo** (6,5–8) |
| Fracción de tejado de la casa | 69–89 / 314–334 | **22–27 %** | en WAKFU el tejado pesa más |
| Huella máxima de casa | 5×5 celdas | 5×5 | huella comparable; falta altura y fachada detallada |
| Calle del mapa | 2–3 celdas de ancho | 2–3 | en el rango correcto (2–3) |
| Plaza/banda abierta | 27×4 celdas | 27×4 | ancha, pero vacía |
| Ciudad amurallada | 27×21 celdas | 27×21 | comparable en tamaño |
| Ocupación del recinto | **129 celdas C / 531 (C+V)** | **24,3 % casas** | muy bajo; Astrub es un mosaico denso |

### 3.3 Diagnóstico: por qué no se parece a WAKFU (con medidas)

1. **El personaje es ancho, no alto.** Aspecto 0,84 (Pipoya 26/31) frente a una mediana ≈ 0,55
   medida en los fotogramas: un 30–50 % más ancho. Cabeza enorme de 32×32 escalada 3,1×. [M]
2. **Las puertas son rendijas.** 0,76 lx de alto (0,56× el personaje) y 0,16 lx de ancho. En WAKFU
   una puerta normal mide 1,5–2× el personaje y ocupa casi toda la arista de una celda (0,45–0,55 lx).
   Una puerta no puede superar 0,559 lx en una fachada de una celda: el diseño actual usa solo el
   28 % de esa arista. [M/D]
3. **Las casas son bajas y todas iguales.** 4,4–4,7 lx (≈ 3,3× el personaje) frente a 6–8 lx
   (≥ 5×). Además `plantas` vale siempre 3, así que no hay casas de una o dos plantas; el tejado
   solo es el 22–27 % del total. [D/M]
4. **La vegetación es de juguete.** Árbol de 1,05 lx (0,77× el personaje) frente a 2,5–3,5 lx
   (≈ 2× el personaje). Un árbol de 16×16 px escalado a 75 px no tiene hojas legibles. [M/E]
5. **No existe la capa de props grandes.** En Astrub hay estatuas de 3,4 lx, postes, vallas,
   carros, fuentes, cajas. El prototipo no dibuja nada mayor de 1,05 lx salvo las casas. Por eso
   todo se ve plano: nada tapa a nada y no hay oclusión que dé profundidad. [M/E]
6. **El suelo está estirado, no dibujado en iso.** El tile de hierba de Kenney es un cuadrado liso
   de 16×16 (verificado: es color plano) que se cizalla sobre un rombo de 71 px: cada píxel de arte
   pasa a 4,4 px de pantalla. WAKFU pinta ≈ 86 px de detalle por celda. Es ≈ 5× menos detalle por
   celda. [M/D]
7. **La ciudad está vacía.** 402 celdas de pavimento frente a 129 de casa dentro del recinto:
   **75,7 % de pavimento**. Las "plazas" son bandas de 27×4 celdas sin nada dentro (filas y=24–27,
   y=32, y=38–39). Astrub es un mosaico de edificios, calles estrechas y plazas con props. [D/M]
8. **Se mezclan tres lenguajes visuales**: pixel art de 16 px (Kenney), pixel art chibi de 32 px
   (Pipoya) y geometría vectorial con sombras elípticas (casas, matas, rocas). WAKFU es un solo
   estilo pintado. La mezcla se nota más que cualquier valor de escala. [O]
9. **La cámara está algo más lejos que la referencia.** 18 celdas a 1280 px (lx 71) frente a las
   14,9 celdas que daría WAKFU a 1280 con celda 86. No es el problema principal, pero al alejar
   se pierden los props pequeños. [D/M]

Lo que **sí** está en escala correcta: el alto del personaje (1,36 lx), el tamaño de la celda en
combate (64–72 px) y el ancho de calles en celdas (2–3). El problema es la **relación props/casa/
personaje**, no el tamaño del personaje.

---

## 4. Sistema de escala propuesto (en lx = ancho de celda)

**Regla base:** `1 lx = ancho de una celda`; alto del rombo = 0,5 lx. `1 lx = 86 px` a escala 1:1
de WAKFU. Todos los valores son **[O] propuesta**, anclados en las medidas de la sección 2.

### 4.1 Unidad de referencia

| Rol | Valor objetivo |
|---|---|
| Personaje jugador (adulto) | **1,30–1,40 lx** alto × **0,55–0,65 lx** ancho |
| Celda (rombo) | 1,00 lx ancho × 0,50 lx alto |

### 4.2 Tabla maestra

| Elemento | Valor objetivo (lx) | px a 86 | Notas |
|---|---:|---:|---|
| **Jugador** | 1,35 alto × 0,60 ancho | 116×52 | silueta; la cabeza no debe pasar del 40 % del alto |
| **NPC** | 1,15–1,40 alto | 99–120 | mismos límites que el jugador |
| **Monstruo pequeño** (oveja, piwi) | 0,50–0,80 | 43–69 | ocupa parte de la celda |
| **Monstruo mediano** (gobball, larva) | 1,00–1,40 | 86–120 | 1–2 celdas |
| **Monstruo grande / jefe** | 2,20–3,20 | 189–275 | 2–4 celdas; debe ocultar parte del entorno |
| **Árbol** | 2,50–3,50 alto; copa 1,60–2,40 ancho; tronco 0,15–0,25 | 215–300 | copa que solape 2 celdas |
| **Arbusto / seto** | 0,50–0,90 | 43–77 | transitable por encima si es decorativo |
| **Roca** | 0,40–0,90 | 34–77 | |
| **Peñasco / acantilado** | 1,10–1,60 | 95–138 | |
| **Flores / matas** | 0,15–0,35 | 13–30 | |
| **Casa — huella** | 2×2 (choza) · 3×3–4×3 (casa) · 5×4–6×5 (edificio) | — | en celdas del mapa |
| **Casa — planta** | 1,60–2,00 de alero | 138–172 | por planta |
| **Casa — altura total** | 3,0–3,8 (1 planta) · 4,6–5,8 (2) · **6,2–7,8** (3) | 258–688 | incluye tejado |
| **Tejado** | 1,40–1,80 | 120–155 | 25–35 % de la altura total |
| **Puerta normal** | **1,90–2,40 alto × 0,45–0,55 ancho** | 163–206 × 39–47 | 1,4–1,8× el personaje; ocupa 80–98 % de la arista de la celda |
| **Puerta monumental** | 2,60–3,20 alto × 0,55–1,00 ancho | 224–275 | murallas, templos |
| **Ventana** | 0,55–0,70 alto × 0,30–0,45 ancho | 47–60 × 26–39 | |
| **Calle de tierra (arte)** | 1,20 | 103 | transitable 2 celdas |
| **Calzada de piedra** | 2,30–3,00 | 198–258 | |
| **Avenida** | 3,00–4,00 | 258–344 | |
| **Plaza mínima** | 8,00 | 688 | 8 lx de diámetro |
| **Plaza mayor** | 15,00–27,00 | 1290–2322 | la actual banda de 27 es válida como ancho máximo |
| **Desnivel por nivel de elevación** | 0,23 | 20 | unidad de elevación del cliente WAKFU (10 px a 1:1) [D] |
| **Profundidad de edificio** | 2–5 celdas | — | huella en el eje de fondo |
| **Profundidad de copa de árbol** | 1–2 celdas | — | para que ocluya |
| **Cámara (escritorio 1280)** | **15 celdas visibles** (lx ≈ 85) · rango efectivo 15–18 por el tope de 86 px | 86 | reproduce la escala 1:1 de WAKFU |
| **Cámara (1920)** | 22 celdas visibles | 86 | mismo lx |
| **lx mínimo legible** | 48 px | — | por debajo, el pixel art de 16 px se rompe |

### 4.3 Reglas de composición que acompañan a la escala

1. **Una capa, una densidad.** Si el suelo es de 64×64 px nativos, los props no pueden ser de
   16×16. Elegir una resolución base (propongo **celda de 64–86 px de ancho en pantalla** para
   exploración, con arte nativo ≥ 64 px) y no mezclar. [O]
2. **Sombra y contacto.** Todo prop alto necesita sombra en el rombo y una base que toque el suelo;
   hoy las sombras elípticas son iguales para todos, sin importar la altura. [O]
3. **Oclusión intencionada.** Un árbol debe tapar al personaje al pasar por detrás; una casa alta
   debe ocultar la calle de atrás. Es lo que da la sensación 2.5D. Con props de 1 lx no ocurre.
4. **Densidad.** Mantener ≈ 25–60 props pequeños por pantalla (como ahora, que ya hay ~0,08
   props/celda), pero añadir **2–5 props grandes por pantalla** (árboles, estatuas, puestos,
   carros) junto a plazas y bordes de camino. La densidad no es el problema; falta la capa grande.
5. **Plazas con contenido, no bandas.** La plaza de 27×4 debe convertirse en 2–3 plazas de 8–12 lx
   con fuente, árboles, puestos y bancos; el resto, casas o jardines.

---

## 5. ¿Es adecuado el pixel art actual?

**Veredicto [O]:** sirve para una identidad "pixel art isométrico" propia, pero **no** para
parecerse a WAKFU tal como está. Las razones son medibles:

- El tile de hierba de Kenney es **plano** (16×16 de un solo color): a 4,4–5,3× no aporta textura.
- El personaje de Pipoya es **chibi cuadrado** (26×31 visible): no hay sitio para piernas largas
  ni silueta esbelta propias de WAKFU.
- El atlas de Kenney es de 16×16: un árbol de una celda no puede dar una copa de 2 lx sin verse
  como un borrón (≈ 11 px de pantalla por píxel de arte).
- Mezclar 16, 32 y vectorial no da un estilo coherente.

Se puede seguir en pixel art si se acepta que el resultado será "pixel art iso", no "WAKFU". Si el
objetivo es WAKFU, el camino es subir la resolución nativa y unificar.

---

## 6. Plan de sustitución gradual (sin tocar scripts; solo assets y, más adelante, constantes)

> Los enlaces son a packs de terceros con licencias compatibles. **Nunca** usar recursos de
> WAKFU/Ankama. Verificar la licencia del archivo concreto antes de incorporarlo.

### Fase 0 — Solo constantes y composición (no cambia assets)

- `celdas_visibles = 15` (lx 85 a 1280) para reproducir la escala 1:1 de WAKFU.
- Puerta a ≈ 1,9 lx de alto y 0,5 lx de ancho; ventana a 0,6×0,35; tejado 1,2–1,6 lx.
- Altura por planta 1,8 lx para que 2 plantas + tejado queden en ≈ 5,1 lx y 3 en ≈ 6,9 lx.
- Variar `plantas` por huella: 1 planta para casas de ≤ 3 celdas, 2 para 3×3, 3 para ≥ 4×4.
- Árboles a 2,5–3 lx (aunque el atlas se vea borroso: es provisional).
- Llenar las bandas de plaza vacías con props y jardines.

### Fase 1 — Suelo (primer cambio de assets)

| Opción | Licencia | Uso |
|---|---|---|
| **Kenney Isometric Tiles Landscape / City** | CC0 1.0 | suelo iso 2:1, agua, caminos, parches |
| **FLARE Isometric Tiles** (OpenGameArt) | CC0 | alternativa coherente |
| **basic isometric tiles 128×128** (OGA) | CC0 | suelo de alta resolución |
| **Isometric city** (OGA) | CC0 | ciudad |
| CraftPix free "Simple Isometric Level Tilesets" | licencia de freebie: uso comercial sí, **no redistribuir** los PNG | solo si se acepta esa restricción |

Criterio: el rombo de suelo debe ser nativo (2:1) y de ≥ 64 px de ancho, no un cuadrado cizallado.

### Fase 2 — Vegetación y props naturales

| Opción | Licencia |
|---|---|
| **Free isometric plants-pack** (OGA) | **CC0** |
| **Kenney Isometric Tiles Landscape** | CC0 |
| **isometric trees** (OGA) | CC-BY-SA 3.0 (evitar si el proyecto no quiere share-alike) |

Árboles de 2–3,5 lx, arbustos de 0,5–0,9, rocas de 0,4–1,2.

### Fase 3 — Edificios y murallas

| Opción | Licencia | Nota |
|---|---|---|
| **Kenney Isometric Tiles Buildings / City** (128 assets) | CC0 | modular, estilo limpio |
| **Isometric 64x64 Medieval Building Tileset** (OGA) | CC-BY 3.0 | atribución |
| **Isometric 64x64 Outside Tileset** (OGA) | CC-BY 3.0 | atribución |
| **Isometric Medieval City Sim Assets** (OGA) | CC-BY 3.0 | ciudad |
| CraftPix free isometric tilesets | freebie: comercial sí, no redistribuir | |

Casa objetivo: huella 3×3–5×4, altura 6–8 lx, puerta 2,0×0,5, ventanas 0,6×0,35.

### Fase 4 — Personajes y criaturas

| Opción | Licencia | Nota |
|---|---|---|
| **Isometric Hero and Heroine** (OGA) | CC-BY 3.0 | pensado para iso |
| **Isometric Hero and Creatures** (OGA) | CC-BY 3.0 | monstruos |
| **Warrior (Animated Character, Isometric)** (OGA) | CC-BY 3.0 | hay variantes Archer/Wizard del mismo autor: verificar cada licencia |
| **Isometric Classic Hero + Tiles (32×32)** (OGA) | CC0 | opción sin atribución |
| **FLARE Avatar Clothes** (OGA) | CC-BY-SA 3.0 | modular; cuidado con share-alike |
| Pipoya (actual) | términos propios; consultar pipoya.itch.io | no es CC0 |

Criterio: sprite de al menos 32×48 (mejor 48×64), silueta esbelta (aspecto ≤ 0,65), 8
direcciones con espejo.

### Fase 5 — Props urbanos y detalle

- **Kenney Isometric Tiles City** (CC0): farolas, bancos, macetas.
- **Isometric Painted Game Assets** (OGA, CC0): props pintados.
- Vallas, barriles, cajas, fuentes, carteles: cualquiera de los packs CC0 anteriores.
- Objetivo: 2–5 props grandes visibles por pantalla, no solo tufts de 0,3 lx.

### Documentación de licencias (resumen)

| Licencia | Qué exige | Aceptable en el proyecto |
|---|---|---|
| **CC0 1.0** (Kenney, FLARE, varios OGA) | nada; atribución opcional | sí |
| **CC-BY 3.0** (OGA medieval, héroes) | atribución visible en créditos | sí, anotar autor y enlace |
| **CC-BY-SA 3.0** (árboles, FLARE avatar) | atribución + compartir derivados con la misma licencia | solo si se acepta share-alike |
| **CraftPix freebie** | uso comercial sí; prohibido redistribuir los PNG | sí dentro del juego; no subir assets sueltos |
| **Pipoya** | términos del pack original | revisar antes de distribuir |
| **WAKFU/Ankama** | copyright | **nunca** |

### Regla de mezcla

No mezclar dos packs de distinta densidad nativa en la misma capa. Orden recomendado de
sustitución: **suelo → vegetación → edificios → personajes → props**, porque cada fase se apoya
en la anterior y el suelo es lo que más superficie ocupa.

---

## 7. Resumen ejecutivo

- **Medido (px) con lx estimado** (celda 43): celda de WAKFU 86×43 px 2:1 [D]; personaje 52–65 px
  ≈ 1,2–1,5 lx de alto y 0,55–0,8 de ancho; edificio de Astrub ≥ 321 px ≈ 7,5 lx; estatua 147 px
  ≈ 3,4 lx; camino 47–54 px ≈ 1,2 lx; calzada 98 px ≈ 2,3 lx; puerta monumental ≈ 2× el personaje.
- **Medido en el prototipo:** con 18 celdas a 1280 px (lx 71): personaje 1,36×1,16 lx; puerta
  0,76×0,16; ventana 0,46×0,22; casa 4,4–4,7 (todas de 3 plantas); árbol 1,05; roca 0,72; ciudad
  27×21 con 75,7 % de pavimento.
- **El mayor desajuste no es el personaje**, es la relación entre personaje y arquitectura: puerta
  ×0,4 de lo que debería, casa ×0,6, árbol ×0,35, y props grandes ausentes (0 frente a 2–5 por
  pantalla en la referencia).
- **Recomendación prioritaria [O]:** (1) subir tejado/puerta/ventana y altura de casa; (2) árboles
  de 2,5–3,5 lx; (3) cámara a 15 celdas; (4) plaza llena de props; (5) sustituir el suelo por tiles
  iso nativos de ≥ 64 px. El estilo pixel art actual puede mantenerse si se acepta su identidad;
  para acercarse a WAKFU hay que subir la resolución nativa y unificar la dirección de arte.

---

## 8. Qué es medido, qué es estimado y qué es opinión

| Afirmación | Confianza |
|---|---|
| Celda 86×43 y proyección 2:1 | **[D]** fuente previa (renderizador) |
| Tamaños en px de personaje, edificio, estatua, caminos, ovejas | **[M]** sobre fotogramas |
| Conversión de esos px a lx | **[E]** depende del zoom (celda 25–45; central 43) |
| Alturas de casa/puerta/ventana actuales | **[M/D]** derivadas del código de `tablero.gd` |
| Huellas de casa y ocupación de la ciudad | **[M]** contadas sobre `MAPA_PRINCIPAL` |
| Ratios de Astrub de muro y puerta | **[E]** a ojo sobre capturas, contra el personaje |
| Valores objetivo de la tabla de escala | **[O]** propuesta de diseño anclada en las medidas |
| Licencias de los packs recomendados | **[D]** verificadas en sus páginas (Kenney, OGA, CraftPix) |

*Las capturas de Astrub se usaron solo para medir y se guardaron en la carpeta temporal,
fuera del proyecto. No se modificó ningún script ni se ejecutó Godot/git.*
