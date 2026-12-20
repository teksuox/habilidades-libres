extends RefCounted

## Progresión del personaje por niveles.
## Cada nivel da 1 punto de aptitud; las ranuras de habilidad se abren
## en los niveles indicados (empiezas con 2 y llegas a 6).

const NIVEL_MAX := 16
const PUNTOS_POR_NIVEL := 1

## nivel -> ranuras de habilidad disponibles al alcanzarlo.
const RANURAS_POR_NIVEL := {
	1: 2,
	5: 3,
	8: 4,
	12: 5,
	16: 6,
}


static func ranuras_en(nivel: int) -> int:
	var ranuras := 2
	for n in RANURAS_POR_NIVEL:
		if nivel >= int(n):
			ranuras = int(RANURAS_POR_NIVEL[n])
	return ranuras


static func puntos_totales(nivel: int) -> int:
	return maxi(0, (nivel - 1) * PUNTOS_POR_NIVEL)


static func xp_para_subir(nivel: int) -> int:
	return 100 * nivel


static func siguiente_hito(nivel: int) -> int:
	for n in RANURAS_POR_NIVEL:
		if int(n) > nivel:
			return int(n)
	return NIVEL_MAX
