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
## Distritos de la capital (interior x 15..64, y 10..49):
##   - Retícula: avenidas en cruz de 5 celdas desde las cuatro puertas (x 38..42
##     e y 28..32), anillo perimetral de 3 celdas pegado al muro y calles
##     secundarias de 2 celdas (x 26..27, 36..37 y 51..52; y 19..20 y 40..41).
##     Las manzanas miden ~8x6: acera de 1 celda y edificios "C" pegados de 3x3
##     a 6x4; los bulevares de la avenida suman 1 celda de acera por lado.
##   - Plaza de los Maestros (NO): 7x7 exacta centrada en (30,23), libre de
##     obstáculos; el jugador aparece en (30,25) y npcs.gd reparte el roster
##     de maestros alrededor de ese centro.
##   - Plaza Mayor (centro): 13x13 centrada en (40,30), con fuente de agua 3x3
##     en el cruce, cuatro árboles y parterres de flores.
##   - Mercado Mayor (SE): plaza de 15x12 (x 45..59, y 34..45) con doce puestos
##     2x2, dos cobertizos y pasillos de 1-2 celdas.
##   - Barrio administrativo (NO): manzanas densas junto a la Plaza de los
##     Maestros. El artesanal ocupa el NE (talleres y Jardín de los Naranjos) y
##     el residencial el SO (casas con cruces peatonales y el Jardín de Amara).
##   - Canal (x 60..61, y 13..46): agua con cuatro puentes de madera "U" (calles
##     norte y sur, avenida y puente del mercado).
##   - Muelles: dos embarcaderos "U" en la costa este, junto a almacenes.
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
## Solo A, R, B, H, C y K bloquean el paso.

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
	"AAAAAAL...F...RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRDDDDDDFKAAAAAAA",
	"AAAAAL...F....RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVFFFFFHHAAVVVRDDDFDDDDLKAAAAA",
	"AAAAAL.AF.....RVVVVCCCCCCVVVVCCCCCCVVVVVVVVVCCCCVCVVVFFFFFBHAAVVVRDDDDDDDDRLAAAAA",
	"AAAAAKABA.....RVVVVCCCCCCVVVVCCCCCCVVVVVVVVVVVVVVVVVVFFFFACHAAVVVRDDDBDADDDDLAAAA",
	"AAAALABAAA....RVVVVCCCCCCVVVVCCCCCCVVVVVVVVVCCCCVCVVVFFFAACCAAVVVRDDDDAAADDRDLAAA",
	"AAAL.FAAAA....RVVVVCCCCCCVVVVCCCCCCVVVVVVVVVCCCCVCVVVHBFFFBHAAVVVRDRDDAAADDDDDLAA",
	"AAL.FAAAAAA.B.RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVHHHFFHHAAVVVRDDDAAAABDDRDDKA",
	"AK.F.AAAAABB..RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRDDRBAAADDDDDDLA",
	"AAL..AAAAAB...RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRDDBBAAADDDDRKAA",
	"AALL..AAAB..F.RVVVVVVVVVVVVVVVVVVVHHVVVVVVVVVVVVVVVVVVVVVVVVAAVVVRDDDRDADDDDDLLAA",
	"AAAAL..AB..F..RVVVVCCCCCCVVVVVVVVVBHVVVVVVVVCCCCCCVVVVCCCCCVAAVVVRDDDDDDDDDDLAAAA",
	"AAAAAL.B..F...RVVVVCCCCCCVVVVVVVVVFHVVVVVVVVCCCCCCVVVVCCCCCVAAVVVRDDDDRDBDDLAAAAA",
	"AAAAAAL..F....RVVVVCCCCCCVVVVVVVVVFVVVVVVVVVVVFCCCVVVVCCCCCVAAVVVRDDDDDDDFKAAAAAA",
	"AAAAAAALF.....RVVVVCCCCCCVVVVVVVVVVBVVVVVVVVVBVCCCVVVVCCCCCVAAVVVRDBDDFRDLAAAAAAA",
	"AAAAAAAL......RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVAAVVVRDCCDDDDLAAAAAAA",
	"AAAAAAAL......RVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVAAVVVRDCCDDDUUUUUAAAA",
	"AAAAAAL.......VVVVVVVVVVVVVVVVVVVVVVVVVFVFVVVVVVVVVVVVVVVVVVUUVVVVDDDDDBDDLAAAAAA",
	"AAAATTTTTTTTTTVVVVVVVVVVVVVVVVVVVVVVVVVAAAVVVVVVVVVVVVVVVVVVUUVVVVTTTTTTTTTTAAAAA",
	"AAALPPATTTTTTTVVVVVVVVVVVVVVVVVVVVVVVVVAAAVVVVVVVVVVVVVVVVVVUUVVVVTTTTTTTTTTTLAAA",
	"AAALTTTTTTTTTTVVVVVVVVVVVVVVVVVVVVVVVVVAAAVVVVVVVVVVVVVVVVVVUUVVVVTTTTTTTTTTTLAAA",
	"AAAKPPPPPAPPTPVVVVVVVVVVVVVVVVVVVVVVVVVFVFVVVVVVVVVVVVVVVVVVUUVVVVNNNNNBNNNNNNLKA",
	"AAABAPFPPPPHTPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVAAVVVRNCCNBNNNNRNNNLA",
	"AAAALPPBPPHPUPRVVVVVVVVVVVVVHHHHFFVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRNCCBNNNNNNNNUUU",
	"AAAAALPAPHPPTPRVVVVCCVCCCVVVHBFFFFVBVVVVVVVVVVVCCVVCCVVCCCCCUUVVVRNNBNNNNNNNRNLAA",
	"AAAAALPPHPPPTPRVVVVCCVCCCVVVFFFAAFFVVVVVVVVVVVVCCVVCCVVCCCCCAAVVVRNBRNNNNNNNNLAAA",
	"AAAAALPHAPABFPRVVVVCCVCCCVVVHFFAAFFHVVVVVVVHFVVVVVVVVVVVVVVVAAVVVRNNNNNNNNNNKAAAA",
	"AAAAAKHAAAPPPPRVVVVVVVVVVVVVHBFFFFBHVVVVVVVHBVVCCVVCCVVCCVVVAAVVVRNNNRNNNNNLAAAAA",
	"AAAABHBAAAPPPPRVVVVVVVVVVVVVHHHHFFHHVVVVVVVHHVVCCVVCCVVCCVVVAAVVVRNNNNNNNNNLAAAAA",
	"AAABHPAAAAAPPPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVUUVVVRNNNNRNNNKAAAAAA",
	"AABAPPPAAAPPPPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVCCVVCCVVCCVVVUUVVVRNNNNNNNNNKAAAAA",
	"AKHPPFPAAABAPPRVVVVVVVVVVVVVHHHHFFHHVVVVVVVHHVVCCVVCCVVCCVVVAAVVVRNNNNNRNNLAAAAAA",
	"ALPPPPAPAPPPHPRVVVVCCCCCCVVVHBFFFFBHVVVVVVVHBVVVVVVVVVVVVVVVAAVVVRNNNNAAANNKAAAAA",
	"AKPPPBPPFPTHPPRVVVVCCCCCCVVVFFFAAFFFVVVVVVVFFVVCCVVCVVVCCCCCAAVVVRNNNNAARNTNKAAAA",
	"AAKPPPPPPATPPPRVVVVCCCCCCVVVHBFAAFBHVVVVVVVHBVVCCVVCCVVCCCCCAAVVVRNNNAAAABTNNLAAA",
	"AAALKPPPPHAFPPRVVVVVVVVVVVVVHHHHFFHHVVVVVVVHHHFFHHHVVHHHFFHHAAVVVRNNNNAABRNNNLAAA",
	"AAAAAKLLHBAAAPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRNNNNABANNLLKAAA",
	"AAAAAAAABAAAAPRVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVRNNNNBANLLAAAAAA",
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
##   nieve    (45,44) (52,44) (60,34) (64,44) (50,47)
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
	Vector2i(60, 34),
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
