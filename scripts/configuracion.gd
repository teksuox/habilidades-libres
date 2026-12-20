extends RefCounted

## Bases del juego en un único lugar.
##
## El personaje es GENÉRICO: no hay clases ni profesiones. Todos empiezan con
## las mismas estadísticas y se diferencian por las habilidades elegidas y las
## aptitudes repartidas.
##
## Otras bases repartidas por el proyecto:
##   scripts/progresion.gd -> niveles, ranuras de habilidad y XP
##   scripts/aptitudes.gd  -> catálogo de aptitudes y su coste
##   scripts/datos.gd      -> hechizos, escuelas y sinergias

const NOMBRE := "Habilidades Libres"

## Estadísticas base del personaje genérico (antes de aptitudes y sinergias).
const STATS_BASE := {
	"hp": 120,
	"pa": 6,
	"pm": 3,
	"escudo": 0,
}

## Elementos del juego. Los ids coinciden con las maestrías de aptitudes.
const ELEMENTOS := ["tierra", "agua", "fuego", "aire", "luz", "sombra"]
