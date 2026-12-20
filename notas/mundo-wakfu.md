# Notas de mundo y movimiento — cliente de Wakfu

**Fecha:** 2026-12-20
**Cliente analizado:** `C:\Users\danie\AppData\Local\Ankama\Wakfu` (instalación oficial, versión de producción)
**Método:** solo lectura. PowerShell + `System.IO.Compression.ZipFile` para listar/extraer entradas concretas, `javap` puntual sobre un puñado de clases ya nombradas del cliente. No se ejecutó Wakfu, ni Godot, ni git.
**Uso:** referencias de diseño para nuestro RPG táctico. No se ha copiado código ni assets de Wakfu al proyecto.

Leyenda usada en todo el documento:

- **[M]** medido directamente en los ficheros.
- **[I]** inferido a partir de estructura o consistencia entre datos.
- **[E]** estimación o valor de diseño propuesto (no está en Wakfu).

---

## 0. Resumen ejecutivo

- Instalación: **5.044 ficheros, 3.439,9 MB (3,36 GB)**.
- El mundo se organiza en **7 “mundos/instancias”** (`paper/full.jar`, ids −1…−7). El mundo principal (−2, “Mundo de los Doce”) contiene **26 islas** sobre una rejilla normalizada de **100×100**.
- La proyección es **isométrica 2:1** en todos los `map.xml` (ancho = 2 × alto ± 1 px de redondeo) y el lienzo del mapa del mundo mide **160.000 × 80.000 px** para una textura de 1024×1024.
- Las 26 islas del mundo principal ocupan el **27,2 %** de la rejilla 100×100 (prácticamente sin solaparse). Tamaño medio de caja: **104,8 u²**; mediana **40 u²**; mayor **Monte Zinit (20×20 = 400 u²)**.
- Hay **983 mapas** instalados (jars en `env/gfx/light/tplg`, ids 9…1505), **1.088 nombres** de mapa en i18n (`content.77.*`), **742 mapas con POI** y **4 naciones** cuyos nombres aparecen en 45–49 mapas cada una.
- Cada mapa se divide en entradas `x_y` (particiones): **32.695** en `env`, `light` y `tplg`, y **42.787** en `gfx`. No se confirmó el tamaño exacto de partición, pero la evidencia apunta a que **una partición agrupa varias celdas, no una sola**.
- Animaciones: **12.773 ficheros `.anm`** + **12.834 `.png`** (937,4 MB). Las animaciones de desplazamiento son `AnimMarche`, `AnimCourse` (+ `-Fin`), `AnimSaut` y `AnimSaut-Marche`, guardadas en **5 de las 8 direcciones (0,1,2,5,6)**; el resto se obtiene por espejo.
- Movimiento: el parámetro `cellSpeed` es *“Time (ms) between two cells”*. En scripts de cinemática se usa **600 ms/celda** (1,67 celdas/s). Existe un multiplicador global por defecto **1.0** (`globalSpeed movement <ratio>`). La velocidad base real está en bytecode ofuscado y no se pudo medir.
- Combate táctico: **3 PM iniciales**, 1 PM = 1 casilla, PA y PM separados, zona de placaje, bonus por atacar de lado/por la espalda, iniciativa y línea temporal.

---

## 1. Inventario medido de lo relevante

| Ruta | Ficheros | Tamaño | Formato / firma observada | ¿Legible? |
|---|---:|---:|---|---|
| `config.properties` | 1 | 20.936 B | texto de configuración (312 líneas) | Sí |
| `zaap.yml` | 1 | 7.781 B | YAML con plantilla Jinja del launcher | Sí |
| `themes\theme_Ymoka_Nightflow` | 40+ | ~1,5 MB | `theme.xml`, `colors.xml`, PNG de UI | Parcial |
| `contents\data\data.jar` | 1 | 6.518 B | JAR con `graphics.xml`, `dayLight.xml`, `shortcuts.xml`, `chat.xml`, `tutorials.xml`, `ambiance.dat` | Sí (XML) |
| `contents\bdata` | 116 jars + `data.bdat` | 26,9 MB | JAR con `.bin` serializados | No |
| `contents\i18n` | 4 jars | 22,0 MB | JAR con `.properties` (`texts_es_cleaned.properties` 11.568.723 B, 159.547 líneas) | Sí |
| `contents\maps` | 4.037 | **517,6 MB** | JARs de particiones, TGAM, XML de mapa del mundo, `.lib` binarios | Parcial |
| `contents\animations` | 9 jars | **937,4 MB** | `.anm` binarios + atlas PNG | Parcial |
| `contents\gui_jar\gui.jar` | 1 | 695,9 MB | JAR de UI (TGA/XML…) | No analizado |
| `contents\hm\hm.jar` | 1 | 64,5 MB | `buildings.lib`, `patches.lib`, TGA y XML de offsets | Parcial |
| `contents\particles\particles.jar` | 1 | 125,8 MB | recursos de partículas | No analizado |
| `contents\sounds` | 17 | 593,9 MB | bancos `.pk` + `sounds.jar` | No analizado |
| `contents\scripts\scripts.jar` | 1 | 14,2 MB | **27.793** scripts `.lua` | Sí |
| `contents\shaders\shaders.jar` | 1 | 0,1 MB | shaders | No analizado |
| `contents\videos\videos.jar` | 1 | 83,5 MB | vídeos | No analizado |
| `lib\wakfu-client.jar` | 1 | **33.647.016 B** | 19.460 entradas Java; paquetes con nombre + clases ofuscadas | Bytecode |
| `manifest.json` | 1 | 8.157.972 B | inventario JSON de ficheros, hashes y trozos | Sí |
| `jre\`, `natives\`, `licenses\`, `zaap\` | varios | resto | runtime Java 17 y librerías | — |

**Total de la instalación: 5.044 ficheros, 3.439,9 MB [M].**

---

## 2. Configuración legible

### 2.1 `config.properties` [M]

No contiene ningún tamaño de tile/celda. Lo relevante:

- Rutas de datos: `elementsFile=.../maps/data.jar!/elements.lib`, `worldInfoFile=.../maps/data.jar!/worlds.lib`, `mapsGfxPath=.../maps/gfx/%d.jar!/`, `mapsLightPath=.../maps/light/%d.jar!/`, `mapsTopologyPath=.../maps/tplg/%d.jar!/`, `mapsEnvironmentPath=.../maps/env/%d.jar!/`.
- Mapas: `fullMapPath=.../maps/paper/%d.jar!/map.xml`, `mapsPoiPath=.../maps/data.jar!/poi/%d/map.poi`.
- Animaciones: `playerGfxPath=.../animations/players/players.jar!/%s.anm`, `npcGfxPath=.../npcs/npcs.jar!/%s.anm`, `ANMIndexFile=.../animations/animations.jar!/index.anmx`.
- Fuentes y partículas: `gfxPath=.../maps/gfx.jar!/gfx/`, `particlePath=.../particles/particles.jar!/`.
- **Resolución mínima de ventana: `resolution.min.width=800`, `resolution.min.height=600`.**
- Tema por defecto: `theme_Ymoka_Nightflow`.
- Datos: `gfxConfigFile=.../data/data.jar!/graphics.xml`, `defaultDayLightFile=.../data/data.jar!/dayLight.xml`.
- i18n: `i18nPath=jar:file:./contents/i18n/i18n.jar!/texts`.

### 2.2 `contents\data\data.jar` [M]

- `graphics.xml` (4.234 B): pools de memoria del motor (ANM 256, Matrix44 15.000, ScreenElement 20.000, partículas 4.096…) y lista de shaders (`transform`, `nation`, `moon_light`, `lava`, `incarnam`…). **Sin tamaño de celda.**
- `dayLight.xml` (2.195 B): ciclo de luz para 4 estaciones. Porcentajes del día:
  - 0–17 %: noche (RGB 77,77,143).
  - 24–75 %: día (255,255,255).
  - 77–82 %: atardecer (194,148,107).
  - 84–99 %: noche.
  - Es decir, **luz diurna ≈ 51 % del ciclo** y transiciones en 17–24 % y 75–84 %.
- `shortcuts.xml` (22.743 B), `chat.xml` (350 B), `tutorials.xml` (1.998 B), `ambiance.dat` (1.777 B).

### 2.3 `zaap.yml` [M]

Plantilla del launcher, no del juego. Ajusta la JVM según RAM (2–4 GB), idioma (`fr/en/es/pt`), `native_ui_scale`, `texture_pack_hd` y opciones avanzadas. No aporta geometría de juego.

### 2.4 Tema `theme_Ymoka_Nightflow` [M]

- `theme.xml` (1.049 B): metadatos (nombre “[Nightflow]”, autor Ymoka & Wakfu team, versión 2.0, compatible con Wakfu 1.90).
- `colors.xml` (12.111 B): paleta de UI (fondos oscuros `#1d2026`, `#24272e`, hover `#4a4f59`…).
- Imágenes PNG de UI (pasaporte, fragmentos, iconos de mazmorra…). Sin medidas de mundo.

---

## 3. Mundo

### 3.1 Sistema de coordenadas del mapa del mundo [M]

El mapa del mundo se guarda en `contents\maps\paper\full.jar`:

- 7 “mundos” (`-1` a `-7`), cada uno con `coords.xml`, `map.xml` y `map.dds`.
- `map.xml` de todos los mundos: `isoX="0" isoY="40000" isoWidth="160000" isoHeight="80000" width="1024" height="1024"`.
- `coords.xml` usa `startX/endX/startY/endY` en una rejilla de **0 a 100** (porcentaje del mapa del mundo). Cada marcador es una isla o dimensión, con un comentario de nombre en francés, id y a veces `animName1/2` para el icono.
- `map_def.xml` solo contiene `<root id="-1"/>`.

### 3.2 Mundos/instancias [M]

| Rejilla | Marcadores | Contenido (nombres de los comentarios / i18n) |
|---|---:|---|
| `-1` | 6 | Ciclo Wakfu/Stasis, **Mundo de los Doce**, Ingloriom, Shushu, Isla Celeste + Incarnam, Excarnam |
| `-2` | 26 | **Mundo de los Doce** (mapa principal con naciones e islas) |
| `-3` | 8 | Ingloriom + Dimensiones Enu, Sram, Xelor Pasado, Xelor Presente, Eca, Osamodas |
| `-4` | 1 | sin comentario de nombre |
| `-5` | 8 | **Monte Zinit**: Mont Zinit, Playa del Zinit, Playa salvaje, Gruta Slek, Bajas Laderas, Gruta del Dor'Mor, Altas Laderas, Sommet |
| `-6` | 8 | **Fab'Hugruta**: Hub “The Crossing” + zonas Victus, Despair, Void, Horror, Dementia, Death, Rushu |
| `-7` | 7 | **Ereboria**: Hub Port d'Ereboria, Playa de los piratas, Playa maldita, Prisión marítima, Mina Neo-Sufokiana, Caverna de los Marteaux-Aigris (+1 sin nombre) |

Nombres de instancia en i18n (`content.145.*`) [M]: `-2` = “mundo de los doce”, `-3` = “inglorium”, `-5` = “monte zinit”, `-6` = “fab'hugruta”, `-7` = “ereboria, la isla maldita”.

### 3.3 Mundo principal `-2`: las 26 islas [M]

Intervalos `[start, end)` en unidades de la rejilla 100×100 (1 unidad = 1 % del mapa del mundo).

| Isla | id | X | Y | Tamaño |
|---|---:|---|---|---|
| Amakna | 1134 | 64–82 | 32–53 | 18×21 |
| Bonta | 1136 | 24–48 | 21–32 | 24×11 |
| Brakmar | 1137 | 35–52 | 74–94 | 17×20 |
| Sufokia | 1135 | 67–84 | 64–85 | 17×21 |
| Astrub | 527 | 63–73 | 14–23 | 10×9 |
| Zinit | -5 | 16–36 | 48–68 | **20×20** |
| Bibliotemplo | 1089 | 51–63 | 30–42 | 12×12 |
| Torre de la Fratría / Mineral | 1201 | 14–25 | 30–39 | 11×9 |
| Isla de las Brumas | 1401 | 12–21 | 71–84 | 9×13 |
| Luna (Moon) | 999 | 89–98 | 47–54 | 9×7 |
| Isla de los Beliades | 1478 | 85–93 | 89–97 | 8×8 |
| Frigost | 504 | 12–18 | 10–17 | 6×7 |
| Kelba | 943 | 70–76 | 27–33 | 6×6 |
| Isla de los Susurradores | 1295 | 51–57 | 46–52 | 6×6 |
| Isla Gueugueu | 337 | 52–57 | 22–28 | 5×6 |
| Bilbiza | 458 | 66–71 | 87–93 | 5×6 |
| Pandalucia | 1252 | 81–85 | 22–26 | 4×4 |
| Saharash | 792 | 92–96 | 26–30 | 4×4 |
| Shushus | 794 | 31–35 | 74–78 | 4×4 |
| Ereboria | -7 | 87–91 | 57–61 | 4×4 |
| Escuela de los Huppermages | 1017 | 39–44 | 12–17 | 5×5 |
| Territorios Salvajes | 711 | 69–74 | 54–59 | 5×5 |
| Isla Wabbit | 1384 | 88–93 | 38–43 | 5×5 |
| Convento Tripotente | 323 | 57–62 | 80–87 | 5×7 |
| Reino Sadida | 1264 | 45–50 | 32–40 | 5×8 |
| Vampiro | 327 | 48–53 | 63–67 | 5×4 |

Estadísticas de las 26 cajas [M]:

- Área de caja: **mín. 16 u², mediana 40 u², media 104,8 u², máx. 400 u²**.
- Unión rasterizada a 1 u: **2.716 de 10.000 u² = 27,2 %**. La suma de cajas es 2.724 u², así que las islas apenas se solapan.
- Las 4 naciones están en cuadrantes distintos: Bonta al NO, Amakna al NE, Brakmar al SO y Sufokia al SE.

### 3.4 Naciones y mapas con nombre [M]

- `nation.short.30=amakna`, `31=bonta`, `32=brakmar`, `33=sufokia` (4 naciones).
- `content.77.*` contiene **1.088 nombres de mapa** (ids 9…1505, el mismo rango que los jars de mapa). Ejemplos: `content.77.1000=mazmorra de los tropikos`, `content.77.1134=amakna`, `content.77.1384=isla de los wabbits`.
- Cruce con los jars instalados:
  - **893** nombres tienen jar de mapa.
  - **90** jars no tienen nombre i18n.
  - **195** nombres no tienen jar local (contenido no instalado o de otro tipo).
- Nombres que mencionan cada nación: **Amakna 46, Bonta 49, Brakmar 45, Sufokia 47**. Otras menciones: Astrub 31, Zinit 26, Incarnam 19, Wabbit 15, Kelba 7, Frigost 4.

---

## 4. Mapas y particiones

### 4.1 Estructura de ficheros [M]

`contents\maps` = 4.037 ficheros, 517,6 MB:

| Elemento | Cantidad | Tamaño |
|---|---:|---:|
| `env\%d.jar` | 983 | 4,8 MB |
| `gfx\%d.jar` | 983 | 34,8 MB |
| `light\%d.jar` | 983 | 19,5 MB |
| `tplg\%d.jar` | 983 | 8,2 MB |
| `paper\%d.jar` | 102 | 41,5 MB |
| `paper\full.jar` | 1 | 1,9 MB |
| `data.jar` | 1 | 626.886 B |
| `gfx.jar` (raíz) | 1 | 425.915.540 B |

- Ids de mapa instalados: **9…1505** (983 jars; no son contiguos).
- `maps\data.jar`: `elements.lib` (800.980 B), `worlds.lib` (102.919 B) y `poi/<id>/map.poi` (742 mapas con POI).
- `maps\gfx.jar`: **16.280 texturas `.tgam`** (páginas de atlas; muchas de ~525.665 B).
- Los `.lib` empiezan con bytes binarios (`DA 70 00 00 DA 28 00 00…`) y **no contienen texto legible**; no se descifraron.

Cada jar de mapa contiene entradas con nombre `x_y` (p. ej. `-1_0`, `0_0`, `12_-3`), más ficheros auxiliares:

- `env/%d.jar`: `data.amd` (84 B) + particiones.
- `gfx/%d.jar`: `coord`, `groups.lib` + particiones.
- `light/%d.jar`: particiones.
- `tplg/%d.jar`: `coord` + particiones.

### 4.2 El fichero `coord`: formato sí descifrado [M]

`coord` es una lista de pares `int16` little-endian en **punto fijo 8.8** (valor / 256, redondeando hacia abajo). Verificado en `tplg\1000`, `tplg\1001` y `gfx\1000`: el conjunto de pares coincide **exactamente** con el conjunto de nombres `x_y` de las entradas del jar.

Ejemplo (`tplg\1001`, 24 B): `-1 -257 0 -257 0 0 -1 0 0 -1 -1 -1` → `-1_-2 0_-2 0_0 -1_0 0_-1 -1_-1`.

Conclusión: `coord` es una lista/orden de las propias particiones, no una tabla de dimensiones.

### 4.3 Tamaño de las particiones [M + I]

| Métrica | env | gfx | light | tplg |
|---|---:|---:|---:|---:|
| Entradas `x_y` | 32.695 | **42.787** | 32.695 | 32.695 |
| Tamaño mínimo | 131 B | 62 B | 9 B | 10 B |
| Mediana | 131 B | 4.199 B | 253 B | 234 B |
| Percentil 90 | 360 B | 10.373 B | 3.196 B | 724 B |
| Máximo | 3.633 B | 21.682 B | 10.656 B | 3.468 B |

- `env`, `light` y `tplg` tienen exactamente el mismo número de entradas en todos los mapas; `gfx` tiene más (decoración).
- Particiones por mapa: **mediana 13, p90 91, máx. 1.589** (mapa 235, “sufokia”).
- Extensión en la rejilla de particiones: **mediana 4×4, p90 14×14, máximo 475×475** (mapa 1211, “bonta – interiores”, con solo 193 particiones repartidas en una rejilla muy dispersa).
- 791 de los 983 mapas tienen al menos una entrada de topología.

**[I] Una entrada `x_y` no es una celda, sino una partición que agrupa varias celdas.** Evidencia: en el mapa 1211 (interiores de Bonta) las particiones se alinean en una rejilla con paso 4; si cada partición fuese una sola celda, los interiores de casa estarían anclados a celdas separadas por solo 4 celdas, un espaciado absurdo para edificios. El tamaño exacto (¿14×14?) **no se pudo confirmar**.

### 4.4 Mapas “paper” (mapa del mundo y minimapas) [M]

- `paper\<id>.jar` (102 jars de islas + `full.jar`): `map.dds` + `map.xml`. `map.xml` da `isoX`, `isoY`, `isoWidth`, `isoHeight`, `width`, `height` de la textura.
- En los 109 `map.xml` revisados, **`isoWidth` = 2 × `isoHeight` ± 1 px** (2:1 isométrico exacto salvo redondeo).
- Ejemplos: isla 1017 → 26.412×13.206 px; 1089 → 8.485×4.243; 1118 → 26.634×13.317; 235 → 96.299×48.149 (varía por isla).
- `paper\full.jar`: `map_def.xml` (`<root id="-1"/>`), `coords.xml` por mundo y `map.dds` de 1024×1024.

### 4.5 TGAM y formatos binarios [M]

- Textura `TGAM`: empieza por los bytes `6D 41 47 54` (ASCII `mAGT`; magic propietario de Ankama). Cabecera con varios enteros pequeños y luego datos. **No decodificada.**
- `data.amd` (ambiente del mapa): 84 B, binario.
- `map.poi`: registros binarios con algún entero ASCII suelto (p. ej. `1426`); no contiene nombres de zona legibles.
- `groups.lib`: 4 B (`00 00 00 00`) en la mayoría de mapas; en otros (p. ej. 1076) lista de `int16` (934 B). Probablemente orden de carga/dibujo de grupos. **[I]**

---

## 5. Animaciones

### 5.1 Inventario [M]

`contents\animations` = 9 jars, 937,4 MB. Total: **12.773 `.anm`** y **12.834 `.png`**.

| Jar | Tamaño | Entradas | `.anm` | `.png` |
|---|---:|---:|---:|---:|
| `dynamics\dynamics.jar` | 17,7 MB | 366 | 183 | 183 |
| `equipments\equipments.jar` | 190,2 MB | 13.074 | 6.514 | 6.560 |
| `gui\gui.jar` | 24,4 MB | 491 | 243 | 248 |
| `interactives\interactives.jar` | 78,4 MB | 5.094 | 2.543 | 2.551 |
| `npcs\npcs.jar` | 402,5 MB | 3.387 | 1.685 | 1.702 |
| `pets\pets.jar` | 75,2 MB | 899 | 447 | 452 |
| `players\players.jar` | 131,1 MB | 1.342 | 681 | 661 |
| `resources\resources.jar` | 63,5 MB | 954 | 477 | 477 |
| `animations.jar` | 454 B | 1 | — | — |

`animations.jar` solo contiene `index.anmx` (1.106 B): una lista de animaciones compartidas (`players/AnimCommunes`, `players/AnimCombat`, `players/AnimEmotesMale`, `gui/AnimLoading`, `interactives/2070`…).

### 5.2 Formato ANM [M]

- Fichero binario propietario. Cabecera constante en los ejemplos revisados: bytes `3F 00 00 19` seguidos de datos compactos y una tabla de cadenas terminadas en `0x00`.
- Nombres internos de sub-animaciones: `AnimCommunes.anm`, `AnimCombat.anm`, `AnimSort_10.anm`, `AnimPosing06.anm`, `AnimMetierMale.anm`…
- No hay XML ni JSON equivalente. **No se decodificaron los recuentos de fotogramas ni las duraciones.**

### 5.3 Animaciones de movimiento [M]

En `players.jar!/AnimCommunes.anm` (805.418 B) aparecen las secuencias base:

- `0_AnimMarche`, `1_AnimMarche`, `2_AnimMarche`, `5_AnimMarche`, `6_AnimMarche`
- `0_AnimCourse`, `0_AnimCourse-Fin`, `1_AnimCourse`, … `6_AnimCourse-Fin`
- `0_AnimSaut`, `0_AnimSaut-Marche`, … (ídem por dirección)
- `1_AnimMarche-Nage` (variante de natación)

**[I] Direcciones:** se almacenan 5 de las 8 direcciones isométricas (0,1,2,5,6). Las direcciones 3, 4, 7 se cubren por espejo horizontal o reutilización, igual que el resto de piezas del personaje.

Otras variantes vistas en scripts [M]: `AnimMarche-Boucle`, `AnimMarche-Fin`, `AnimMarche-HorsCombat`, `AnimCourse-Debut`, `AnimCourse-Boucle`, `AnimCourse-Foufou-Boucle`, `AnimMarche02`.

### 5.4 Atlas PNG [M]

Las animaciones se empaquetan en páginas de atlas PNG de potencia de dos. En `players.jar` (661 PNG): 512×256 (233), 256×256 (99), 512×512 (92), 256×128 (60), 128×128 (36), 1024×512 (28), 1024×1024 (17), 2048×1024 (4)… Es decir, el sistema de animación es **atlas + ANM**, no sprites sueltos.

---

## 6. Movimiento y combate

### 6.1 Velocidad [M]

- El binding Lua `setCustomWalkStyle(mobileId, animationName, cellSpeed)` describe el tercer parámetro como:
  **“Time (ms) between two cells (see MovementSpeed.java)”** (cadena leída en la clase `aiH` del cliente).
- En scripts de cinemática se usa **600 ms/celda** (5 llamadas explícitas; 44 llamadas omiten el valor y usan el estilo por defecto). 600 ms/celda = **1,67 celdas/s**.
- Existe un **multiplicador global de movimiento** por defecto **1,0** (`globalSpeed movement <ratio>`), y otro de animación (también 1,0). Son multiplicadores, no la velocidad base.
- La velocidad base de caminar/correr está en una clase ofuscada (`MovementSpeed.java` no existe con ese nombre en el jar) y **no se pudo medir sin decompilar a fondo**.
- Nuestro prototipo ya usa **4,0 celdas/s (250 ms/celda)** en exploración y 1,6 celdas/s en monstruos errantes.

### 6.2 Combate táctico [M]

Texto del tutorial del cliente (`i18n_es.properties`):

- **PM iniciales = 3** (“empiezan siendo 3 PM”), recuperados al inicio de cada turno.
- **PA y PM separados**: PA para hechizos/armas/objetos; PM para desplazamiento. **1 PM = 1 casilla [I, convención del juego]**.
- **Zona de placaje**: al estar en casillas contiguas, quien quiera moverse debe superar una esquiva; si falla, pierde el turno.
- **Ataques de lado o por la espalda** hacen más daño que de frente.
- **Iniciativa**: barra de iniciativa; el que la completa antes recibe bonus (turno extra, PA extra, daño…), y hay línea temporal por turnos.
- También hay línea de visión y casillas resaltadas para el alcance de hechizos.

---

## 7. Tabla consolidada de medidas y referencias

| Métrica | Valor | Tipo |
|---|---|---|
| Relación de proyección isométrica | 2:1 (ancho = 2 × alto) | M |
| Resolución mínima de ventana | 800 × 600 px | M |
| Lienzo isométrico del mapa del mundo | 160.000 × 80.000 px | M |
| Rejilla de UI del mundo | 100 × 100 unidades | M |
| Mundos/instancias de mapa | 7 | M |
| Islas en el mundo principal | 26 | M |
| Cobertura de las islas | 27,2 % de la rejilla | M |
| Caja media de isla | 104,8 u² (mediana 40; máx. 400) | M |
| Mapas instalados | 983 (ids 9…1505) | M |
| Nombres de mapa i18n | 1.088 | M |
| Mapas con POI | 742 | M |
| Naciones | 4 | M |
| Particiones por mapa | mediana 13, p90 91, máx. 1.589 | M |
| Extensión de particiones | mediana 4×4, p90 14×14, máx. 475×475 | M |
| Entradas `x_y` totales | 32.695 (env/light/tplg), 42.787 (gfx) | M |
| Tamaño de partición en celdas | desconocido (se cree grupo de ~14×14) | I |
| Tamaño de celda en px | desconocido | ? |
| Animaciones `.anm` | 12.773 | M |
| Atlas `.png` | 12.834 | M |
| Direcciones de marcha almacenadas | 5 de 8 (0,1,2,5,6) | M/I |
| Velocidad de caminata scripted | 600 ms/celda (1,67 c/s) | M |
| Multiplicador global de movimiento | 1,0 por defecto | M |
| PM iniciales en combate | 3 | M |
| Luz diurna | 24–75 % del ciclo | M |
| Prototipo: velocidad de exploración | 4,0 celdas/s (250 ms/celda) | E (ya implementado) |

---

## 8. Qué no se pudo determinar

1. **Tamaño de celda en píxeles** del cliente. No aparece en `config.properties`, `graphics.xml`, `zaap.yml`, XMLs de tema ni `map.xml`; las clases que lo contienen están ofuscadas.
2. **Tamaño exacto de la partición `x_y`** (¿1 celda?, ¿14×14 celdas?).
3. **Recuento de fotogramas y duración** de `AnimMarche`/`AnimCourse`: el ANM es binario y no se decodificó.
4. **Velocidad base** de caminar/correr. Solo se midieron multiplicadores y un `cellSpeed` de script.
5. Contenido de `worlds.lib`, `elements.lib`, `*.bin` de `bdata`, `map.poi`, `data.amd`, `groups.lib` y texturas TGAM.
6. Nombres de zona en i18n más allá de `content.77.*` (mapas) y `content.145.*` (instancias); los nombres de isla del mapa del mundo están en comentarios en francés dentro de `coords.xml`.

---

## 9. Recomendaciones para nuestro prototipo

Contexto leído del prototipo (sin modificarlo): Godot 4.6, ventana 1280×800, tablero de combate **13×13**, isla de **81×61** celdas, proyección isométrica 2:1, cámara de exploración con **22 celdas visibles**, celda de 40–72 px, velocidad de exploración **4 celdas/s**, PA/PM ya implementados.

### 9.1 Escala y tamaño de celda

- Mantener la proyección **2:1** (ya está bien): es la misma que usa Wakfu en todos sus `map.xml`.
- **Combate:** celda de **64×32 px** (tablero 13×13 = 832×416 px) o como máximo 72×36 (936×468). Deja sitio para HUD y barras en 1280×800.
- **Exploración:** **48×24 a 56×28 px**. Con 56 px de ancho, 22 celdas ocupan 1.232 px (casi todo el ancho).
- **Personajes:** el alto *visible* (sin transparencia) debería quedar entre **2 y 3 veces el alto de celda** (64–96 px con celda de 32 de alto), como en Wakfu. El prototipo escala el sprite a 2,1× el ancho de celda; si el dibujo ocupa todo el marco cuadrado, el alto nominal sería 4,2× el alto de celda (demasiado). Medir el alto visible y, si hace falta, bajar la escala a ~1,2–1,5× el ancho de celda.

### 9.2 Número de casillas visibles

- **Combate:** el tablero completo de 13×13 (169 casillas) debe verse de una vez. Con celda 64×32 son 832×416 px; sobra espacio.
- **Exploración:** Wakfu, con su celda de ~86 px y 1280 de ancho, mostraría unas **15 celdas**. Nuestras 22 son una vista más amplia. Recomendación: **16–18 celdas visibles** para exploración normal (más parecido a Wakfu y más legible), y dejar 22 solo para el modo mapa/zoom mínimo.
- **Mínimo 800×600** (referencia de Wakfu): con celda 64×32 se ven 12,5×18,75 celdas; el tablero 13×13 cabe casi entero, aceptable.

### 9.3 Ancho de calles y plazas

No se pudo medir el ancho de calle real de Wakfu; estos son valores de diseño coherentes con nuestro tablero:

| Elemento | Ancho recomendado | Razón |
|---|---|---|
| Callejón | 2 celdas | Paso de una unidad; no permite cruzarse. |
| Calle normal | **3 celdas** | Dos unidades se cruzan. Es el mínimo táctico. |
| Avenida | **4–5 celdas** | Permite arcos, empujes y una fila de obstáculos. |
| Plaza / zona de combate | **13×13 celdas** | El tablero completo cabe sin recortar. |
| Puerta de ciudad | 3 celdas | Ya está implementado. |

**Recomendación clave:** si el tablero de combate es fijo 13×13 y las calles tienen 2–3 celdas, un combate en la calle no cabrá. Opciones: (a) ampliar avenidas y plazas a 13×13, o (b) hacer que el tablero se recorte al espacio libre (por ejemplo 7×13 en una calle de 3). Wakfu coloca el “área de combate” sobre el mapa, así que el espacio disponible manda.

### 9.4 Velocidad de caminata

| Situación | ms/celda | celdas/s | Base |
|---|---:|---:|---|
| Exploración normal | **200–250** | 4–5 | Prototipo: 250 (ya correcto) |
| Combate (por PM) | **125–167** | 6–8 | Para que 3 PM se resuelvan en 0,4–0,5 s |
| Monstruos errando | **600–650** | 1,5–1,7 | Prototipo: 625 (1,6 c/s) |
| Cinemática / caminar lento | **600** | 1,67 | Referencia medida en Wakfu |

La referencia medida de Wakfu (600 ms/celda) es para caminatas forzadas de guion, no la velocidad normal. Nuestro 250 ms/celda está en el rango razonable; solo bajaría a ~150 ms en combate.

### 9.5 Animaciones

- Usar **8 direcciones con espejo** (Wakfu guarda 5 de 8: 0,1,2,5,6). En Godot basta con 5 sprites y `flip_h` para las 3 restantes.
- Ciclo de **caminar: 6 fotogramas a 8–10 fps** (~0,6–0,75 s).
- Ciclo de **correr: 6 fotogramas a 12–14 fps**.
- **Idle: 4–6 fotogramas a 5 fps** (el prototipo ya usa 5 fps para NPC).
- Mantener transiciones **`-Debut` / `-Boucle` / `-Fin`** para correr y para cambios de dirección, como hace Wakfu.
- La animación debe ir ligada a la velocidad real (duración por celda), no a un fps fijo, para que no patine al subir velocidad.

### 9.6 Mundo y zonas

- Wakfu coloca las 4 naciones en cuadrantes: **Bonta NO, Amakna NE, Brakmar SO, Sufokia SE**. Es un patrón fácil de leer y replicable.
- Las islas cubren solo el **27 %** del mapa del mundo: deja océano y respira. Si ampliamos el mundo, usar una rejilla de 100×100 y 8–12 islas de 40–100 u², no llenar todo.
- Mantener la estructura actual de “isla-mapa” de 81×61 con 4 biomas + ciudad central: es un buen tamaño de escena explorable.
- **Día/noche:** si se implementa, usar los cortes medidos: noche hasta 17 %, amanecer 17–24 %, día 24–75 %, atardecer 75–84 %, noche 84–100 %. Cuatro estaciones con la misma curva de luz.

### 9.7 Combate

- **3 PM base**, 1 PM = 1 casilla (Wakfu). Ya tenemos PA/PM: ajustar el PM inicial a 3 y dar +1 PM por punto de movilidad.
- Añadir **zona de placaje** (enemigo contiguo → tirada de esquiva) y **bonus por ataque lateral/trasero**, que son mecánicas centrales de Wakfu y encajan con un táctico por casillas.
- Usar **iniciativa + línea temporal** visible; Wakfu premia completar la barra de iniciativa con bonus (turno extra, PA extra).
- Mantener el alcance y el área 3×3/cruz ya existentes; el tablero 13×13 es un buen tamaño (no medimos el tamaño del tablero de Wakfu, pero 13×13 permite 3 PM + alcances 4–6 sin quedar apretado).

### 9.8 Resolución y legibilidad

- Ventana objetivo 1280×800: bien.
- Con celda de 64×32 en combate y 56×28 en exploración se mantiene el pixel art nítido (`default_texture_filter=0` ya configurado).
- Evitar celdas menores de 40 px de ancho en exploración si se quieren leer bien las siluetas: 40 px es el mínimo actual del prototipo.

---

## 10. Método reproducible (sin ejecutar el juego)

1. Listar JARs y tamaños con `System.IO.Compression.ZipFile::OpenRead`.
2. Extraer solo entradas concretas pequeñas (`map.xml`, `coord`, `graphics.xml`, `dayLight.xml`, `texts_es_cleaned.properties`, `index.anmx`…).
3. Buscar cadenas ASCII en las clases del cliente (`wakfu-client.jar`) para localizar nombres de constantes (`NORMAL_WALK_SPEED`, `cellSpeed`, `globalSpeed`…).
4. Confirmar el significado de `cellSpeed` con `javap -p -c` sobre la clase del binding Lua (`aiH`) y sobre las clases ya nombradas, sin desofuscar el resto.
5. Verificar `coord` emparejando sus pares `int16/256` con los nombres `x_y` de las entradas del jar correspondiente.

No se abrió el juego, no se renderizó ningún asset y no se copió contenido de Wakfu al proyecto.
