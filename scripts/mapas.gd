extends RefCounted

## Mundo principal del prototipo: una isla de 81x61 celdas con cuatro zonas
## naturales alrededor de una capital amurallada que ocupa el centro.
##
## Diseño del mundo (cuadrantes separados por x = 40 e y = 30):
##   - Noroeste  BOSQUE:   arboleda con claros, flores, setos y un estanque alargado.
##   - Noreste   DESIERTO: dunas de arena, rocas, palmeras y un oasis con agua.
##   - Suroeste  PANTANO:  barro, charcas de agua, juncos (setos) y árboles
##                        retorcidos.
##   - Sureste   NIEVE:    nieve, coníferas, rocas y una laguna helada.
##   - Centro    CIUDAD:   capital amurallada con 50x40 celdas interiores
##                        (x 15..64, y 10..49). El muro de roca va por x = 14 y
##                        x = 65, y = 9 e y = 50, con cuatro puertas de 5 celdas
##                        (norte y sur en x 38..42, oeste y este en y 28..32).
##
## Distritos de la capital (interior x 15..64, y 10..49), con la gramática de
## Astrub: núcleo denso, avenidas anchas, callejones y grandes jardines.
##   - Muralla "R" en x = 14 y x = 65, y = 9 e y = 50, con cuatro puertas de 5
##     celdas (norte y sur en x 38..42, oeste y este en y 28..32).
##   - Retícula: avenidas en cruz de 5 celdas desde las cuatro puertas (x 38..42
##     e y 28..32) y anillo perimetral de 3 pegado al muro; calles secundarias
##     de 2 celdas (x 26..27, x 51..52, y 19..20 e y 40..41).
##   - Plaza de los Maestros (NO): 7x7 exacta en x 27..33, y 20..26, centrada
##     en (30,23) y libre de obstáculos; el jugador aparece en (30,25) y
##     npcs.gd reparte el roster de maestros alrededor de ese centro.
##   - Plaza Mayor (centro): 13x13 en x 34..46, y 24..36, reutilizada: fuente-
##     estatua "S" 2x2 en (40,30)..(41,31) dentro de una pila 4x4 "A", casa "C"
##     3x3 en x 44..46 / y 25..27 con acera, canal "A" en el borde oeste y
##     jardines "B/H/F" en las esquinas. Detalle en el bloque "PLAZA MAYOR"
##     bajo MAPA_PRINCIPAL.
##   - Distrito cívico (N): templo "C" 5x3 (x 43..47, y 13..15) asomado a la
##     avenida, con plaza del templo al sur y jardín simétrico de setos "H" y
##     flores "F".
##   - Núcleo denso (NE): manzanas de casas pegadas separadas por callejones de
##     1 celda, con patios de flores; es el casco viejo de tejados apretados.
##   - Mercado Mayor (SE): plaza en x 45..59, y 34..45, con puestos "C" 2x2 en
##     retícula, pasillos "V" de 1-2 celdas y naves junto al canal.
##   - Jardines (NO y SO): cuatro jardines cercados con setos "H" y puertas,
##     cruces de caminos "T", estanque en el parque SO, flores y árboles.
##   - Canal y puerto interior (E): canal de 2 celdas en x 60..61, y 13..46,
##     con tres puentes "U" (y 19..20, avenida y 28..32, y 40..41), dos muelles
##     "U" (y 14 e y 44) y almacenes "C" en la orilla oeste.
##   - Residencial (SO): casas con cruces peatonales entre la avenida y el
##     parque.
##   - Pavimento: el "V" se limita a calles, aceras y plazas; no quedan bandas
##     vacías, todo pavimento linda con manzanas, jardines, mercado o canal.
##   - Todo el mapa queda conectado a pie desde el inicio: sin bolsas aisladas
##     de celdas transitables.
##
## Avenidas exteriores (3 celdas de ancho, transitables y conectadas):
##   - Cruz desde las cuatro puertas hasta las cuatro costas:
##     norte x 39..41, sur x 39..41, oeste y 29..31, este y 29..31.
##   - Pasarela de tablones "U" sobre el pantano hasta el spawn (12,36).
##   - Los puentes "U" son también las avenidas cruzando charcas interiores;
##     las avenidas nunca cruzan el mar.
##
## La costa es irregular: playas "L" en la mayoría del litoral, acantilados "K"
## en tramos alternos y algunas ensenadas.
##
## Leyenda de terrenos (contrato con tablero.gd y principal.gd):
##   "." hierba        "T" camino          "F" flores
##   "A" agua (bloquea) "R" roca (bloquea) "B" árbol (bloquea)
##   "H" seto (bloquea) "C" casa (bloquea) "K" acantilado (bloquea)
##   "D" arena/desierto "N" nieve          "P" pantano
##   "V" pavimento de ciudad
##   "L" playa (transitable)   "U" puente (transitable)
##   "S" estatua (bloquea): fuente-estatua monumental de la Plaza Mayor.
## Solo A, R, B, H, C, K y S bloquean el paso.

const ANCHO := 81
const ALTO := 61

const TERRENOS := {
	".": {"nombre": "Hierba", "bloquea": false},
	"T": {"nombre": "Camino", "bloquea": false},
	"F": {"nombre": "Flores", "bloquea": false},
	"A": {"nombre": "Agua", "bloquea": true},
	"R": {"nombre": "Roca", "bloquea": true},
	"B": {"nombre": "Árbol", "bloquea": true},
	"H": {"nombre": "Seto", "bloquea": true},
	"C": {"nombre": "Casa", "bloquea": true},
	"D": {"nombre": "Arena", "bloquea": false},
	"N": {"nombre": "Nieve", "bloquea": false},
	"P": {"nombre": "Pantano", "bloquea": false},
	"V": {"nombre": "Pavimento", "bloquea": false},
	"L": {"nombre": "Playa", "bloquea": false},
	"U": {"nombre": "Puente", "bloquea": false},
	"K": {"nombre": "Acantilado", "bloquea": true},
	"S": {"nombre": "Estatua", "bloquea": true},
}

## Isla completa. Se genera de forma determinista y se incrusta como texto para
## que tipo_en sea O(1): una búsqueda por índice dentro de la fila.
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

## =====================================================================
## PLAZA MAYOR: pedacito de ciudad en 13x13 celdas, centrado en (40,30)
## =====================================================================
## Ocupa x 34..46 e y 24..36, justo donde se cruzan las avenidas en cruz de
## la capital (norte/sur x 38..42, oeste/este y 28..32). Se compone como la
## captura de referencia de Astrub: una casa de tejado azul a un lado, una
## fuente-estatua monumental en medio, agua y vegetación en las esquinas.
##
## Rejilla local (u = x - 34, v = y - 24), 13x13:
##
##        u:  0  1  2  3  4  5  6  7  8  9 10 11 12
##   v0  y24: B  H  F  V  T  T  T  T  T  V  F  V  V
##   v1  y25: H  F  V  V  T  T  T  T  T  V  C  C  C
##   v2  y26: F  V  V  V  T  T  T  T  T  V  C  C  C
##   v3  y27: V  V  V  V  T  T  T  T  T  V  C  C  C
##   v4  y28: T  T  T  T  V  V  V  V  V  V  T  T  T
##   v5  y29: T  T  T  T  V  A  A  A  A  V  T  T  T
##   v6  y30: T  T  T  T  V  A  S  S  A  V  T  T  T
##   v7  y31: T  T  T  T  V  A  S  S  A  V  T  T  T
##   v8  y32: T  T  T  T  V  A  A  A  A  V  T  T  T
##   v9  y33: A  A  F  V  V  F  V  V  V  V  V  V  V
##   v10 y34: A  A  V  F  T  T  T  T  T  V  V  F  V
##   v11 y35: A  A  V  V  T  T  T  T  T  V  V  F  H
##   v12 y36: A  A  F  V  T  T  T  T  T  V  V  H  B
##
## Piezas:
##   - Fuente-estatua "S": 2x2 en (40,30) (41,30) (40,31) (41,31), o sea el
##     bloque u6..7 / v6..7. Un 2x2 no puede centrarse en una sola celda
##     (13x13 tiene centro de celda en (40,30)); se centra en el cruce de
##     (40,30) con (41,31) y la pila lo rodea de forma simétrica.
##   - Pila de agua "A": anillo 4x4 en u5..8 / v5..8 = x 39..42, y 29..32
##     (la estatua ocupa su centro exacto) con un anillo de pavimento "V"
##     alrededor (v4, v9, u4 y u9) para rodearla.
##   - Casa "C": 3x3 en u10..12 / v1..3 = x 44..46, y 25..27, en la esquina
##     NE de la plaza: acera "V" al norte (v0) y al este (x47), y su fachada
##     este ocupa el borde de la plaza (u12) sin fundirse con la manzana
##     vecina.
##   - Canal "A": 2x4 en u0..1 / v9..12 = x 34..35, y 33..36, con orilla de
##     flores "F" (u2), como el río de la captura.
##   - Jardines de esquina: NO con árbol "B" en (34,24), setos "H" en
##     (35,24) y (34,25) y flores; SE con árbol "B" en (46,36), setos en
##     (45,36) y (46,35) y flores. Manchas de flores "F" sueltas entre las
##     losas en (36,33) y (39,33).
##   - Caminos "T": brazos de 3-5 celdas que empalman con las cuatro
##     avenidas (norte 5x4, sur 5x3, oeste 3x5, este 3x5).
##
## Límites respetados: la Plaza de los Maestros (x 27..33, y 20..26), su
## centro (30,23) y el inicio del jugador (30,25) quedan fuera del recuadro
## (x < 34) y siguen libres. Ningún spawn de ENEMIGOS_INICIO cae dentro.

## El jugador aparece en la Plaza de los Maestros de la capital, en (30,25),
## dentro del cuadro 7x7 centrado en (30,23). La plaza está libre de obstáculos
## y npcs.gd reparte el roster de maestros alrededor de ese centro, así que
## todos quedan a la vista al empezar.
const JUGADOR_INICIO := Vector2i(30, 25)
## Enemigos repartidos por las cuatro zonas (cinco por zona según _zona_en de
## principal.gd), todos en celdas transitables, con espacio de vagabundeo y
## alcanzables a pie desde la plaza. Con la capital ampliada, diecinueve caen
## dentro del recinto amurallado (calles, jardines, plazas y mercado) y uno en
## el pantano; su zona asignada sigue saliendo del cuadrante en que se hallan:
##   bosque   (18,14) (15,19) (18,22) (16,25) (26,12)
##   desierto (46,12) (54,14) (63,18) (58,12) (48,15)
##   pantano  (16,42) (21,38) (12,36) (24,46) (18,45)
##   nieve    (45,44) (52,44) (59,34) (64,44) (50,47)
const ENEMIGOS_INICIO := [
	Vector2i(18, 14),
	Vector2i(15, 19),
	Vector2i(18, 22),
	Vector2i(16, 25),
	Vector2i(26, 12),
	Vector2i(46, 12),
	Vector2i(54, 14),
	Vector2i(63, 18),
	Vector2i(58, 12),
	Vector2i(48, 15),
	Vector2i(16, 42),
	Vector2i(21, 38),
	Vector2i(12, 36),
	Vector2i(24, 46),
	Vector2i(18, 45),
	Vector2i(45, 44),
	Vector2i(52, 44),
	Vector2i(59, 34),
	Vector2i(64, 44),
	Vector2i(50, 47),
]


## Devuelve el tipo de terreno de una celda (hierba si está fuera del mapa).
static func tipo_en(celda: Vector2i) -> Dictionary:
	if celda.y < 0 or celda.y >= ALTO or celda.x < 0 or celda.x >= ANCHO:
		return TERRENOS["."]
	var fila: String = MAPA_PRINCIPAL[celda.y]
	return TERRENOS.get(fila[celda.x], TERRENOS["."])


static func bloquea(celda: Vector2i) -> bool:
	return bool(tipo_en(celda)["bloquea"])


## Diccionario Vector2i -> true con todas las celdas que bloquean el paso.
static func celdas_bloqueadas() -> Dictionary:
	var bloqueadas := {}
	for y in ALTO:
		for x in ANCHO:
			var celda := Vector2i(x, y)
			if bloquea(celda):
				bloqueadas[celda] = true
	return bloqueadas
