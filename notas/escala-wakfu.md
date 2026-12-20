# Escala de referencia de Wakfu para calibrar el prototipo

Analista de referencias visuales · 2026-12-20
Fuentes: fotogramas locales `fotogramas/frame_001.png … frame_012.png` (480×853),
capturas oficiales de WAKFU en Steam a 1920×1080 (1:1) y el renderizador de mapas
open-source `jac3km4/vakfu` (MIT, reverse engineering del cliente real).

> Leyenda de cada dato:
> **[MEDIDO]** = medición de píxeles sobre las imágenes (script propio, System.Drawing).
> **[DOCUMENTADO]** = constante sacada de código fuente del renderizador de Wakfu.
> **[ESTIMADO]** = inferencia razonada con incertidumbre (se explica el método).
> **[OPINIÓN]** = recomendación de diseño, no un hecho.

---

## 1. Método

1. Leí los 12 fotogramas con la herramienta de lectura de imágenes.
2. Segmenté por color (camino, piedra, pelo rojo, ovejas) y medí cajas delimitadoras
   y anchos de franja en píxeles con scripts de PowerShell + `System.Drawing`
   (un barrido por fila/columna contando píxeles que cumplen un rango de color).
3. Para verificar la proyección, medí la pendiente del borde de la plaza de piedra de
   `frame_010` (borde superior entre x=270..396): Δy/Δx = 64/126 = **0.51**, es decir,
   isométrico 2:1 exacto (la misma que usa el prototipo: `RELACION_ISO := 0.5`).
4. Busqué la constante de celda del cliente real en el renderizador de mapas
   `jac3km4/vakfu` (Rust, MIT): `CELL_WIDTH: i32 = 86`, `CELL_HEIGHT: i32 = 43`,
   `ELEVATION_UNIT: i32 = 10`.
5. Comprobé esa referencia 1:1 en capturas oficiales de Steam a 1920×1080: los rombos
   de suelo (arena del puerto, pasto, y las casillas rojas de un AoE en combate)
   miden ≈ **86 px de ancho** → [DOCUMENTADO] confirmado visualmente.

Los fotogramas 001 y 009 son el mapa del mundo; 003–007 y 011–012 son la
enciclopedia con la escena del juego en miniatura; 002, 008 y 010 son gameplay a
pantalla completa y son los que sirven para medir.

## 2. Observaciones numeradas de los fotogramas

1. **[MEDIDO]** `frame_002` (pueblo, cruce de caminos): el personaje jugador (rojo)
   mide ≈ **40×52 px** (cuerpo visible ≈ 24 px de ancho, sombrero incluido).
2. **[MEDIDO]** `frame_002`: el ancho perpendicular del camino horizontal (cuerda
   vertical en x=300 y x=360) es **47–54 px**; cerca del cruce (x=240) llega a 61 px
   porque se fusionan dos caminos.
3. **[MEDIDO]** `frame_002`: la casa/muralla de madera de arriba a la derecha ocupa
   **≈ 205 px** de ancho; la tienda roja ≈ **70×90 px**; la tótem de madera
   ≈ 60×70 px.
4. **[MEDIDO]** `frame_002`: una oveja pequeña mide **≈ 24×29 px**.
5. **[MEDIDO]** `frame_008`: oveja blanca/azul grande **≈ 65–70 px** de ancho, oveja
   negra ≈ 40 px. Están a 30–55 px entre centros (en Wakfu los miembros de un grupo
   de monstruos comparten casilla, así que no sirve para deducir la celda).
6. **[MEDIDO]** `frame_010` (muelle/píos de piedra): el personaje rojo mide
   **53×63 px**; la calzada de piedra principal ≈ **98 px** de ancho (x=420) y una
   secundaria ≈ 53 px.
7. **[MEDIDO]** `frame_002`: el cursor del ratón ocupa ≈ 17×26 px, coherente con un
   cursor de Windows al 100–150 % de escala: el vídeo está a escala ≈ 1:1 respecto a
   la pantalla original (no está muy reescalado).
8. **[ESTIMADO]** El vídeo es un recorte vertical del juego (el marco de la UI se ve
   recortado a izquierda y derecha); la pendiente 2:1 se conserva, así que no hay
   estiramiento no uniforme: es recorte y/o reescalado uniforme.

## 3. Tamaño de celda en el vídeo (la incógnita central)

La celda de Wakfu es 86×43 px a 1:1 [DOCUMENTADO]. El vídeo está más ampliado que
una vista de escritorio 1:1, pero no puedo fijar el factor de zoom con certeza.
Acotándolo:

- **Cota superior** [ESTIMADO]: dos criaturas al lado no pueden estar separadas por
  menos de media celda; las ovejas están a ~35–45 px → celda ≲ 45 px.
- **Cota inferior** [ESTIMADO]: en las capturas 1:1 los personajes miden 0.9–2.3
  anchos de celda; el personaje del vídeo (52 px) → celda ≳ 23 px.
- **Mejor ajuste** [ESTIMADO]: con celda ≈ **43 px** todo cuadra con proporciones
  típicas de Wakfu: personaje 1.2 celdas de alto, camino 1.2, oveja grande 1.6,
  tienda 1.6, casa 4.8, árboles 2–3. Es el valor que uso como estimación central
  (equivale a un recorte vertical de una vista 1920×1080 con zoom ≈ 0.5).

Con celda = 43 px: **≈ 11 celdas a lo ancho** en el vídeo (rango 11–19).
Para referencia 1:1 de escritorio [DOCUMENTADO]: **22.3 celdas a lo ancho en 1920**
(15 en una ventana de 1280).

## 4. Tabla de medidas

| Elemento | px en el vídeo (480 de ancho) | En celdas si celda=43 (rango con celda 25–45) | Confianza |
|---|---|---|---|
| Celda de referencia Wakfu | – | 86×43 px a 1:1 | [DOCUMENTADO] |
| Personaje jugador (alto) | 52 (50–65) | 1.2 (1.2–2.6) | [MEDIDO] px / [ESTIMADO] celdas |
| Camino de tierra (ancho perpendicular) | 47–54 | 1.2 (1.2–2.2) | [MEDIDO] px / [ESTIMADO] celdas |
| Calzada de piedra principal | 98 | 2.3 (2.3–4.5) | [MEDIDO] px / [ESTIMADO] celdas |
| Oveja pequeña | 24×29 | 0.6 (0.6–1.2) | [MEDIDO] px / [ESTIMADO] celdas |
| Oveja grande | 65–70 | 1.6 (1.6–3.2) | [MEDIDO] px / [ESTIMADO] celdas |
| Tienda roja | 70×90 | 1.6×2.1 | [MEDIDO] px |
| Casa/muralla | 205 | 4.8 (4.8–9.5) | [MEDIDO] px |
| Casillas a lo ancho (vídeo) | 480 | ≈ 11 (11–19) | [ESTIMADO] |
| Casillas a lo ancho (escritorio 1920, 1:1) | – | 22.3 | [DOCUMENTADO] |
| Casillas a lo ancho (ventana 1280, 1:1) | – | 14.9 | [DOCUMENTADO] |
| Personaje Wakfu (capturas 1:1) | – | 0.9–2.3 celdas de alto | [MEDIDO] sobre Steam |
| Decoración pequeña por pantalla | – | ≈ 25–60 props | [ESTIMADO] (conteo a ojo) |
| Props grandes por pantalla | – | 2–5 | [ESTIMADO] (conteo a ojo) |
| Casillas visibles por pantalla (celda 43) | – | ≈ 890 casillas | [ESTIMADO] |

## 5. Recomendaciones para el prototipo

Contexto actual (`prototipo-godot/scripts/tablero.gd`): `CELDAS_VISIBLES := 24`,
`CELDA_ANCHA_MIN := 30`, `CELDA_ANCHA_MAX := 72`, sprites Pipoya de 32×32 con
`ESCALA_JUGADOR := 1.8` y `ESCALA_MONSTRUO := 1.4`. La parte visible de esos
sprites ocupa ≈ 31 px de alto y ≈ 27–29 de ancho [MEDIDO sobre los PNG].

1. **CELDAS_VISIBLES** [OPINIÓN]: **22** para escritorio (idéntico encuadre que
   Wakfu a 1:1 en 1920). Rango razonable 20–24; el 24 actual queda algo lejos.
   Si el objetivo fuera móvil vertical (como el encuadre del vídeo), bajar a ~14.
2. **ESCALA_JUGADOR** [OPINIÓN]: subir de 1.8 a **≈ 2.2–2.4** (con 22 celdas y
   ventana de 1280, lx ≈ 58 px y el personaje quedaría a ≈ 1.2 anchos de celda,
   la mediana de Wakfu). Los sprites Pipoya son anchos y bajos frente a los de
   Wakfu (altos y estrechos): mejor igualar el ANCHO que el alto
   (≈ 0.8–1.0 de lx ⇒ ESCALA ≈ 2.0–2.2) para que dos personajes en casillas
   contiguas no se solapen en exceso.
3. **ESCALA_MONSTRUO** [OPINIÓN]: **≈ 1.6–1.8**. En Wakfu los monstruos van de
   0.5 a 3 celdas; con una sola escala conviene algo menor que el jugador.
4. **CELDA_ANCHA_MIN / MAX** [OPINIÓN]: mantener el máximo 72–86 (Wakfu 1:1 es
   86) y subir el mínimo de 30 a ~40: por debajo de 40 px la casilla se vuelve
   ilegible con sprites de 16 px de origen.
5. **Ancho de calles en el mapa** [OPINIÓN]: en Wakfu los caminos de tierra ocupan
   ≈ 2 celdas transitables (el arte, 1.2; la calzada de piedra, 2–4). En
   `mapas.gd` las avenidas principales tienen hoy 1 celda: recomendar **3**
   celdas para las cuatro avenidas de puerta a costa, **2** para caminos
   secundarios y **1** solo para senderos de bosque. La plaza central, 4–6.
6. **Densidad de decoración** [OPINIÓN]: en el vídeo los props pequeños se
   agrupan en los bordes (junto a caminos, agua y acantilados), no repartidos al
   azar: ≈ 1 prop pequeño por cada 25–35 celdas visibles y 1 grande por cada
   200–400. Para el prototipo: **1 decoración pequeña cada 40–80 celdas
   transitables**, concentrada en bordes de camino y costa; 1 prop grande cada
   300–600 celdas.
7. **Altura / desniveles** [DATO ÚTIL]: en el motor real `ELEVATION_UNIT := 10`
   px por nivel a 1:1 (≈ 0.23 de celda): un acantilado de 3 niveles ≈ 0.7 celda de
   alto aparente. No hace falta más que eso si se añaden desniveles.

## 6. Resumen de confianza

- **Sólido**: la celda 86×43 2:1, la pendiente 2:1 en los fotogramas, los tamaños
  en px de personaje/caminos/plaza/ovejas/casas, y que en escritorio 1920 se ven
  22.3 celdas.
- **Débil**: el zoom exacto del vídeo (solo acotado a celda 25–45 px); por eso
  todo lo "en celdas" del vídeo se da como rango.
- **Opinión**: los valores concretos de ESCALA_*, CELDAS_VISIBLES y anchos de calle.
