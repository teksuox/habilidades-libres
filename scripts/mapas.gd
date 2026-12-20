extends RefCounted

## Mundo principal del prototipo: una isla de 81x61 celdas con cuatro zonas muy
## distintas alrededor de una capital amurallada en el centro.
##
## Diseño del mundo (cuadrantes separados por x = 40 e y = 30):
##   - Noroeste  BOSQUE:   arboleda con claros, setos, flores y un río que baja
##                        serpenteando de norte a sur entre charcas.
##   - Noreste   DESIERTO: dunas de arena, rocas, palmeras y un oasis con agua.
##   - Suroeste  PANTANO:  barro, charcas de agua, juncos (setos) y árboles
##                        retorcidos.
##   - Sureste   NIEVE:    nieve, coníferas, rocas, estanques helados y un lago.
##   - Centro    CIUDAD:   capital amurallada de 29x23 celdas (x 24..52, y 18..40)
##                        con muralla de roca y cuatro puertas de tres celdas
##                        (norte y sur en x 39..41, oeste y este en y 29..31).
##
## Distritos de la capital (interior x 25..51, y 19..39):
##   - Plaza de los Maestros (NO): pozo central en (30,23) rodeado de jardineras,
##     una estatua y árboles. El jugador aparece en su borde sur, (30,25), y el
##     roster de NPC (npcs.gd) se reparte a su alrededor.
##   - Barrio de los Artesanos (NE): manzanas densas de 2x2 a 5x4 separadas por
##     callejones de una celda; es el distrito más edificado.
##   - Jardín de Amara (SO): seto perimetral con entrada norte y puerta trasera
##     sur, estanque, árboles, flores y un pabellón 2x2; villas 4x4 y 3x3 en el
##     borde este y dos casas 4x2 al sur.
##   - Mercado Mayor (SE): puestos 2x2 sobre la plaza de mercado (pasillos de
##     una a tres celdas) y dos manzanas grandes, 4x4 y 5x4, al sur.
##   - Plaza Mayor (centro): fuente en el cruce de las avenidas (40,30), con
##     estatuas y árboles en las esquinas; se pasa por ambos lados de la fuente.
##   - Avenidas: cruz de tres celdas que desemboca en las cuatro puertas y de la
##     que cuelgan todas las calles y callejones. El interior suma 234 casas
##     frente a 256 celdas de pavimento (52,2 % de V sobre C+V; antes 75,7 %),
##     más jardines, setos, estanques y plazas con contenido.
##   - Todo el mapa queda conectado a pie desde el inicio: sin bolsas aisladas
##     de celdas transitables.
##
## Avenidas (todas de 3 celdas de ancho, transitables y conectadas):
##   - Cruz principal desde las cuatro puertas hasta las cuatro costas:
##     norte x 39..41, sur x 39..41, oeste y 29..31, este y 29..31.
##   - Ramales a las cuatro zonas que forman lazos con la cruz:
##     horizontales y 11..13 y y 45..47, verticales x 14..16 y x 64..66.
##   - Claros al final de los ramales junto al bosque, el oasis, el pantano y
##     el lago.
##   - Los puentes "U" son las avenidas cruzando el río y las charcas interiores;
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
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAATAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKKTTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAALK.TTTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAALL..TTTKAAAAAAKKLAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAALLLLLLLLLLBB.TTTKKAAAKKKDLLLAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAALLLB..BB..B..B.TTTDKKKKKRDDDDLLLLAAALAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAALLLLAAAAATTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAALLB.LLLATTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAL..TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAALLTTTTT...B.H......BF.F.B..TTTDDDDDDDDBDRDDDDDDDRDDDTTAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAALATTTTTB...F....B..B......FTTTDDDDDDDDDDDDDDDDDDDDDDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAAALATTTTTH.B..BBB....B.H.....TTTDRDDDDDDDDDRDDDDDDDDDDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAL.TTTTTFBBHBB......BBBBB..HTTTDDDDDRRDRDDDBDDDDDDRBDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAKKTTTTT..BB.RRRRRRRRRRRRRRRTTTRRRRRRRRRRRDRDAAAAADTTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAKTUU...BBF.RCCCCVVCCCCVCCCVVVCCCCVCCCCCRDDAAAAAAATTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAKTUUB.....FRCCCCVVCCCCVCCCVVVCCCCVCCCCCRDDAAAAAAATTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAKKUUTB...H..RCCFVVVVVVFVVVVVVVVVVVVVVVVVRDDAAAAAAATTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAKAUTT..H....RCCVVVFVVVRCCCCVVVCCCCVCCCCCRDDDAAAAADTTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAKKFTTT...BB..RVVVVFAFVVVCCCCVVVCCCCVCCCCCRRDDDDDDDDDDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAAK..TTT..B...FRCCVVVFVVVVCCCCVVVCCCCVCCCCCRDDDDDDDDDDDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAKK..TTTB.H..B.RCCVVVVVVVVVVVVVVVVVVVVVVVVVRDDDDDDDRDDDTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAK...TTT...HF.HRVVFVVVVVVBVCCCVVVCCCCVCCCCCRDDDDDRDDDDDTTTAAAAAAAAKKAAAA",
	"AAAAAAAAAAK.B.TTTBB.....RCCCCCVCCCCVCCCVVVCCCCVCCCCCRDDDDDRDDDDDTTTKAAAAAAAKKAAAA",
	"AAAAAAAAAAKABBTTT...FHB.RCCCCCVCCCCVCCCVVVCCCCVCCCCCRDDDDRRDDDDRTTTKAAAAAAAKKAAAA",
	"AAAAAAAAAATTTUUTTTTTTTTTTVVVVVVVVVVVVBRVFVRBVVVVVVVVTTTTTTTTTTTTTTTTAAAAAAAKKAAAA",
	"AAAAAAAAAATTTTUUTTTTTTTTTVVVVVVVVVVVVVVFAFVVVVVVVVVVTTTTTTTTTTTTTTTTAAAAAAKKAAAAA",
	"AAAAAAAAAATTTTTTTUTTTTTTTVVVVVVVVVVVVBRVFVRBVVVVVVVVTTTTTTTTTTUTUTTTTAAAAKKKAAAAA",
	"AAAAAAAAAAKHPHTTTPAPPPPHRHHHHHVHHHHCCCCVVVVCCVVCCVCCRNANNNNNNBNBTTTBKKKKKKKKAAAAA",
	"AAAAAAAAAAKPPPTTTPPHPPBPRHFF...FF.HCCCCVVVVCCVVCCVCCRNNNNRNNNNANUTTNNNNNBNKAAAAAA",
	"AAAAAAAAAAKPAPUTTPPPPPPPRH..AA.CCBHCCCCVVVVVVVVVVVVVRBNNBNANNNRNTTTNNNBBNNKAAAAAA",
	"AAAAAAAAAALPPHTTTPPPPPPPRH..AA.CCBHCCCCVVVVVVVVVVVVVRNNNBNNNNNNNUTTNNNNBBNKAAAAAA",
	"AAAAAAAAAALPPPTTTBPPPPHHRHB..F.F..HVVVVVVVCCCCVCCCCCRRRNNBNANNNNUTTNBNNNBNKAAAAAA",
	"AAAAAAAAALLPPPTTTPPPPPPHRHHHHVHHHHHVCCCVVVCCCCVCCCCCRNNNBNNRNNNNTTTANRNNNNKAAAAAA",
	"AAAAAAAAALPPPPTTTPPPPPPPRCCCCVCCCCVVCCCVVVCCCCVCCCCCRNNNNBNNNNBNTTTNNNNNBNKAAAAAA",
	"AAAAAAAAALLHPPTTTPPPBHPPRCCCCVCCCCVVCCCVVVCCCCVCCCCCRNNNNBNNNNNNTTTNNNNNNKKAAAAAA",
	"AAAAAAAAAALLBPTTTHPBPPPHRRRRRRRRRRRRRRRTTTRRRRRRRRRRRBNNNNNBNNNBTUTNNNNKKKAAAAAAA",
	"AAAAAAAAAAALLHTTUPPPPPPPPPPPPPPPPPPPPPPTTTBNNNBNANNNRNNRNNNNNNRNTTTAKKKKAAAAAAAAA",
	"AAAAAAAAAAAALLTTTTTAPPPPPPPPPHAPHPPAPHPTTTNNNNANNNNNNBNNNRNBNNTTTTTKKAAAAAAAAAAAA",
	"AAAAAAAAAAAAALTTTTTPPPPPPPPPPPPPPPPHPPPTTTABNNBNNNNNBNNNNNNNNRTTTTTLAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAATTTTTPAPPPPPPPPPPPPPPABPPTTTNNNNBNANNNNNBRNBNNNNTTTTTAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAATTTTTTTTTTTTTTTTTTTTTUTTTTTTTTTTTTTTTTTTTTTTTTTUTTTTAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAATTTTTTTTTTUTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAALLLAAATTTTTTTTTTTTTTTTTUTTTTTTTTTTTTTTTTTTTTTTTTAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAALLAAAAALLPPPAPPPTTTBNNLLLLLLALLNNNNBNNNLAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAALKAPPPPBTTTNBLLAAAAAAALNNLLLLLLLAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKAAAPHPTUTNNLAAAAAAAALLLLAAALLAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKAPAPPPTTTANLAAAAAAAAALLAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKPPPPPPTTTKKLAAAAAAAAALAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKKKPPPATTTKAAAAAAAAAAALAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKKKKPTTTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKKTAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
]

## El jugador aparece en la Plaza de los Maestros de la capital, dos celdas al
## sur del pozo. npcs.gd reparte el roster de maestros alrededor de (30,23),
## que es justo el pozo, así que todos quedan a la vista al empezar.
const JUGADOR_INICIO := Vector2i(30, 25)
## Enemigos repartidos por las cuatro zonas (cinco por zona), todos en celdas
## transitables, con espacio de vagabundeo y alcanzables a pie desde la plaza:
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
