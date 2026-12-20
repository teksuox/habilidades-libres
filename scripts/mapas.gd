extends RefCounted

## Mundo principal del prototipo: una gran isla exuberante de 61x45 celdas con
## cuatro zonas muy distintas alrededor de una ciudad amurallada en el centro.
##
## Diseño del mundo:
##   - Noroeste  BOSQUE:   bosque denso con claros, setos, flores y un río que lo
##                        cruza de norte a sur (con puentes donde pasan caminos).
##   - Noreste   DESIERTO: dunas de arena, rocas y un oasis con agua y palmeras.
##   - Suroeste  PANTANO:  charcas de agua dispersas, juncos (setos) y árboles
##                        retorcidos entre el barro.
##   - Sureste   NIEVE:    nieve, coníferas, rocas y un lago helado.
##   - Centro    CIUDAD:   muralla de piedra con cuatro puertas, plaza con
##                        fuente, calles en cruz, distritos de casas y jardines.
##
## La costa alterna playas transitables con tramos de acantilado sobre un mar
## irregular. Cuatro avenidas salen de las puertas de la ciudad y llegan a la
## costa; además hay una senda en el bosque (cruza el río por un puente) y otra
## en el desierto que lleva al oasis.
##
## Leyenda de terrenos (contrato con tablero.gd y principal.gd):
##   "." hierba        "T" camino          "F" flores
##   "A" agua (bloquea) "R" roca (bloquea) "B" árbol (bloquea)
##   "H" seto (bloquea) "C" casa (bloquea) "K" acantilado (bloquea)
##   "D" arena/desierto "N" nieve          "P" pantano
##   "V" pavimento de ciudad
##   "L" playa (transitable)   "U" puente (transitable)
## Solo A, R, B, H, C y K bloquean el paso.

const ANCHO := 61
const ALTO := 45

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
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAALTLLLLLLLLLLLAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAALLLTLLLLLLLLLLLLLLAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAALLLLAAAAAALLLLLTTDDDDDDDDDLLLLLLLLLLLAAAAAAAAAA",
	"AAAAAAAAAAAKKAALLLLLLLLLLLLLLTFDDDDDDDDDDDDLLLLLLLLLLAAAAAAAA",
	"AAAAAAAAAKKKKKALLLLLLLLLLLBB.T.DDDDDDDDDRDDDDBB.DLLLLLAAAAAAA",
	"AAAAAAAAKKKKKAA.......BBBBBB.T.DDDDDDDDDDDDD..A.FDDLLLLAAAAAA",
	"AAAAAALLLKKBBA.....FBBBBBHBB.T.DDDDDDDDDRDDB.AAABDDDLLLAAAAAA",
	"AAAAALLLLLFBBAA..HFF.BBBBHBB.T.DDDDDDDDDDDD.AAAABDDDRLLLAAAAA",
	"AAAALLLLBBBBBAA.....B.BBB.HBFT.RDDDRDDDDDDDB.AAABDDDDLLLAAAAA",
	"AAALLLLBBTTTTUA.......F.B....T.DDDDDDDDDDDDDFTB.DDDDDDLLAAAAA",
	"AAALLTTTTTBBBUUTT.B......FFF.TTDDDDDDDDDDDDDRTTDDDDDDDLLAAAAA",
	"AAALLTTF.BFBBAABTTTT.H..F.....TDDDDDDDRRRDDDDDTDRDDDDRLLLAAAA",
	"AAALL......BBBAABBBBFF........TDDDDDDDDDDDDDDDTDDDDDDDLLLAAAA",
	"AAALLH.....BBBAA.....RRRRRRRRCVCRRRRRRRRDDDDDDTTDDDDDDDLLAAAA",
	"AAALLF.HF...BBBAABBB.RVVVVVVVVVVVVVVVVVRDDDDDDDTDDDRDRLLLAAAA",
	"AAALL..H...FHBBBABBB.RVCCCCVHHVHHVCCCCVRDDDDDDDTRDDDDDLLLAAAA",
	"AAALLF....F..BBBAHHB.RVVVVVVHFVFHVVVVVVRDDDDDRDTDDDDDDLLAAAAA",
	"AAALLF....F..H.HAB...RVCCCCVHFVFHVCCCCVRDDDDDDTTDDDDDLLLAAAAA",
	"AAALLBB...FFFF.AAFBB.RVCCCCVVVVVVVCCCCVRDDDDDDTRDRDDDLLLAAAAA",
	"AAALLHBBB.TTTTTUTTT..RVCCCCVVVFVVVCCCCVRDDDDDDTDDDDDDTTAAAAAA",
	"AAALLBBHTTTF.F.A..TTTVVVVVVVVFAFVVVVVVVVTTTDDDDDDDTTTTLAAAAAA",
	"AAATTTTTTBPPFPPAAPBPPRVCCCCVVVVVVVCCCCVRNNTTTTTTTTTNNLLAAAAAA",
	"AAALLPBPPPPPPPFAAPPPPRVCCCCVVVVVVVCCCCVRNNNNNNBNNNNNNLLAAAAAA",
	"AAALLPPPPPFBPPBPABFPPRVCCCCVHFVFHVCCCCVRNNNRNNNNNNNNNLLAAAAAA",
	"AAALLPPPPPPPPPFPAAPPPRVVVVVVHFVFHVVVVVVRNNNNNNNNNNNRNLLAAAAAA",
	"AAALLBPPPBHHHPPPPAAAPRVCCCCVHHVHHVCCCCVRNNNNNNNNNNNNNKKAAAAAA",
	"AAALLPBPPPAAAAHPPBPPPRVVVVVVVVVVVVVVVVVRNNNNNNNNNNNNNKKKAAAAA",
	"AAALLPPPPPAAAAPPPPPPBRRRRRRRRCVCRRRRRRRRNNNNNNNNNNNNNKKKAAAAA",
	"AAALLPPPPAAAAAAHPPPPPPPPBPPPPPTNNBBBBBBNNNNNNNNNNNNNNNKKAAAAA",
	"AAALLLLPPAAAAAAHPPPPPPPFPPPPPPTNNBBBBBBBNNBNBNNBRNNNNNKKKAAAA",
	"AAALLLLLHAAAAAHHPFPPPPFBPPPPPPTTNBBBBBBBNBBBBABRNNBNNNKKKAAAA",
	"AAAAALLLKHAAAAHPPPPPPFPPPPPPPPPTNNBBBBBBNBBAAAAAARBNNNNLKAAAA",
	"AAAAAAKKKKKHHHHPPPPPFPPPPPPPPFPTNNNBBBBBNNRAAAAAAARBNNLLLAAAA",
	"AAAAAAAKKKKPPPPHPPPPPBPPPPPPPFPTNNNNBBBNRNNAAAAAAANNNNLLLAAAA",
	"AAAAAAAAKKKLPPPFHHHHFPPPPPPPPPPTNNNNNNNNNBNAAAAAAARBNLLLAAAAA",
	"AAAAAAAAAKLLLPPPHHHHHPPPPPPFPPFTNNRNNNNRNNRAAAAAAABBLLLLAAAAA",
	"AAAAAAAAAALLLLFPPPHPLLLLLLPPPPPTNNNNNNNNNBBAAAAAALLLLLLAAAAAA",
	"AAAAAAAAAAALLLLLLLLLLLLLLLLLLPPTNNNNNNNNNLLLLLLLLLLLLLAAAAAAA",
	"AAAAAAAAAAAALLLLLLLLLLAALLLLLLTTNNNNNLLLLLLLLLLLLLLAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAALLLTLLLLLLLLLLLLAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAATTLLLLLLLLAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
]

## El jugador aparece en la plaza de la ciudad, junto a la fuente central.
const JUGADOR_INICIO := Vector2i(30, 23)
## Enemigos repartidos por las cuatro zonas, todos en celdas transitables y
## alcanzables a pie desde la plaza:
##   bosque 12,11 · 17,7 · 24,12   desierto 44,8 · 52,15
##   pantano 12,35 · 17,38 · 24,34  nieve 45,31 · 50,35
const ENEMIGOS_INICIO := [
	Vector2i(12, 11),
	Vector2i(17, 7),
	Vector2i(24, 12),
	Vector2i(44, 8),
	Vector2i(52, 15),
	Vector2i(12, 35),
	Vector2i(17, 38),
	Vector2i(24, 34),
	Vector2i(45, 31),
	Vector2i(50, 35),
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
