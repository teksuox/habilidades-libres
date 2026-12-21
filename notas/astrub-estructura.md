# Astrub → prototipo: estructura y propuesta de nivel

Análisis de los planos reales de Astrub (mapa 527) y propuesta jugable para
`prototipo-godot` dentro del mapa de 81x61. Este documento es solo una nota de
diseño: no toca código del juego.

Marcas de confianza usadas en todo el documento:

- **[M] Medido** sobre archivos reales (imágenes, binarios, código del proyecto).
- **[E] Estimado** a partir de medidas con una calibración aproximada.
- **[O] Opinión** de diseño (elecciones, sustituciones, reparto de distritos).

---

## 0. Resumen

- Astrub es una ciudad **densa y ortogonal** con un núcleo de manzanas
  apretadas, **avenidas anchas (4–6 celdas)** y **callejones de 1 celda**,
  rodeado de **grandes jardines** con estanques y canales. [M px / E celdas]
- El complejo urbano real ocupa **decenas de sub-mapas** (coordenadas -17..7 y
  -14..4 en la topología), imposible de reproducir 1:1: se condensa. [M]
- La gramática de Astrub encaja con la del prototipo actual (avenida de 5
  celdas, calles de 2, anillo de 3, plaza 13x13, manzanas ~8x6).
- Se conserva el marco 81x61 y el interior amurallado de 50x40 (x 15..64,
  y 10..49) y se reordenan sus distritos: **núcleo denso al NE**, **templo y
  plaza cívica al N**, **mercado junto al canal al SE**, **jardines grandes al
  NO y SO**, **canal con puerto interior al E**.
- Se conservan intactos: inicio del jugador (30,25), Plaza de los Maestros
  (7x7 centrada en 30,23), la Plaza Mayor existente (13x13, x 34..46,
  y 24..36) y la retícula de calles principales.
- Solo hay que reubicar un enemigo: (60,34) cae en el canal → (59,34). Los
  otros 19 puntos de `ENEMIGOS_INICIO` quedan transitables (verificado).

---

## 1. Fuentes y método

Leído:

- `prototipo-godot/scripts/mapas.gd` (leyenda, dimensiones 81x61, plaza,
  mercado, canal, enemigos), `principal.gd` (`_zona_en`), `npcs.gd`
  (`CENTRO_PLAZA = (30,23)`), `tablero.gd` (celda real de Wakfu = 86 px de ancho).
- `informe-wakfu/README.md`, `Astrup.md`, `03-como-se-dibujan-los-mapas.md`.
- Planos `imagenes/astrub/map.png` y `667.png`, `756.png`…`762.png` y sus
  `mask*.png`; POI `datos/astrub-527/map.poi`; topología `tplg/527.jar`.

Método de medida:

1. Los PNG son renders isométricos de 1024x1024 (solo la franja superior tiene
   dibujo; el resto es blanco). Se recortaron quadrantes a 4x para poder leer
   calles y manzanas (recortes en `%TEMP%\opencode\recortes\667_*.png`).
2. Se recorrieron líneas horizontales de 667.png clasificando cada píxel en
   agua / verde / pavimento claro / edificio y se midieron longitudes de tramo
   (run-length) en píxeles.
3. Conversión a celdas con la referencia del proyecto: celda de Wakfu = 86x43
   px a escala 1:1 (`tablero.gd`). Los planos "en papel" están dibujados a
   escala reducida, así que 86 px/celda no aplica directamente; se calibra
   abajo.

---

## 2. Medidas y calibración

### 2.1 Calibración de los planos [E]

Los planos son ilustraciones a escala reducida. Calibración usada: el complejo
de Astrub ocupa 25x19 franjas de sub-mapa [M: nombres de archivo del `tplg`];
con franjas de ~14x14 celdas (tamaño habitual de sub-mapa) la ciudad mide
~350x266 celdas y en 667.png ocupa ~900 px de ancho → **≈2,5 px por celda**
(rango 2–3 px). Incertidumbre alta: ±40%. Aun así los ratios entre elementos
(callejón:avenida:manzana) no dependen de la calibración.

### 2.2 Tramos medidos en 667.png (píxeles) [M] y su conversión [E]

| Elemento | Medido en el plano (px) | ≈ celdas (2,5 px/celda) |
|---|---|---|
| Callejón estrecho del núcleo | 2–4 | 1 |
| Calle secundaria | 5–7 | 2 |
| Avenida principal | 10–16 | 4–6 |
| Manzana edificada (run de edificio entre calles) | 22–50 | 8–20 |
| Canal / estanque interior | 10–18 | 4–7 |
| Estanque grande de jardín | 37–106 | 15–40 |
| Mar abierto (borde E) | 244–403 | - |
| Isla completa (map.png) | ~910 px de ancho | ~350 celdas |

Comparación con el prototipo actual: avenida 5, calles 2, anillo 3, plaza 13,
manzana ~8x6, edificio 3x3–6x4, canal 2 celdas. Coincide salvo el canal, algo
más estrecho que en Astrub.

### 2.3 Otros datos duros [M]

- Topología por franjas: x de -17 a 7 (25), y de -14 a 4 (19); las franjas más
  "pesadas" (~1,8 KB) se agrupan en x -3..3, y -3..2, el corazón urbano.
- `map.poi`: 16.255 bytes; contiene enteros y cadenas ASCII (p. ej. `False`),
  pero su formato serializado no se pudo descifrar con lo disponible; cabecera
  `00 8B 00 37` sin interpretación concluyente.
- Colores dominantes de la ciudad: tejados azul pizarra con acentos rosa, rojo
  y marrón; manzanas verdes y beige.

---

## 3. Lectura estructural de Astrub

Distritos y piezas identificadas en los planos (la etiqueta funcional es
interpretación; la forma es observada):

| Pieza | Evidencia | Confianza |
|---|---|---|
| Murallas y puertas | No distinguibles en los PNG a esta resolución; la ciudad es isleña con casco compacto | Sin medir |
| Avenidas principales | Bandas claras continuas, una E-O dominante y varias N-S | [M] px |
| Plazas | Zonas abiertas grandes dentro del núcleo; no separables de las avenidas a esta resolución | [E] |
| Núcleo urbano denso | NE/E de 667: malla ortogonal apretada | [M] |
| Jardines y parques | NO, SO y SE de 667: grandes extensiones verdes con caminos | [M] |
| Agua interior | Estanques en jardines y canal en el parque SO | [M] color/posición |
| Mar y puerto | Agua al E de 667 y de map.png; puerto no confirmado | [E] |
| Mercado / oficios | No rotulado; se asume en el núcleo denso | [O] |
| Templos | No identificables en el plano | [O] |
| Edificios singulares | Hileras de 22–50 px y alguna huella mayor (137, 118, 97 px) | [M] px |

---

## 4. Propuesta jugable

### 4.1 Escala: ¿por qué 81x61? [O]

Se mantiene 81x61 (y el interior amurallado de 50x40) porque:

- ya encaja con la cámara (~15 celdas visibles), los cuatro biomas y el
  reparto de zonas de `principal.gd`;
- Astrub real ocupa miles de celdas en decenas de sub-mapas [M]; reproducirlo
  1:1 no es jugable ni legible. 50x40 conserva la gramática (avenidas 5,
  calles 2, manzanas 8x6, plaza 13) con una densidad jugable;
- evita romper anclas existentes (spawn, plaza de maestros, Plaza Mayor,
  mercado, canal).

Si en el futuro se quiere más fidelidad, el primer paso sería ensanchar el
canal a 3–4 celdas (Astrub mide 4–7) y añadir una segunda plaza en el SO.

### 4.2 Organización del interior (x 15..64, y 10..49) [O]

- **Muralla** "R" en x14/x65 e y9/y50 con cuatro puertas de 5 celdas
  (N y S en x38..42; O y E en y28..32). Se conserva.
- **Avenidas en cruz de 5**: N-S (x38..42) y O-E (y28..32). Anillo perimetral
  de 3 pegado al muro. Calles secundarias de 2: x26..27, x51..52, y19..20,
  y40..41.
- **Plaza de los Maestros**: 7x7 libre en (27..33, 20..26), centro (30,23);
  inicio del jugador en (30,25). Intacta.
- **Plaza Mayor**: 13x13 existente (x34..46, y24..36) con fuente-estatua "S"
  2x2, pila "A", casa, canaleta y jardines; se reutiliza tal cual.
- **Núcleo denso (NE)**: manzanas de 3x3 pegadas, separadas por callejones de
  1 celda, con patios de flores; es el "casco viejo" de tejados apretados.
- **Distrito cívico (N, junto a la avenida)**: templo "C" 5x3, plaza del templo
  con jardín simétrico (F/H) y casas administrativas.
- **Mercado Mayor (SE)**: plaza 15x12 (x45..59, y34..45) con 12 puestos 2x2 en
  retícula y naves junto al canal.
- **Jardines (NO y SO)**: cuatro jardines amurallados por setos con puertas y
  cruces de caminos; estanque en el parque SO; flores y árboles.
- **Canal y puerto interior (E)**: canal de 2 celdas en x60..61, y13..46, con
  tres puentes "U" (en las calles norte, sur y la avenida), dos muelles "U" y
  almacenes "C" en la orilla oeste.
- **Residencial (SO)**: casas con cruces peatonales entre la avenida y el
  parque.

### 4.3 MAPA ASCII completo (81x61) listo para pegar

Sustituye íntegramente el `MAPA_PRINCIPAL` de `mapas.gd`. El exterior de la isla
es idéntico al actual: solo cambian las filas y10..49.

```gdscript
const MAPA_PRINCIPAL := [
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAALLKLLKLLKLLLLLLKLLKLTTTLLKLLKLLKLLLLLLKLLKLLKLAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAALLLL.....B..F...F......BTTTDDBRDDDDDDDDDDDBDDDDDDDKBAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAALKF.......B..F...F......B.TTTDDDDDDDDDDDBRDDDDDDDRDDDBLAAAAAAAAAAAAA",
	"AAAAAAAAAALLK..........................TTTDDDDDDDDDDDDDDDDDDDDDDDDDDKLAAAAAAAAAAA",
	"AAAAAAAKLL....RRRRRRRRRRRRRRRRRRRRRRRRVVVVVRRRRRRRRRRRRRRRRRRRRRRRDDDDLAAAAAAAAAA",
	"AAAAAAL.....F.RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRDDDDBLAAAAAAAAA",
	"AAAAAL.....F..RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRDDDDDDKAAAAAAAA",
	"AAAAAAL...F...RVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVVVVRDDDDDDFKAAAAAAA",
	"AAAAAL...F....RVVVHHHHTHHHVVCCCVCCVCCCVVVVVCCCCCFFHVVVVVVVVVAAVVVRDDDFDDDDLKAAAAA",
	"AAAAAL.AF.....RVVVTBF.T.BHVVCCCVCCVCCCVVVVVCCCCCFFHVVVVVVVVFUUVVVRDDDDDDDDRLAAAAA",
	"AAAAAKABA.....RVVVH...T..HVVCCCVCCVCCCFVVVVCCCCCFFHVVVVVVVVFAAVVVRDDDBDADDDDLAAAA",
	"AAAALABAAA....RVHVTTTTTTTTVVVVVVVVFFFFVVVVVVVTTTVVVVVVVVVVVVAAVVVRDDDDAAADDRDLAAA",
	"AAAL.FAAAA....RVVVHB..T.BHVVVVVVVVHHHHVVVVVVVVVVVVVVVCCCVCCCAAVVVRDRDDAAADDDDDLAA",
	"AAL.FAAAAAA.B.RVVVHHHHTHHHVVVVVVVVFFFFVVVVFBVVVVVVVVVCCFVCCFAAVVVRDDDAAAABDDRDDKA",
	"AK.F.AAAAABB..RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVHVRDDRBAAADDDDDDLA",
	"AAL..AAAAAB...RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRDDBBAAADDDDRKAA",
	"AALL..AAAB..F.RVVVHHHHTHHHVVVVVVVVVCCCFVVVVCCCCVCCCVVCCFVCCCAAVVVRDDDRDADDDDDLLAA",
	"AAAAL..AB..F..RVVVTBF.T.BHVVVVVVVVVCCCVVVVVCCCCVCCCVVCCCVCCCAAVVVRDDDDDDDDDDLAAAA",
	"AAAAAL.B..F...RVHVH...T..HVVVVVVVVVVVVVVVVVCCCCVCCCVVVVVVVCCAAVVVRDDDDRDBDDLAAAAA",
	"AAAAAAL..F....RVVVTTTTTTTTVVVVVVVVBHFVTTTTTVFVVVVVVVVCCCVCCCAAVVVRDDDDDDDFKAAAAAA",
	"AAAAAAALF.....RVVVH...T..HVVVVVVVVHFVVTTTTTVCCCVVVVVVCCFVCCCAAVVVRDBDDFRDLAAAAAAA",
	"AAAAAAAL......RVVVHB..T.BHVVVVVVVVFVVVTTTTTVCCCVVVVVVCCFVCCCAAVHVRDCCDDDDLAAAAAAA",
	"AAAAAAAL......RVVVHHHHTHHHVVVVVBVVVVVVTTTTTVCCCVVBVVVCCCVCCCAAVVVRDCCDDDUUUUUAAAA",
	"AAAAAAL.......VVVVVFVVVVVFVVVVVFVVTTTTVVVVVVTTTVVFVVVVVFVVVVUUVVVVDDDDDBDDLAAAAAA",
	"AAAATTTTTTTTTTVVVVVVVVVVVVVVVVVVVVTTTTVAAAAVTTTVVVVVVVVVVVVVUUVVVVTTTTTTTTTTAAAAA",
	"AAALPPATTTTTTTVVHVVVVVVVVVVVVVVVVVTTTTVASSAVTTTVVVVVVVVVVVVVUUVVVVTTTTTTTTTTTLAAA",
	"AAALTTTTTTTTTTVVVVVVVVVVVVVVVVVVVVTTTTVASSAVTTTVVVVVVVVVVVVVUUVVVVTTTTTTTTTTTLAAA",
	"AAAKPPPPPAPPTPVVVVVVVVFVVVVVFVVVVVTTTTVAAAAVTTTVVVVVFVVVVVFVUUVVFVNNNNNBNNNNNNLKA",
	"AAABAPFPPPPHTPRVVVHHHHTHHHVVCCCVVVAAFVVFVVVVVVVVVVVVBVVVVVBVAAVHBRNCCNBNNNNRNNNLA",
	"AAAALPPBPPHPUPRVVVHBAAAABHVVCCCVVVAAVFTTTTTVVFVVVVVVVVVVVVVVAAVVVRNCCBNNNNNNNNUUU",
	"AAAAALPAPHPPTPRVVVH.AAAA.HVVVVVVVVAAVVTTTTTVVFHCVVCVVVCCVVCCAAVVVRNNBNNNNNNNRNLAA",
	"AAAAALPPHPPPTPRVVVTTTTTTTTVVVVVVVVAAFVTTTTTVVHBCVVCVVVCCVVCCAAVVVRNBRNNNNNNNNLAAA",
	"AAAAALPHAPABFPRVHVH...T..HVVCCCVCCVCCCVVVVVVVVVVVVVVVVVVVVVVAAVVVRNNNNNNNNNNKAAAA",
	"AAAAAKHAAAPPPPRVVVHB..T.BHVVCCCVCCVCCCVVVVVVVVVVVVVVVVVVVVVVAAVVVRNNNRNNNNNLAAAAA",
	"AAAABHBAAAPPPPRVVVHHHHTHHHVVCCCVCCVCCCFVVVVVVVCCVVCVVVCCVVCCAAVVVRNNNNNNNNNLAAAAA",
	"AAABHPAAAAAPPPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVCCVVCCVVCCVVCCUUVHVRNNNNRNNNKAAAAAA",
	"AABAPPPAAAPPPPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRNNNNNNNNNKAAAAA",
	"AKHPPFPAAABAPPRVVVHHHHTHHHVVCCCVCCVCCCVVVVFBVVVVVVVVVVVVVVVVAAVVVRNNNNNRNNLAAAAAA",
	"ALPPPPAPAPPPHPRVVVHBF.T.BHVVCCCVCCVCCCVVVVVVVVCCVVCCVVCCVVCCAAVVVRNNNNAAANNKAAAAA",
	"AKPPPBPPFPTHPPRVVVTTTTTTTTVVCCCVCCVCCCVVVVVVVVCCVVCCVVCCVVCCUUVVVRNNNNAARNTNKAAAA",
	"AAKPPPPPPATPPPRVVVTB..T.THVVCCCVCCVCCCFVVVVVVVVVVVVVVVVVVVVVAAVVVRNNNAAAABTNNLAAA",
	"AAALKPPPPHAFPPRVVVHHHHTHTHVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVAAVVVRNNNNAABRNNNLAAA",
	"AAAAAKLLHBAAAPRVVVVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVVHVVVVVRNNNNABANNLLKAAA",
	"AAAAAAAABAAAAPRVVVVVVVVVVVVVVVVVVVVVVVVVVVFBVVVVVVVVVVVVVVVVVVVVVRNNNNBANLLAAAAAA",
	"AAAAAAAAABBKPPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRNNNBNLLAAAAAAAA",
	"AAAAAAAAAAAALPRRRRRRRRRRRRRRRRRRRRRRRRVVVVVRRRRRRRRRRRRRRRRRRRRRRRNNBLLAAAAAAAAAA",
	"AAAAAAAAAAAKPPPPPPPPPPPPPPPPPPPPPPPPPPPTTTNNNNNNNNNNNNNNNNNNNNNNNNNBBAAAAAAAAAAAA",
	"AAAAAAAAAAAAKAHPAPHPPBPPPPPPPAPPPPPPFPPTTTNNNNNNFNNBNNNNNNNRNNNNNNLLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAALPPPHPPPPPFAPPPHPBPPPPPPAPTTTNRNNNNFNBRNNNNNNNNNNNNNLAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAALKHPPAPPPPPPPHPPPPAPPPPPHTTTNNNNNNFBNNNNNNNNNNRNNNKAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAALLLLKLLKLLKLLLKLLKLLKLLTTTLKLLKLLKLLLKLLKLLKLLLLAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
]
```

---

## 5. Leyenda

Todo el mapa usa solo los caracteres existentes de `mapas.gd`:

| Char | Terreno | Bloquea | En la ciudad |
|---|---|---|---|
| `.` | Hierba | no | patios de los jardines |
| `T` | Camino | no | caminos de jardín y brazos de la Plaza Mayor |
| `F` | Flores | no | jardines, patios, bordes de avenida |
| `A` | Agua | sí | canal, estanques, pila de la plaza |
| `R` | Roca | sí | muralla (x14/x65, y9/y50) |
| `B` | Árbol | sí | jardines y alamedas |
| `H` | Seto | sí | cercas de jardín y arriates |
| `C` | Casa | sí | manzanas, templo, mercado, almacenes |
| `D` | Arena | no | desierto exterior (sin cambios) |
| `N` | Nieve | no | zona de nieve exterior (sin cambios) |
| `P` | Pantano | no | pantano exterior (sin cambios) |
| `V` | Pavimento | no | calles, plazas, aceras |
| `L` | Playa | no | costa exterior (sin cambios) |
| `U` | Puente | no | puentes y muelles del canal |
| `K` | Acantilado | sí | costa exterior (sin cambios) |
| `S` | Estatua | sí | fuente-estatua de la Plaza Mayor (única) |

---

## 6. Puntos de interés (rejilla 81x61)

| # | POI | Celda(s) | Notas |
|---|---|---|---|
| 1 | Inicio del jugador | (30,25) | dentro de la Plaza de los Maestros |
| 2 | Plaza de los Maestros | centro (30,23) | 7x7 libre, x27..33, y20..26 |
| 3 | Plaza Mayor y fuente-estatua | (40,30)–(41,31) | "S" 2x2 rodeada de agua "A" |
| 4 | Gran Puerta Norte | (40,9) / plaza (40,11) | 5 celdas en el muro, avenida N-S |
| 5 | Puerta Sur | (40,50) | avenida hacia el mercado |
| 6 | Puerta Oeste | (14,30) | avenida O-E |
| 7 | Puerta Este | (65,30) | avenida hacia el canal |
| 8 | Templo cívico | (45,14) | "C" 5x3, x43..47, y13..15 |
| 9 | Plaza del Templo | (46,17) | x43..50, y16..18, con jardín F/H |
| 10 | Núcleo denso NE | (56,22) | manzanas 3x3 con callejones de 1 |
| 11 | Mercado Mayor | (52,39) | x45..59, y34..45 |
| 12 | Almacenes del canal | (58,36) | "C" en la orilla oeste del canal |
| 13 | Jardín de los Naranjos N | (21,15) | x18..25, y13..18 |
| 14 | Jardín de los Naranjos S | (21,24) | x18..25, y21..27 |
| 15 | Parque del Estanque | (21,34) | estanque "A" x20..23, y34..35 |
| 16 | Jardín de Flores SO | (21,44) | x18..25, y42..46 |
| 17 | Canal y puerto interior | (60,14) y (60,44) | muelles "U"; puente de la avenida en y28..32 |
| 18 | Barrio residencial SO | (32,39) | casas con cruces peatonales |

---

## 7. Elementos de Astrub imposibles con nuestros assets

Nuestro render solo tiene 16 terrenos y un único edificio "C" (casas), una única
estatua "S" y puentes "U". Sustituciones propuestas [O]:

| Elemento de Astrub | Sustituto elegante |
|---|---|
| Templos con cúpula y columnata | Templo "C" 5x3 exento + plaza simétrica con setos "H" en fila (columnata) y flores "F" |
| Tejados azules característicos | No hay variantes de "C": se evoca con manzanas compactas y patios verdes interiores |
| Puerto marítimo con barcos | Canal interior con muelles "U", almacenes "C" y puentes; el mar queda fuera del muro |
| Varias estatuas y fuentes menores | Un solo "S" monumental en la Plaza Mayor; el resto se hace con flores/setos |
| Farolas, bancos, escalinatas, terrazas | Flores "F", setos "H" y árboles "B" como mobiliario; no hay desniveles |
| Mercadillo con toldos | Puestos "C" 2x2 en retícula con pasillos "V" de 2 |
| Ciudadanos y vendedores NPC | Roster de `npcs.gd` (maestros) ya repartido en la plaza; villanos decorativos |
| Interiores de edificios, varias plantas | No soportado: los "C" son solo huellas que bloquean |
| Murallas con torreones y rastrillos | Muro "R" + huecos "V" de 5 celdas en las puertas |

---

## 8. Notas de integración

1. Pegar el bloque de §4.3 en `mapas.gd` (61 filas, 81 caracteres cada una;
   verificado). El exterior de la isla no cambia.
2. `ENEMIGOS_INICIO`: mover **(60,34) → (59,34)** (en el canal). El resto
   (19 puntos) cae en celda transitable con este diseño (verificado por
   búsqueda en anchura sobre la rejilla final).
3. `JUGADOR_INICIO (30,25)` y `Npcs.CENTRO_PLAZA (30,23)` no cambian.
4. Actualizar los comentarios de `mapas.gd`: la calle secundaria x36..37
   desaparece; se añaden distrito cívico al N, núcleo denso al NE, jardines
   ampliados NO/SO y huecos en setos. El Mercado Mayor y el Canal conservan
   sus recuadros documentados (x45..59/y34..45 y x60..61/y13..46).
5. La esquina NO del mercado queda bajo la Plaza Mayor, igual que en el diseño
   actual (ambos recuadros se solapan desde antes).
6. `_zona_en` no cambia: la caja "ciudad" de `principal.gd` sigue siendo
   x29..51, y21..39; la mayoría del recinto sigue fuera de ella como hasta
   ahora.

---

## 9. Qué es medido, estimado u opinión

- **[M]** dimensiones del proyecto (81x61; interior 50x40; celda real 86x43);
  extensión del complejo real de Astrub en sub-mapas (tplg); tramos en píxeles
  de los planos (callejones 2–4 px, avenidas 10–16 px, manzanas 22–50 px);
  colores de la ciudad; validación del ASCII (anchos, conectividad, puertas,
  anclas, enemigos).
- **[E]** conversión px→celdas (≈2,5 px/celda, ±40%); identificación de
  murallas, puerto y plazas a partir de los planos; huellas de edificio.
- **[O]** la asignación de distritos (templo, mercado, oficios, residencial),
  las sustituciones de §7, la escala 81x61 y el trazado concreto del interior.
