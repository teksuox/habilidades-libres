extends RefCounted

## Roster de NPCs del pueblo: un "maestro de escuela" por cada escuela de
## Datos.ESCUELAS (fuego, agua, tierra, aire, neutro, soporte y movilidad) y el
## "Maestro de habilidades", que abre la pantalla completa de habilidades y
## aptitudes.
##
## Este archivo no depende de otros scripts: los ids de escuela y de apariencia
## se copian como texto (coinciden con Datos.ESCUELAS y Personajes.APARIENCIAS)
## para que el roster pueda cargarse solo.
##
## Integración prevista:
##   - principal.gd coloca el roster en el pueblo con
##     `Npcs.colocar_en_plaza(Mapas.celdas_bloqueadas())` y lo guarda en
##     `mundo_npcs`. Cada NPC devuelto lleva una clave "pos" (Vector2i).
##   - El clic derecho sobre un NPC de tipo "escuela" abre la lista de hechizos
##     filtrada por su escuela (`Npcs.por_escuela(...)` + Datos.HECHIZOS).
##   - El clic derecho sobre el NPC de tipo "build" abre la pantalla completa
##     de habilidades/aptitudes.
##   - VILLANOS son NPCs decorativos de la ciudad (tipo "villano"): solo
##     muestran un saludo corto en una caja de diálogo al hacer clic derecho.
##     principal.gd los reparte por huecos libres alrededor de la plaza y del
##     mercado con `_hueco_cercano`.
##   - tablero.gd dibuja cada NPC con su "color" e "icono" (un glifo textual).
##
## Campos de cada NPC:
##   id          identificador único
##   nombre      nombre propio
##   escuela     id de Datos.ESCUELAS ("" para el maestro de build)
##   tipo        "escuela" | "build"
##   color       color hex acorde a su elemento
##   icono       símbolo textual de una sola pieza
##   apariencia  id de Personajes.APARIENCIAS
##   archivo     ruta res:// del spritesheet de Pipoya (96x128) que lo dibuja
##   saludo      frase al hablar por primera vez
##   despedida   frase al terminar
##   descripcion resumen corto de lo que enseña
##   consejo     pista de juego
##   offset      desplazamiento respecto al centro de la plaza (Vector2i)

## Centro de la plaza: hoy coincide con Mapas.JUGADOR_INICIO. Los NPCs se reparten
## a su alrededor con desplazamientos relativos para sobrevivir a cambios del
## mapa (si el mapa se rediseña, basta con ajustar los offsets).
const CENTRO_PLAZA := Vector2i(30, 23)

## Radio máximo (distancia Manhattan) que explora colocar_en_plaza cuando la
## celda base está ocupada.
const RADIO_BUSQUEDA := 6

const NPCS := [
	# --- Escuela de Fuego ---
	{
		"id": "maestra_fuego",
		"nombre": "Ignara",
		"escuela": "fuego",
		"tipo": "escuela",
		"color": "#e8643a",
		"icono": "♨",
		"apariencia": "female_01",
		"archivo": "res://assets/pipoya/npcs/npc_fuego.png",
		"saludo": "Bienvenido a la forja. Aquí el fuego enseña antes de herir.",
		"despedida": "Que tus llamas nunca se apaguen... salvo cuando toque.",
		"descripcion": "Maestra del fuego: daño directo y áreas ardientes.",
		"consejo": "El fuego brilla en área: apunta para que el 3x3 alcance a varios muñecos.",
		"offset": Vector2i(-3, -1),
	},
	# --- Escuela de Agua ---
	{
		"id": "maestro_agua",
		"nombre": "Maren",
		"escuela": "agua",
		"tipo": "escuela",
		"color": "#3a8fe8",
		"icono": "≈",
		"apariencia": "male_02",
		"archivo": "res://assets/pipoya/npcs/npc_agua.png",
		"saludo": "El agua escucha antes de golpear. ¿Qué traes?",
		"despedida": "Fluye, no forces.",
		"descripcion": "Maestro del agua: daño, curación y robo de vida.",
		"consejo": "Lanza de agua y Drenaje curan mientras dañan: aguantarás más rondas.",
		"offset": Vector2i(-2, 2),
	},
	# --- Escuela de Tierra ---
	{
		"id": "maestro_tierra",
		"nombre": "Gravin",
		"escuela": "tierra",
		"tipo": "escuela",
		"color": "#b08a4a",
		"icono": "▲",
		"apariencia": "male_03",
		"archivo": "res://assets/pipoya/npcs/npc_tierra.png",
		"saludo": "Pisa fuerte y no te moverán. Mira lo que la roca puede hacer.",
		"despedida": "La piedra recuerda cada paso. Deja el tuyo.",
		"descripcion": "Maestro de la tierra: golpes contundentes, empujes y escudos.",
		"consejo": "Terremoto empuja en 3x3: lánzalo desde fuera del área para no quedar en medio.",
		"offset": Vector2i(2, 3),
	},
	# --- Escuela de Aire ---
	{
		"id": "maestra_aire",
		"nombre": "Zéfira",
		"escuela": "aire",
		"tipo": "escuela",
		"color": "#4fc98a",
		"icono": "↻",
		"apariencia": "female_02",
		"archivo": "res://assets/pipoya/npcs/npc_aire.png",
		"saludo": "¡Rápido, rápido! El viento no espera a los lentos.",
		"despedida": "Si dudas, muévete: el viento suele decidir por ti.",
		"descripcion": "Maestra del aire: alcance largo, empujes y tormentas.",
		"consejo": "Ráfaga llega a 6 celdas y empuja: aleja a los enemigos antes de que te rodeen.",
		"offset": Vector2i(3, 1),
	},
	# --- Escuela Neutra ---
	{
		"id": "maestro_neutro",
		"nombre": "Nexo",
		"escuela": "neutro",
		"tipo": "escuela",
		"color": "#b9b9c8",
		"icono": "★",
		"apariencia": "male_01",
		"archivo": "res://assets/pipoya/npcs/npc_neutro.png",
		"saludo": "No tomo partido. Pruebo lo que funciona. ¿Empezamos?",
		"despedida": "Mide, prueba y decide. Eso es todo.",
		"descripcion": "Maestro del neutro: ataques precisos y baratos.",
		"consejo": "El neutro gasta poco: Golpe neutro (2 PA) deja margen para moverte o lanzar otra cosa.",
		"offset": Vector2i(-4, 3),
	},
	# --- Escuela de Soporte ---
	{
		"id": "maestra_soporte",
		"nombre": "Lumina",
		"escuela": "soporte",
		"tipo": "escuela",
		"color": "#d8b94a",
		"icono": "♥",
		"apariencia": "female_01",
		"archivo": "res://assets/pipoya/npcs/npc_soporte.png",
		"saludo": "Antes de ganar, aprende a no caer. Te enseño a sostenerte.",
		"despedida": "Cuídate; vuelve cuando necesites un respiro.",
		"descripcion": "Maestra del soporte: curaciones, escudos y ayudas.",
		"consejo": "Bendición y Curación se lanzan sobre ti: úsalas antes de un combate duro.",
		"offset": Vector2i(0, -3),
	},
	# --- Escuela de Movilidad ---
	{
		"id": "maestra_movilidad",
		"nombre": "Trisca",
		"escuela": "movilidad",
		"tipo": "escuela",
		"color": "#9a7ad8",
		"icono": "→",
		"apariencia": "female_02",
		"archivo": "res://assets/pipoya/npcs/npc_movilidad.png",
		"saludo": "¿Quieres llegar antes? Aprende a ir donde nadie te espera.",
		"despedida": "¡Nos vemos al otro lado!",
		"descripcion": "Maestra de la movilidad: saltos, teletransportes y PM.",
		"consejo": "Salto cruza hasta 4 celdas: escapa de un cerco o alcanza una cobertura.",
		"offset": Vector2i(4, -2),
	},
	# --- Pantalla completa de habilidades/aptitudes ---
	{
		"id": "maestro_habilidades",
		"nombre": "Maestro de habilidades",
		"escuela": "",
		"tipo": "build",
		"color": "#e6c86e",
		"icono": "◆",
		"apariencia": "male_02",
		"archivo": "res://assets/pipoya/npcs/npc_habilidades.png",
		"saludo": "¿Quieres probar todas tus habilidades en un mismo sitio? Aquí está la pantalla completa.",
		"despedida": "Elige, combina y vuelve al pueblo a probarlo.",
		"descripcion": "Abre la pantalla completa de habilidades y aptitudes.",
		"consejo": "Combina escuelas: las sinergias dan bonos al empezar el combate.",
		"offset": Vector2i(0, 3),
	},
]


## Villanos decorativos de la ciudad (tipo "villano"): pícaros, guardias
## corruptos, mascotas callejeras y tahúres que dan vida a las calles al estilo
## de una capital comercial. No abren menús ni combate: al hacer clic derecho
## muestran su "saludo" en la caja de diálogo genérica.
##
## Los sprites salen de categorías variadas de PIPOYA FREE RPG Character
## Sprites 32x32 (Other, Soldier, Animal, Male y Female) y se copiaron a
## assets/pipoya/npcs/ con nombres normalizados villano_01.png … villano_09.png.
## La carpeta "Japanese school characters" del paquete está vacía, así que no
## hay sprites de esa categoría. Todos los spritesheets son de 96x128 (3x4
## fotogramas), igual que el resto de NPCs.
##
## Campos de cada villano:
##   id      identificador único
##   nombre  nombre propio con guiño humorístico
##   tipo    siempre "villano" (lo usa el match de interacción)
##   color   color de respaldo si la textura no carga
##   icono   glifo de respaldo
##   archivo ruta res:// del spritesheet de Pipoya
##   saludo  frase corta que muestra la caja de diálogo
const VILLANOS := [
	{
		"id": "villano_01",
		"nombre": "Timo el Carterista",
		"tipo": "villano",
		"color": "#8a6ad8",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_01.png",
		"saludo": "¿Un autógrafo? Mejor un bolsillo descuidado.",
	},
	{
		"id": "villano_02",
		"nombre": "Mascahuesos",
		"tipo": "villano",
		"color": "#b08a4a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_02.png",
		"saludo": "Grrr... digo, buenas tardes. ¿Tienes algo de comer?",
	},
	{
		"id": "villano_03",
		"nombre": "Sargento Clang",
		"tipo": "villano",
		"color": "#c04a4a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_03.png",
		"saludo": "¡Circule! Aquí no se estacionan las dudas.",
	},
	{
		"id": "villano_04",
		"nombre": "Cabo Púa",
		"tipo": "villano",
		"color": "#c07a3a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_04.png",
		"saludo": "Yo vigilo la puerta. Tú vigila tu bolsa.",
	},
	{
		"id": "villano_05",
		"nombre": "Doña Musaraña",
		"tipo": "villano",
		"color": "#7a7a8a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_05.png",
		"saludo": "Miau. Si me das pescado, finjo no verte.",
	},
	{
		"id": "villano_06",
		"nombre": "Canelo el Pulgoso",
		"tipo": "villano",
		"color": "#b08a4a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_06.png",
		"saludo": "¡Guau! ¿Ese hueso es tuyo o de nadie?",
	},
	{
		"id": "villano_07",
		"nombre": "El Susurrador",
		"tipo": "villano",
		"color": "#5a4a7a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_07.png",
		"saludo": "Psst... todo lo que oyes aquí tiene un precio.",
	},
	{
		"id": "villano_08",
		"nombre": "Nieve la Contrabandista",
		"tipo": "villano",
		"color": "#4a8ac0",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_08.png",
		"saludo": "Llevo cosas que no preguntes de dónde salen.",
	},
	{
		"id": "villano_09",
		"nombre": "Rengo el Tahúr",
		"tipo": "villano",
		"color": "#7a5a3a",
		"icono": "☠",
		"archivo": "res://assets/pipoya/npcs/villano_09.png",
		"saludo": "¿Una mano de cartas? Te dejo ganar la primera.",
	},
]


## Posición base de un NPC: centro de la plaza más su desplazamiento.
static func posicion(npc: Dictionary) -> Vector2i:
	var desplazamiento: Vector2i = npc.get("offset", Vector2i.ZERO)
	return CENTRO_PLAZA + desplazamiento


## Devuelve copias del roster con una "pos" libre cerca de su posición base.
## `bloqueadas` es un diccionario Vector2i -> true (por ejemplo,
## Mapas.celdas_bloqueadas()). Se buscan huecos en anillos de Manhattan de
## radio 0..RADIO_BUSQUEDA y se evitan las celdas bloqueadas y las ya
## asignadas a otro NPC. Si no hay hueco, se conserva la posición base.
static func colocar_en_plaza(bloqueadas: Dictionary) -> Array:
	var resultado: Array = []
	var asignadas := {}
	for npc in NPCS:
		var copia: Dictionary = npc.duplicate(true)
		var base := posicion(copia)
		var elegida := base
		var encontrada := false
		for radio in range(0, RADIO_BUSQUEDA + 1):
			for celda in _anillo(base, radio):
				if bloqueadas.has(celda) or asignadas.has(celda):
					continue
				elegida = celda
				encontrada = true
				break
			if encontrada:
				break
		copia["pos"] = elegida
		asignadas[elegida] = true
		resultado.append(copia)
	return resultado


## Celdas a distancia Manhattan exacta `radio` de `centro`, en orden estable
## (norte, oeste, este, sur...). Es el "anillo" que recorre la búsqueda espiral.
static func _anillo(centro: Vector2i, radio: int) -> Array[Vector2i]:
	var celdas: Array[Vector2i] = []
	if radio == 0:
		celdas.append(centro)
		return celdas
	for dy in range(-radio, radio + 1):
		for dx in range(-radio, radio + 1):
			if absi(dx) + absi(dy) != radio:
				continue
			celdas.append(centro + Vector2i(dx, dy))
	return celdas


## Primer NPC de la escuela indicada ({} si no existe). Útil para filtrar la
## lista de hechizos al hacer clic derecho sobre un maestro.
static func por_escuela(escuela: String) -> Dictionary:
	for npc in NPCS:
		if str(npc["escuela"]) == escuela:
			return npc
	return {}


## NPC por id ({} si no existe).
static func por_id(id: String) -> Dictionary:
	for npc in NPCS:
		if str(npc["id"]) == id:
			return npc
	return {}


## Ids de las escuelas que tienen maestro, en el orden del roster.
static func escuelas_cubiertas() -> Array:
	var cubiertas: Array = []
	for npc in NPCS:
		var escuela := str(npc["escuela"])
		if escuela != "" and not cubiertas.has(escuela):
			cubiertas.append(escuela)
	return cubiertas
