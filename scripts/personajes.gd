extends RefCounted

## Apariencias del personaje (sprites de Pipoya, 32x32, 3 fotogramas por dirección).
## El personaje es genérico: la apariencia es solo visual.

const APARIENCIAS := [
	{"id": "male_01", "nombre": "Chico 1", "archivo": "male_01.png"},
	{"id": "male_02", "nombre": "Chico 2", "archivo": "male_02.png"},
	{"id": "male_03", "nombre": "Chico 3", "archivo": "male_03.png"},
	{"id": "female_01", "nombre": "Chica 1", "archivo": "female_01.png"},
	{"id": "female_02", "nombre": "Chica 2", "archivo": "female_02.png"},
]


static func ruta_idle(apariencia_id: String) -> String:
	for a in APARIENCIAS:
		if str(a["id"]) == apariencia_id:
			return "res://assets/pipoya/personajes/" + str(a["archivo"])
	return "res://assets/pipoya/personajes/male_01.png"
