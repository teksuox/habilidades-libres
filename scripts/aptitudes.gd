extends RefCounted

## Aptitudes del personaje (al estilo de las aptitudes de Wakfu): cada punto
## sube una estadística. Dos grupos:
##   "base"     -> vida, PA, PM, alcance, armadura
##   "elemento" -> maestrías que potencian los hechizos de ese elemento
##
## Campos: coste = puntos que cuesta subir 1 nivel; max = niveles máximos;
## valor = cuánto aporta cada nivel.

const APTITUDES := [
	{"id": "vida", "nombre": "Vida", "grupo": "base", "coste": 1, "max": 10, "valor": 8, "desc": "+8 de vida por nivel"},
	{"id": "pa", "nombre": "Puntos de Acción", "grupo": "base", "coste": 3, "max": 2, "valor": 1, "desc": "+1 PA por nivel (caro)"},
	{"id": "pm", "nombre": "Puntos de Movimiento", "grupo": "base", "coste": 3, "max": 2, "valor": 1, "desc": "+1 PM por nivel (caro)"},
	{"id": "alcance", "nombre": "Alcance", "grupo": "base", "coste": 2, "max": 3, "valor": 1, "desc": "+1 de alcance a los hechizos"},
	{"id": "armadura", "nombre": "Armadura", "grupo": "base", "coste": 2, "max": 3, "valor": 1, "desc": "Reduce 1 el daño recibido por nivel"},
	{"id": "fuego", "nombre": "Maestría Fuego", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Fuego"},
	{"id": "agua", "nombre": "Maestría Agua", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Agua"},
	{"id": "tierra", "nombre": "Maestría Tierra", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Tierra"},
	{"id": "aire", "nombre": "Maestría Aire", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Aire"},
	{"id": "luz", "nombre": "Maestría Luz", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Luz/Neutro y a curas/escudos"},
	{"id": "sombra", "nombre": "Maestría Sombra", "grupo": "elemento", "coste": 1, "max": 20, "valor": 3, "desc": "+3 de poder a hechizos de Sombra (drenaje y movilidad)"},
]

## Elemento de aptitud de cada hechizo, para aplicar la maestría correspondiente.
const APTITUD_HECHIZO := {
	# Fuego
	"chispa": "fuego", "llama": "fuego", "onda_calor": "fuego", "fenix": "fuego",
	# Agua
	"lanza_agua": "agua", "marea_vital": "agua", "ola_helada": "agua",
	# Tierra
	"muro_piedra": "tierra", "terremoto": "tierra", "piel_piedra": "tierra", "lanza_roca": "tierra",
	# Aire
	"rafaga": "aire", "tormenta": "aire", "ciclon": "aire", "daga_viento": "aire",
	# Luz: neutro y soporte
	"golpe_neutro": "luz", "impacto_neutro": "luz", "golpe_certero": "luz", "contragolpe": "luz",
	"bendicion": "luz", "curacion": "luz", "baluarte": "luz", "purificacion": "luz",
	# Sombra: drenaje y movilidad
	"drenaje": "sombra", "salto": "sombra", "impulso": "sombra", "traslacion": "sombra", "paso_fantasma": "sombra",
}


static func por_id(id: String) -> Dictionary:
	for a in APTITUDES:
		if str(a["id"]) == id:
			return a
	return APTITUDES[0]


static func de_grupo(grupo: String) -> Array:
	var lista: Array = []
	for a in APTITUDES:
		if str(a["grupo"]) == grupo:
			lista.append(a)
	return lista


static func aptitud_de_hechizo(id: String) -> String:
	return str(APTITUD_HECHIZO.get(id, "luz"))
