extends RefCounted

## Mundo principal del prototipo: una isla grande de 61x45 celdas con cuatro
## zonas distintas y una ciudad amurallada en el centro.
##
## Diseño de las zonas (cuadrantes aproximados, con fronteras irregulares):
##   - Noroeste: BOSQUE   (hierba, árboles, setos y flores).
##   - Noreste:  DESIERTO (arena con rocas y algunos claros de hierba).
##   - Suroeste: PANTANO  (charcas de agua, juncos y árboles dispersos).
##   - Sureste:  NIEVE    (nieve con coníferas y rocas).
##   - Centro:   CIUDAD   (pavimento, plaza con fuente, casas y caminos).
##
## Dos avenidas (x = 30 vertical, y = 22 horizontal) cruzan toda la isla y
## enlazan la ciudad con las cuatro zonas a través de las puertas de su muralla.
## La costa es agua irregular de 2-3 celdas alrededor de toda la isla.
##
## Leyenda de terrenos (contrato con tablero.gd y principal.gd):
##   "." hierba        "T" camino          "F" flores
##   "A" agua (bloquea) "R" roca (bloquea) "B" árbol (bloquea)
##   "H" seto (bloquea) "C" casa (bloquea)
##   "D" arena/desierto "N" nieve         "P" pantano
##   "V" pavimento de ciudad
## Solo A, R, B, H y C bloquean el paso.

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
}

## Isla completa. Se genera de forma determinista y se incrusta como texto para
## que tipo_en sea O(1): una búsqueda por índice dentro de la fila.
const MAPA_PRINCIPAL := [
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAB.AA.FAAFBAAAAF.....AAAAAAHBAADDDDAAAAAA.D.DAAAAAADDDDAADAA",
	"AAFB.F...B....H..F.B...B...B..TDDDDDDDDDDDDDRD.DDDD.DDD.DDDAA",
	"AAAHF.HHB.H.B.B.FB....H..H..FBTDDDD.DDDDDDDDD.DDDDDDDDDDDDAAA",
	"AAA......F...........B..F.B.BDTDDDDDDDDDDDDDRDDDDDDDDRDDDDAAA",
	"AAA.BFB.B..F..HBBB.BB..HFB..DDTDDDRD.DDDDDDDDDDDDDDD.DDRDDDAA",
	"AAAB...H....H..BF...B...B.BB.DTDDDDDDDDDDDDDDDDDDDDDDDDDDDDAA",
	"AAABF....B.BB..BH..B.B...B..BHTDD.D.D.DRDDDDDDDDDDDDDDDDDDDAA",
	"AAA.BB.....HHBBH..HB.HB.HBHB.BT..DDDRDDDDDDDRDDDDDDDDDDDDDDAA",
	"AAAB.....FBB...HFB..HB..BF.B..TD.RDDDDDDDDDDDDDDRDDDDDDDDDAAA",
	"AAA..BBB.....BB...........F...TDDDDD.DD.DDDDDDDDD.DRDDDDDDAAA",
	"AAAB.B.B.FHB...HH.....B.....DDTDDDDDDD.DDDRDDDDDDDDDDDDDDRDAA",
	"AAABH..B..H...B.....BBF...B...TDDDDDDDDDDDDDDDD.RDDDDDDDDDDAA",
	"AAB..H..B.B..F.B..BH.....F..HBT.DDDDDDDDDDDDDDDDDDDDDDDDDDDAA",
	"AA...B.F....BBFF.B....B.BF.D.DTDD.DDDDDRDDDDDDDDDD.DDDDDDDDAA",
	"AAA.BHF...BH....BB...FHHHTHHHHTHHHHTHHHDRDDDDDDDDDDDDDDDDDDAA",
	"AAA.B..BBF.B.B..F.B...HVCTVVVCTCVCVTVVHDDDDDDDDDDDDDDDDDRDDAA",
	"AA...B.F..F..H.H..FB..HCVTCVVVTCVVCTVCHDDDDDDDRDDD.DDDDDDDAAA",
	"AA.BB.FPBB..P.....PPP.TTTTTVVVVVVVTTTTTDDD.NDNNDDNNDDDDDN.AAA",
	"AA.F..BA.A..A.PPB.PPPPHVVTCVVVVVVVCTVVH.DDDNDNNDDNNDDDDDNDDAA",
	"AA.PBPPA.PP.PPPP.BPPPHHCVTCVVFVFVVCTCVHNNDDNRNNDNBNNDDDNNDRAA",
	"AAATTTTTTTTTTTTTTTTTTTTTTTTVVVAVVVTTTTTTTTTTTTTTTTTTTTTTTTTAA",
	"AAAPPPPPBHP.PAPBFBPAPPHVCTVVVFVFVVCTVVHNNNDNDRNNNNNNDDDNNNNAA",
	"AAPPPAHPAPP.APPPBPAPABHVVTCVVVVVVVVTVCHNNN.NNNNNRNNRNNNNBNAAA",
	"AAPPPPBAPAPAPPPPAPAPAPTTTTTVVVVVVVTTTTTNNNNNNNNNBNBNBNNBNNAAA",
	"AAAPAPPAPPBBPPPPAPPPPPHVCTCCCCTVVCVTCVHBRNNRNBNBRNNNBNNNNNNAA",
	"AAAPPPPPPPPAPPPPPPPPPPHVCTCVCCTVVCVTCVHNNNNBNNNBBNBNNNBNNNBAA",
	"AAAPAPPPPPHPPPAPBPPPPBHHHTHHHHTHHHHTHHHRNNNNRNNNNBNNBNNNNNAAA",
	"AAPAPPPAAPPPAPPPPPPPPAPHPBPPPNTNNNBNNRNNNNNNNNNNNNNNNNNNNNAAA",
	"AAAPPPPPPPAPPPPPAPPAPPPPPPABNNTNNNNNNBNBNNBNBNNNNNNNNRNNBRAAA",
	"AAAPPAPPPPPPPAAPPPPPPPAHPHPPHNTNBNBNNNNNRNNNNBNNNNBNBNNNNNAAA",
	"AAAPPPPPPHPPPPBPHAPPPPPHHPPPNBTBNNBBNNBNNNNNNNNBNNNNNNNBRRAAA",
	"AAAPPPPPPPPHPHHAPPPPPBAPPPPAPATNNNNNNNNNBBNNNNNNNNNNNNNRBNAAA",
	"AAAPPPPAAPPPPPPPPAPPAAPPPPPBPPTNNNRBNNNNNNNNBBNNNNNBNNNNNBNAA",
	"AAAPPHPPPPPAAPPPPPPHHPPPPPPPAPTNRNNNNNNNNNNNBNNNBNNNNNNNNNNAA",
	"AAAPAPPHPPPPAPPPPPPPHPBAPPPNNBTNNNNBNBNNNRNNNNNNNBNNNNNNNNNAA",
	"AAAPPPPPPPPPAPPPPPPPPAPPAPPPPPTNNNNNNNNNNBBNNNBNNNNBBNNBNNNAA",
	"AAPPHPPPPAPPPAPAPHHPPPPPPPPPBPTPANNNNNNNBBBNNNNNNNNNNNNNNNNAA",
	"AABPPPPPPAAPAPPPPPABPPPPPPPNNNTNNNNNRNNNNNNNNNNNNNNNNNNNBNNAA",
	"AAAPPPPPHHPPPAPAPPAAPBPPBPPPNNTBBNNNNNNNNBNNNNNNNBNNNNNNNBNAA",
	"AAAAAPPPPPPPPPPPABHPPPAPPPPPNRTBNNNBNNBNNNNNNNBNNNNNNBNNNNBAA",
	"AAAAAAAAAAPPAAAAAAPAAAAPAAAAAATPPNNNAANNNNNNNNNBRNAAAAAANNNAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
]

## El jugador aparece en la plaza de la ciudad, junto a la fuente central.
const JUGADOR_INICIO := Vector2i(30, 23)
## Enemigos repartidos por las cuatro zonas, todos en celdas transitables.
const ENEMIGOS_INICIO := [
	Vector2i(12, 10),
	Vector2i(18, 6),
	Vector2i(45, 9),
	Vector2i(52, 15),
	Vector2i(12, 34),
	Vector2i(17, 37),
	Vector2i(45, 33),
	Vector2i(52, 39),
	Vector2i(24, 12),
	Vector2i(40, 30),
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
