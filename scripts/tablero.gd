extends Control

## Tablero táctico con vista ISOMÉTRICA (proyección en diamante, 2.5D). Pinta el
## terreno y los personajes con pixel art de los packs CC0 (ver
## assets/LICENCIAS.md) y cae al dibujo vectorial original si falta algún asset.
## No conoce las reglas del juego: solo dibuja el estado que le pasa
## principal.gd y emite clics/hover por celda.
##
## Proyección: pantalla(x, y) = origen + Vector2((x - y) * lado_x * 0.5,
## (x + y) * lado_y * 0.5), con lado_y = lado_x * 0.5 (aspecto 2:1). Cada celda
## es un rombo; el suelo se dibuja por profundidad (x + y ascendente) y los
## objetos/personajes se dibujan en pie en el centro de su rombo, intercalados
## con los obstáculos por profundidad.
##
## Tiene dos vistas:
##  - Mapa completo (por defecto): encaja todo el mapa en el Control. Es la que
##    usa el combate.
##  - Cámara que sigue al jugador (seguir_jugador = true): escala fija (rombo
##    de 36-86 px de ancho, zoom con la rueda entre 14 y 24 celdas visibles),
##    con zona muerta en pantalla, adelanto de marcha, recorte en los bordes
##    del mapa y un minimapa ortogonal en la esquina superior derecha. Es la de
##    exploración.
##
## El terreno se cachea por SECTORES (chunks de CHUNK x CHUNK celdas, cada uno
## en su propio SubViewport): se generan los visibles, se precarga el anillo
## vecino y se libera lo que queda a más de dos anillos, repartido entre varios
## fotogramas. Mientras un sector no está listo, sus celdas se dibujan con el
## método vectorial directo: nunca hay huecos ni parpadeos.

signal celda_clicada(celda: Vector2i)
signal celda_clicada_derecha(celda: Vector2i)
signal celda_soltada()
signal celda_hover(celda: Vector2i)

const Mapas = preload("res://scripts/mapas.gd")

const COLOR_JUGADOR := Color(0.29, 0.56, 0.91)
const COLOR_ENEMIGO := Color(0.85, 0.36, 0.36)
const COLOR_TEXTO := Color(1, 1, 1)
const COLOR_REJILLA := Color(0.067, 0.078, 0.102, 0.55)

# --- Cámara de seguimiento ---
# Con la cámara activa se ven ~15 celdas de ancho (la rueda del ratón ajusta
# entre 14 y 24). 15 celdas a 1280 px dan lx ≈ 85 px, casi la celda 1:1 de
# WAKFU (86 px, ver notas/proporciones-astrub.md): reproduce su escala de
# escritorio en vez de alejarse. El tamaño de celda no depende del tamaño del
# mundo: el mapa puede crecer sin cambiar el zoom. El streaming no sufre: con
# menos celdas visibles la caja proyectada es menor, así que se tocan menos
# sectores que antes con la misma rejilla de CHUNK y el mismo presupuesto.
var celdas_visibles := 15.0
const CELDAS_VISIBLES_MIN := 14.0
const CELDAS_VISIBLES_MAX := 24.0
# Ancho del rombo de celda con la cámara activa (el alto siempre es la mitad).
# 36 px es el mínimo legible y 86 px es la celda real de Wakfu a escala 1:1.
const CELDA_ANCHA_MIN := 36.0
const CELDA_ANCHA_MAX := 86.0
# Aspecto isométrico 2:1: alto = ancho * RELACION_ISO.
const RELACION_ISO := 0.5

# --- Sensación de cámara ---
# Zona muerta en pantalla (fracción del Control): el jugador se mueve dentro
# de ella sin arrastrar la cámara.
const CAMARA_ZONA_X := 0.12
const CAMARA_ZONA_Y := 0.08
# Adelanto de la cámara en la dirección de marcha, en celdas.
const CAMARA_ADELANTO := 1.5
# Rigidez del suavizado exponencial al salir de la zona muerta:
# t = 1 - exp(-CAMARA_RIGIDEZ * delta).
const CAMARA_RIGIDEZ := 9.0
# El adelanto entra y sale algo más despacio que el seguimiento.
const CAMARA_RIGIDEZ_ADELANTO := 6.0
# Tiempo sin tocar la rueda antes de regenerar los sectores tras el zoom.
const ZOOM_ESPERA := 0.15

# --- Streaming del suelo por sectores (chunks) ---
# Lado del sector en celdas. El mapa (81x61) queda en 6x4 sectores con 16 y la
# caja visible (con 15 celdas de ancho abarca ~34 celdas por eje, ~2 sectores)
# toca 3-4 sectores por eje. 16 se elige frente a 24: cada sector es de 256 celdas,
# así el primer sector visible aparece antes, el presupuesto de 4 ms alcanza
# para 1-2 por frame (con 24 serían 576 celdas y casi siempre solo uno) y al
# ajustar el zoom se invalidan texturas más pequeñas. Con 24 habría menos draw
# calls, pero el coste por sector crece más deprisa que el ahorro. Fácil de
# cambiar: todo el streaming deriva de esta constante.
const CHUNK := 16
# Anillos de sectores vecinos que se generan por adelantado.
const CHUNK_PRECARGA := 1
# Anillos que se conservan antes de liberar un sector (histéresis: evita
# regenerar al ir y volver por una frontera).
const CHUNK_MANTENER := 2
# Tope de sectores en memoria: acota la VRAM cuando se explora mucho.
const CHUNK_MAX := 40
# Presupuesto de generación por frame: como mucho dos sectores y ~4 ms.
const CHUNKS_POR_FRAME := 2
const PRESUPUESTO_CACHE_MS := 4.0
# Margen alrededor del sector (en lx) para no recortar la decoración del borde.
const CHUNK_MARGEN := 0.5

# --- Hierba animada sobre el caché ---
# El suelo estático se cachea, así que el viento se repinta solo alrededor del
# jugador: radio Manhattan en celdas y tope de celdas para acotar el coste.
const HIERBA_RADIO := 6
const HIERBA_MAX_CELDAS := 40

# --- Minimapa (solo con la cámara activa) ---
const MINIMAPA_MARGEN := 10.0
const MINIMAPA_ANCHO_MAX := 190.0
# El minimapa nunca ocupa más de esta fracción de la altura del Control.
const MINIMAPA_ALTO_FRAC := 0.32

# --- Rutas de los assets (todas opcionales: hay fallback vectorial) ---
const RUTA_HIERBA := "res://assets/tiny-town/Tiles/tile_0000.png"
const RUTA_HIERBA_VAR := "res://assets/tiny-town/Tiles/tile_0001.png"
const RUTA_FLORES := "res://assets/tiny-town/Tiles/tile_0002.png"
const RUTA_ROCA := "res://assets/tiny-farm/Tiles/tile_0077.png"
const RUTA_ROCA_GRANDE := "res://assets/tiny-farm/Tiles/tile_0089.png"
const RUTA_ATLAS_ROGUE := "res://assets/roguelike-rpg-pack/Spritesheet/roguelikeSheet_transparent.png"
const RUTA_JUGADOR := "res://assets/pipoya/personajes/male_01.png"
const RUTA_ENEMIGO_1 := "res://assets/pipoya/enemigos/enemy_01.png"
const RUTA_ENEMIGO_2 := "res://assets/pipoya/enemigos/enemy_02.png"
const RUTA_ENEMIGO_3 := "res://assets/pipoya/enemigos/enemy_03.png"

# Sprites de Pipoya: 32x32, 3 columnas x 4 filas (una fila por dirección).
# Orden de filas verificado recortando la hoja: 0 abajo (frente), 1 izquierda,
# 2 derecha y 3 arriba (espalda).
const TAM_JUGADOR := 32
const TAM_MONSTRUO := 32
# Tamaño de los personajes respecto al ancho de celda (lx): el jugador ocupa
# ~1.2-1.5 celdas de alto y los monstruos algo menos, al estilo Wakfu. El
# tamaño final se redondea a múltiplos del arte (32 px) para que el pixel art
# no tiemble al escalar con filtro nearest.
const ESCALA_JUGADOR := 1.4
const ESCALA_MONSTRUO := 1.15
# Los NPC del pueblo ocupan algo menos que el jugador para que la plaza respire.
const ESCALA_NPC := 1.05
# Velocidad del ciclo de caminata (fotogramas por segundo) de los NPC quietos.
const VELOCIDAD_ANIM_NPC := 5.0
const FRAMES := 3
const DIR_ABAJO := 0
const DIR_IZQUIERDA := 1
const DIR_DERECHA := 2
const DIR_ARRIBA := 3
# Celdas recorridas por fotograma de caminata: el ciclo va ligado a la
# distancia, así que su ritmo sigue la velocidad real de desplazamiento.
const PASO_ANIM := 0.6
# Salto mayor que este (en celdas) se trata como teletransporte/aparición.
const SALTO_MAX := 1.5
# Tiempo quieto tras el que el monstruo vuelve a la pose neutra.
const ESPERA_NEUTRA := 0.12
# El atlas de Kenney (roguelike) tiene celdas de 16 px con 1 px de margen.
const PASO_ATLAS := 17

var obstaculos: Dictionary = {}
var jugador_pos := Vector2i.ZERO
var enemigos: Array = []
var npcs: Array = []
var alcanzables: Dictionary = {}
var rango_resaltado: Dictionary = {}
var aoe_preview: Dictionary = {}

# --- Movimiento suave y ambiente ---
var usar_visuales := false
var jugador_visual := Vector2.ZERO
var enemigos_visuales: Dictionary = {}
var caminando := false
var ambiente := false
## Cámara que sigue al jugador (true) o mapa completo encajado (false).
## El setter redibuja al cambiarla desde fuera.
var seguir_jugador := false:
	set(valor):
		if valor and not seguir_jugador:
			# Al entrar en la vista de exploración la cámara arranca de nuevo
			# pegada al jugador.
			_camara_inicializada = false
		seguir_jugador = valor
		if is_inside_tree():
			queue_redraw()
var _tiempo := 0.0
var _acumulado_redibujo := 0.0
# Comparador de profundidad listo para reutilizar: evita crear una lambda por
# cubo en cada _draw.
var _cmp_profundidad: Callable

# --- Cámara con zona muerta ---
# Celda continua que queda en el centro del Control. Es el estado propio de la
# cámara: el jugador se mueve dentro de la zona muerta sin arrastrarla.
var _camara_celda := Vector2.ZERO
var _camara_inicializada := false
# Última posición del jugador (en celdas) para deducir su dirección de marcha.
var _camara_ultima_jug := Vector2.ZERO
# Adelanto suavizado en la dirección de marcha (en celdas).
var _adelanto := Vector2.ZERO

# --- Edificios ---
# Grupos de celdas "C" contiguas (flood-fill): cada grupo es UN edificio con
# huella propia. Se calculan una sola vez porque el mapa es estático.
var _edificios: Array = []
var _edificio_de: Dictionary = {}
var _edificios_listos := false
# Por edificio: sus bandas diagonales ya agrupadas y ordenadas (banda, celdas y
# la entidad de dibujo reutilizable). Evita escanear la huella entera por banda
# en cada redibujado.
var _bandas_edificios: Array = []
# Acumuladores de la sopa de triángulos de una banda: toda su geometría
# vectorial (tejados, muros, ventanas, líneas y chimenea) se envía al render con
# UNA llamada a RenderingServer. Cada banda guarda su sopa y solo la rehace si
# cambia el lx cuantizado (igual que el caché del suelo).
var _sopa_puntos := PackedVector2Array()
var _sopa_colores := PackedColorArray()
var _sopa_indices := PackedInt32Array()
# Entidades de obstáculo precomputadas para el `obstaculos` actual,
# indexadas por banda diagonal.
var _obst_cache_origen: Dictionary = {}
var _obst_por_banda: Dictionary = {}
# Props decorativos (antorchas, faroles, estandartes, puestos, bancos,
# barriles, cajones, vallas, macetas y estatuas) repartidos junto a edificios y
# plazas: se calculan una vez porque el mapa es estático y se indexan por banda
# como los obstáculos. Nunca bloquean el paso: son puro adorno con su propia
# profundidad.
var _props_listos := false
var _props_por_banda: Dictionary = {}
# Estatuas-fuente (celdas "Estatua") agrupadas por flood-fill como los
# edificios: se dibuja UNA fuente monumental por grupo, indexada por banda.
var _estatuas: Array = []
var _estatuas_listas := false
var _estatuas_por_banda: Dictionary = {}
var _estatua_de: Dictionary = {}
# Cubos por diagonal reutilizados entre redibujados (se vacían, no se recrean).
var _cubos: Array = []

# --- Streaming del suelo por sectores (chunks) --------------------------
# El mundo se divide en sectores de CHUNK x CHUNK celdas y cada uno se
# rasteriza en su PROPIO SubViewport: nunca hay una textura del mapa entero.
# `zoom_forzado` > 0 marca las instancias hijas que solo rasterizan un sector.
var zoom_forzado := 0.0
# Segundos que quedan antes de regenerar los sectores tras la última muesca.
var _zoom_pendiente := 0.0
var mostrar_rejilla := true
var mostrar_minimapa := true
# Sector -> { "vp": SubViewport listo (o null), "lx": ancho de celda con el que
# se rasterizó, "vp_pendiente"/"lx_pendiente"/"espera": regeneración en curso }.
var _chunks: Dictionary = {}
# Sectores cuya textura se está rasterizando: no se piden dos veces.
var _en_proceso: Dictionary = {}
# Sectores visibles ahora mismo y sectores que se quieren tener (visibles +
# anillo de precarga). Alimentan la cola y las estadísticas.
var _chunks_visibles: Dictionary = {}
var _chunks_deseados: Dictionary = {}
# Centro de la vista en coordenadas de sector: prioriza la cola de generación.
var _orden_centro := Vector2i.ZERO
# Tiempo (ms) dedicado a generar sectores en el último frame: mide la
# preparación en script de los SubViewport; su rasterización ocurre en el
# render y queda acotada por el presupuesto de 1-2 sectores por frame.
var _cache_ms := 0.0
# Duración del último frame (ms) y objetos del mapa dibujados, para estadisticas().
var _frame_ms := 0.0
var _objetos_visibles := 0
# Modo caché por sector: si no está vacío, esta instancia solo dibuja estas
# celdas y sitúa su esquina proyectada en (0,0) del Control. Lo usa el padre
# para rasterizar cada sector en su SubViewport.
var recorte := Rect2i()
# Ruta del spritesheet idle del personaje elegido (la fija principal.gd).
var ruta_jugador := RUTA_JUGADOR

var _tex_hierba: Texture2D
var _tex_hierba_var: Texture2D
var _tex_flores: Texture2D
var _tex_roca: Texture2D
var _tex_roca_grande: Texture2D
var _atlas_rogue: Texture2D
var _tex_jugador: Texture2D
var _tex_enemigos: Array = []
# Texturas de NPC por ruta res://, cargadas una sola vez (null si no existen).
var _tex_npcs: Dictionary = {}

# Imagen base del minimapa cacheada (1 px por celda). Solo se regenera si
# cambia el tamaño del mundo; los marcadores se dibujan aparte cada frame.
var _mini_textura: ImageTexture = null
var _mini_tam := Vector2i.ZERO

var _frame := 1
# --- Orientación y animación por distancia ---
# La fila de la hoja se deduce del desplazamiento en pantalla y se conserva al
# parar; el fotograma avanza con la distancia recorrida, no con el reloj.
var _dir_jugador := DIR_ABAJO
var _ultima_pos_jugador := Vector2.INF
var _dist_jugador := 0.0
var _dir_enemigos: Dictionary = {}
var _dist_enemigos: Dictionary = {}
var _frame_enemigos: Dictionary = {}
var _ultima_pos_enemigos: Dictionary = {}
var _espera_enemigos: Dictionary = {}


func _ready() -> void:
	# Las instancias del caché por sector se dimensionan a medida: no imponen
	# el mínimo del tablero de juego.
	if zoom_forzado <= 0.0:
		custom_minimum_size = Vector2(560, 560)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Filtro nearest para que el pixel art se vea nítido al escalar.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Con la cámara activa el mapa es más grande que el Control: recortamos para
	# que nada se dibuje sobre el panel lateral.
	clip_contents = true
	resized.connect(queue_redraw)
	_cargar_texturas()
	_cmp_profundidad = _orden_profundidad


func _cargar_texturas() -> void:
	_tex_hierba = _cargar(RUTA_HIERBA)
	_tex_hierba_var = _cargar(RUTA_HIERBA_VAR)
	_tex_flores = _cargar(RUTA_FLORES)
	_tex_roca = _cargar(RUTA_ROCA)
	_tex_roca_grande = _cargar(RUTA_ROCA_GRANDE)
	_atlas_rogue = _cargar(RUTA_ATLAS_ROGUE)
	_tex_jugador = _cargar(ruta_jugador)
	_tex_enemigos = [_cargar(RUTA_ENEMIGO_1), _cargar(RUTA_ENEMIGO_2), _cargar(RUTA_ENEMIGO_3)]


## Carga opcional: devuelve null si el asset no existe o no se puede cargar.
func _cargar(ruta: String) -> Texture2D:
	if not ResourceLoader.exists(ruta):
		return null
	return load(ruta) as Texture2D


func _process(delta: float) -> void:
	_tiempo += delta
	_frame_ms = delta * 1000.0
	_actualizar_animaciones(delta)
	# La cámara se actualiza cada frame (el suavizado depende de delta); el
	# redibujo puede ir a menos fps cuando no hay movimiento.
	if seguir_jugador and zoom_forzado <= 0.0:
		_actualizar_camara(delta)
	# Tras la última muesca de zoom se da un respiro antes de regenerar.
	if _zoom_pendiente > 0.0:
		_zoom_pendiente -= delta
		if _zoom_pendiente <= 0.0:
			_zoom_pendiente = 0.0
			queue_redraw()
	# Streaming del suelo: decide sectores a cargar/precargar/liberar y genera
	# como mucho el presupuesto del frame.
	_actualizar_chunks()
	# Al caminar hace falta máxima fluidez; quieto basta con ~30 fps para
	# la hierba mecida y los monstruos errantes.
	if caminando:
		queue_redraw()
	elif ambiente or seguir_jugador:
		_acumulado_redibujo += delta
		if _acumulado_redibujo >= 1.0 / 30.0:
			_acumulado_redibujo = 0.0
			queue_redraw()


## Orientación y ciclo de caminata del jugador y de los monstruos a partir del
## desplazamiento de su posición visual. La fila de la hoja se conserva al
## parar y el fotograma avanza con la distancia recorrida.
func _actualizar_animaciones(delta: float) -> void:
	if zoom_forzado > 0.0:
		return  # la instancia del caché no dibuja personajes
	# --- Jugador ---
	var pos := _centro_jugador()
	var dif := pos - _ultima_pos_jugador
	_ultima_pos_jugador = pos
	var largo := dif.length()
	if largo > SALTO_MAX:
		# Teletransporte o primer frame: conserva la orientación y reinicia el ciclo.
		_dist_jugador = 0.0
	elif largo > 0.0001:
		_dir_jugador = _direccion_de(dif, _dir_jugador)
		_dist_jugador += largo
	_frame = int(_dist_jugador / PASO_ANIM) % FRAMES if caminando else 1

	# --- Monstruos (misma hoja de 3x4) ---
	for i in enemigos.size():
		var e: Dictionary = enemigos[i]
		if int(e.get("hp", 1)) <= 0:
			continue
		var pos_e := Vector2(e["pos"])
		if usar_visuales and enemigos_visuales.has(i):
			pos_e = enemigos_visuales[i]
		var anterior: Vector2 = _ultima_pos_enemigos.get(i, pos_e)
		_ultima_pos_enemigos[i] = pos_e
		var dif_e := pos_e - anterior
		var largo_e := dif_e.length()
		var dir: int = _dir_enemigos.get(i, DIR_ABAJO)
		var dist: float = _dist_enemigos.get(i, 0.0)
		var espera := 0.0
		if largo_e > SALTO_MAX:
			dist = 0.0
		elif largo_e > 0.0001:
			dir = _direccion_de(dif_e, dir)
			dist += largo_e
		else:
			espera = float(_espera_enemigos.get(i, 0.0)) + delta
		_dir_enemigos[i] = dir
		_dist_enemigos[i] = dist
		_espera_enemigos[i] = espera
		_frame_enemigos[i] = int(dist / PASO_ANIM) % FRAMES if espera < ESPERA_NEUTRA else 1


## Fila de la hoja para un desplazamiento en celdas del mundo. Se proyecta el
## delta a pantalla para que la orientación coincida con lo que se ve en el
## isométrico: abajo, izquierda, derecha o arriba.
func _direccion_de(delta: Vector2, actual: int) -> int:
	var pantalla := Vector2(delta.x - delta.y, (delta.x + delta.y) * RELACION_ISO)
	if absf(pantalla.x) < 0.0001 and absf(pantalla.y) < 0.0001:
		return actual
	if absf(pantalla.x) >= absf(pantalla.y):
		return DIR_DERECHA if pantalla.x > 0.0 else DIR_IZQUIERDA
	return DIR_ABAJO if pantalla.y > 0.0 else DIR_ARRIBA


# =====================================================================
# Cámara y proyección isométrica
# =====================================================================

## Ancho en píxeles del rombo de cada celda. Con la cámara activa es fijo
## (entre 36 y 86 px según el zoom) para que el zoom no dependa del tamaño del
## mundo; sin cámara se encoge lo necesario para que todo el mapa quepa.
func _lado() -> float:
	if zoom_forzado > 0.0:
		return zoom_forzado
	if seguir_jugador:
		return clampf(size.x / celdas_visibles, CELDA_ANCHA_MIN, CELDA_ANCHA_MAX)
	var total := float(Mapas.ANCHO + Mapas.ALTO)
	if total <= 0.0:
		return 0.0
	# Ancho del mapa proyectado: total * lado / 2. Alto: total * lado / 4.
	return minf(size.x * 2.0 / total, size.y * 4.0 / total) * 0.96


## Alto del rombo: la mitad del ancho (aspecto 2:1).
func _lado_y(lx: float) -> float:
	return lx * RELACION_ISO


## Proyección de coordenadas de celda (continuas) a píxeles del Control.
## Es exactamente pantalla(x, y) = origen + ((x - y) * lx/2, (x + y) * ly/2).
func _proyectar(x: float, y: float, lx: float, ly: float, origen: Vector2) -> Vector2:
	return origen + Vector2((x - y) * lx * 0.5, (x + y) * ly * 0.5)


## Centro en pantalla del rombo de una celda entera.
func _centro_celda(c: Vector2i, lx: float, ly: float, origen: Vector2) -> Vector2:
	return _proyectar(float(c.x) + 0.5, float(c.y) + 0.5, lx, ly, origen)


## Punto dentro del rombo: `frac` (0..1, 0..1) recorre las dos diagonales
## (0,0) = esquina superior, (1,0) = derecha, (0,1) = izquierda, (1,1) = inferior.
func _punto_rombo(c: Vector2i, frac: Vector2, lx: float, ly: float, origen: Vector2) -> Vector2:
	var base := _proyectar(float(c.x), float(c.y), lx, ly, origen)
	return base + Vector2(frac.x - frac.y, frac.x + frac.y) * Vector2(lx * 0.5, ly * 0.5)


## Vértices del rombo de una celda (arriba, derecha, abajo, izquierda).
func _rombo(c: Vector2i, lx: float, ly: float, origen: Vector2) -> PackedVector2Array:
	var centro := _centro_celda(c, lx, ly, origen)
	var hx := lx * 0.5
	var hy := ly * 0.5
	return PackedVector2Array([
		centro + Vector2(0, -hy),
		centro + Vector2(hx, 0),
		centro + Vector2(0, hy),
		centro + Vector2(-hx, 0),
	])


## Rombo escalado hacia su centro (factor < 1 encoge, > 1 agranda): se usa para
## resaltados, detalles y para solapar un poco el relleno base entre vecinos.
func _rombo_inset(c: Vector2i, lx: float, ly: float, origen: Vector2, factor: float) -> PackedVector2Array:
	var centro := _centro_celda(c, lx, ly, origen)
	var hx := lx * 0.5 * factor
	var hy := ly * 0.5 * factor
	return PackedVector2Array([
		centro + Vector2(0, -hy),
		centro + Vector2(hx, 0),
		centro + Vector2(0, hy),
		centro + Vector2(-hx, 0),
	])


## Rombo cerrado (5 puntos, el último repite el primero) para draw_polyline.
func _rombo_cerrado(c: Vector2i, lx: float, ly: float, origen: Vector2) -> PackedVector2Array:
	var puntos := _rombo(c, lx, ly, origen)
	puntos.append(puntos[0])
	return puntos


## Cierra un polígono para dibujar su contorno.
func _cerrar(poli: PackedVector2Array) -> PackedVector2Array:
	var cerrado := poli.duplicate()
	if not cerrado.is_empty():
		cerrado.append(cerrado[0])
	return cerrado


## Esquina superior del rombo del mapa en coordenadas del Control. Con la
## cámara activa se centra en `_camara_celda` (estado propio de la cámara, no
## la posición directa del jugador). El recorte a los bordes del mapa ya lo
## hace `_actualizar_camara` antes de suavizar, así que aquí no se recorta:
## recortar después del suavizado haría temblar la cámara en los bordes.
func _origen() -> Vector2:
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0:
		return size * 0.5
	if recorte.size.x > 0:
		# Instancia de caché: la esquina noroeste de la caja envolvente
		# proyectada del sector va al origen, con margen para la decoración que
		# sobresale del rombo. La caja envolvente mezcla dos esquinas: su mínimo
		# x sale de (x0 - y1) y su mínimo y de (x0 + y0). Usar la esquina oeste
		# (x0, y1) para ambas desplazaba el sector hacia arriba y dejaba huecos.
		var margen := CHUNK_MARGEN * lx
		return Vector2(
			margen - float(recorte.position.x - recorte.end.y) * lx * 0.5,
			margen - float(recorte.position.x + recorte.position.y) * ly * 0.5
		)
	var w := float(Mapas.ANCHO)
	var h := float(Mapas.ALTO)
	# Caja envolvente del mapa proyectado: [min_x, max_x] x [0, max_y].
	var min_x := -h * lx * 0.5
	var max_x := w * lx * 0.5
	var max_y := (w + h) * ly * 0.5
	var ancho := max_x - min_x
	if not seguir_jugador:
		# Encaja el mapa completo centrando su caja envolvente en el Control.
		return Vector2((size.x - ancho) * 0.5 - min_x, (size.y - max_y) * 0.5)
	if not _camara_inicializada:
		_camara_celda = _centro_jugador() + Vector2(0.5, 0.5)
		_camara_inicializada = true
	var centro := Vector2(
		(_camara_celda.x - _camara_celda.y) * lx * 0.5,
		(_camara_celda.x + _camara_celda.y) * ly * 0.5
	)
	return size * 0.5 - centro


## Actualiza la cámara con zona muerta, adelanto de marcha y suavizado
## exponencial. Se llama cada frame desde _process mientras seguir_jugador está
## activo. La zona muerta se desplaza con el adelanto: se ve más hacia donde
## camina el jugador sin que el personaje se pegue al centro.
func _actualizar_camara(delta: float) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0:
		return
	var jug := _centro_jugador() + Vector2(0.5, 0.5)
	if not _camara_inicializada:
		_camara_celda = _limitar_camara(jug, lx, ly)
		_camara_inicializada = true
		_camara_ultima_jug = jug
		_adelanto = Vector2.ZERO
		return
	# Dirección de marcha a partir del desplazamiento visual (en celdas). Se
	# ignora un salto grande (teletransporte, teletransportarse en combate…).
	var dif := jug - _camara_ultima_jug
	_camara_ultima_jug = jug
	if dif.length() > 0.0001 and dif.length() <= SALTO_MAX:
		var objetivo := dif.normalized() * CAMARA_ADELANTO
		_adelanto = _adelanto.lerp(objetivo, 1.0 - exp(-CAMARA_RIGIDEZ_ADELANTO * delta))
	else:
		_adelanto = _adelanto.lerp(Vector2.ZERO, 1.0 - exp(-CAMARA_RIGIDEZ_ADELANTO * 0.5 * delta))
	# Desfase en pantalla entre el jugador y el centro de la cámara.
	var d := jug - _camara_celda
	var desfase := Vector2(d.x - d.y, (d.x + d.y) * RELACION_ISO) * (lx * 0.5)
	var centro_zona := (
		Vector2(_adelanto.x - _adelanto.y, (_adelanto.x + _adelanto.y) * RELACION_ISO) * (lx * 0.5)
	)
	var exceso := desfase - centro_zona
	var mitad := Vector2(size.x * CAMARA_ZONA_X, size.y * CAMARA_ZONA_Y) * 0.5
	var correccion := Vector2.ZERO
	if absf(exceso.x) > mitad.x:
		correccion.x = exceso.x - signf(exceso.x) * mitad.x
	if absf(exceso.y) > mitad.y:
		correccion.y = exceso.y - signf(exceso.y) * mitad.y
	if correccion == Vector2.ZERO:
		return
	# De pantalla a celdas: inversa de la proyección isométrica.
	var dc := Vector2(
		correccion.x / lx + correccion.y / ly,
		correccion.y / ly - correccion.x / lx
	) * 0.5
	# Clamp a los bordes del mapa ANTES de suavizar: el objetivo siempre es
	# válido y la cámara no tiembla al chocar con el borde.
	var objetivo_celda := _limitar_camara(_camara_celda + dc, lx, ly)
	_camara_celda = _camara_celda.lerp(objetivo_celda, 1.0 - exp(-CAMARA_RIGIDEZ * delta))


## Recorta la celda central de la cámara para que la vista nunca enseñe vacío
## fuera del mapa. Si el mapa es más pequeño que el Control, lo centra.
func _limitar_camara(c: Vector2, lx: float, ly: float) -> Vector2:
	var w := float(Mapas.ANCHO)
	var h := float(Mapas.ALTO)
	var min_x := -h * lx * 0.5
	var max_x := w * lx * 0.5
	var max_y := (w + h) * ly * 0.5
	var centro := Vector2((c.x - c.y) * lx * 0.5, (c.x + c.y) * ly * 0.5)
	var x_min := min_x + size.x * 0.5
	var x_max := max_x - size.x * 0.5
	if x_min <= x_max:
		centro.x = clampf(centro.x, x_min, x_max)
	else:
		centro.x = (min_x + max_x) * 0.5
	var y_min := size.y * 0.5
	var y_max := max_y - size.y * 0.5
	if y_min <= y_max:
		centro.y = clampf(centro.y, y_min, y_max)
	else:
		centro.y = max_y * 0.5
	var a := centro.x * 2.0 / lx
	var b := centro.y * 2.0 / ly
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


## Posición del jugador en coordenadas de celda (visual si está disponible).
func _centro_jugador() -> Vector2:
	return jugador_visual if usar_visuales else Vector2(jugador_pos)


## Inversa de la proyección: devuelve la celda continua (u, v) de un punto de
## pantalla. Despejando de la fórmula:
##   a = (px - ox) * 2 / lx = x - y
##   b = (py - oy) * 2 / ly = x + y
##   x = (a + b) / 2      y = (b - a) / 2
func _celda_flotante(p: Vector2, lx: float, ly: float, origen: Vector2) -> Vector2:
	var rel := p - origen
	var a := rel.x * 2.0 / lx
	var b := rel.y * 2.0 / ly
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


## Celdas que caen dentro del Control: sirve para no dibujar lo que no se ve.
func _rango_visible(lx: float, ly: float, origen: Vector2) -> Rect2i:
	if lx <= 0.0 or ly <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return Rect2i(0, 0, Mapas.ANCHO, Mapas.ALTO)
	var p0 := _celda_flotante(Vector2.ZERO, lx, ly, origen)
	var p1 := _celda_flotante(Vector2(size.x, 0), lx, ly, origen)
	var p2 := _celda_flotante(Vector2(0, size.y), lx, ly, origen)
	var p3 := _celda_flotante(Vector2(size.x, size.y), lx, ly, origen)
	var x0 := floori(minf(minf(p0.x, p1.x), minf(p2.x, p3.x))) - 1
	var y0 := floori(minf(minf(p0.y, p1.y), minf(p2.y, p3.y))) - 1
	var x1 := ceili(maxf(maxf(p0.x, p1.x), maxf(p2.x, p3.x))) + 1
	var y1 := ceili(maxf(maxf(p0.y, p1.y), maxf(p2.y, p3.y))) + 1
	x0 = maxi(0, x0)
	y0 = maxi(0, y0)
	x1 = mini(Mapas.ANCHO, x1)
	y1 = mini(Mapas.ALTO, y1)
	if x1 <= x0 or y1 <= y0:
		return Rect2i(0, 0, 0, 0)
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


## ¿El rombo de la celda toca el Control? La caja de la vista es un rectángulo
## girado: este test descarta las esquinas que el rectángulo engloba de más.
func _rombo_visible(c: Vector2i, lx: float, ly: float, origen: Vector2) -> bool:
	# Misma prueba que intersección de Rect2 (sin bordes) pero sin crear cajas:
	# es una de las comprobaciones más repetidas de _draw.
	var centro := _centro_celda(c, lx, ly, origen)
	var hx := lx * 0.5
	var hy := ly * 0.5
	return (
		centro.x - hx < size.x + 1.0 and centro.x + hx > -1.0
		and centro.y - hy < size.y + 1.0 and centro.y + hy > -1.0
	)


## ¿El punto cae dentro del Control (con margen)? Evita dibujar personajes
## fuera de la vista de la cámara.
func _visible(p: Vector2, margen: float) -> bool:
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	return (
		p.x >= -margen and p.x < size.x + margen
		and p.y >= -margen and p.y < size.y + margen
	)


func _draw() -> void:
	var fuente := ThemeDB.fallback_font
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var origen := _origen()
	var vista := _rango_visible(lx, ly, origen)
	if recorte.size.x > 0:
		# Instancia de caché: solo el sector asignado.
		vista = vista.intersection(recorte)
	# Objetos y personajes agrupados por profundidad (x + y) para intercalarlos
	# con el suelo en el mismo recorrido.
	var entidades := _cubos_entidades(lx, ly, origen, vista)

	# Suelo: primero los sectores ya rasterizados (una textura por sector) y
	# después el dibujo vectorial de los que aún no tienen caché, para que no
	# haya huecos ni parpadeos mientras llega la generación diferida.
	_dibujar_chunks(lx, ly, origen)
	_dibujar_suelo_pendiente(lx, ly, origen, vista)
	# El caché no puede mecerse: encima se repinta el viento cerca del jugador.
	_dibujar_hierba_animada(lx, ly, origen)
	# Brillos de agua que se desplazan: solo con la cámara y celdas grandes.
	_dibujar_agua_animada(lx, ly, origen, vista)
	# Los resaltados cambian con el ratón: nunca forman parte del caché.
	_dibujar_resaltados_visibles(lx, ly, origen)

	# Recorrido por diagonales: todo lo que tiene x + y = d se dibuja antes que
	# lo que tiene x + y = d + 1, así lo cercano tapa a lo lejano.
	for d in range(entidades.size()):
		var lista = entidades[d]
		if lista == null:
			continue
		if lista.size() > 1:
			# Orden fino dentro de la diagonal: lo que está más atrás, primero.
			lista.sort_custom(_cmp_profundidad)
		for e in lista:
			_dibujar_entidad(e, fuente, lx, ly, origen)

	# --- Minimapa (solo en la vista de exploración, siempre ortogonal) ---
	if seguir_jugador and mostrar_minimapa:
		_dibujar_minimapa(lx, origen)


## Reúne obstáculos, jugador, enemigos y NPCs en cubos indexados por la parte
## entera de su profundidad (x + y). Sin ordenaciones por frame.
func _cubos_entidades(lx: float, ly: float, origen: Vector2, vista: Rect2i) -> Array:
	# Cubos reutilizados entre frames: solo se vacían las listas ya creadas.
	if _cubos.size() != Mapas.ANCHO + Mapas.ALTO + 1:
		_cubos.resize(Mapas.ANCHO + Mapas.ALTO + 1)
	for i in _cubos.size():
		var anterior = _cubos[i]
		if anterior != null:
			(anterior as Array).clear()
	var cubos := _cubos
	if zoom_forzado > 0.0:
		# Instancia del caché visual: solo rasteriza el suelo de su sector.
		_objetos_visibles = 0
		return cubos
	var objetos := 0
	# Huellas de edificios: estáticas, se calculan una vez (el caché no las usa).
	if zoom_forzado <= 0.0:
		_asegurar_edificios()

	# Obstáculos y props indexados por banda diagonal: solo se recorren las
	# diagonales que tocan la vista. El margen de dos celdas deja entrar las
	# copas de árbol y estatuas altas que sobresalen de su rombo.
	_asegurar_obstaculos()
	var b0 := maxi(0, vista.position.x + vista.position.y - 3)
	var b1 := mini(cubos.size() - 2, (vista.end.x - 1) + (vista.end.y - 1) + 3)
	var margen_alto := vista.grow(2)
	# Visibilidad antes que el tipo de terreno: descarta casi todo el mapa con
	# la cámara activa.
	objetos += _agregar_bandas_visibles(cubos, _obst_por_banda, b0, b1, margen_alto, lx, ly, origen)
	# Props decorativos junto a edificios y plazas, con su profundidad propia y
	# culling por sectores (desaparecen cuando su chunk sale de la vista).
	_asegurar_props()
	objetos += _agregar_bandas_visibles(
		cubos, _props_por_banda, b0, b1, margen_alto, lx, ly, origen, true
	)
	# Estatuas-fuente: hitos altos con su propia profundidad; el culling deja
	# entrar la cima aunque la base asome por el borde de la vista.
	_asegurar_estatuas()
	objetos += _agregar_estatuas(cubos, b0, b1, lx, ly, origen)

	# Jugador (posición continua si hay visuales). Margen amplio: el sprite es
	# más alto que una celda y no debe aparecer cortado en el borde de la vista.
	var pj := _centro_jugador()
	if _visible(_proyectar(pj.x + 0.5, pj.y + 0.5, lx, ly, origen), lx * 2.0):
		_agregar_entidad(cubos, pj.x + pj.y, {"tipo": "jugador"})

	# Enemigos vivos.
	for i in enemigos.size():
		var e: Dictionary = enemigos[i]
		if int(e.get("hp", 1)) <= 0:
			continue
		var pos := Vector2(e["pos"])
		if usar_visuales and enemigos_visuales.has(i):
			pos = enemigos_visuales[i]
		if not _visible(_proyectar(pos.x + 0.5, pos.y + 0.5, lx, ly, origen), lx * 1.6):
			continue
		_agregar_entidad(cubos, pos.x + pos.y, {"tipo": "enemigo", "indice": i, "datos": e})

	# NPCs.
	for npc in npcs:
		var pos := Vector2(npc["pos"])
		if not _visible(_proyectar(pos.x + 0.5, pos.y + 0.5, lx, ly, origen), lx):
			continue
		_agregar_entidad(cubos, pos.x + pos.y, {"tipo": "npc", "npc": npc})

	# Edificios: cada banda diagonal de la huella es una entidad propia con su
	# profundidad (d = x + y + 1), así el jugador queda delante o detrás de cada
	# tramo del edificio según su propia profundidad. El margen de culling
	# crece con la altura para que un tejado alto no aparezca cortado.
	# El caché del suelo no los pinta: su instancia hija no dibuja entidades.
	if zoom_forzado <= 0.0:
		# Culling por caja: si la caja proyectada del edificio no toca la vista,
		# se descarta con una sola comprobación.
		var vista_rect := Rect2(Vector2.ZERO, size).grow(lx * 0.5)
		for i in _edificios.size():
			var ed: Dictionary = _edificios[i]
			if not _caja_edificio(ed, lx, ly, origen).intersects(vista_rect):
				continue
			var alto_total := (float(ed["muro"]) + float(ed["tejado"])) * lx
			var alfa := -1.0
			for datos in _bandas_edificios[i]:
				var visible := false
				for c in datos["celdas"]:
					if _visible(_centro_celda(c, lx, ly, origen), alto_total + lx):
						visible = true
						break
				if not visible:
					continue
				if alfa < 0.0:
					# El alfa se suaviza una sola vez por edificio y frame.
					alfa = _alfa_edificio(ed, lx, ly, origen)
				var entidad: Dictionary = datos["entidad"]
				entidad["alfa"] = alfa
				_agregar_datos(cubos, entidad)
				objetos += 1
	_objetos_visibles = objetos
	return cubos


## Inserta una entidad ya preparada en el cubo de su profundidad `_d`.
func _agregar_datos(cubos: Array, datos: Dictionary) -> void:
	var i := clampi(int(floorf(float(datos["_d"]))), 0, cubos.size() - 1)
	var cubo = cubos[i]
	if cubo == null:
		cubo = []
		cubos[i] = cubo
	cubo.append(datos)


## Inserta una entidad en el cubo de su profundidad (creándolo si hace falta).
func _agregar_entidad(cubos: Array, profundidad: float, datos: Dictionary) -> void:
	# +1: el sprite se apoya en el borde frontal de su rombo, así que se dibuja
	# después del suelo de su propia diagonal y no queda tapado al moverse.
	datos["_d"] = profundidad + 1.0
	_agregar_datos(cubos, datos)


## Recorre las bandas diagonales [b0, b1] de un índice celda -> entidades y
## agrega las que caen dentro de la vista y del margen. Con
## `solo_sectores_visibles` además exige que el sector de la celda esté en la
## vista (lo usan los props para desaparecer con el culling de chunks).
## Devuelve cuántas.
func _agregar_bandas_visibles(
		cubos: Array, indice: Dictionary, b0: int, b1: int,
		margen: Rect2i, lx: float, ly: float, origen: Vector2,
		solo_sectores_visibles := false
) -> int:
	var puestas := 0
	for b in range(b0, b1 + 1):
		var lista = indice.get(b)
		if lista == null:
			continue
		for datos in lista:
			var c: Vector2i = datos["celda"]
			if solo_sectores_visibles and not _sector_visible(c):
				continue
			if not margen.has_point(c):
				continue
			if not _rombo_visible(c, lx, ly, origen):
				continue
			_agregar_datos(cubos, datos)
			puestas += 1
	return puestas


## Índice por banda diagonal de los obstáculos que se dibujan como entidad
## (sin agua ni casas agrupadas). Se rehace solo si cambia `obstaculos`: el
## mapa es estático durante la partida.
func _asegurar_obstaculos() -> void:
	if is_same(obstaculos, _obst_cache_origen):
		return
	_obst_cache_origen = obstaculos
	_obst_por_banda.clear()
	for c in obstaculos:
		if not _en_tablero(c):
			continue
		var nombre := str(Mapas.tipo_en(c)["nombre"])
		if nombre == "Agua":
			continue  # el agua ya se dibuja como suelo
		if nombre == "Casa" and _edificio_de.has(c):
			continue  # las casas se dibujan agrupadas, una entidad por banda diagonal
		if nombre == "Estatua":
			continue  # la fuente monumental se dibuja agrupada (una por grupo)
		var b: int = c.x + c.y
		if not _obst_por_banda.has(b):
			_obst_por_banda[b] = []
		(_obst_por_banda[b] as Array).append({
			"tipo": "obstaculo", "celda": c, "_d": float(b) + 1.0,
		})


## Dibuja una entidad ya reunida (siempre en pie, sin cizallar).
func _dibujar_entidad(e: Dictionary, fuente: Font, lx: float, ly: float, origen: Vector2) -> void:
	match e["tipo"]:
		"obstaculo":
			_dibujar_obstaculo(e["celda"], lx, ly, origen)
		"jugador":
			_dibujar_jugador(fuente, lx, ly, origen)
		"enemigo":
			_dibujar_enemigo(int(e["indice"]), e["datos"], fuente, lx, ly, origen)
		"npc":
			_dibujar_npc(e["npc"], fuente, lx, ly, origen)
		"edificio":
			_dibujar_edificio_banda(e, lx, origen)
		"prop":
			_dibujar_prop(str(e["prop"]), e["celda"], int(e["semilla"]), lx, ly, origen)
		"estatua":
			_dibujar_estatua(int(e["indice"]), lx, ly, origen)


## Comparador de profundidad dentro de un cubo (se reutiliza cada frame).
func _orden_profundidad(a: Dictionary, b: Dictionary) -> bool:
	return float(a["_d"]) < float(b["_d"])


# =====================================================================
# Terreno
# =====================================================================

## Terreno según el mapa de mapas.gd. Los nombres vienen de Mapas.TERRENOS,
## así que los terrenos nuevos se reconocen añadiendo un caso aquí. El agua
## sigue siendo un obstáculo para la lógica (la define principal.gd); aquí
## solo se pinta.
func _tipo_suelo(c: Vector2i) -> String:
	match Mapas.tipo_en(c)["nombre"]:
		"Agua":
			return "agua"
		"Camino":
			# Las calles del mundo también son de piedra, como en Astrub:
			# comparten el pavimento de la ciudad (la variación por celda y la
			# junta cálida las diferencian sin otro tipo de suelo).
			return "pavimento"
		"Flores":
			return "flores"
		"Seto":
			return "seto"
		"Arena", "Desierto", "Arena/Desierto":
			return "arena"
		"Nieve":
			return "nieve"
		"Pantano":
			return "pantano"
		"Pavimento", "Pavimento de ciudad", "Ciudad":
			return "pavimento"
		"Estatua":
			# La fuente monumental se alza sobre el pavimento de la plaza; su
			# propio dibujo (entidad) cubre el rombo.
			return "pavimento"
		"Playa":
			return "playa"
		"Puente":
			return "puente"
		"Acantilado":
			return "acantilado"
		_:
			return "hierba"


# Paleta de la calzada de piedra al estilo de Astrub: losas de beige cálido,
# junta marrón desaturada y toques de musgo. El tono de cada losa sale del hash
# de la celda, así que la calle nunca repite el mismo patrón.
const PAV_TONOS := [
	Color(0.85, 0.8, 0.68),
	Color(0.8, 0.74, 0.61),
	Color(0.88, 0.83, 0.72),
	Color(0.76, 0.7, 0.57),
	Color(0.82, 0.77, 0.65),
	Color(0.78, 0.75, 0.68),
]
const PAV_JUNTA := Color(0.53, 0.47, 0.37)
const PAV_LUZ := Color(1.0, 0.97, 0.88, 0.2)
const PAV_MUSGO := Color(0.44, 0.52, 0.28, 0.5)


## Color base del rombo (fallback vectorial y fondo bajo las texturas).
func _color_base_suelo(tipo: String, c: Vector2i) -> Color:
	match tipo:
		"agua":
			return Color(0.18, 0.35, 0.55)
		"tierra":
			return Color(0.35, 0.26, 0.18)
		"flores":
			return Color(0.22, 0.4, 0.2)
		"seto":
			return Color(0.18, 0.32, 0.16)
		"arena":
			return Color(0.83, 0.73, 0.46)
		"playa":
			return Color(0.91, 0.84, 0.62)
		"nieve":
			return Color(0.84, 0.89, 0.97)
		"pantano":
			return Color(0.24, 0.3, 0.18)
		"pavimento":
			# Junta cálida de la calzada: es el fondo que asoma entre las losas.
			return PAV_JUNTA
		"puente":
			return Color(0.5, 0.35, 0.2)
		"acantilado":
			return Color(0.38, 0.37, 0.41)
		_:
			return Color(0.125, 0.141, 0.18) if (c.x + c.y) % 2 == 0 else Color(0.149, 0.169, 0.216)


func _dibujar_suelo(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var tipo := _tipo_suelo(c)
	# Relleno base solo cuando no habrá textura que cubra el rombo (fallback
	# vectorial y terrenos sin tile): ahorra cientos de comandos por frame.
	if not _terreno_texturizado(tipo):
		draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 1.01), _color_base_suelo(tipo, c))
	match tipo:
		"agua":
			# Lámina propia (color por celda, oleaje y espuma): no usa el atlas
			# para no quedar congelada al hornearse en el caché por sectores.
			_dibujar_agua(c, lx, ly, origen)
		"tierra":
			if _atlas_rogue:
				_textura_rombo(_atlas_rogue, c, lx, ly, origen, Rect2(6 * PASO_ATLAS, 1 * PASO_ATLAS, 16, 16))
		"flores":
			# Terreno transitable de flores: base del tileset y flores que se mecen.
			if _tex_flores:
				_textura_rombo(_tex_flores, c, lx, ly, origen)
			else:
				_dibujar_textura_hierba(c, lx, ly, origen)
			_dibujar_matas_y_flores(c, lx, ly, origen, _hash_celda(c), true)
		"seto":
			# El seto se pinta como obstáculo encima; aquí va su base de hierba
			# con una sombra suave para que se asiente en el suelo.
			_dibujar_textura_hierba(c, lx, ly, origen)
			draw_colored_polygon(_rombo(c, lx, ly, origen), Color(0, 0, 0, 0.14))
		"arena":
			_detalle_arena(c, lx, ly, origen, false)
		"playa":
			_detalle_arena(c, lx, ly, origen, true)
		"nieve":
			_detalle_nieve(c, lx, ly, origen)
		"pantano":
			_detalle_pantano(c, lx, ly, origen)
		"pavimento":
			_detalle_pavimento(c, lx, ly, origen)
		"puente":
			_detalle_puente(c, lx, ly, origen)
		"acantilado":
			_detalle_acantilado(c, lx, ly, origen)
		_:
			_dibujar_textura_hierba(c, lx, ly, origen)
			# Solo una de cada tres celdas lleva matas: el efecto de viento se
			# mantiene sin disparar el número de comandos de dibujo.
			if ambiente and _hash_celda(c) % 3 == 0:
				_dibujar_matas_y_flores(c, lx, ly, origen, _hash_celda(c), false)
	# Sombra de las fachadas vecinas sobre la calle: va al final para quedar
	# encima del terreno de esta celda.
	_sombra_edificios_vecinos(c, lx, ly, origen)


## Sombra difusa de los edificios colindantes sobre la calle: si hay una casa al
## oeste o al norte, su fachada frontal (+x / +y) vierte una franja suave sobre
## el borde de este rombo. Se pinta en el caché del suelo (sin coste por frame)
## y nunca tapa las paredes del edificio.
func _sombra_edificios_vecinos(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var oeste := (
		_en_tablero(c + Vector2i.LEFT)
		and str(Mapas.tipo_en(c + Vector2i.LEFT)["nombre"]) == "Casa"
	)
	var norte := (
		_en_tablero(c + Vector2i.UP)
		and str(Mapas.tipo_en(c + Vector2i.UP)["nombre"]) == "Casa"
	)
	if not oeste and not norte:
		return
	var tono := Color(0.16, 0.13, 0.09)
	# Tres franjas de anchura decreciente y alfa creciente: el borde queda
	# difuminado hacia la calle en vez de una línea de contacto dura.
	for i in 3:
		var a := 0.18 - float(i) * 0.055
		var alfa := 0.035 + float(i) * 0.015
		var color := Color(tono.r, tono.g, tono.b, alfa)
		if oeste:
			draw_colored_polygon(PackedVector2Array([
				_punto_rombo(c, Vector2(0.0, 0.0), lx, ly, origen),
				_punto_rombo(c, Vector2(0.0, 1.0), lx, ly, origen),
				_punto_rombo(c, Vector2(a, 1.0), lx, ly, origen),
				_punto_rombo(c, Vector2(a, 0.0), lx, ly, origen),
			]), color)
		if norte:
			draw_colored_polygon(PackedVector2Array([
				_punto_rombo(c, Vector2(0.0, 0.0), lx, ly, origen),
				_punto_rombo(c, Vector2(1.0, 0.0), lx, ly, origen),
				_punto_rombo(c, Vector2(1.0, a), lx, ly, origen),
				_punto_rombo(c, Vector2(0.0, a), lx, ly, origen),
			]), color)


## ¿El terreno se pinta con una textura opaca que cubre el rombo entero?
func _terreno_texturizado(tipo: String) -> bool:
	match tipo:
		"agua":
			# _dibujar_agua pinta el rombo entero (lámina, oleaje y espuma).
			return true
		"tierra":
			return _atlas_rogue != null
		"flores":
			return _tex_flores != null
		"hierba", "seto":
			return _tex_hierba != null
	return false


## Textura de hierba con variación determinista por celda (y fallback: queda el
## color base del rombo, ya pintado).
func _dibujar_textura_hierba(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var tex := _tex_hierba
	var h := _hash_celda(c)
	if h % 11 == 0 and _tex_flores:
		tex = _tex_flores
	elif h % 5 == 0 and _tex_hierba_var:
		tex = _tex_hierba_var
	if tex:
		_textura_rombo(tex, c, lx, ly, origen)


## Dibuja una textura deformada para que ocupe el rombo de la celda. La matriz
## lleva el cuadrado unidad (0..1) al rombo: es una cizalladura isométrica.
func _textura_rombo(
		tex: Texture2D, c: Vector2i, lx: float, ly: float, origen: Vector2,
		region: Rect2 = Rect2(), modulate: Color = Color.WHITE
) -> void:
	if tex == null:
		return
	# Se infla un 2 % alrededor del centro para que no queden costuras finas
	# entre rombos vecinos.
	var ajuste := 1.02
	var hx := lx * 0.5 * ajuste
	var hy := ly * 0.5 * ajuste
	var base := _proyectar(float(c.x), float(c.y), lx, ly, origen)
	base.y += ly * 0.5 * (1.0 - ajuste)
	draw_set_transform_matrix(Transform2D(Vector2(hx, hy), Vector2(-hx, hy), base))
	var cuadrado := Rect2(0, 0, 1, 1)
	if region.size.x > 0.0:
		draw_texture_rect_region(tex, cuadrado, region, modulate)
	else:
		draw_texture_rect(tex, cuadrado, false, modulate)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Matas de hierba y flores que se mecen. `denso` se usa en el terreno de flores.
func _dibujar_matas_y_flores(
		c: Vector2i, lx: float, ly: float, origen: Vector2, semilla: int, denso: bool
) -> void:
	var cantidad := 2 if denso else 1
	var tam := ly * 0.9
	for i in cantidad:
		var h := (semilla + i * 977) & 0x7fffffff
		# Punto determinista dentro del rombo y fase distinta por mata.
		var frac := Vector2(0.18 + float(h % 64) / 100.0, 0.5 + float((h >> 6) % 40) / 100.0)
		var punto := _punto_rombo(c, frac, lx, ly, origen)
		var fase := _tiempo * 2.0 + float(h % 628) / 100.0
		if h % 3 == 0:
			_dibujar_flor(punto, tam, fase, _color_flor(h))
		else:
			_dibujar_mata(punto, tam, fase)


## Capa ligera de hierba mecida encima del caché estático. El caché no puede
## animarse sin rehacerse, así que se repinta el viento solo en un rombo de
## celdas alrededor del jugador (radio Manhattan fijo y tope de celdas) con dos
## trazos por mata: coste acotado y siempre por debajo de las entidades.
func _dibujar_hierba_animada(lx: float, ly: float, origen: Vector2) -> void:
	if not ambiente:
		return
	var pj := _centro_jugador()
	var cx := floori(pj.x)
	var cy := floori(pj.y)
	var dibujadas := 0
	# Todas las briznas comparten color, tamaño y ancho: se acumulan y se
	# pintan en UN draw_multiline en vez de dos comandos por mata.
	var puntos := PackedVector2Array()
	# Por anillos: primero lo más cercano al jugador y se corta al llegar al tope.
	for radio in range(HIERBA_RADIO + 1):
		for dx in range(-radio, radio + 1):
			var dy := radio - absi(dx)
			if _mata_animada(Vector2i(cx + dx, cy + dy), lx, ly, origen, puntos):
				dibujadas += 1
			if dy != 0 and _mata_animada(Vector2i(cx + dx, cy - dy), lx, ly, origen, puntos):
				dibujadas += 1
			if dibujadas >= HIERBA_MAX_CELDAS:
				break
		if dibujadas >= HIERBA_MAX_CELDAS:
			break
	if not puntos.is_empty():
		draw_multiline(puntos, Color(0.33, 0.6, 0.28, 0.95), maxf(1.0, ly * 0.8 * 0.05))


## Añade una mata mecida a `puntos` si la celda es hierba transitable y libre.
## El hash salpica la capa (no es una alfombra uniforme) y aporta su fase.
func _mata_animada(
		c: Vector2i, lx: float, ly: float, origen: Vector2, puntos: PackedVector2Array
) -> bool:
	if not _en_tablero(c) or obstaculos.has(c):
		return false
	var h := _hash_celda(c)
	if h % 2 != 0 or _tipo_suelo(c) != "hierba":
		return false
	_acumular_mata(_punto_rombo(c, _punto_celda(c, 11), lx, ly, origen), ly * 0.8, _fase(c, 13), puntos)
	return true


## Mata de tres briznas que se inclina con el viento.
func _dibujar_mata(centro: Vector2, tam: float, fase: float) -> void:
	var puntos := PackedVector2Array()
	_acumular_mata(centro, tam, fase, puntos)
	draw_multiline(puntos, Color(0.33, 0.6, 0.28, 0.95), maxf(1.0, tam * 0.05))


## Añade los dos trazos de una mata a la lista de segmentos.
func _acumular_mata(centro: Vector2, tam: float, fase: float, puntos: PackedVector2Array) -> void:
	var vaiven := sin(fase) * tam * 0.1
	for i in 2:
		var dx := (float(i) - 1.0) * tam * 0.14
		var alto := tam * (0.3 + 0.08 * float(i))
		puntos.append(centro + Vector2(dx, tam * 0.18))
		puntos.append(centro + Vector2(dx + vaiven, tam * 0.18 - alto))


## Flor de tallo fino con cuatro pétalos y centro amarillo.
func _dibujar_flor(centro: Vector2, tam: float, fase: float, color: Color) -> void:
	var vaiven := sin(fase) * tam * 0.12
	var tallo := Color(0.25, 0.5, 0.22, 0.95)
	var base := centro + Vector2(0, tam * 0.2)
	var punta := base + Vector2(vaiven, -tam * 0.34)
	draw_line(base, punta, tallo, maxf(1.0, tam * 0.045))
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_circle(punta + d * tam * 0.06, tam * 0.07, color)
	draw_circle(punta, tam * 0.05, Color(0.95, 0.85, 0.35))


## Paleta de flores determinista.
func _color_flor(semilla: int) -> Color:
	match semilla % 4:
		0:
			return Color(0.93, 0.55, 0.7)  # rosa
		1:
			return Color(0.95, 0.85, 0.4)  # amarillo
		2:
			return Color(0.92, 0.92, 0.98)  # blanco
		_:
			return Color(0.6, 0.7, 0.95)  # azul


## Decoración pequeña sobre el terreno: flores, matas y props del atlas.
## Nunca se pinta sobre casas, agua, rocas, árboles, setos, puentes ni acantilados.
func _dibujar_decoracion(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var tipo := str(Mapas.tipo_en(c)["nombre"])
	if tipo in ["Agua", "Casa", "Roca", "Árbol", "Seto", "Acantilado", "Puente", "Estatua"]:
		return
	var h := _hash_celda(c)
	# Matas y flores vectoriales que se mecen.
	if h % 9 == 1:
		_dibujar_mata(_punto_rombo(c, _punto_celda(c, 11), lx, ly, origen), ly * 0.85, _fase(c, 13))
	if h % 11 == 2:
		_dibujar_flor(
			_punto_rombo(c, _punto_celda(c, 5), lx, ly, origen),
			ly * 0.85,
			_fase(c, 7),
			_color_flor(h)
		)
	# Parches de textura pequeños: flores del tileset y arbustos del atlas.
	if h % 19 == 3 and _tex_flores:
		var tam := ly * 0.45
		draw_texture_rect(
			_tex_flores,
			Rect2(
				_punto_rombo(c, _punto_celda(c, 17), lx, ly, origen) - Vector2(tam, tam) * 0.5,
				Vector2(tam, tam)
			),
			false,
			Color(1, 1, 1, 0.85)
		)
	if h % 31 == 4 and _atlas_rogue:
		var tam := ly * 0.55
		draw_texture_rect_region(
			_atlas_rogue,
			Rect2(
				_punto_rombo(c, _punto_celda(c, 23), lx, ly, origen) - Vector2(tam, tam * 0.4),
				Vector2(tam, tam)
			),
			_celda_atlas(13, 9)
		)


## Punto determinista dentro de una celda (entre 0.18 y 0.82).
func _punto_celda(c: Vector2i, sal: int) -> Vector2:
	var h := (_hash_celda(Vector2i(c.x + sal, c.y - sal)) ^ (sal * 2654435761)) & 0x7fffffff
	return Vector2(0.18 + float(h % 65) / 100.0, 0.18 + float((h >> 7) % 65) / 100.0)


## Fase de balanceo distinta por celda y por tipo de decoración.
func _fase(c: Vector2i, sal: int) -> float:
	return _tiempo * 1.9 + float((_hash_celda(c) + sal * 131) % 628) / 100.0


# --- Detalles vectoriales por terreno (fallback si faltan texturas) ---

## Puntitos deterministas dentro del rombo.
func _motas(
		c: Vector2i, lx: float, ly: float, origen: Vector2, sal: int, cantidad: int,
		color: Color, tam: float
) -> void:
	var h := _hash_celda(c) ^ (sal * 2654435761)
	for _i in cantidad:
		h = (h * 1103515245 + 12345) & 0x7fffffff
		var frac := Vector2(0.15 + float(h % 70) / 100.0, 0.15 + float((h >> 7) % 70) / 100.0)
		draw_circle(_punto_rombo(c, frac, lx, ly, origen), maxf(1.0, tam), color)


# --- Agua ---
# Lámina azul-turquesa: el tono sale del hash de la celda (el mar nunca repite
# el mismo patrón) y se aclara hacia la orilla para insinuar profundidad. La
# espuma y el oleaje estático se hornean en el caché por sectores; los brillos
# que se desplazan se repintan encima solo con la cámara activa (ver
# _dibujar_agua_animada).
const AGUA_TONOS := [
	Color(0.10, 0.32, 0.42),
	Color(0.12, 0.36, 0.46),
	Color(0.15, 0.40, 0.49),
	Color(0.18, 0.44, 0.51),
]
const AGUA_ORILLA := Color(0.34, 0.66, 0.64)
const AGUA_ESPUMA := Color(0.86, 0.97, 0.96)
const AGUA_BRILLO := Color(0.82, 0.97, 1.0)
# Con celdas menores que esto el oleaje fino no se distingue y solo gastaría
# comandos de dibujo: se omite (la espuma de orilla sí se mantiene).
const AGUA_FINO_MIN := 24.0
# Tope de brillos animados por frame en la vista de cámara.
const AGUA_ANIM_MAX := 80


## ¿Hay tierra firme en la celda? Fuera del mapa cuenta como agua: el mar
## continúa más allá del borde y no debe rodearse de espuma.
func _es_tierra(c: Vector2i) -> bool:
	if not _en_tablero(c):
		return false
	return str(Mapas.tipo_en(c)["nombre"]) != "Agua"


## Agua del mapa: rombo azul-turquesa con variación determinista por celda,
## oleaje suave y espuma en los bordes que tocan tierra (según Mapas.tipo_en de
## las celdas vecinas). Es estática a propósito para poder hornearse en el caché
## por sectores; la animación se dibuja encima en _dibujar_agua_animada.
func _dibujar_agua(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var h := _hash_celda(c)
	# Una sola consulta del terreno vecino por lado: alimenta el tono de
	# profundidad y la espuma. Sin arreglos: esto corre por cada celda de mar.
	var t_norte := _es_tierra(c + Vector2i.UP)
	var t_este := _es_tierra(c + Vector2i.RIGHT)
	var t_sur := _es_tierra(c + Vector2i.DOWN)
	var t_oeste := _es_tierra(c + Vector2i.LEFT)
	var orilla := int(t_norte) + int(t_este) + int(t_sur) + int(t_oeste)
	# Lámina: tono de la paleta, más clara junto a la orilla (menos profundidad).
	var tono: Color = AGUA_TONOS[h % AGUA_TONOS.size()]
	tono = tono.lerp(AGUA_ORILLA, float(orilla) * 0.14)
	draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 1.01), tono)
	# Mancha de fondo algo más oscura en algunas celdas: rompe la uniformidad
	# del mar sin añadir ruido.
	if h % 7 == 0:
		# Dos rombos concéntricos de alfa bajo: un remanso más profundo con el
		# borde difuminado, sin dibujar un contorno duro.
		draw_colored_polygon(
			_rombo_inset(c, lx, ly, origen, 0.55), Color(0.02, 0.10, 0.14, 0.07)
		)
		draw_colored_polygon(
			_rombo_inset(c, lx, ly, origen, 0.32), Color(0.02, 0.10, 0.14, 0.06)
		)
	if lx >= AGUA_FINO_MIN:
		# Oleaje estático: una línea horizontal corta por celda, en sitio distinto.
		var p := _punto_rombo(c, _punto_celda(c, 29), lx, ly, origen)
		var largo := lx * (0.08 + float(h % 5) * 0.018)
		var vaiven := sin(float(h % 628) / 100.0) * ly * 0.05
		draw_line(
			p + Vector2(-largo + vaiven, 0), p + Vector2(largo + vaiven, 0),
			Color(AGUA_BRILLO, 0.14), maxf(1.0, ly * 0.03)
		)
	# Espuma de orilla: un trazo nítido en el borde que comparte con la tierra y
	# otro difuso hacia el interior, para que el contacto no sea un filo duro.
	# Se dibuja en cualquier zoom: a escala pequeña sigue siendo la pista de
	# costa más útil y cuesta una línea por lado con tierra.
	var r := _rombo(c, lx, ly, origen)
	var centro := _centro_celda(c, lx, ly, origen)
	var ancho := maxf(1.0, ly * 0.045)
	if t_norte:
		_espuma_agua(r[0], r[1], centro, ancho)
	if t_este:
		_espuma_agua(r[1], r[2], centro, ancho)
	if t_sur:
		_espuma_agua(r[2], r[3], centro, ancho)
	if t_oeste:
		_espuma_agua(r[3], r[0], centro, ancho)


## Espuma en el borde de una celda de agua: filo claro pegado a la orilla y una
## segunda línea tenue hacia el interior.
func _espuma_agua(a: Vector2, b: Vector2, centro: Vector2, ancho: float) -> void:
	draw_line(
		a.lerp(centro, 0.06), b.lerp(centro, 0.06),
		Color(AGUA_ESPUMA, 0.42), ancho
	)
	draw_line(
		a.lerp(centro, 0.18), b.lerp(centro, 0.18),
		Color(AGUA_ESPUMA, 0.14), ancho * 0.7
	)


## Brillos de agua que se desplazan sobre el caché. Se limita a la vista de
## cámara con celdas grandes: en el mapa completo el detalle no se aprecia y no
## se gasta trabajo por frame. Coste acotado (AGUA_ANIM_MAX líneas) y sin
## asignaciones por celda descartada.
func _dibujar_agua_animada(lx: float, ly: float, origen: Vector2, vista: Rect2i) -> void:
	if zoom_forzado > 0.0 or lx < AGUA_FINO_MIN or vista.size.x <= 0 or vista.size.y <= 0:
		return
	var puestos := 0
	for y in range(vista.position.y, vista.end.y):
		for x in range(vista.position.x, vista.end.x):
			var c := Vector2i(x, y)
			if not _en_tablero(c) or str(Mapas.tipo_en(c)["nombre"]) != "Agua":
				continue
			var h := _hash_celda(c)
			# Módulo impar: reparte los brillos sin bandas regulares.
			if h % 7 != 0:
				continue
			var centro := _centro_celda(c, lx, ly, origen)
			var fase := float(h % 628) / 100.0
			# Deriva lateral lenta y alfa que respira: brillo suave, sin parpadeo.
			var deriva := sin(_tiempo * 1.1 + fase) * lx * 0.12
			var brillo := 0.08 + 0.08 * (0.5 + 0.5 * sin(_tiempo * 1.7 + fase * 1.3))
			var largo := lx * 0.09
			var altura := -ly * (0.05 + float(h % 3) * 0.08)
			draw_line(
				centro + Vector2(-largo + deriva, altura),
				centro + Vector2(largo + deriva, altura),
				Color(AGUA_BRILLO, brillo), maxf(1.0, ly * 0.035)
			)
			# Oleaje fino debajo, desfasado: la lámina parece moverse, no solo
			# brillar.
			var deriva_ola := sin(_tiempo * 0.8 + fase + 1.7) * lx * 0.16
			draw_line(
				centro + Vector2(-largo * 1.5 - deriva_ola, altura + ly * 0.12),
				centro + Vector2(largo * 0.5 - deriva_ola, altura + ly * 0.12),
				Color(AGUA_BRILLO, brillo * 0.45), maxf(1.0, ly * 0.025)
			)
			puestos += 1
			if puestos >= AGUA_ANIM_MAX:
				return


## Arena clara (playa) o arena de desierto, con motas de conchas y sombras.
func _detalle_arena(c: Vector2i, lx: float, ly: float, origen: Vector2, playa: bool) -> void:
	var oscuro := Color(0.72, 0.6, 0.38, 0.55)
	var claro := Color(0.98, 0.94, 0.78, 0.75) if playa else Color(0.94, 0.86, 0.6, 0.6)
	_motas(c, lx, ly, origen, 3, 4, oscuro, ly * 0.035)
	_motas(c, lx, ly, origen, 7, 3, claro, ly * 0.03)
	if playa and _hash_celda(c) % 9 == 0:
		# Pequeña línea de espuma en el borde del rombo.
		var r := _rombo(c, lx, ly, origen)
		draw_line(r[0].lerp(r[3], 0.15), r[0].lerp(r[1], 0.15), Color(1, 1, 1, 0.35), maxf(1.0, ly * 0.035))


## Nieve con motas azuladas y brillos.
func _detalle_nieve(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	_motas(c, lx, ly, origen, 3, 3, Color(0.7, 0.78, 0.9, 0.5), ly * 0.04)
	_motas(c, lx, ly, origen, 9, 2, Color(1, 1, 1, 0.8), ly * 0.05)


## Pantano: manchas oscuras y alguna charca.
func _detalle_pantano(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	_motas(c, lx, ly, origen, 5, 3, Color(0.16, 0.22, 0.12, 0.7), ly * 0.06)
	if _hash_celda(c) % 7 == 0:
		draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 0.45), Color(0.15, 0.3, 0.3, 0.55))


## Ruido determinista 0..1 a partir del hash de celda y una sal: reparte
## tamaños y tonos de las losas sin depender del orden de dibujo.
func _ruido(semilla: int, sal: int) -> float:
	var h := (semilla + sal * 0x9E3779B1) & 0x7fffffff
	h = ((h ^ (h >> 15)) * 0x85EBCA6B) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	return float(h & 0xFFFF) / 65535.0


## Pavimento de piedra al estilo de Astrub: losas irregulares de beige cálido
## con juntas oscuras sutiles, algún canto iluminado, grietas, musgo y matas de
## hierba entre las piedras. Todo sale del hash de la celda (determinista y sin
## repetir patrón) y las losas desbordan un poco el rombo para que no se lea la
## cuadrícula de celdas. El fondo de junta ya lo pinta _dibujar_suelo.
func _detalle_pavimento(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var h := _hash_celda(c)
	# Con celdas pequeñas (mapa completo) el detalle fino no se distingue y
	# multiplicaría comandos de dibujo: menos filas y sin adornos.
	var fino := lx >= 30.0
	var filas := 3 if fino else 2
	var junta := 0.022 if fino else 0.03
	# La mitad de las celdas giran el despiece: dos tramas de losas distintas.
	var giro := (h & 1) == 1
	for fila in filas:
		# Límites de fila irregulares que se salen de la celda y tapan la
		# costura con las vecinas.
		var va := (
			-0.05 if fila == 0
			else float(fila) / float(filas) + (_ruido(h, fila * 7) - 0.5) * 0.09
		)
		var vb := (
			1.05 if fila == filas - 1
			else float(fila + 1) / float(filas) + (_ruido(h, fila * 7 + 1) - 0.5) * 0.09
		)
		# Hilada a matajunta: cada fila empieza desplazada de forma distinta.
		var u := -0.05 - _ruido(h, fila * 13 + 3) * 0.18
		var k := 0
		while u < 1.05 and k < 6:
			var ub := minf(u + 0.3 + _ruido(h, fila * 19 + k * 5 + 2) * 0.3, 1.05)
			# La última losa de la hilada puede quedar recortada a casi nada:
			# un quad con lados cruzados rompe la triangulación, así que se
			# descarta y la hilada termina.
			if ub - u > junta * 2.0 + 0.02 and vb - va > junta * 2.0 + 0.02:
				var pa := Vector2(u + junta, va + junta)
				var pb := Vector2(ub - junta, va + junta)
				var pc := Vector2(ub - junta, vb - junta)
				var pd := Vector2(u + junta, vb - junta)
				if giro:
					pa = Vector2(pa.y, pa.x)
					pb = Vector2(pb.y, pb.x)
					pc = Vector2(pc.y, pc.x)
					pd = Vector2(pd.y, pd.x)
				var poli := PackedVector2Array([
					_punto_rombo(c, pa, lx, ly, origen),
					_punto_rombo(c, pb, lx, ly, origen),
					_punto_rombo(c, pc, lx, ly, origen),
					_punto_rombo(c, pd, lx, ly, origen),
				])
				var tono: Color = PAV_TONOS[(h + fila * 31 + k * 17) % PAV_TONOS.size()]
				# Ninguna losa es igual a otra: varía su luminosidad un poco.
				tono = tono.lightened((_ruido(h, fila * 41 + k * 7 + 5) - 0.5) * 0.08)
				draw_colored_polygon(poli, tono)
				if fino:
					# Bisel claro en los cantos que miran arriba y grieta ocasional.
					if (h + fila * 3 + k) % 3 == 0:
						draw_line(poli[0], poli[1], PAV_LUZ, 1.0)
						draw_line(poli[0], poli[3], PAV_LUZ, 1.0)
					if (h + fila * 5 + k * 11) % 7 == 0:
						var m := _punto_rombo(
							c, Vector2((u + ub) * 0.5, (va + vb) * 0.5), lx, ly, origen
						)
						draw_line(
							m, m + Vector2(lx * 0.05, ly * 0.04),
							PAV_JUNTA.darkened(0.2), 1.0
						)
						draw_line(
							m + Vector2(lx * 0.05, ly * 0.04),
							m + Vector2(lx * 0.02, ly * 0.1),
							PAV_JUNTA.darkened(0.2), 1.0
						)
			u = ub
			k += 1
	# Matas de hierba y musgo entre las piedras, en algunas celdas. La fase es
	# fija (no depende de _tiempo): así el caché por sectores es determinista.
	if fino and h % 4 == 0:
		var p := Vector2(0.2 + _ruido(h, 11) * 0.6, 0.2 + _ruido(h, 12) * 0.6)
		_dibujar_mata(
			_punto_rombo(c, p, lx, ly, origen), ly * 0.55, float(h % 628) / 100.0
		)
	if fino and h % 6 == 0:
		var q := Vector2(0.12 + _ruido(h, 21) * 0.7, 0.12 + _ruido(h, 22) * 0.7)
		draw_colored_polygon(PackedVector2Array([
			_punto_rombo(c, q, lx, ly, origen),
			_punto_rombo(c, q + Vector2(0.12, 0.03), lx, ly, origen),
			_punto_rombo(c, q + Vector2(0.08, 0.1), lx, ly, origen),
			_punto_rombo(c, q + Vector2(-0.02, 0.07), lx, ly, origen),
		]), PAV_MUSGO)


## Puente de madera: tablones paralelos a una de las diagonales.
func _detalle_puente(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var r := _rombo(c, lx, ly, origen)
	var ancho := maxf(1.0, ly * 0.045)
	for t in [0.25, 0.5, 0.75]:
		draw_line(r[0].lerp(r[3], t), r[1].lerp(r[2], t), Color(0.3, 0.2, 0.1, 0.7), ancho)
	# Bordes laterales más oscuros: da sensación de pasarela.
	draw_line(r[0], r[3], Color(0.3, 0.2, 0.1, 0.5), ancho * 1.4)
	draw_line(r[1], r[2], Color(0.3, 0.2, 0.1, 0.5), ancho * 1.4)


## Acantilado: facetas de roca dentro del rombo.
func _detalle_acantilado(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var r := _rombo(c, lx, ly, origen)
	var centro := _centro_celda(c, lx, ly, origen)
	draw_colored_polygon(PackedVector2Array([r[0], r[1], centro, r[3]]), Color(0.5, 0.49, 0.53, 0.8))
	draw_colored_polygon(PackedVector2Array([r[3], r[2], centro]), Color(0.3, 0.29, 0.33, 0.8))


## Resaltados (alcanzables, rango y AoE) como rombos semitransparentes.
func _dibujar_resaltados(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	if alcanzables.has(c):
		draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 0.84), Color(0.35, 0.65, 1.0, 0.3))
	if rango_resaltado.has(c):
		draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 0.84), Color(1.0, 0.8, 0.3, 0.2))
	if aoe_preview.has(c):
		draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 0.84), Color(1.0, 0.45, 0.3, 0.4))


# =====================================================================
# Objetos del mapa
# =====================================================================

func _dibujar_obstaculo(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var centro := _centro_celda(c, lx, ly, origen)
	var tipo := str(Mapas.tipo_en(c)["nombre"])
	var h := _hash_celda(c)
	match tipo:
		"Casa":
			_dibujar_casa(centro, lx, ly)
		"Roca":
			if h % 2 == 0 and _tex_roca_grande:
				draw_texture_rect(_tex_roca_grande, _rect_en_pie(centro, lx, 0.95), false)
			elif _tex_roca:
				draw_texture_rect(_tex_roca, _rect_en_pie(centro, lx, 0.8), false)
			else:
				_dibujar_penasco(centro, lx, ly, h, false)
		"Seto":
			_dibujar_seto(centro, lx, ly, h)
		"Acantilado":
			_dibujar_penasco(centro, lx, ly, h, true)
		_:
			# Árboles (y cualquier otro obstáculo bloqueante). Un tile de 16 px
			# estirado a 2.5-3.5 lx se vería como un borrón de 14 aumentos, así
			# que la copa es vectorial con la silueta de su zona.
			_dibujar_arbol(centro, lx, ly, h, _tipo_suelo(c))


## Peñasco vectorial (rocas y acantilados) con una cara iluminada.
func _dibujar_penasco(centro: Vector2, lx: float, ly: float, semilla: int, grande: bool) -> void:
	# Acantilado ~1 lx de alto y roca suelta ~0.55 (objetivo: peñasco 1.1-1.6
	# por niveles; aquí un nivel de elevación).
	var alto := lx * (1.0 if grande else 0.55)
	var ancho := lx * (0.9 if grande else 0.65)
	var base := centro + Vector2(0, ly * 0.2)
	var poli := PackedVector2Array([
		base + Vector2(-ancho * 0.5, 0),
		base + Vector2(-ancho * 0.35, -alto * 0.55),
		base + Vector2(-ancho * 0.1, -alto),
		base + Vector2(ancho * 0.25, -alto * 0.75),
		base + Vector2(ancho * 0.5, -alto * 0.15),
	])
	draw_colored_polygon(poli, Color(0.36, 0.35, 0.39))
	draw_colored_polygon(
		PackedVector2Array([poli[2], poli[3], poli[4], base + Vector2(0, -alto * 0.3)]),
		Color(0.47, 0.46, 0.5)
	)
	draw_polyline(_cerrar(poli), Color(0.22, 0.21, 0.24), 1.5)
	if grande and semilla % 3 == 0:
		# Grieta para variar los acantilados.
		draw_line(base + Vector2(-ancho * 0.1, -alto * 0.8), base + Vector2(ancho * 0.05, -alto * 0.2), Color(0.24, 0.23, 0.26, 0.8), 1.0)


## Árbol de 2.55-3.1 lx de alto con la silueta de su zona (frondoso, conífera,
## palmera o retorcido) y tronco de 0.15-0.25 lx, como la referencia medida.
func _dibujar_arbol(centro: Vector2, lx: float, ly: float, semilla: int, suelo: String) -> void:
	_dibujar_sombra(centro + Vector2(0, ly * 0.22), lx, 0.38)
	var base := centro + Vector2(0, ly * 0.3)
	var alto := lx * (2.55 + float(semilla % 6) * 0.11)
	match suelo:
		"nieve":
			_arbol_conifera(base, lx, alto, semilla)
		"arena":
			_arbol_palmera(base, lx, alto, semilla)
		"pantano":
			_arbol_retorcido(base, lx, alto, semilla)
		_:
			_arbol_frondoso(base, lx, alto, semilla)


## Árbol de copa redonda: tronco grueso y varias bolas de verde.
func _arbol_frondoso(base: Vector2, lx: float, alto: float, semilla: int) -> void:
	var tronco := alto * 0.4
	var ancho := lx * 0.2
	draw_line(base, base - Vector2(0, tronco), Color(0.33, 0.22, 0.14), ancho)
	draw_line(
		base - Vector2(ancho * 0.2, 0), base - Vector2(ancho * 0.2, tronco),
		Color(0.45, 0.31, 0.19), ancho * 0.35
	)
	var copa := base + Vector2((float(semilla % 5) - 2.0) * lx * 0.05, -(alto - lx * 0.8))
	var r := lx * (0.72 + float(semilla % 4) * 0.03)
	var oscuro := Color(0.14, 0.31, 0.15)
	var medio := Color(0.21, 0.44, 0.21)
	var claro := Color(0.33, 0.57, 0.28)
	draw_circle(copa + Vector2(-r * 0.55, r * 0.2), r * 0.62, oscuro)
	draw_circle(copa + Vector2(r * 0.55, r * 0.18), r * 0.6, oscuro)
	draw_circle(copa + Vector2(0, r * 0.42), r * 0.66, medio)
	draw_circle(copa + Vector2(-r * 0.2, -r * 0.2), r * 0.7, medio)
	draw_circle(copa + Vector2(r * 0.25, -r * 0.28), r * 0.52, claro)
	draw_circle(copa + Vector2(-r * 0.5, -r * 0.05), r * 0.48, medio)
	draw_circle(copa + Vector2(r * 0.02, -r * 0.55), r * 0.4, claro)


## Conífera de nieve: tronco corto y tres pisos triangulares con nieve.
func _arbol_conifera(base: Vector2, lx: float, alto: float, semilla: int) -> void:
	draw_line(base, base - Vector2(0, alto * 0.22), Color(0.31, 0.22, 0.15), maxf(2.0, lx * 0.16))
	var verde := Color(0.15, 0.32, 0.22)
	var verde_claro := Color(0.22, 0.43, 0.28)
	var nieve := Color(0.88, 0.93, 1.0, 0.9)
	for i in 3:
		var y := base.y - alto * (0.15 + float(i) * 0.22)
		var semiancho := lx * (0.9 - float(i) * 0.22)
		var apex := alto * (0.34 + float((semilla >> i) % 3) * 0.02)
		draw_colored_polygon(PackedVector2Array([
			Vector2(base.x, y - apex),
			Vector2(base.x + semiancho, y),
			Vector2(base.x - semiancho, y),
		]), verde if i % 2 == 0 else verde_claro)
		draw_line(
			Vector2(base.x - semiancho * 0.7, y - apex * 0.12),
			Vector2(base.x, y - apex * 0.9),
			nieve, maxf(1.0, lx * 0.05)
		)


## Palmera de desierto: tronco alto y fino y un abanico de hojas.
func _arbol_palmera(base: Vector2, lx: float, alto: float, semilla: int) -> void:
	var copa := base - Vector2(lx * 0.08, alto * 0.8)
	var medio := base.lerp(copa, 0.5) + Vector2(lx * 0.06, 0)
	draw_line(base, medio, Color(0.4, 0.29, 0.17), maxf(2.0, lx * 0.14))
	draw_line(medio, copa, Color(0.46, 0.34, 0.2), maxf(1.5, lx * 0.11))
	for i in 6:
		var angulo := -PI + (float(i) + 0.5) * PI / 6.0
		var punta := copa + Vector2(cos(angulo), sin(angulo) * 0.8) * lx * 0.85
		var control := copa + Vector2(cos(angulo), sin(angulo) * 0.8 - 0.35) * lx * 0.45
		draw_polyline(
			PackedVector2Array([copa, control, punta]),
			Color(0.2, 0.45, 0.22), maxf(1.5, lx * 0.06)
		)
	for i in 3:
		var d := Vector2(float(i - 1), 0.3) * lx * 0.06
		draw_circle(copa + d, maxf(1.0, lx * 0.035), Color(0.45, 0.3, 0.15))


## Árbol retorcido de pantano: tronco inclinado, ramas secas y copa caída.
func _arbol_retorcido(base: Vector2, lx: float, alto: float, semilla: int) -> void:
	var inclina := (float(semilla % 5) - 2.0) * lx * 0.06
	var codo := base - Vector2(inclina, alto * 0.35)
	var copa := codo - Vector2(inclina * 1.5, alto * 0.4)
	draw_line(base, codo, Color(0.3, 0.23, 0.17), maxf(2.0, lx * 0.2))
	draw_line(codo, copa, Color(0.36, 0.28, 0.2), maxf(1.5, lx * 0.14))
	draw_line(codo, codo + Vector2(-lx * 0.35, -lx * 0.25), Color(0.26, 0.2, 0.15), maxf(1.0, lx * 0.05))
	draw_line(codo, codo + Vector2(lx * 0.3, -lx * 0.15), Color(0.26, 0.2, 0.15), maxf(1.0, lx * 0.05))
	var r := lx * 0.6
	draw_circle(copa + Vector2(-r * 0.4, 0), r * 0.55, Color(0.18, 0.31, 0.19))
	draw_circle(copa + Vector2(r * 0.35, -r * 0.15), r * 0.5, Color(0.22, 0.36, 0.2))
	draw_circle(copa + Vector2(0, r * 0.25), r * 0.6, Color(0.15, 0.27, 0.17))
	draw_circle(copa + Vector2(0, -r * 0.4), r * 0.4, Color(0.27, 0.42, 0.22))
	# Musgo colgante.
	draw_line(
		copa + Vector2(-r * 0.5, 0), copa + Vector2(-r * 0.5, r * 0.7),
		Color(0.3, 0.42, 0.25, 0.8), maxf(1.0, lx * 0.03)
	)


## Seto/arbusto verde: varias bolas superpuestas que se balancean con el viento.
func _dibujar_seto(centro: Vector2, lx: float, ly: float, semilla: int) -> void:
	var vaiven := 0.0
	if ambiente:
		vaiven = sin(_tiempo * 1.6 + float(semilla % 17)) * lx * 0.01
	# Sombra/base oscura para asentar el seto en el rombo.
	draw_set_transform(centro + Vector2(0, ly * 0.25), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, lx * 0.42, Color(0.12, 0.24, 0.13, 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Arbusto de ~0.85 lx: bolas de 0.18-0.3 lx de radio apiladas en altura.
	var tono := float(semilla % 3) * 0.03
	for i in 7:
		var h := semilla + i * 53
		var cx := (float(h % 64) / 100.0 - 0.32) * lx
		var cy := -(float((h >> 6) % 42) / 100.0) * lx * 0.55
		var radio := lx * (0.18 + float((h >> 4) % 12) / 100.0)
		var col := (
			Color(0.22 + tono, 0.45, 0.2) if i % 2 == 0
			else Color(0.27 + tono, 0.52, 0.24)
		)
		draw_circle(centro + Vector2(cx + vaiven, cy), radio, col)
	# Brillo superior para dar volumen.
	draw_circle(centro + Vector2(vaiven - lx * 0.12, -lx * 0.5), lx * 0.18, Color(0.35, 0.6, 0.3, 0.8))


## Casa vectorial de una sola celda (pared, tejado y puerta). Es el respaldo:
## las casas del mapa se dibujan agrupadas y con volumen en
## `_dibujar_edificio_banda`; esto queda por si una celda "Casa" llegara
## suelta sin grupo.
func _dibujar_casa(centro: Vector2, lx: float, ly: float) -> void:
	var base := centro + Vector2(0, ly * 0.15)
	draw_set_transform(base, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, lx * 0.45, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Choza de respaldo a escala de casa de una planta (~3.4 lx con el tejado).
	var pared := Rect2(base + Vector2(-lx * 0.42, -lx * 1.9), Vector2(lx * 0.84, lx * 1.9))
	draw_rect(pared, Color(0.78, 0.62, 0.42))
	draw_rect(pared, Color(0.35, 0.26, 0.18), false, 2.0)
	var tejado := PackedVector2Array([
		base + Vector2(-lx * 0.55, -lx * 1.85),
		base + Vector2(0, -lx * 3.4),
		base + Vector2(lx * 0.55, -lx * 1.85),
	])
	draw_colored_polygon(tejado, Color(0.62, 0.24, 0.2))
	draw_polyline(_cerrar(tejado), Color(0.4, 0.15, 0.12), 1.5)
	var puerta := Rect2(base + Vector2(-lx * 0.235, -lx * 1.85), Vector2(lx * 0.47, lx * 1.85))
	draw_rect(puerta, Color(0.3, 0.2, 0.14))


# =====================================================================
# Edificios con volumen (celdas "C" agrupadas)
# =====================================================================

# Paletas de fachada y tejado: se eligen de forma determinista por edificio.
# Muros claros de piedra/yeso y tejados azul-verdosos, como la referencia de
# Astrub (captura02): teja azulada sobre muro encalado.
const PALETA_MUROS := [
	Color(0.88, 0.84, 0.74),
	Color(0.84, 0.77, 0.65),
	Color(0.8, 0.78, 0.72),
	Color(0.91, 0.87, 0.78),
]
const PALETA_TEJADOS := [
	Color(0.3, 0.45, 0.52),
	Color(0.24, 0.4, 0.47),
	Color(0.33, 0.47, 0.5),
	Color(0.37, 0.43, 0.52),
]
# Piedra de los detalles (marcos de ventana, escalones, macetas): se aclara u
# oscurece por edificio para no cantar contra el muro.
const COLOR_MADERA_PUERTA := Color(0.4, 0.26, 0.16)
# Todos los edificios tienen UNA sola planta. El muro mide 2.0 lx (zócalo de
# piedra de 0.2 + planta de 1.8) y el tejado 1.4-1.8 lx: 3.4-3.8 lx de altura
# total, el objetivo de una casa de una planta (proporciones-astrub.md). La
# puerta de 1.95 lx cabe justo bajo el alero.
const ALTURA_PLANTA := 1.8
const ZOCALO_MURO := 0.2


## Agrupa las celdas "Casa" contiguas (flood-fill en 4 direcciones) y
## precalcula lo estático de cada edificio: huella, paleta, plantas, alturas y
## piezas destacadas (puerta y chimenea). Se ejecuta una sola vez.
func _asegurar_edificios() -> void:
	if _edificios_listos:
		return
	_edificios_listos = true
	var visitadas := {}
	for y in Mapas.ALTO:
		for x in Mapas.ANCHO:
			var inicio := Vector2i(x, y)
			if visitadas.has(inicio) or str(Mapas.tipo_en(inicio)["nombre"]) != "Casa":
				continue
			# Flood-fill iterativo de la huella del edificio.
			var grupo: Array = []
			var cola: Array = [inicio]
			visitadas[inicio] = true
			while not cola.is_empty():
				var c: Vector2i = cola.pop_front()
				grupo.append(c)
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n: Vector2i = c + d
					if visitadas.has(n) or not _en_tablero(n):
						continue
					if str(Mapas.tipo_en(n)["nombre"]) != "Casa":
						continue
					visitadas[n] = true
					cola.append(n)
			if grupo.is_empty():
				continue
			var minimo: Vector2i = grupo[0]
			var maximo: Vector2i = grupo[0]
			for c in grupo:
				minimo.x = mini(minimo.x, c.x)
				minimo.y = mini(minimo.y, c.y)
				maximo.x = maxi(maximo.x, c.x)
				maximo.y = maxi(maximo.y, c.y)
			var semilla := _hash_celda(minimo)
			var ancho_x := maximo.x - minimo.x + 1
			var ancho_y := maximo.y - minimo.y + 1
			var menor := mini(ancho_x, ancho_y)
			# Todos los edificios tienen UNA sola planta, sea cual sea su
			# huella: el muro de 2.0 lx + el tejado de 1.4-1.8 lx dan una
			# altura total de 3.4-3.8 lx (objetivo 3.2-3.8 de una planta).
			var plantas := 1
			var conjunto := {}
			for c in grupo:
				conjunto[c] = true
			# Puerta: la celda más adelantada (mayor x + y); siempre tiene sus
			# dos caras frontales al exterior.
			var puerta: Vector2i = grupo[0]
			for c in grupo:
				if (c.x + c.y > puerta.x + puerta.y
						or (c.x + c.y == puerta.x + puerta.y and c.x > puerta.x)):
					puerta = c
			# Extremos en pantalla de la huella (en celdas): la caja proyectada
			# se reconstruye en O(1) por frame en vez de recorrer todas las celdas.
			var min_sx := 0x7fffffff
			var max_sx := -0x7fffffff
			var min_sy := 0x7fffffff
			var max_sy := -0x7fffffff
			for c in grupo:
				min_sx = mini(min_sx, c.x - c.y)
				max_sx = maxi(max_sx, c.x - c.y)
				min_sy = mini(min_sy, c.x + c.y)
				max_sy = maxi(max_sy, c.x + c.y)
			_edificios.append({
				"celdas": grupo,
				"conjunto": conjunto,
				"min": minimo,
				"max": maximo,
				"min_sx": min_sx,
				"max_sx": max_sx,
				"min_sy": min_sy,
				"max_sy": max_sy,
				"semilla": semilla,
				"plantas": plantas,
				# Alturas en múltiplos de lx; se multiplican al dibujar.
				# Muro = zócalo + una planta × 1.8 lx = 2.0 lx (la puerta de
				# 1.95 lx cabe bajo el alero) y tejado de 1.4-1.8 lx, más
				# pesado en huellas grandes.
				"muro": ZOCALO_MURO + plantas * ALTURA_PLANTA,
				"tejado": clampf(1.1 + 0.18 * float(menor), 1.4, 1.8),
				"cumbrera_x": ancho_x >= ancho_y,
				"color_muro": PALETA_MUROS[semilla % PALETA_MUROS.size()],
				"color_tejado": PALETA_TEJADOS[(semilla >> 3) % PALETA_TEJADOS.size()],
				"puerta": puerta,
				"chimenea": grupo[(semilla >> 5) % grupo.size()],
				"alfa": 1.0,
			})
			var indice_ed := _edificios.size() - 1
			for c in grupo:
				_edificio_de[c] = indice_ed
			# Bandas diagonales de la huella, ya agrupadas y ordenadas de
			# izquierda a derecha: se reutilizan en cada redibujado.
			var por_banda := {}
			for c in grupo:
				var b: int = c.x + c.y
				if not por_banda.has(b):
					por_banda[b] = []
				(por_banda[b] as Array).append(c)
			var claves: Array = por_banda.keys()
			claves.sort()
			var bandas: Array = []
			for b in claves:
				var lista: Array = por_banda[b]
				lista.sort_custom(_orden_x)
				bandas.append({
					"banda": int(b),
					"celdas": lista,
					"entidad": {
						"tipo": "edificio", "indice": indice_ed, "banda": int(b),
						"celdas": lista, "alfa": 1.0, "_d": float(b) + 1.0,
					},
				})
			_bandas_edificios.append(bandas)


## Comparador de celdas por x (se reutiliza al agrupar las bandas).
func _orden_x(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x


## Dibuja la parte de un edificio que cae en una banda diagonal (x + y).
## Al ser entidades separadas por banda, el jugador se intercala con cada tramo.
## La geometría de la banda se construye una vez por lx cuantizado y se envía al
## render en UNA sola llamada (sopa de triángulos con color por vértice).
func _dibujar_edificio_banda(e: Dictionary, lx: float, origen: Vector2) -> void:
	var indice := int(e["indice"])
	var alfa := float(e["alfa"])
	if indice < 0 or indice >= _edificios.size() or alfa <= 0.01:
		return
	var lx_c := _lx_cache(lx)
	if float(e.get("lx", 0.0)) != lx_c:
		_construir_sopa_banda(e, lx_c)
	# Sombra de contacto del edificio: una sola vez, en su banda trasera. Las
	# paredes que se dibujan después la tapan donde apoyan y solo asoma su
	# borde difuso sobre la calle.
	var bandas: Array = _bandas_edificios[indice]
	if int(e["banda"]) == int(bandas[0]["banda"]):
		var ed: Dictionary = _edificios[indice]
		var minimo: Vector2i = ed["min"]
		var maximo: Vector2i = ed["max"]
		var puerta: Vector2i = ed["puerta"]
		var ly := _lado_y(lx)
		# Centrada en la esquina frontal del solar: la mitad trasera queda
		# bajo las paredes y la delantera se derrama suave sobre la calle.
		var pie := _proyectar(float(puerta.x) + 1.0, float(puerta.y) + 1.0, lx, ly, origen)
		var ancho := (
			float(maximo.x - minimo.x + 1) + float(maximo.y - minimo.y + 1)
		) * lx * 0.25
		_sombra_suave(pie + Vector2(0, ly * 0.4), ancho * 0.6, 0.24 * alfa, 0.32)
	var colores: PackedColorArray = e["colores"]
	if alfa < 0.999:
		# Edificio atenuado porque tapa al jugador: se escala el alfa de la copia
		# (la sopa original queda intacta para el resto de frames).
		colores = colores.duplicate()
		for i in colores.size():
			var color: Color = colores[i]
			color.a *= alfa
			colores[i] = color
	# La sopa está construida a lx_c y origen cero: se dibuja escalada y
	# trasladada a la proyección real (la proyección es lineal en lx).
	draw_set_transform(origen, 0.0, Vector2(lx / lx_c, lx / lx_c))
	RenderingServer.canvas_item_add_triangle_array(
		get_canvas_item(), e["indices"], e["puntos"], colores
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Construye (o rehace) la sopa de una banda para un lx cuantizado.
func _construir_sopa_banda(e: Dictionary, lx: float) -> void:
	_sopa_puntos.clear()
	_sopa_colores.clear()
	_sopa_indices.clear()
	var ed: Dictionary = _edificios[int(e["indice"])]
	var ly := _lado_y(lx)
	var celdas: Array = e["celdas"]
	# Mismo orden que el dibujo directo: tejado, muros y chimenea.
	for c in celdas:
		_dibujar_tejado_celda(ed, c, 1.0, lx, ly, Vector2.ZERO)
	for c in celdas:
		_dibujar_muros_celda(ed, c, 1.0, lx, ly, Vector2.ZERO)
	for c in celdas:
		if c == ed["chimenea"]:
			_dibujar_chimenea(ed, c, 1.0, lx, ly, Vector2.ZERO)
	e["lx"] = lx
	e["puntos"] = _sopa_puntos.duplicate()
	e["colores"] = _sopa_colores.duplicate()
	e["indices"] = _sopa_indices.duplicate()


## Añade un triángulo de color plano a la sopa.
func _sopa_tri(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	var i := _sopa_puntos.size()
	_sopa_puntos.append(a)
	_sopa_puntos.append(b)
	_sopa_puntos.append(c)
	_sopa_colores.append(color)
	_sopa_colores.append(color)
	_sopa_colores.append(color)
	_sopa_indices.append(i)
	_sopa_indices.append(i + 1)
	_sopa_indices.append(i + 2)


## Añade un quad como abanico de dos triángulos (equivale a draw_primitive).
func _sopa_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	_sopa_tri(a, b, c, color)
	_sopa_tri(a, c, d, color)


## Añade un polígono simple triangulado en abanico desde su primer vértice.
func _sopa_poligono(puntos: PackedVector2Array, color: Color) -> void:
	for i in range(1, puntos.size() - 1):
		_sopa_tri(puntos[0], puntos[i], puntos[i + 1], color)


## Añade un segmento grueso como quad (equivale a draw_line).
func _sopa_linea(a: Vector2, b: Vector2, color: Color, ancho: float) -> void:
	var d := b - a
	if d.length_squared() < 0.000001:
		return
	var n := Vector2(-d.y, d.x).normalized() * (ancho * 0.5)
	_sopa_quad(a + n, b + n, b - n, a - n, color)


## Altura (px) de la superficie del tejado en un punto continuo (u, v) de la
## huella: rampa desde los aleros hasta la cumbrera.
func _altura_tejado(ed: Dictionary, u: float, v: float, lx: float) -> float:
	var minimo: Vector2i = ed["min"]
	var maximo: Vector2i = ed["max"]
	var muro := float(ed["muro"]) * lx
	var alto := float(ed["tejado"]) * lx
	var t := 0.0
	if bool(ed["cumbrera_x"]):
		var medio_y := maxf(0.5, float(maximo.y - minimo.y + 1) * 0.5)
		t = 1.0 - absf(v - (float(minimo.y) + float(maximo.y + 1)) * 0.5) / medio_y
	else:
		var medio_x := maxf(0.5, float(maximo.x - minimo.x + 1) * 0.5)
		t = 1.0 - absf(u - (float(minimo.x) + float(maximo.x + 1)) * 0.5) / medio_x
	return muro + alto * clampf(t, 0.0, 1.0)


## Punto del edificio en coordenadas de celda continua (u, v) y altura h.
func _punto_alto(u: float, v: float, h: float, lx: float, ly: float, origen: Vector2) -> Vector2:
	return _proyectar(u, v, lx, ly, origen) - Vector2(0.0, h)


## Punto de la superficie del tejado sobre una celda: `ta` recorre el ancho de
## la celda (eje paralelo a la cumbrera) y `tp` la pendiente (0 alero, 1 hacia la
## cumbrera). Centraliza la parametrización para relleno, tejas y remates.
func _punto_tejado(
		ed: Dictionary, c: Vector2i, ta: float, tp: float, lx: float, ly: float, origen: Vector2
) -> Vector2:
	var u := float(c.x)
	var v := float(c.y)
	if bool(ed["cumbrera_x"]):
		u += ta
		v += tp
	else:
		u += tp
		v += ta
	return _punto_alto(u, v, _altura_tejado(ed, u, v, lx), lx, ly, origen)


## Superficie del tejado sobre una celda: faldón con filas de tejas, juntas
## alternas, cumbrera con tejas de caballete, alero y contorno. Se pinta en
## franjas a lo largo del eje de pendiente: con celdas grandes, el desnivel de
## una celda entera pliega el quad y la triangulación falla.
func _dibujar_tejado_celda(
		ed: Dictionary, c: Vector2i, alfa: float, lx: float, ly: float, origen: Vector2
) -> void:
	var base: Color = ed["color_tejado"]
	var minimo: Vector2i = ed["min"]
	var maximo: Vector2i = ed["max"]
	var cumbrera_x := bool(ed["cumbrera_x"])
	# El faldón que mira al espectador recibe más luz que el de atrás.
	var medio := 0.0
	var pos := 0.0
	if cumbrera_x:
		medio = (float(minimo.y) + float(maximo.y + 1)) * 0.5
		pos = float(c.y) + 0.5
	else:
		medio = (float(minimo.x) + float(maximo.x + 1)) * 0.5
		pos = float(c.x) + 0.5
	var frontal := pos >= medio
	var color := base.lightened(0.1) if frontal else base.darkened(0.2)
	color.a = alfa
	var alto_tejado := float(ed["tejado"]) * lx
	var segmentos := maxi(1, ceili(alto_tejado / maxf(1.0, ly * 0.75)))
	for i in segmentos:
		var ta := float(i) / float(segmentos)
		var tb := float(i + 1) / float(segmentos)
		# Se oscurece hacia el alero: el faldón gana volumen aunque sea plano.
		var tramo := color.lerp(base.darkened(0.35), (1.0 - (ta + tb) * 0.5) * 0.4)
		tramo.a = alfa
		_sopa_quad(
			_punto_tejado(ed, c, 0.0, ta, lx, ly, origen),
			_punto_tejado(ed, c, 1.0, ta, lx, ly, origen),
			_punto_tejado(ed, c, 1.0, tb, lx, ly, origen),
			_punto_tejado(ed, c, 0.0, tb, lx, ly, origen),
			tramo
		)
	# Sombra bajo el alero: la última franja del faldón se oscurece.
	var sombra_faldon := Color(0.05, 0.08, 0.1, alfa * 0.22)
	_sopa_quad(
		_punto_tejado(ed, c, 0.0, 0.0, lx, ly, origen),
		_punto_tejado(ed, c, 1.0, 0.0, lx, ly, origen),
		_punto_tejado(ed, c, 1.0, 0.14, lx, ly, origen),
		_punto_tejado(ed, c, 0.0, 0.14, lx, ly, origen),
		sombra_faldon
	)
	# Filas de tejas visibles: borde oscuro, brillo encima y juntas alternas que
	# se leen como tejas superpuestas a cualquier zoom.
	var ancho_junta := maxf(1.0, lx * 0.012)
	var filas := 3
	for fila in filas:
		var tf := (float(fila) + 1.0) / float(filas + 1)
		var oscuro := base.darkened(0.42)
		oscuro.a = alfa * 0.5
		var brillo := base.lightened(0.28)
		brillo.a = alfa * 0.32
		var p0 := _punto_tejado(ed, c, 0.0, tf, lx, ly, origen)
		var p1 := _punto_tejado(ed, c, 1.0, tf, lx, ly, origen)
		_sopa_linea(p0, p1, oscuro, ancho_junta)
		_sopa_linea(p0 - Vector2(0, lx * 0.016), p1 - Vector2(0, lx * 0.016), brillo, ancho_junta)
		var desfase := 0.5 if fila % 2 == 1 else 0.0
		for k in 3:
			var tc := (float(k) + 0.5 + desfase) / 3.0
			if tc >= 1.0:
				continue
			_sopa_linea(
				_punto_tejado(ed, c, tc, tf, lx, ly, origen),
				_punto_tejado(ed, c, tc, minf(1.0, tf + 0.22), lx, ly, origen),
				oscuro, ancho_junta
			)
	# Cumbrera: si el caballete cruza esta celda, remate claro, sombra debajo y
	# tejas de caballete.
	var t_cresta := -1.0
	if cumbrera_x and medio >= float(c.y) and medio <= float(c.y + 1):
		t_cresta = medio - float(c.y)
	elif not cumbrera_x and medio >= float(c.x) and medio <= float(c.x + 1):
		t_cresta = medio - float(c.x)
	if t_cresta >= 0.0:
		var clara := base.lightened(0.32)
		clara.a = alfa
		var sombra := base.darkened(0.4)
		sombra.a = alfa * 0.5
		var a := _punto_tejado(ed, c, 0.0, t_cresta, lx, ly, origen)
		var b := _punto_tejado(ed, c, 1.0, t_cresta, lx, ly, origen)
		_sopa_linea(a, b, clara, maxf(2.0, lx * 0.05))
		_sopa_linea(
			a + Vector2(0, lx * 0.045), b + Vector2(0, lx * 0.045),
			sombra, maxf(1.0, lx * 0.02)
		)
		for k in 3:
			var t := (float(k) + 0.5) / 3.0
			var pm := _punto_tejado(ed, c, t, t_cresta, lx, ly, origen)
			_sopa_linea(
				pm + Vector2(-lx * 0.028, lx * 0.012),
				pm + Vector2(lx * 0.028, lx * 0.012),
				clara, maxf(1.0, lx * 0.02)
			)
	# Alero: remate volado en el borde del faldón que mira al espectador y su
	# sombra sobre el muro.
	var alero := base.lightened(0.18)
	alero.a = alfa
	var sombra_alero := Color(0.05, 0.08, 0.1, alfa * 0.35)
	if (cumbrera_x and c.y == maximo.y) or (not cumbrera_x and c.x == maximo.x):
		var aa := _punto_tejado(ed, c, 0.0, 1.0, lx, ly, origen)
		var bb := _punto_tejado(ed, c, 1.0, 1.0, lx, ly, origen)
		_sopa_linea(aa, bb, alero, maxf(2.0, lx * 0.04))
		_sopa_linea(
			aa + Vector2(0, lx * 0.05), bb + Vector2(0, lx * 0.05),
			sombra_alero, maxf(1.0, lx * 0.05)
		)
	# Contorno del faldón: perfila las aristas para separar celdas vecinas.
	var borde := base.darkened(0.5)
	borde.a = alfa * 0.45
	var p00 := _punto_tejado(ed, c, 0.0, 0.0, lx, ly, origen)
	var p10 := _punto_tejado(ed, c, 1.0, 0.0, lx, ly, origen)
	var p11 := _punto_tejado(ed, c, 1.0, 1.0, lx, ly, origen)
	var p01 := _punto_tejado(ed, c, 0.0, 1.0, lx, ly, origen)
	_sopa_linea(p00, p10, borde, 1.0)
	_sopa_linea(p10, p11, borde, 1.0)
	_sopa_linea(p11, p01, borde, 1.0)
	_sopa_linea(p01, p00, borde, 1.0)


## Muros exteriores de una celda: las dos caras que miran al espectador (+x y
## +y) si su vecino no pertenece al edificio.
func _dibujar_muros_celda(
		ed: Dictionary, c: Vector2i, alfa: float, lx: float, ly: float, origen: Vector2
) -> void:
	var conjunto: Dictionary = ed["conjunto"]
	if not conjunto.has(c + Vector2i.RIGHT):
		_dibujar_cara_edificio(ed, c, Vector2i.RIGHT, alfa, lx, ly, origen)
	if not conjunto.has(c + Vector2i.DOWN):
		_dibujar_cara_edificio(ed, c, Vector2i.DOWN, alfa, lx, ly, origen)


## Una cara exterior del edificio: pared hasta el tejado con sillería sutil,
## zócalo, alero con sombra, ventanas por planta y puerta en la celda elegida.
func _dibujar_cara_edificio(
		ed: Dictionary, c: Vector2i, dir: Vector2i, alfa: float,
		lx: float, ly: float, origen: Vector2
) -> void:
	# Esquinas inferiores de la cara sobre el suelo.
	var a_pie: Vector2
	var b_pie: Vector2
	if dir == Vector2i.RIGHT:
		a_pie = _proyectar(float(c.x + 1), float(c.y), lx, ly, origen)
		b_pie = _proyectar(float(c.x + 1), float(c.y + 1), lx, ly, origen)
	else:
		a_pie = _proyectar(float(c.x), float(c.y + 1), lx, ly, origen)
		b_pie = _proyectar(float(c.x + 1), float(c.y + 1), lx, ly, origen)
	# Contorno de la pared: base y perfil superior (alero o hastial).
	var perfil := _perfil_cara(ed, c, dir, lx)
	var pared := PackedVector2Array([a_pie, b_pie])
	for i in range(perfil.size() - 1, -1, -1):
		var t: float = perfil[i].x
		var h: float = perfil[i].y
		pared.append(a_pie.lerp(b_pie, t) - Vector2(0.0, h))
	var base: Color = ed["color_muro"]
	var color := base.lightened(0.06) if dir == Vector2i.RIGHT else base.darkened(0.1)
	color.a = alfa
	_sopa_poligono(pared, color)
	# Sillería: bloques irregulares de piedra recortados al perfil del tejado.
	_sopa_silleria(a_pie, b_pie, perfil, alfa, lx, int(ed["semilla"]) + c.x * 31 + c.y * 17)
	# Zócalo de piedra en la base, con remate claro.
	var alto_zocalo := lx * 0.2
	_sopa_quad(
		a_pie, b_pie,
		b_pie - Vector2(0, alto_zocalo), a_pie - Vector2(0, alto_zocalo),
		Color(0.44, 0.42, 0.4, alfa)
	)
	_sopa_linea(
		a_pie - Vector2(0, alto_zocalo), b_pie - Vector2(0, alto_zocalo),
		Color(0.62, 0.6, 0.56, alfa), maxf(1.0, lx * 0.015)
	)
	# Alero: remate oscuro que vuela sobre la pared en el borde superior y su
	# sombra proyectada hacia abajo.
	var color_alero: Color = ed["color_tejado"]
	color_alero = color_alero.darkened(0.35)
	color_alero.a = alfa
	var ancho_alero := maxf(2.0, lx * 0.05)
	var sombra_alero := Color(0.08, 0.1, 0.12, alfa * 0.22)
	for i in range(perfil.size() - 1):
		var p0 := a_pie.lerp(b_pie, perfil[i].x) - Vector2(0, perfil[i].y)
		var p1 := a_pie.lerp(b_pie, perfil[i + 1].x) - Vector2(0, perfil[i + 1].y)
		_sopa_linea(p0, p1, color_alero, ancho_alero)
		_sopa_quad(p0, p1, p1 + Vector2(0, lx * 0.1), p0 + Vector2(0, lx * 0.1), sombra_alero)
	# Fachada: ventana por planta (con marco, cruz y postigos) y, en la celda de
	# la puerta, una puerta de madera con marco, pomo, escalón y cartel.
	var es_puerta: bool = c == ed["puerta"] and dir == Vector2i.DOWN
	var plantas := int(ed["plantas"])
	var semilla := int(ed["semilla"]) + c.x * 53 + c.y * 97 + (1 if dir == Vector2i.RIGHT else 0)
	for planta in plantas:
		var z0 := lx * (0.35 + float(planta) * ALTURA_PLANTA)
		if planta == 0 and es_puerta:
			# Puerta de casi toda la arista (0.47 lx de ancho × 1.95 de alto);
			# sin ventana encima para no solaparse con el dintel.
			var alto_puerta: float = minf(2.1, float(ed["muro"]) - 0.05) * lx
			_detalle_fachada(
				a_pie, b_pie, 0.08, 0.92, 0.0, alto_puerta,
				COLOR_MADERA_PUERTA * Color(1, 1, 1, alfa), true, lx * 0.02, semilla
			)
			# Escalón de piedra delante de la puerta.
			var umbral := Color(0.66, 0.64, 0.58, alfa)
			_sopa_quad(
				a_pie.lerp(b_pie, 0.06), a_pie.lerp(b_pie, 0.94),
				a_pie.lerp(b_pie, 0.94) + Vector2(0, lx * 0.06),
				a_pie.lerp(b_pie, 0.06) + Vector2(0, lx * 0.06),
				umbral
			)
			if semilla % 3 == 0:
				_detalle_cartel(
					a_pie, b_pie,
					minf(float(ed["muro"]) - lx * 0.18, z0 + alto_puerta + lx * 0.3),
					alfa, lx, semilla
				)
			continue
		_detalle_fachada(
			a_pie, b_pie, 0.22, 0.78, z0, z0 + lx * 0.65,
			Color(0.2, 0.24, 0.3, alfa), false, lx * 0.02, semilla + planta * 131
		)
		if planta == 0 and semilla % 4 == 0:
			# Maceta con flores al pie del muro, bajo la ventana.
			_detalle_maceta_muro(a_pie, b_pie, 0.5, alfa, lx, semilla)


## Altura del borde superior de la cara en la coordenada t: interpolación
## lineal del perfil (que ya viene ordenado por t).
func _altura_perfil(perfil: Array, t: float) -> float:
	if perfil.is_empty():
		return 0.0
	for i in range(perfil.size() - 1):
		var a: Vector2 = perfil[i]
		var b: Vector2 = perfil[i + 1]
		if t <= b.x:
			var tramo := b.x - a.x
			if tramo <= 0.0001:
				return maxf(a.y, b.y)
			return lerpf(a.y, b.y, clampf((t - a.x) / tramo, 0.0, 1.0))
	return float(perfil[perfil.size() - 1].y)


## Hiladas de sillería sobre una cara: juntas horizontales irregulares, juntas
## verticales alternas y algún bloque iluminado. Todo se recorta al perfil del
## tejado, así que nunca se sale del muro. Coste acotado (≈ 15-20 hiladas) y va
## dentro de la sopa cacheada por banda.
func _sopa_silleria(
		a_pie: Vector2, b_pie: Vector2, perfil: Array, alfa: float, lx: float, semilla: int
) -> void:
	var alto_fila := lx * 0.36
	var maxh := 0.0
	for m in perfil:
		maxh = maxf(maxh, float(m.y))
	if maxh <= 0.0:
		return
	var junta := Color(0.24, 0.21, 0.18, alfa * 0.16)
	var luz := Color(1.0, 0.98, 0.92, alfa * 0.07)
	var z := lx * 0.24 + alto_fila
	var fila := 0
	while z < maxh:
		var h := (semilla + fila * 7919) & 0x7fffffff
		var t0 := 0.04 + float(h % 18) / 100.0
		var t1 := 0.96 - float((h >> 5) % 18) / 100.0
		var h0 := _altura_perfil(perfil, t0)
		var h1 := _altura_perfil(perfil, t1)
		if t1 > t0 and minf(h0, h1) > z:
			_sopa_linea(
				a_pie.lerp(b_pie, t0) - Vector2(0, z),
				a_pie.lerp(b_pie, t1) - Vector2(0, z),
				junta, 1.0
			)
		# Junta vertical entre dos bloques de la hilada (alterna por fila).
		var tv := lerpf(t0, t1, 0.32 + 0.36 * float(fila % 2))
		if _altura_perfil(perfil, tv) > z + alto_fila:
			_sopa_linea(
				a_pie.lerp(b_pie, tv) - Vector2(0, z),
				a_pie.lerp(b_pie, tv) - Vector2(0, z + alto_fila),
				junta, 1.0
			)
		# Bloque iluminado ocasional: relieve sin cargar de geometría.
		if h % 7 == 0:
			var zz := z + alto_fila * 0.15
			if minf(h0, h1) > zz + alto_fila * 0.7:
				_sopa_quad(
					a_pie.lerp(b_pie, t0) - Vector2(0, zz),
					a_pie.lerp(b_pie, t1) - Vector2(0, zz),
					a_pie.lerp(b_pie, t1) - Vector2(0, zz + alto_fila * 0.7),
					a_pie.lerp(b_pie, t0) - Vector2(0, zz + alto_fila * 0.7),
					luz
				)
		z += alto_fila
		fila += 1


## Muestras (t, altura) del borde superior de una cara: extremos y, si la
## cumbrera lo cruza, su pico.
func _perfil_cara(ed: Dictionary, c: Vector2i, dir: Vector2i, lx: float) -> Array:
	var u0 := float(c.x) + (1.0 if dir == Vector2i.RIGHT else 0.0)
	var v0 := float(c.y) + (1.0 if dir == Vector2i.DOWN else 0.0)
	var du := 0.0 if dir == Vector2i.RIGHT else 1.0
	var dv := 1.0 if dir == Vector2i.RIGHT else 0.0
	var minimo: Vector2i = ed["min"]
	var maximo: Vector2i = ed["max"]
	var muestras: Array = [0.0, 1.0]
	# Coordenada de la cumbrera en el eje que recorre este borde.
	var t_cresta := -1.0
	if bool(ed["cumbrera_x"]) and dv > 0.0:
		t_cresta = (float(minimo.y) + float(maximo.y + 1)) * 0.5 - v0
	elif not bool(ed["cumbrera_x"]) and du > 0.0:
		t_cresta = (float(minimo.x) + float(maximo.x + 1)) * 0.5 - u0
	if t_cresta > 0.0 and t_cresta < 1.0:
		muestras.append(t_cresta)
	muestras.sort()
	var perfil: Array = []
	for t in muestras:
		perfil.append(Vector2(t, _altura_tejado(ed, u0 + du * t, v0 + dv * t, lx)))
	return perfil


## Rectángulo de fachada (ventana o puerta) en coordenadas de la cara: u a lo
## largo del borde inferior y z de altura sobre el suelo. La ventana lleva
## marco de piedra, cruz y postigos; la puerta, marco, tablas, travesaños, pomo
## y aldaba. Todo va a la sopa: las fachadas se repiten por todo el mapa.
func _detalle_fachada(
		a_pie: Vector2, b_pie: Vector2, u0: float, u1: float,
		z0: float, z1: float, color: Color, puerta: bool, grosor: float, semilla: int
) -> void:
	var p00 := a_pie.lerp(b_pie, u0) - Vector2(0, z0)
	var p10 := a_pie.lerp(b_pie, u1) - Vector2(0, z0)
	var p11 := a_pie.lerp(b_pie, u1) - Vector2(0, z1)
	var p01 := a_pie.lerp(b_pie, u0) - Vector2(0, z1)
	_sopa_quad(p00, p10, p11, p01, color)
	var fino := maxf(1.0, grosor)
	if puerta:
		var marco := Color(0.93, 0.88, 0.78, color.a)
		var hierro := Color(0.24, 0.2, 0.16, color.a)
		# Marco de piedra: dintel grueso y jambas.
		_sopa_linea(p01, p11, marco, fino * 2.6)
		_sopa_linea(p00, p01, marco.darkened(0.16), fino * 1.8)
		_sopa_linea(p10, p11, marco.darkened(0.16), fino * 1.8)
		# Tablas verticales de la hoja.
		for k in 4:
			var t := 0.2 + 0.2 * float(k)
			_sopa_linea(p00.lerp(p10, t), p01.lerp(p11, t), color.darkened(0.25), fino * 0.8)
		# Travesaños y junta central.
		_sopa_linea(p00.lerp(p01, 0.32), p10.lerp(p11, 0.32), color.darkened(0.35), fino)
		_sopa_linea(p00.lerp(p01, 0.7), p10.lerp(p11, 0.7), color.darkened(0.35), fino)
		var medio := p00.lerp(p10, 0.5)
		_sopa_linea(medio, medio + (p01.lerp(p11, 0.5) - medio), color.darkened(0.4), fino)
		# Aldaba y pomo dorado.
		var alto_hoja := p01.lerp(p11, 0.5) - medio
		var pomo := medio + alto_hoja * 0.55
		_sopa_quad(
			pomo, pomo + Vector2(fino * 1.6, 0),
			pomo + Vector2(fino * 1.6, -fino * 1.6), pomo + Vector2(0, -fino * 1.6),
			Color(0.94, 0.82, 0.42, color.a)
		)
		var aldaba := medio + alto_hoja * 0.78
		_sopa_linea(aldaba, aldaba + Vector2(-fino * 2.4, 0), hierro, fino)
		return
	# --- Ventana: cristal, reflejo, marco de piedra, cruz y postigos ---
	var reflejo := color.lightened(0.25)
	reflejo.a = color.a * 0.5
	_sopa_quad(p00.lerp(p01, 0.55), p10.lerp(p11, 0.55), p11, p01, reflejo)
	var marco := Color(0.95, 0.91, 0.82, color.a)
	_sopa_linea(p00, p10, marco, fino)
	_sopa_linea(p01, p11, marco.darkened(0.1), fino)
	_sopa_linea(p00, p01, marco.darkened(0.16), fino * 0.8)
	_sopa_linea(p10, p11, marco.darkened(0.16), fino * 0.8)
	# Cruz: parteluz y travesaño.
	_sopa_linea(p00.lerp(p10, 0.5), p01.lerp(p11, 0.5), marco, fino * 0.9)
	_sopa_linea(p00.lerp(p01, 0.5), p10.lerp(p11, 0.5), marco, fino * 0.9)
	# Postigos de madera a ambos lados, con dos tablillas.
	var borde := (b_pie - a_pie).normalized()
	var ancho_postigo := p00.distance_to(p10) * 0.24
	var madera := Color(0.38, 0.27, 0.18, color.a)
	for signo in [-1.0, 1.0]:
		var q0 := p00 if signo < 0.0 else p10
		var q1 := p01 if signo < 0.0 else p11
		var d: Vector2 = borde * ancho_postigo * float(signo)
		_sopa_quad(q0, q0 + d, q1 + d, q1, madera)
		_sopa_linea(q0.lerp(q1, 0.3) + d, q0.lerp(q1, 0.3), madera.darkened(0.3), fino * 0.7)
		_sopa_linea(q0.lerp(q1, 0.7) + d, q0.lerp(q1, 0.7), madera.darkened(0.3), fino * 0.7)
	# Alféizar volado.
	_sopa_linea(
		p00 - borde * ancho_postigo * 0.5 + Vector2(0, fino),
		p10 + borde * ancho_postigo * 0.5 + Vector2(0, fino),
		marco.lightened(0.04), fino * 1.3
	)


## Cartel de taberna colgado en la fachada: soporte de hierro, tablilla de
## madera y emblema dorado.
func _detalle_cartel(
		a_pie: Vector2, b_pie: Vector2, z: float, alfa: float, lx: float, semilla: int
) -> void:
	var ancho := lx * 0.3
	var alto := lx * 0.22
	var centro := a_pie.lerp(b_pie, 0.62) - Vector2(0, z)
	var soporte := Color(0.25, 0.23, 0.22, alfa)
	_sopa_linea(
		centro + Vector2(-ancho * 0.5, 0), centro + Vector2(ancho * 0.5, 0),
		soporte, maxf(1.0, lx * 0.02)
	)
	_sopa_linea(
		centro, centro + Vector2(0, -alto * 0.9), soporte, maxf(1.0, lx * 0.02)
	)
	var tablilla := Color(0.5, 0.34, 0.2, alfa)
	_sopa_quad(
		centro + Vector2(-ancho * 0.45, 0),
		centro + Vector2(ancho * 0.45, 0),
		centro + Vector2(ancho * 0.45, alto),
		centro + Vector2(-ancho * 0.45, alto),
		tablilla
	)
	_sopa_linea(
		centro + Vector2(-ancho * 0.45, 0), centro + Vector2(ancho * 0.45, 0),
		tablilla.darkened(0.35), maxf(1.0, lx * 0.015)
	)
	# Emblema: copa dorada que varia de forma con la semilla del edificio.
	var emblema := centro + Vector2(0, alto * 0.5)
	var dorado := Color(0.9, 0.78, 0.4, alfa)
	if semilla % 2 == 0:
		_sopa_quad(
			emblema + Vector2(-ancho * 0.16, alto * 0.2),
			emblema + Vector2(ancho * 0.16, alto * 0.2),
			emblema + Vector2(ancho * 0.08, -alto * 0.2),
			emblema + Vector2(-ancho * 0.08, -alto * 0.2),
			dorado
		)
	else:
		_sopa_linea(emblema + Vector2(-ancho * 0.14, 0), emblema + Vector2(ancho * 0.14, 0), dorado, maxf(1.0, lx * 0.025))
		_sopa_linea(emblema + Vector2(0, -alto * 0.2), emblema + Vector2(0, alto * 0.2), dorado, maxf(1.0, lx * 0.025))


## Maceta con flores al pie del muro: adorno pequeño de fachada.
func _detalle_maceta_muro(
		a_pie: Vector2, b_pie: Vector2, u: float, alfa: float, lx: float, semilla: int
) -> void:
	var base := a_pie.lerp(b_pie, u)
	var ancho := lx * 0.16
	var alto := lx * 0.2
	var maceta := PackedVector2Array([
		base + Vector2(-ancho * 0.5, 0),
		base + Vector2(ancho * 0.5, 0),
		base + Vector2(ancho * 0.36, -alto),
		base + Vector2(-ancho * 0.36, -alto),
	])
	_sopa_poligono(maceta, Color(0.64, 0.35, 0.2, alfa))
	_sopa_linea(
		base + Vector2(-ancho * 0.46, -alto * 0.85),
		base + Vector2(ancho * 0.46, -alto * 0.85),
		Color(0.74, 0.44, 0.26, alfa), maxf(1.0, lx * 0.015)
	)
	var cima := base - Vector2(0, alto)
	for k in 3:
		var d := Vector2((float(k) - 1.0) * ancho * 0.3, -float(k % 2) * lx * 0.05)
		_sopa_linea(
			cima, cima + d + Vector2(0, -lx * 0.08),
			Color(0.3, 0.5, 0.25, alfa), maxf(1.0, lx * 0.012)
		)
		var flor := _color_flor(semilla + k * 7)
		flor.a = alfa
		_sopa_quad(
			cima + d + Vector2(-lx * 0.025, -lx * 0.1),
			cima + d + Vector2(lx * 0.025, -lx * 0.1),
			cima + d + Vector2(lx * 0.025, -lx * 0.15),
			cima + d + Vector2(-lx * 0.025, -lx * 0.15),
			flor
		)


## Chimenea de ladrillo sobre la celda elegida: prisma con dos caras y tapa.
func _dibujar_chimenea(
		ed: Dictionary, c: Vector2i, alfa: float, lx: float, ly: float, origen: Vector2
) -> void:
	var centro := _centro_celda(c, lx, ly, origen)
	var alto_roof := _altura_tejado(ed, float(c.x) + 0.5, float(c.y) + 0.5, lx)
	var base := centro - Vector2(0, alto_roof)
	var ancho := lx * 0.26
	var alto := lx * 0.85
	var color := Color(0.55, 0.32, 0.26, alfa)
	var color_oscuro := Color(0.4, 0.22, 0.18, alfa)
	var color_tapa := Color(0.28, 0.24, 0.22, alfa)
	# Cara derecha del prisma.
	_sopa_quad(
		base + Vector2(ancho * 0.5, 0),
		base + Vector2(0, ancho * 0.25),
		base + Vector2(0, ancho * 0.25 - alto),
		base + Vector2(ancho * 0.5, -alto),
		color
	)
	# Cara izquierda.
	_sopa_quad(
		base + Vector2(0, ancho * 0.25),
		base + Vector2(-ancho * 0.5, 0),
		base + Vector2(-ancho * 0.5, -alto),
		base + Vector2(0, ancho * 0.25 - alto),
		color_oscuro
	)
	# Tapa romboidal.
	_sopa_quad(
		base + Vector2(0, -ancho * 0.25 - alto),
		base + Vector2(ancho * 0.5, -alto),
		base + Vector2(0, ancho * 0.25 - alto),
		base + Vector2(-ancho * 0.5, -alto),
		color_tapa
	)
	# Boca oscura y remate claro de la cornisa: la chimenea se lee mejor.
	_sopa_quad(
		base + Vector2(0, -ancho * 0.16 - alto),
		base + Vector2(ancho * 0.32, -alto),
		base + Vector2(0, ancho * 0.16 - alto),
		base + Vector2(-ancho * 0.32, -alto),
		Color(0.12, 0.1, 0.1, alfa)
	)
	_sopa_linea(
		base + Vector2(-ancho * 0.5, -alto * 0.86), base + Vector2(0, ancho * 0.25 - alto * 0.86),
		Color(0.7, 0.47, 0.38, alfa), maxf(1.0, lx * 0.018)
	)
	# Hiladas de ladrillo en las dos caras.
	for t in [0.3, 0.6]:
		_sopa_linea(
			base + Vector2(ancho * 0.5, -alto * t),
			base + Vector2(0, ancho * 0.25 - alto * t),
			color_oscuro.darkened(0.2), maxf(1.0, lx * 0.012)
		)
		_sopa_linea(
			base + Vector2(0, ancho * 0.25 - alto * t),
			base + Vector2(-ancho * 0.5, -alto * t),
			color_oscuro.darkened(0.2), maxf(1.0, lx * 0.012)
		)


## Alfa del edificio: si el jugador queda dentro de la caja proyectada del
## tejado/fachada y el edificio se dibuja después que él (lo tapa), baja a 0.35
## para no perderlo de vista. La transición es suave para que no parpadee.
func _alfa_edificio(ed: Dictionary, lx: float, ly: float, origen: Vector2) -> float:
	var objetivo := 1.0
	var pj := _centro_jugador() + Vector2(0.5, 0.5)
	var maximo: Vector2i = ed["max"]
	if pj.x + pj.y < float(maximo.x + maximo.y + 1):
		if _caja_edificio(ed, lx, ly, origen).has_point(_proyectar(pj.x, pj.y, lx, ly, origen)):
			objetivo = 0.35
	var actual := lerpf(float(ed["alfa"]), objetivo, 0.22)
	ed["alfa"] = actual
	return actual


## Caja en pantalla que ocupa el edificio: huella a ras de suelo más la altura
## del tejado hacia arriba. Los extremos de la huella están precalculados, así
## que cuesta O(1) por edificio y frame.
func _caja_edificio(ed: Dictionary, lx: float, ly: float, origen: Vector2) -> Rect2:
	var alto := (float(ed["muro"]) + float(ed["tejado"])) * lx
	var hx := lx * 0.5
	var hy := ly * 0.5
	var minimo := Vector2(
		origen.x + (float(ed["min_sx"]) - 1.0) * hx,
		origen.y + float(ed["min_sy"]) * hy - alto
	)
	var maximo := Vector2(
		origen.x + (float(ed["max_sx"]) + 1.0) * hx,
		origen.y + (float(ed["max_sy"]) + 2.0) * hy
	)
	return Rect2(minimo, maximo - minimo)


# =====================================================================
# Estatuas-fuente monumentales (celdas "Estatua")
# =====================================================================

## Altura de la estatua en múltiplos de la altura del personaje (~4,5): se
## convierte a lx con ESCALA_JUGADOR para que acompañe al resto del arte.
const ESTATUA_ALTURA_PERSONAJES := 4.5


## Agrupa las celdas "Estatua" contiguas (4 direcciones) y precalcula lo
## estático de cada fuente: huella, centro, semilla y banda de profundidad.
## Se ejecuta una sola vez (el mapa no cambia).
func _asegurar_estatuas() -> void:
	if _estatuas_listas:
		return
	_estatuas_listas = true
	var visitadas := {}
	for y in Mapas.ALTO:
		for x in Mapas.ANCHO:
			var inicio := Vector2i(x, y)
			if visitadas.has(inicio) or str(Mapas.tipo_en(inicio)["nombre"]) != "Estatua":
				continue
			var grupo: Array = []
			var cola: Array = [inicio]
			visitadas[inicio] = true
			while not cola.is_empty():
				var c: Vector2i = cola.pop_front()
				grupo.append(c)
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n: Vector2i = c + d
					if visitadas.has(n) or not _en_tablero(n):
						continue
					if str(Mapas.tipo_en(n)["nombre"]) != "Estatua":
						continue
					visitadas[n] = true
					cola.append(n)
			if grupo.is_empty():
				continue
			var minimo: Vector2i = grupo[0]
			var maximo: Vector2i = grupo[0]
			var frontal: Vector2i = grupo[0]
			var medio := Vector2.ZERO
			for c in grupo:
				minimo.x = mini(minimo.x, c.x)
				minimo.y = mini(minimo.y, c.y)
				maximo.x = maxi(maximo.x, c.x)
				maximo.y = maxi(maximo.y, c.y)
				if c.x + c.y > frontal.x + frontal.y:
					frontal = c
				medio += Vector2(c) + Vector2(0.5, 0.5)
			medio /= float(grupo.size())
			var prof := maximo.x + maximo.y
			_estatuas.append({
				"celdas": grupo,
				"min": minimo,
				"max": maximo,
				"centro": medio,
				"frontal": frontal,
				"ancho": float(maximo.x - minimo.x + 1),
				"fondo": float(maximo.y - minimo.y + 1),
				"semilla": _hash_celda(minimo),
				"prof": prof,
				"alfa": 1.0,
			})
			var indice_est := _estatuas.size() - 1
			for c in grupo:
				_estatua_de[c] = indice_est
			if not _estatuas_por_banda.has(prof):
				_estatuas_por_banda[prof] = []
			(_estatuas_por_banda[prof] as Array).append({
				"tipo": "estatua", "indice": indice_est,
				"celda": frontal, "_d": float(prof) + 1.0,
			})


## Inserta las estatuas visibles en sus cubos de profundidad. Devuelve cuántas.
func _agregar_estatuas(
		cubos: Array, b0: int, b1: int, lx: float, ly: float, origen: Vector2
) -> int:
	var puestas := 0
	for b in range(b0, b1 + 1):
		var lista = _estatuas_por_banda.get(b)
		if lista == null:
			continue
		for datos in lista:
			var est: Dictionary = _estatuas[int(datos["indice"])]
			var centro := _proyectar(float(est["centro"].x), float(est["centro"].y), lx, ly, origen)
			# La estatua es alta: basta con que asome su base o su cima.
			if (
				not _visible(centro, lx * 1.5)
				and not _visible(centro - Vector2(0, lx * 4.0), lx * 2.0)
			):
				continue
			_agregar_datos(cubos, datos)
			puestas += 1
	return puestas


## Alfa de la estatua: si tapa al jugador (que queda detrás de su banda), baja
## para no perderlo de vista; la transición es suave para que no parpadee.
func _alfa_estatua(est: Dictionary, lx: float, ly: float, origen: Vector2) -> float:
	var objetivo := 1.0
	var pj := _centro_jugador() + Vector2(0.5, 0.5)
	if pj.x + pj.y < float(est["prof"]):
		var centro := _proyectar(float(est["centro"].x), float(est["centro"].y), lx, ly, origen)
		var alto := ESTATUA_ALTURA_PERSONAJES * ESCALA_JUGADOR * lx
		var caja := Rect2(centro - Vector2(lx, alto), Vector2(lx * 2.0, alto + ly))
		if caja.has_point(_proyectar(pj.x, pj.y, lx, ly, origen)):
			objetivo = 0.35
	var actual := lerpf(float(est["alfa"]), objetivo, 0.22)
	est["alfa"] = actual
	return actual


## Fuente-estatua monumental: pileta ancha de piedra con agua animada, pedestal
## en dos cuerpos y figura central de guardián con ánfora y surtidores. Se dibuja
## en pie sobre el centro de su huella (2x2 celdas en la plaza) y se anima con
## _tiempo. El conjunto mide ~4,5 veces la altura del personaje.
func _dibujar_estatua(indice: int, lx: float, ly: float, origen: Vector2) -> void:
	if indice < 0 or indice >= _estatuas.size():
		return
	var est: Dictionary = _estatuas[indice]
	var alfa := _alfa_estatua(est, lx, ly, origen)
	if alfa <= 0.02:
		return
	var p := _proyectar(float(est["centro"].x), float(est["centro"].y), lx, ly, origen)
	var h := lx
	# La pileta ocupa casi la huella: 2x2 celdas → ~1,9 lx de ancho.
	var celdas := (float(est["ancho"]) + float(est["fondo"])) * 0.5
	var rx := h * (0.4 + 0.27 * celdas)
	var ry := rx * 0.34
	var piedra := Color(0.71, 0.69, 0.63, alfa)
	var piedra_luz := Color(0.9, 0.88, 0.8, alfa)
	var piedra_sombra := Color(0.44, 0.43, 0.4, alfa)
	var agua := Color(0.21, 0.52, 0.6, alfa)
	var agua_clara := Color(0.68, 0.93, 0.98, alfa)
	var fase := float(int(est["semilla"]) % 53) * 0.11
	# 1) Sombra de contacto bajo la pileta.
	_elipse(p + Vector2(0, ry * 0.7), rx * 1.06, 0.2, Color(0, 0, 0, 0.2 * alfa))
	# 2) Pileta: brocal, lámina de agua y ondas concéntricas.
	_elipse(p, rx, ry / rx, piedra_sombra)
	_elipse(p + Vector2(0, -ry * 0.12), rx * 0.88, ry * 0.8 / (rx * 0.88), agua)
	for k in 4:
		var t := fmod(_tiempo * 0.3 + float(k) / 4.0 + fase, 1.0)
		var onda := rx * (0.12 + 0.72 * t)
		_arco_elipse(
			p + Vector2(0, -ry * 0.08), onda, onda * ry / rx, 0.0, TAU,
			Color(agua_clara.r, agua_clara.g, agua_clara.b, (1.0 - t) * 0.55 * alfa),
			maxf(1.0, h * 0.012), 20
		)
	# 3) Pedestal en dos cuerpos con cornisa.
	var pie := p + Vector2(0, -ry * 0.1)
	_prisma_iso(pie, h * 0.8, h * 0.5, piedra, piedra_sombra, piedra_luz)
	_prisma_iso(
		pie - Vector2(0, h * 0.5), h * 0.56, h * 0.4,
		piedra_luz, piedra, piedra_luz.lightened(0.06)
	)
	_prisma_iso(
		pie - Vector2(0, h * 0.9), h * 0.66, h * 0.12,
		piedra_luz.lightened(0.05), piedra, piedra_luz
	)
	# 4) Brocal frontal de la pileta, por delante del pedestal.
	_arco_elipse(
		p + Vector2(0, ry * 0.02), rx, ry, 0.0, PI, piedra_luz, maxf(2.0, h * 0.055), 20
	)
	_arco_elipse(
		p + Vector2(0, -ry * 0.02), rx * 0.9, ry * 0.9, 0.0, PI, piedra_sombra,
		maxf(1.0, h * 0.018), 20
	)
	# 5) Figura central sobre el pedestal.
	var pf := pie - Vector2(0, h * 1.02)
	var boca := _figura_estatua(pf, h, piedra, piedra_luz, piedra_sombra, alfa)
	# 6) Surtidores animados: del ánfora a la pileta y dos chorros del brocal.
	_chorro_agua(boca, p + Vector2(rx * 0.62, -ry * 0.05), h * 1.15, fase, alfa, lx)
	_chorro_agua(boca, p + Vector2(-rx * 0.5, -ry * 0.02), h * 0.55, fase + 0.37, alfa, lx)
	_chorro_agua(
		p + Vector2(rx * 0.78, -ry * 0.12), p + Vector2(rx * 0.5, -ry * 0.02),
		h * 0.55, fase + 0.71, alfa, lx
	)
	_chorro_agua(
		p + Vector2(-rx * 0.78, -ry * 0.12), p + Vector2(-rx * 0.5, -ry * 0.02),
		h * 0.45, fase + 0.19, alfa, lx
	)


## Figura de piedra de la fuente: guardián de las aguas con túnica de pliegues,
## torso, corona de olas, brazos y ánfora. `pf` es el apoyo (pies) y h = lx la
## unidad. Devuelve la boca del ánfora, de donde sale el agua.
func _figura_estatua(
		pf: Vector2, h: float, piedra: Color, luz: Color, sombra: Color, alfa: float
) -> Vector2:
	# Túnica acampanada, mitad iluminada y franja en sombra del costado.
	draw_colored_polygon(PackedVector2Array([
		pf + Vector2(-0.42, 0) * h,
		pf + Vector2(0.42, 0) * h,
		pf + Vector2(0.3, -1.6) * h,
		pf + Vector2(0.34, -2.6) * h,
		pf + Vector2(0.18, -3.0) * h,
		pf + Vector2(-0.18, -3.0) * h,
		pf + Vector2(-0.34, -2.6) * h,
		pf + Vector2(-0.3, -1.6) * h,
	]), piedra)
	draw_colored_polygon(PackedVector2Array([
		pf + Vector2(0.03, 0) * h,
		pf + Vector2(0.42, 0) * h,
		pf + Vector2(0.3, -1.6) * h,
		pf + Vector2(0.34, -2.6) * h,
		pf + Vector2(0.18, -3.0) * h,
		pf + Vector2(0.03, -3.0) * h,
	]), luz)
	# Costado en sombra: un trazo grueso evita el polígono fino degenerado.
	draw_line(
		pf + Vector2(-0.36, -0.05) * h, pf + Vector2(-0.21, -2.95) * h,
		sombra, maxf(1.5, h * 0.075)
	)
	# Pliegues de la túnica.
	for k in 4:
		var x := -0.24 + 0.16 * float(k)
		draw_line(
			pf + Vector2(x, -0.3) * h, pf + Vector2(x * 1.3, -2.7) * h,
			sombra, maxf(1.0, h * 0.012)
		)
	# Torso con hombros y pecho iluminado.
	draw_colored_polygon(PackedVector2Array([
		pf + Vector2(-0.3, -2.85) * h,
		pf + Vector2(0.3, -2.85) * h,
		pf + Vector2(0.38, -3.7) * h,
		pf + Vector2(0.14, -4.15) * h,
		pf + Vector2(-0.14, -4.15) * h,
		pf + Vector2(-0.38, -3.7) * h,
	]), piedra)
	draw_colored_polygon(PackedVector2Array([
		pf + Vector2(0.03, -2.85) * h,
		pf + Vector2(0.3, -2.85) * h,
		pf + Vector2(0.38, -3.7) * h,
		pf + Vector2(0.14, -4.15) * h,
		pf + Vector2(0.03, -4.15) * h,
	]), luz)
	# Brazos: derecho en alto con el ánfora, izquierdo sujetando el báculo.
	draw_line(pf + Vector2(0.32, -3.85) * h, pf + Vector2(0.5, -4.25) * h, luz, maxf(2.0, h * 0.09))
	draw_line(pf + Vector2(0.5, -4.25) * h, pf + Vector2(0.42, -4.55) * h, piedra, maxf(2.0, h * 0.08))
	draw_line(pf + Vector2(-0.32, -3.85) * h, pf + Vector2(-0.5, -3.45) * h, sombra, maxf(2.0, h * 0.08))
	# Báculo rematado en una ola de tres puntas: alarga la silueta.
	var asta_x := -0.54
	draw_line(
		pf + Vector2(asta_x, -2.15) * h, pf + Vector2(asta_x, -4.45) * h,
		sombra, maxf(2.0, h * 0.045)
	)
	for k in 3:
		draw_line(
			pf + Vector2(asta_x, -4.4) * h,
			pf + Vector2(asta_x + (float(k) - 1.0) * 0.1, -4.68 + absf(float(k) - 1.0) * 0.12) * h,
			luz, maxf(1.5, h * 0.04)
		)
	# Cabeza: melena en sombra, rostro iluminado y corona de olas.
	draw_circle(pf + Vector2(-0.06, -4.5) * h, h * 0.28, sombra)
	draw_circle(pf + Vector2(0.04, -4.46) * h, h * 0.2, luz)
	draw_line(pf + Vector2(-0.14, -4.64) * h, pf + Vector2(0.22, -4.58) * h, piedra, maxf(1.0, h * 0.02))
	for k in 3:
		var bx := -0.16 + 0.15 * float(k)
		draw_colored_polygon(PackedVector2Array([
			pf + Vector2(bx, -4.68) * h,
			pf + Vector2(bx + 0.065, -4.92) * h,
			pf + Vector2(bx + 0.13, -4.68) * h,
		]), luz)
	# Ánfora inclinada sobre el hombro derecho, separada de la cabeza.
	var anfora := pf + Vector2(0.42, -4.62) * h
	draw_circle(anfora, h * 0.17, luz)
	draw_circle(anfora + Vector2(-h * 0.04, h * 0.03), h * 0.14, piedra)
	draw_line(
		anfora + Vector2(h * 0.06, -h * 0.1), anfora + Vector2(h * 0.22, -h * 0.26),
		luz, maxf(2.0, h * 0.06)
	)
	# Broche dorado en el pecho.
	draw_circle(pf + Vector2(0.03, -3.45) * h, maxf(1.5, h * 0.045), Color(0.92, 0.8, 0.42, alfa))
	return anfora + Vector2(0.22, -0.26) * h


## Chorro de agua parabólico con gotas animadas y salpicadura. `fase` desfasa
## cada chorro para que no laten al unísono y `alto` controla su arco.
func _chorro_agua(
		desde: Vector2, hasta: Vector2, alto: float, fase: float, alfa: float, lx: float
) -> void:
	var n := 10
	var puntos := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / float(n)
		puntos.append(desde.lerp(hasta, t) + Vector2(0, -sin(PI * t) * alto))
	draw_polyline(puntos, Color(0.74, 0.95, 1.0, alfa * 0.8), maxf(1.0, lx * 0.022))
	# Gotas que recorren el chorro.
	for k in 3:
		var t := fmod(_tiempo * 0.8 + fase + float(k) / 3.0, 1.0)
		var q := desde.lerp(hasta, t) + Vector2(0, -sin(PI * t) * alto)
		draw_circle(q, maxf(1.0, lx * 0.024), Color(0.88, 0.98, 1.0, alfa * (0.95 - 0.45 * t)))
	# Salpicadura: dos anillos que crecen y se apagan.
	for k in 2:
		var t := fmod(_tiempo * 0.9 + fase + float(k) * 0.5, 1.0)
		_arco_elipse(
			hasta, lx * (0.05 + 0.18 * t), lx * (0.018 + 0.065 * t), 0.0, TAU,
			Color(0.8, 0.96, 1.0, (1.0 - t) * 0.55 * alfa), maxf(1.0, lx * 0.014), 12
		)


## Prisma isométrico simple (dos caras visibles y tapa) apoyado en `base`.
func _prisma_iso(
		base: Vector2, ancho: float, alto: float, frente: Color, lado: Color, tapa: Color
) -> void:
	var hx := ancho * 0.5
	var hy := hx * RELACION_ISO
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, hy), base + Vector2(hx, 0),
		base + Vector2(hx, -alto), base + Vector2(0, hy - alto),
	]), frente)
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-hx, 0), base + Vector2(0, hy),
		base + Vector2(0, hy - alto), base + Vector2(-hx, -alto),
	]), lado)
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -hy - alto), base + Vector2(hx, -alto),
		base + Vector2(0, hy - alto), base + Vector2(-hx, -alto),
	]), tapa)


## Arco de elipse (0..TAU para el anillo entero) como polilínea.
func _arco_elipse(
		centro: Vector2, rx: float, ry: float, desde: float, hasta: float,
		color: Color, ancho: float, pasos := 16
) -> void:
	var puntos := PackedVector2Array()
	for i in pasos + 1:
		var a := lerpf(desde, hasta, float(i) / float(pasos))
		puntos.append(centro + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(puntos, color, ancho)


# =====================================================================
# Props decorativos: antorchas, faroles, estandartes, puestos, bancos,
# barriles, cajones, vallas, macetas y estatuas junto a edificios y plazas
# (nunca bloquean el paso)
# =====================================================================

# Tope por tipo: acota el coste de dibujo al explorar el mapa entero.
const PROP_CAP := {
	"antorcha": 22, "farol": 16, "estandarte": 16, "puesto": 12,
	"banco": 14, "barril": 18, "cajon": 16,
	"maceta": 20, "valla": 14, "estatua": 4,
}
# Presupuesto por sector de CHUNK x CHUNK celdas: como mucho 4 props en total
# (2 junto a edificios y 2 más en el pavimento) para que la densidad no crezca
# con el mapa y el coste por frame quede acotado al explorar.
const PROPS_POR_SECTOR := 4
const PROPS_EDIFICIO_POR_SECTOR := 2
# Una celda de pavimento de cada PROP_CADA puede llevar prop (hash estable).
const PROP_CADA := 5


## Calcula una sola vez los props estáticos: junto a cada edificio (antorcha o
## farol pegado a la puerta y adorno variado en las calles adyacentes) y en las
## plazas de pavimento (estandartes, puestos, bancos...). Se indexan por banda
## diagonal como los obstáculos, así que cada uno tiene su propia profundidad.
## Solo se usan celdas transitables: ni agua, ni casas, ni árboles, ni setos ni
## rocas. Son decorativos: nunca bloquean el paso.
func _asegurar_props() -> void:
	if _props_listos:
		return
	_props_listos = true
	_asegurar_edificios()
	_asegurar_estatuas()
	var ocupados := {}
	var cuenta := {}
	# Props por sector de streaming: la densidad no crece con el mapa.
	var por_sector := {}
	# 1) Alrededor de cada edificio: vecinos libres y transitables del solar.
	for i in _edificios.size():
		var ed: Dictionary = _edificios[i]
		var puerta: Vector2i = ed["puerta"]
		var candidatos: Array = []
		for c in ed["celdas"]:
			for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var n: Vector2i = c + d
				if ocupados.has(n) or not _en_tablero(n):
					continue
				if Mapas.bloquea(n) or _edificio_de.has(n):
					continue
				candidatos.append(n)
		candidatos.sort_custom(_orden_hash)
		var maximo := 2 + int(_hash_celda(ed["min"]) % 2)
		var puestos := 0
		for n in candidatos:
			if puestos >= maximo:
				break
			if ocupados.has(n):
				continue  # un vecino compartido por dos celdas del solar aparece dos veces
			if int(por_sector.get(_sector_de(n), 0)) >= PROPS_EDIFICIO_POR_SECTOR:
				continue
			var h := _hash_celda(n)
			var tipo := ""
			if absi(n.x - puerta.x) + absi(n.y - puerta.y) <= 1:
				match h % 4:
					0:
						tipo = "antorcha"
					1:
						tipo = "maceta"
					2:
						tipo = "farol"
					_:
						tipo = "estandarte"
			else:
				match h % 14:
					0, 1:
						tipo = "barril"
					2, 3:
						tipo = "cajon"
					4, 5:
						tipo = "maceta"
					6, 7:
						tipo = "valla"
					8:
						tipo = "banco"
					9:
						tipo = "antorcha"
					10:
						tipo = "farol"
					11:
						tipo = "estandarte"
					12:
						tipo = "puesto"
					_:
						tipo = ""
			if tipo == "" or not _hay_hueco_prop(tipo, cuenta):
				continue
			_pintar_prop(n, tipo, h, ocupados, cuenta, por_sector)
			puestos += 1
	# 1b) Alrededor de cada estatua-fuente: antorchas y estandartes en el borde
	# de su plaza para que el hito se lea desde lejos. Solo celdas libres y
	# transitables, y sin apurar los topes globales.
	for est in _estatuas:
		var alrededor: Array = []
		for c in est["celdas"]:
			for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var n: Vector2i = c + d
				if ocupados.has(n) or not _en_tablero(n):
					continue
				if Mapas.bloquea(n) or _edificio_de.has(n) or _estatua_de.has(n):
					continue
				alrededor.append(n)
		alrededor.sort_custom(_orden_hash)
		var colocados := 0
		for n in alrededor:
			if colocados >= 4:
				break
			if ocupados.has(n):
				continue
			var h := _hash_celda(n)
			var tipo := "antorcha" if colocados % 2 == 0 else "estandarte"
			if not _hay_hueco_prop(tipo, cuenta):
				tipo = "farol" if tipo == "antorcha" else "maceta"
			if not _hay_hueco_prop(tipo, cuenta):
				continue
			_pintar_prop(n, tipo, h, ocupados, cuenta, por_sector)
			colocados += 1
	# 2) Plazas y calles de pavimento: una celda de cada PROP_CADA, con topes.
	for y in Mapas.ALTO:
		for x in Mapas.ANCHO:
			var c := Vector2i(x, y)
			if ocupados.has(c) or _edificio_de.has(c) or _estatua_de.has(c):
				continue
			if (c - Mapas.JUGADOR_INICIO).length_squared() < 9:
				continue  # deja despejada la plaza donde aparece el jugador
			if str(Mapas.tipo_en(c)["nombre"]) != "Pavimento":
				continue
			var h := _hash_celda(c)
			if h % PROP_CADA != 0:
				continue
			if int(por_sector.get(_sector_de(c), 0)) >= PROPS_POR_SECTOR:
				continue
			var tipo := ""
			match (h >> 5) % 24:
				0, 1, 2:
					tipo = "antorcha"
				3, 4, 5:
					tipo = "estandarte"
				6, 7:
					tipo = "maceta"
				8, 9, 10:
					tipo = "barril"
				11, 12:
					tipo = "cajon"
				13:
					tipo = "valla"
				14, 15:
					tipo = "banco"
				16, 17:
					tipo = "puesto"
				18:
					tipo = "farol"
				19:
					tipo = "estatua"
				_:
					tipo = ""
			if tipo == "" or not _hay_hueco_prop(tipo, cuenta):
				continue
			_pintar_prop(c, tipo, h, ocupados, cuenta, por_sector)
	# 3) Índice por banda diagonal (x + y), como los obstáculos.
	for c in ocupados:
		var datos: Dictionary = ocupados[c]
		var b: int = c.x + c.y
		if not _props_por_banda.has(b):
			_props_por_banda[b] = []
		(_props_por_banda[b] as Array).append(datos)


## ¿Queda hueco global para un prop de este tipo? (tope por tipo)
func _hay_hueco_prop(tipo: String, cuenta: Dictionary) -> bool:
	return int(cuenta.get(tipo, 0)) < int(PROP_CAP.get(tipo, 0))


## Sector de streaming (CHUNK x CHUNK celdas) que contiene una celda.
func _sector_de(c: Vector2i) -> Vector2i:
	return Vector2i(
		floori(float(c.x) / float(CHUNK)), floori(float(c.y) / float(CHUNK))
	)


## ¿Se está dibujando el sector de esta celda? Los props desaparecen con el
## mismo culling por sectores que el suelo cacheado. Si todavía no hay sectores
## calculados (primer frame), no se recorta: la vista ya limita el dibujo.
func _sector_visible(c: Vector2i) -> bool:
	if _chunks_visibles.is_empty():
		return true
	return _chunks_visibles.has(_sector_de(c))


## Anota un prop en su celda, cuenta su tipo y su sector.
func _pintar_prop(
		c: Vector2i, tipo: String, h: int, ocupados: Dictionary,
		cuenta: Dictionary, por_sector: Dictionary
) -> void:
	ocupados[c] = {
		"tipo": "prop", "prop": tipo, "celda": c, "semilla": h,
		"_d": float(c.x + c.y) + 1.0,
	}
	cuenta[tipo] = int(cuenta.get(tipo, 0)) + 1
	var s := _sector_de(c)
	por_sector[s] = int(por_sector.get(s, 0)) + 1


## Comparador de celdas por hash (orden estable del reparto de props).
func _orden_hash(a: Vector2i, b: Vector2i) -> bool:
	return _hash_celda(a) < _hash_celda(b)


## Dibuja un prop vectorial sobre su celda, con sombra de contacto común.
func _dibujar_prop(
		tipo: String, c: Vector2i, semilla: int, lx: float, ly: float, origen: Vector2
) -> void:
	var centro := _centro_celda(c, lx, ly, origen)
	var base := centro + Vector2(0, ly * 0.16)
	match tipo:
		"farol":
			_dibujar_sombra(base, lx, 0.12)
			var poste := Color(0.22, 0.2, 0.24)
			var alto := lx * 1.0
			draw_line(base, base - Vector2(0, alto), poste, maxf(1.5, lx * 0.045))
			var brazo := base - Vector2(0, alto)
			draw_line(brazo, brazo + Vector2(lx * 0.12, -lx * 0.05), poste, maxf(1.0, lx * 0.035))
			var luz := brazo + Vector2(lx * 0.12, -lx * 0.14)
			draw_circle(luz, lx * 0.2, Color(1.0, 0.86, 0.42, 0.13))
			var caja := Rect2(luz - Vector2(lx * 0.07, lx * 0.11), Vector2(lx * 0.14, lx * 0.22))
			draw_rect(caja, Color(0.17, 0.15, 0.13))
			draw_rect(caja.grow(-maxf(1.0, lx * 0.025)), Color(1.0, 0.9, 0.55, 0.95))
			draw_line(caja.position, Vector2(caja.end.x, caja.position.y), poste, maxf(1.0, lx * 0.03))
		"antorcha":
			_dibujar_sombra(base, lx, 0.12)
			var hierro := Color(0.28, 0.25, 0.23)
			var alto_antorcha := lx * 1.15
			draw_line(
				base, base - Vector2(0, alto_antorcha), Color(0.24, 0.2, 0.17),
				maxf(2.0, lx * 0.05)
			)
			var cima := base - Vector2(0, alto_antorcha)
			# Abrazadera y cuenco de hierro donde prende la llama.
			draw_line(
				cima + Vector2(-lx * 0.06, lx * 0.1), cima + Vector2(lx * 0.06, lx * 0.1),
				hierro, maxf(1.0, lx * 0.03)
			)
			draw_colored_polygon(PackedVector2Array([
				cima + Vector2(-lx * 0.1, lx * 0.02),
				cima + Vector2(lx * 0.1, lx * 0.02),
				cima + Vector2(lx * 0.05, lx * 0.12),
				cima + Vector2(-lx * 0.05, lx * 0.12),
			]), hierro)
			_dibujar_llama(cima + Vector2(0, lx * 0.02), lx * 0.3, semilla)
		"estandarte":
			_dibujar_sombra(base, lx, 0.14)
			var asta := Color(0.34, 0.24, 0.15)
			var alto_asta := lx * 1.5
			draw_line(base, base - Vector2(0, alto_asta), asta, maxf(2.0, lx * 0.045))
			draw_circle(
				base - Vector2(0, alto_asta), maxf(1.5, lx * 0.06), Color(0.82, 0.66, 0.32)
			)
			var tela := (
				Color(0.3, 0.44, 0.72) if semilla % 2 == 0 else Color(0.72, 0.3, 0.28)
			)
			var vaiven := sin(_tiempo * 2.1 + float(semilla % 43)) * lx * 0.035
			var y_tela := base - Vector2(0, alto_asta - lx * 0.08)
			var tela_poli := PackedVector2Array([
				y_tela + Vector2(lx * 0.02, 0),
				y_tela + Vector2(lx * 0.42, lx * 0.08),
				y_tela + Vector2(lx * 0.4 + vaiven, lx * 0.62),
				y_tela + Vector2(lx * 0.16 + vaiven * 0.7, lx * 0.5),
				y_tela + Vector2(lx * 0.02, lx * 0.64),
			])
			draw_colored_polygon(tela_poli, tela)
			draw_polyline(_cerrar(tela_poli), tela.darkened(0.35), maxf(1.0, lx * 0.02))
			# Emblema: rombo dorado con centro oscuro.
			var emblema := y_tela + Vector2(lx * 0.2, lx * 0.3)
			draw_colored_polygon(PackedVector2Array([
				emblema + Vector2(0, -lx * 0.08), emblema + Vector2(lx * 0.07, 0),
				emblema + Vector2(0, lx * 0.08), emblema + Vector2(-lx * 0.07, 0),
			]), Color(0.88, 0.78, 0.42))
			draw_circle(emblema, maxf(1.0, lx * 0.03), tela.darkened(0.3))
		"puesto":
			_dibujar_sombra(base, lx, 0.3)
			var ancho_p := lx * 0.62
			var madera_p := Color(0.5, 0.34, 0.19)
			var madera_osc := madera_p.darkened(0.25)
			var alto_postes := lx * 1.0
			# Postes traseros y mostrador.
			draw_line(
				base + Vector2(-ancho_p * 0.5, 0), base + Vector2(-ancho_p * 0.5, -alto_postes),
				madera_osc, maxf(1.5, lx * 0.035)
			)
			draw_line(
				base + Vector2(ancho_p * 0.5, 0), base + Vector2(ancho_p * 0.5, -alto_postes),
				madera_osc, maxf(1.5, lx * 0.035)
			)
			var mostrador := Rect2(
				base + Vector2(-ancho_p * 0.55, -lx * 0.42), Vector2(ancho_p * 1.1, lx * 0.12)
			)
			draw_rect(mostrador, madera_p)
			draw_rect(
				Rect2(mostrador.position, Vector2(mostrador.size.x, maxf(1.0, lx * 0.035))),
				madera_p.lightened(0.18)
			)
			# Mercancía sobre el mostrador (paleta de flores del proyecto).
			for k in 3:
				draw_circle(
					base + Vector2((float(k) - 1.0) * ancho_p * 0.3, -lx * 0.47),
					maxf(1.0, lx * 0.07), _color_flor(semilla + k * 7)
				)
			# Toldo a rayas rojas y crema.
			var t_izq := base + Vector2(-ancho_p * 0.72, -alto_postes)
			var t_der := base + Vector2(ancho_p * 0.72, -alto_postes)
			var t_izq_ab := base + Vector2(-ancho_p * 0.6, -alto_postes + lx * 0.22)
			var t_der_ab := base + Vector2(ancho_p * 0.6, -alto_postes + lx * 0.22)
			var franjas := 4
			for j in franjas:
				var fa := float(j) / float(franjas)
				var fb := float(j + 1) / float(franjas)
				var color_franja := (
					Color(0.78, 0.28, 0.24) if j % 2 == 0 else Color(0.92, 0.86, 0.72)
				)
				draw_colored_polygon(PackedVector2Array([
					t_izq.lerp(t_der, fa), t_izq.lerp(t_der, fb),
					t_izq_ab.lerp(t_der_ab, fb), t_izq_ab.lerp(t_der_ab, fa),
				]), color_franja)
			draw_line(t_izq, t_der, Color(0.35, 0.2, 0.15), maxf(1.0, lx * 0.025))
		"banco":
			_dibujar_sombra(base, lx, 0.2)
			var ancho := lx * 0.44
			var madera := Color(0.52, 0.35, 0.2)
			var oscura := Color(0.34, 0.22, 0.12)
			for dx in [-0.4, 0.4]:
				draw_line(
					base + Vector2(ancho * dx, 0), base + Vector2(ancho * dx, ly * 0.2),
					oscura, maxf(1.5, lx * 0.05)
				)
			draw_line(
				base + Vector2(-ancho * 0.5, -lx * 0.02), base + Vector2(ancho * 0.5, -lx * 0.02),
				madera, maxf(2.0, lx * 0.07)
			)
			draw_line(
				base + Vector2(-ancho * 0.5, -lx * 0.09), base + Vector2(ancho * 0.5, -lx * 0.09),
				madera.lightened(0.12), maxf(1.5, lx * 0.04)
			)
			draw_line(
				base + Vector2(-ancho * 0.45, -lx * 0.34), base + Vector2(ancho * 0.45, -lx * 0.34),
				madera, maxf(1.5, lx * 0.05)
			)
			draw_line(
				base + Vector2(-ancho * 0.45, -lx * 0.22), base + Vector2(ancho * 0.45, -lx * 0.22),
				madera.lightened(0.1), maxf(1.5, lx * 0.04)
			)
			for dx in [-0.4, 0.4]:
				draw_line(
					base + Vector2(ancho * dx, -lx * 0.02), base + Vector2(ancho * dx, -lx * 0.34),
					oscura, maxf(1.0, lx * 0.035)
				)
		"barril":
			_dibujar_sombra(base, lx, 0.16)
			var r := lx * 0.14
			var alto := lx * 0.42
			var cuerpo := Color(0.52, 0.34, 0.18)
			draw_rect(Rect2(base + Vector2(-r, -alto), Vector2(r * 2, alto)), cuerpo)
			_elipse(base - Vector2(0, alto), r, 0.45, cuerpo.lightened(0.18))
			_elipse(base, r, 0.45, cuerpo.darkened(0.25))
			for t in [0.2, 0.55, 0.9]:
				draw_line(
					base + Vector2(-r, -alto * t), base + Vector2(r, -alto * t),
					Color(0.3, 0.3, 0.33), maxf(1.0, lx * 0.025)
				)
			draw_line(
				base + Vector2(-r * 0.35, -alto), base + Vector2(-r * 0.35, 0),
				Color(0.42, 0.26, 0.13, 0.6), maxf(1.0, lx * 0.02)
			)
		"cajon":
			_dibujar_sombra(base, lx, 0.16)
			var lado := lx * 0.32
			var frente := Rect2(base + Vector2(-lado * 0.5, -lado * 0.72), Vector2(lado, lado * 0.72))
			draw_rect(frente, Color(0.63, 0.46, 0.26))
			draw_rect(frente, Color(0.38, 0.26, 0.14), false, maxf(1.0, lx * 0.02))
			draw_colored_polygon(PackedVector2Array([
				frente.position,
				frente.position + Vector2(lado * 0.5, -lado * 0.22),
				Vector2(frente.end.x, frente.position.y),
				frente.position + Vector2(lado * 0.5, lado * 0.22),
			]), Color(0.7, 0.53, 0.31))
			draw_line(frente.position, frente.end, Color(0.45, 0.3, 0.16), maxf(1.0, lx * 0.02))
			draw_line(
				Vector2(frente.end.x, frente.position.y), Vector2(frente.position.x, frente.end.y),
				Color(0.45, 0.3, 0.16), maxf(1.0, lx * 0.02)
			)
		"maceta":
			_dibujar_sombra(base, lx, 0.1)
			var ancho := lx * 0.2
			var alto := lx * 0.24
			var maceta := PackedVector2Array([
				base + Vector2(-ancho * 0.5, 0),
				base + Vector2(ancho * 0.5, 0),
				base + Vector2(ancho * 0.36, -alto),
				base + Vector2(-ancho * 0.36, -alto),
			])
			draw_colored_polygon(maceta, Color(0.66, 0.36, 0.2))
			draw_polyline(_cerrar(maceta), Color(0.45, 0.24, 0.13), maxf(1.0, lx * 0.015))
			draw_line(
				base + Vector2(-ancho * 0.46, -alto * 0.82), base + Vector2(ancho * 0.46, -alto * 0.82),
				Color(0.75, 0.45, 0.26), maxf(1.5, lx * 0.03)
			)
			var cima := base - Vector2(0, alto)
			if _tex_flores:
				var tam := lx * 0.34
				draw_texture_rect(
					_tex_flores, Rect2(cima - Vector2(tam * 0.5, tam * 0.86), Vector2(tam, tam)), false
				)
			else:
				_dibujar_mata(cima, lx * 0.45, _tiempo * 2.0 + float(semilla % 17))
				_dibujar_flor(
					cima - Vector2(lx * 0.05, lx * 0.2), lx * 0.4,
					float(semilla % 31), _color_flor(semilla)
				)
		"valla":
			_dibujar_sombra(base, lx, 0.18)
			var ancho := lx * 0.52
			var alto := lx * 0.5
			var madera := Color(0.55, 0.4, 0.24)
			for i in 3:
				var x := -ancho * 0.5 + ancho * float(i) * 0.5
				draw_line(
					base + Vector2(x, 0), base + Vector2(x, -alto),
					madera.darkened(0.18), maxf(1.5, lx * 0.05)
				)
			for t in [0.32, 0.72]:
				draw_line(
					base + Vector2(-ancho * 0.5, -alto * t), base + Vector2(ancho * 0.5, -alto * t),
					madera, maxf(1.0, lx * 0.035)
				)
		"estatua":
			_dibujar_sombra(base, lx, 0.24)
			var ancho := lx * 0.34
			var alto_ped := lx * 0.55
			var piedra := Color(0.56, 0.55, 0.52)
			var piedra_clara := Color(0.7, 0.69, 0.65)
			draw_rect(Rect2(base + Vector2(-ancho * 0.5, -alto_ped), Vector2(ancho, alto_ped)), piedra)
			draw_colored_polygon(PackedVector2Array([
				base + Vector2(-ancho * 0.5, -alto_ped),
				base + Vector2(0, -alto_ped - ancho * 0.25),
				base + Vector2(ancho * 0.5, -alto_ped),
				base + Vector2(0, -alto_ped + ancho * 0.25),
			]), piedra_clara)
			draw_line(
				base + Vector2(-ancho * 0.5, 0), base + Vector2(ancho * 0.5, 0),
				piedra_clara, maxf(1.5, lx * 0.03)
			)
			var pie := base - Vector2(0, alto_ped)
			draw_colored_polygon(PackedVector2Array([
				pie + Vector2(-ancho * 0.22, 0), pie + Vector2(ancho * 0.22, 0),
				pie + Vector2(ancho * 0.14, -lx * 0.55), pie + Vector2(-ancho * 0.14, -lx * 0.55),
			]), piedra_clara)
			draw_circle(pie + Vector2(0, -lx * 0.66), lx * 0.09, piedra_clara)
			draw_line(
				pie + Vector2(ancho * 0.1, -lx * 0.5), pie + Vector2(ancho * 0.28, -lx * 0.82),
				piedra, maxf(1.0, lx * 0.04)
			)
			draw_line(
				pie + Vector2(-ancho * 0.1, -lx * 0.5), pie + Vector2(-ancho * 0.26, -lx * 0.3),
				piedra, maxf(1.0, lx * 0.04)
			)


## Círculo achatado (elipse) en pantalla: tapas y bases de barriles.
func _elipse(centro: Vector2, radio: float, achatado: float, color: Color) -> void:
	draw_set_transform(centro, 0.0, Vector2(1.0, achatado))
	draw_circle(Vector2.ZERO, radio, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Llama de antorcha: parpadea y se inclina con _tiempo, con halo cálido. La
## fase depende de la semilla de la celda: cada antorcha baila distinto pero de
## forma determinista (no depende de en qué orden se dibuje).
func _dibujar_llama(base: Vector2, tam: float, semilla: int) -> void:
	var fase := _tiempo * 8.5 + float(semilla % 97)
	var vaiven := sin(fase) * tam * 0.18
	var alto := tam * (1.25 + sin(fase * 1.7) * 0.15)
	# Halo en dos círculos translúcidos: la luz no oculta lo que hay detrás.
	draw_circle(base + Vector2(0, -tam * 0.4), tam * 0.95, Color(1.0, 0.72, 0.3, 0.1))
	draw_circle(base + Vector2(0, -tam * 0.45), tam * 0.55, Color(1.0, 0.8, 0.35, 0.16))
	# Llama exterior naranja con la punta mecida.
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-tam * 0.42, 0),
		base + Vector2(-tam * 0.3 + vaiven, -alto * 0.5),
		base + Vector2(vaiven, -alto),
		base + Vector2(tam * 0.34 + vaiven, -alto * 0.46),
		base + Vector2(tam * 0.42, 0),
		base + Vector2(0, tam * 0.16),
	]), Color(1.0, 0.55, 0.16, 0.95))
	# Corazón amarillo.
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-tam * 0.22, 0),
		base + Vector2(vaiven * 0.6, -alto * 0.5),
		base + Vector2(tam * 0.22, 0),
		base + Vector2(0, tam * 0.1),
	]), Color(1.0, 0.86, 0.38, 0.95))


# =====================================================================
# Personajes (siempre en pie, sin cizallar)
# =====================================================================

func _dibujar_jugador(fuente: Font, lx: float, ly: float, origen: Vector2) -> void:
	var pos := _centro_jugador() + Vector2(0.5, 0.5)
	var centro := _proyectar(pos.x, pos.y, lx, ly, origen)
	if not _visible(centro, lx * 2.0):
		return
	# El sprite se apoya en la celda (pies en el centro del rombo) y crece hacia
	# arriba; la sombra va a sus pies, un poco por delante.
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx, 0.22)
	var alto := _tam_sprite(lx, ESCALA_JUGADOR)
	if _tex_jugador:
		var region := Rect2(
			_frame * TAM_JUGADOR, _dir_jugador * TAM_JUGADOR, TAM_JUGADOR, TAM_JUGADOR
		)
		draw_texture_rect_region(_tex_jugador, _rect_en_pie_px(centro, alto), region)
	else:
		draw_circle(centro - Vector2(0, alto * 0.55), lx * 0.3, COLOR_JUGADOR)
		draw_string(
			fuente,
			centro + Vector2(-lx * 0.5, lx * 0.05),
			"TÚ",
			HORIZONTAL_ALIGNMENT_CENTER,
			lx,
			int(lx * 0.24),
			COLOR_TEXTO
		)


func _dibujar_enemigo(
		indice: int, e: Dictionary, fuente: Font, lx: float, ly: float, origen: Vector2
) -> void:
	if int(e["hp"]) <= 0:
		return
	var pos := Vector2(e["pos"])
	if usar_visuales and enemigos_visuales.has(indice):
		pos = enemigos_visuales[indice]
	var centro := _proyectar(pos.x + 0.5, pos.y + 0.5, lx, ly, origen)
	if not _visible(centro, lx * 1.6):
		return
	var tex: Texture2D = null
	if not _tex_enemigos.is_empty():
		tex = _tex_enemigos[indice % _tex_enemigos.size()]
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx, 0.18)
	var alto := _tam_sprite(lx, ESCALA_MONSTRUO)
	if tex:
		var region := Rect2(
			int(_frame_enemigos.get(indice, 1)) * TAM_MONSTRUO,
			int(_dir_enemigos.get(indice, DIR_ABAJO)) * TAM_MONSTRUO,
			TAM_MONSTRUO,
			TAM_MONSTRUO
		)
		draw_texture_rect_region(tex, _rect_en_pie_px(centro, alto), region)
	else:
		draw_circle(centro - Vector2(0, alto * 0.55), lx * 0.28, COLOR_ENEMIGO)
		draw_string(
			fuente,
			centro + Vector2(-lx * 0.5, lx * 0.05),
			"E%d" % (indice + 1),
			HORIZONTAL_ALIGNMENT_CENTER,
			lx,
			int(lx * 0.22),
			COLOR_TEXTO
		)
	# Barra de vida por encima de la cabeza, centrada y legible a cualquier zoom.
	var ratio := clampf(float(e["hp"]) / float(e["hp_max"]), 0.0, 1.0)
	var ancho_barra := lx * 0.8
	var alto_barra := maxf(2.0, lx * 0.09)
	var barra := Rect2(
		centro + Vector2(-ancho_barra * 0.5, -alto - alto_barra - lx * 0.06),
		Vector2(ancho_barra, alto_barra)
	)
	draw_rect(barra, Color(0.23, 0.11, 0.11))
	draw_rect(Rect2(barra.position, Vector2(barra.size.x * ratio, barra.size.y)), Color(0.88, 0.39, 0.39))


## NPC del pueblo: sprite de Pipoya si define "archivo" y la textura carga;
## si no, marcador con el color de su escuela y su inicial (respaldo).
func _dibujar_npc(npc: Dictionary, fuente: Font, lx: float, ly: float, origen: Vector2) -> void:
	var pos := Vector2(npc["pos"]) + Vector2(0.5, 0.5)
	var centro := _proyectar(pos.x, pos.y, lx, ly, origen)
	if not _visible(centro, lx):
		return
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx, 0.15)
	var tex := _textura_npc(str(npc.get("archivo", "")))
	if tex:
		# Misma hoja 3x4 que jugador y monstruos: fila 0 = frente. El ciclo de
		# caminata va por tiempo (los NPC no se mueven) y cada uno lleva un
		# desfase estable según su celda para que no marchen al unísono.
		var celda := Vector2i(npc["pos"])
		var fase := float((celda.x * 7 + celda.y * 13) & 1023)
		var frame := int(_tiempo * VELOCIDAD_ANIM_NPC + fase) % FRAMES
		var region := Rect2(frame * TAM_MONSTRUO, 0, TAM_MONSTRUO, TAM_MONSTRUO)
		draw_texture_rect_region(tex, _rect_en_pie_px(centro, _tam_sprite(lx, ESCALA_NPC)), region)
		return
	var color := Color(str(npc.get("color", "#e6c86e")))
	var r := lx * 0.24
	var arriba := centro - Vector2(0, lx * 0.16)
	draw_circle(arriba, r, color)
	draw_circle(arriba, r, Color(0.1, 0.1, 0.14), false, 2.0)
	draw_string(
		fuente,
		arriba + Vector2(-lx * 0.5, lx * 0.1),
		str(npc.get("nombre", "?")).substr(0, 1),
		HORIZONTAL_ALIGNMENT_CENTER,
		lx,
		int(lx * 0.3),
		Color(0.1, 0.08, 0.04)
	)


## Textura de NPC por ruta, cacheada. Devuelve null si la ruta está vacía o el
## recurso no existe (así el dibujo cae al círculo de color).
func _textura_npc(ruta: String) -> Texture2D:
	if ruta == "":
		return null
	if not _tex_npcs.has(ruta):
		_tex_npcs[ruta] = _cargar(ruta)
	return _tex_npcs[ruta] as Texture2D


# =====================================================================
# Streaming del suelo por sectores (chunks)
# =====================================================================

## Prepara los sectores visibles y el anillo de precarga, libera los que
## quedaron lejos y genera como mucho el presupuesto del frame. Se llama cada
## frame desde _process; las instancias del caché (zoom_forzado > 0) no hacen
## streaming, solo rasterizan su sector.
func _actualizar_chunks() -> void:
	_cache_ms = 0.0
	if zoom_forzado > 0.0:
		return
	# 1) Sectores en proceso: su SubViewport ya se rasterizó tras dos frames.
	for clave in _en_proceso.keys():
		var dato = _chunks.get(clave)
		if dato == null:
			_en_proceso.erase(clave)
			continue
		dato["espera"] = int(dato.get("espera", 0)) + 1
		if int(dato["espera"]) >= 2:
			_rematar_chunk(clave)
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var origen := _origen()
	var visibles := _chunks_de_vista(lx, ly, origen)
	_chunks_visibles = visibles
	_orden_centro = _chunk_camara()
	# 2) Histéresis: se conserva la vista y dos anillos; lo demás se libera.
	var conservar := _expandir_chunks(visibles, CHUNK_MANTENER)
	for clave in _chunks.keys():
		if not conservar.has(clave):
			_liberar_chunk(clave)
	_limitar_chunks(visibles)
	# 3) Cola: primero los visibles (de dentro afuera), luego el anillo. Los
	# sectores ya generados solo se regeneran si el zoom se asentó y cambió su
	# lx cuantizado: al mover la rueda se conserva lo que ya había.
	var objetivo := _lx_cache(lx)
	var regenerar := _zoom_pendiente <= 0.0
	var cola: Array = []
	for clave in visibles:
		if _necesita_chunk(clave, objetivo, regenerar):
			cola.append(clave)
	cola.sort_custom(_orden_chunks)
	var precarga := _expandir_chunks(visibles, CHUNK_PRECARGA)
	_chunks_deseados = precarga
	for clave in precarga:
		if visibles.has(clave):
			continue
		if _necesita_chunk(clave, objetivo, regenerar):
			cola.append(clave)
	# 4) Generación diferida con presupuesto: nunca se crean todos a la vez.
	if cola.is_empty():
		return
	var inicio := Time.get_ticks_usec()
	var hechos := 0
	for clave in cola:
		if hechos >= CHUNKS_POR_FRAME:
			break
		if hechos > 0 and _ms_desde(inicio) >= PRESUPUESTO_CACHE_MS:
			break
		_crear_chunk(clave, lx)
		hechos += 1
	_cache_ms = _ms_desde(inicio)
	# Quedan sectores por generar: mantén el redibujo del respaldo vectorial.
	queue_redraw()


## Milisegundos transcurridos desde una marca de Time.get_ticks_usec().
func _ms_desde(inicio: int) -> float:
	return float(Time.get_ticks_usec() - inicio) / 1000.0


## Crea (o regenera) la textura de un sector. Si ya había una textura válida se
## mantiene dibujada mientras la nueva se rasteriza y se sustituye al terminar:
## un cambio de zoom no provoca parpadeos.
func _crear_chunk(clave: Vector2i, lx: float) -> void:
	var lx_c := _lx_cache(lx)
	var rect := _rect_chunk(clave)
	var tam := _tam_chunk(rect, lx_c, _lado_y(lx_c))
	var margen := CHUNK_MARGEN * lx_c
	var vp_tam := Vector2i(ceili(tam.x + margen * 2.0), ceili(tam.y + margen * 2.0))
	if vp_tam.x <= 0 or vp_tam.y <= 0:
		return
	var vp := SubViewport.new()
	vp.name = "CacheSector_%d_%d" % [clave.x, clave.y]
	vp.size = vp_tam
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var hijo = get_script().new()
	hijo.zoom_forzado = lx_c
	hijo.seguir_jugador = false
	hijo.ambiente = false
	# La rejilla solo se hornea en la vista de mapa completo, igual que antes.
	hijo.mostrar_rejilla = mostrar_rejilla and not seguir_jugador
	hijo.mostrar_minimapa = false
	hijo.recorte = rect
	vp.add_child(hijo)
	hijo.size = Vector2(vp_tam)
	hijo.set_process(false)
	var dato: Dictionary = _chunks.get(clave, {})
	dato["vp_pendiente"] = vp
	dato["lx_pendiente"] = lx_c
	dato["espera"] = 0
	_chunks[clave] = dato
	_en_proceso[clave] = true


## Da por terminada la rasterización de un sector pendiente: sustituye la
## textura vieja (si la había) por la nueva.
func _rematar_chunk(clave: Vector2i) -> void:
	_en_proceso.erase(clave)
	var dato = _chunks.get(clave)
	if dato == null:
		return
	var vp: SubViewport = dato.get("vp_pendiente")
	if vp == null:
		return
	var viejo: SubViewport = dato.get("vp")
	if viejo != null and is_instance_valid(viejo):
		viejo.queue_free()
	dato["vp"] = vp
	dato["vp_pendiente"] = null
	dato["lx"] = dato.get("lx_pendiente", _lx_cache(_lado()))
	dato["espera"] = 0
	queue_redraw()


## Libera la textura de un sector (lista o en proceso) y lo saca de los mapas.
func _liberar_chunk(clave: Vector2i) -> void:
	var dato = _chunks.get(clave)
	if dato == null:
		return
	for campo in ["vp", "vp_pendiente"]:
		var vp = dato.get(campo)
		if vp != null and is_instance_valid(vp):
			(vp as Node).queue_free()
	_chunks.erase(clave)
	_en_proceso.erase(clave)


## ¿Hay que crear (o regenerar) la textura de este sector? `regenerar` solo es
## cierto cuando el zoom ya se asentó: durante la rueda se conserva lo anterior.
func _necesita_chunk(clave: Vector2i, objetivo: float, regenerar: bool) -> bool:
	if _en_proceso.has(clave):
		return false
	var dato = _chunks.get(clave)
	if dato == null or dato.get("vp") == null:
		return true
	return regenerar and absf(float(dato["lx"]) - objetivo) > 0.01


## Tope duro de memoria: si hay más sectores que CHUNK_MAX se sueltan los más
## lejanos a la cámara (nunca uno visible).
func _limitar_chunks(visibles: Dictionary) -> void:
	if _chunks.size() <= CHUNK_MAX:
		return
	var claves: Array = _chunks.keys()
	var centro := _orden_centro
	claves.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - centro).length_squared() > (b - centro).length_squared()
	)
	for clave in claves:
		if _chunks.size() <= CHUNK_MAX:
			break
		if visibles.has(clave):
			continue
		_liberar_chunk(clave)


## Sectores que tocan la pantalla ahora: se prueba la caja proyectada de cada
## sector contra el Control (el área real visible, no solo las fronteras).
func _chunks_de_vista(lx: float, ly: float, origen: Vector2) -> Dictionary:
	var salida := {}
	var pantalla := Rect2(Vector2.ZERO, size)
	var maximo := _chunks_totales()
	for cy in maximo.y:
		for cx in maximo.x:
			var clave := Vector2i(cx, cy)
			var rect := _rect_chunk(clave)
			var caja := Rect2(origen + _esquina_chunk(rect, lx, ly), _tam_chunk(rect, lx, ly))
			if caja.intersects(pantalla):
				salida[clave] = true
	return salida


## Expande un conjunto de sectores `anillos` posiciones (recortado al mapa).
func _expandir_chunks(base: Dictionary, anillos: int) -> Dictionary:
	var salida := {}
	var maximo := _chunks_totales()
	for clave in base:
		for dy in range(-anillos, anillos + 1):
			for dx in range(-anillos, anillos + 1):
				var k := Vector2i(clave.x + dx, clave.y + dy)
				if k.x < 0 or k.y < 0 or k.x >= maximo.x or k.y >= maximo.y:
					continue
				salida[k] = true
	return salida


## Comparador de la cola: primero los sectores más cerca del centro de la vista.
func _orden_chunks(a: Vector2i, b: Vector2i) -> bool:
	return (a - _orden_centro).length_squared() < (b - _orden_centro).length_squared()


## Sector que contiene el centro de la cámara (o el del mapa si no se sigue).
func _chunk_camara() -> Vector2i:
	var c := Vector2(float(Mapas.ANCHO) * 0.5, float(Mapas.ALTO) * 0.5)
	if seguir_jugador:
		c = _camara_celda
	return Vector2i(floori(c.x / float(CHUNK)), floori(c.y / float(CHUNK)))


## Número de sectores del mapa (la última fila/columna puede ser parcial).
func _chunks_totales() -> Vector2i:
	return Vector2i(ceili(float(Mapas.ANCHO) / CHUNK), ceili(float(Mapas.ALTO) / CHUNK))


## Celdas que cubre un sector, recortadas al mapa.
func _rect_chunk(clave: Vector2i) -> Rect2i:
	var x0 := clave.x * CHUNK
	var y0 := clave.y * CHUNK
	return Rect2i(x0, y0, mini(CHUNK, Mapas.ANCHO - x0), mini(CHUNK, Mapas.ALTO - y0))


## Esquina superior (en pantalla) de la caja proyectada de un rectángulo de
## celdas: el mínimo de (x - y) * lx/2 y de (x + y) * ly/2.
func _esquina_chunk(rect: Rect2i, lx: float, ly: float) -> Vector2:
	return Vector2(
		float(rect.position.x - rect.end.y) * lx * 0.5,
		float(rect.position.x + rect.position.y) * ly * 0.5
	)


## Tamaño en pantalla de la caja proyectada de un rectángulo de celdas.
func _tam_chunk(rect: Rect2i, lx: float, ly: float) -> Vector2:
	var largo := float(rect.size.x + rect.size.y)
	return Vector2(largo * lx * 0.5, largo * ly * 0.5)


## Dibuja la textura de cada sector ya rasterizado. El caché se hizo a un lx
## cuantizado: se estira a la caja del sector en el zoom actual (la proyección
## es lineal), así queda alineado aunque el zoom haya cambiado.
func _dibujar_chunks(lx: float, ly: float, origen: Vector2) -> void:
	var pantalla := Rect2(Vector2.ZERO, size)
	for clave in _chunks:
		var dato: Dictionary = _chunks[clave]
		var vp: SubViewport = dato.get("vp")
		if vp == null or not is_instance_valid(vp):
			continue
		var rect := _rect_chunk(clave)
		var escala := lx / maxf(1.0, float(dato.get("lx", lx)))
		var margen := CHUNK_MARGEN * lx
		var destino := Rect2(
			origen + _esquina_chunk(rect, lx, ly) - Vector2(margen, margen),
			Vector2(vp.size) * escala
		)
		if not destino.intersects(pantalla):
			continue
		draw_texture_rect(vp.get_texture(), destino, false)


## Respaldo vectorial del streaming: dibuja suelo, decoración y rejilla de las
## celdas visibles que caen en sectores aún sin textura. Es el mismo dibujo
## directo de siempre limitado a los sectores pendientes: sin huecos ni
## parpadeos mientras se generan.
func _dibujar_suelo_pendiente(lx: float, ly: float, origen: Vector2, vista: Rect2i) -> void:
	for clave in _chunks_de_vista(lx, ly, origen):
		var dato = _chunks.get(clave)
		if dato != null and dato.get("vp") != null:
			continue
		var rect := _rect_chunk(clave).intersection(vista)
		if rect.size.x <= 0 or rect.size.y <= 0:
			continue
		for d in range(rect.position.x + rect.position.y, rect.end.x + rect.end.y - 1):
			var x0 := maxi(rect.position.x, d - (rect.end.y - 1))
			var x1 := mini(rect.end.x - 1, d - rect.position.y)
			for x in range(x0, x1 + 1):
				var c := Vector2i(x, d - x)
				if not _rombo_visible(c, lx, ly, origen):
					continue
				_dibujar_suelo(c, lx, ly, origen)
				_dibujar_decoracion(c, lx, ly, origen)
				if not seguir_jugador and mostrar_rejilla:
					draw_polyline(_rombo_cerrado(c, lx, ly, origen), COLOR_REJILLA, 1.0)


## Ancho de celda cuantizado a múltiplos de 4 px: dos muescas de rueda que
## cambian lx menos que eso reutilizan las mismas texturas de sector.
func _lx_cache(lx: float) -> float:
	return maxf(1.0, roundf(lx / 4.0) * 4.0)


## Métricas del tablero para el HUD y las pruebas. Claves exactas:
##  - fps / frame_ms: ritmo real y duración del último frame.
##  - cache_ms: tiempo de generación de sectores en el último frame.
##  - chunks_cargados / chunks_precargados / chunks_pendientes: sectores con
##    textura lista, de ellos cuántos fuera de la vista y cuántos deseados aún
##    sin textura (o desactualizada respecto al zoom actual).
##  - entidades_activas / entidades_suspendidas: las rellena principal.gd.
##  - objetos_visibles: obstáculos y tramos de edificio dibujados.
##  - cache_mb: memoria de las texturas de sector (RGBA8).
func estadisticas() -> Dictionary:
	var cargados := 0
	var precargados := 0
	var bytes := 0
	for clave in _chunks:
		var dato: Dictionary = _chunks[clave]
		for campo in ["vp", "vp_pendiente"]:
			var vp: SubViewport = dato.get(campo)
			if vp == null or not is_instance_valid(vp):
				continue
			bytes += int(vp.size.x) * int(vp.size.y) * 4
			if campo == "vp":
				cargados += 1
				if not _chunks_visibles.has(clave):
					precargados += 1
	var objetivo := _lx_cache(_lado())
	var pendientes := 0
	for clave in _chunks_deseados:
		var dato = _chunks.get(clave)
		if (
			dato == null or dato.get("vp") == null
			or absf(float(dato.get("lx", 0.0)) - objetivo) > 0.01
		):
			pendientes += 1
	return {
		"fps": Engine.get_frames_per_second(),
		"frame_ms": snappedf(_frame_ms, 0.01),
		"cache_ms": snappedf(_cache_ms, 0.01),
		"chunks_cargados": cargados,
		"chunks_precargados": precargados,
		"chunks_pendientes": pendientes,
		"entidades_activas": 0,
		"entidades_suspendidas": 0,
		"objetos_visibles": _objetos_visibles,
		"cache_mb": snappedf(float(bytes) / 1048576.0, 0.01),
	}


## Resaltados de rango/AoE encima del suelo cacheado.
func _dibujar_resaltados_visibles(lx: float, ly: float, origen: Vector2) -> void:
	# En exploración casi siempre están vacíos: evita construir el diccionario.
	if alcanzables.is_empty() and rango_resaltado.is_empty() and aoe_preview.is_empty():
		return
	var marcadas := {}
	for c in alcanzables:
		marcadas[c] = true
	for c in rango_resaltado:
		marcadas[c] = true
	for c in aoe_preview:
		marcadas[c] = true
	for c in marcadas:
		if _rombo_visible(c, lx, ly, origen):
			_dibujar_resaltados(c, lx, ly, origen)


# =====================================================================
# Minimapa (vista ortogonal, se mantiene igual que antes)
# =====================================================================

## Rectángulo del minimapa en la esquina superior derecha del Control.
## Se adapta al tamaño del mundo y al espacio disponible.
func _rect_minimapa() -> Rect2:
	if size.x <= 0.0 or size.y <= 0.0 or Mapas.ANCHO <= 0 or Mapas.ALTO <= 0:
		return Rect2()
	# Ancho proporcional al Control, con un mínimo legible y un máximo para no
	# tapar media pantalla; la altura sale de la proporción real del mundo.
	var ancho_max := maxf(1.0, size.x - MINIMAPA_MARGEN * 2.0)
	var ancho := minf(clampf(size.x * 0.24, 90.0, MINIMAPA_ANCHO_MAX), ancho_max)
	var lado := ancho / float(Mapas.ANCHO)
	var alto := lado * float(Mapas.ALTO)
	var alto_max := maxf(1.0, size.y * MINIMAPA_ALTO_FRAC)
	if alto > alto_max:
		alto = alto_max
		lado = alto / float(Mapas.ALTO)
		ancho = lado * float(Mapas.ANCHO)
	return Rect2(Vector2(size.x - ancho - MINIMAPA_MARGEN, MINIMAPA_MARGEN), Vector2(ancho, alto))


## Imagen del terreno a 1 px por celda, cacheada. Se reconstruye solo si cambia
## Mapas.ANCHO/ALTO: los datos del mapa son estáticos durante la ejecución.
func _textura_minimapa() -> ImageTexture:
	var tam := Vector2i(Mapas.ANCHO, Mapas.ALTO)
	if tam.x <= 0 or tam.y <= 0:
		return null
	if _mini_textura != null and _mini_tam == tam:
		return _mini_textura
	var img := Image.create_empty(tam.x, tam.y, false, Image.FORMAT_RGBA8)
	for y in tam.y:
		for x in tam.x:
			img.set_pixel(x, y, _color_terreno(Vector2i(x, y)))
	_mini_textura = ImageTexture.create_from_image(img)
	_mini_tam = tam
	return _mini_textura


## Color del minimapa para una celda según el nombre del terreno de Mapas.
## Los terrenos nuevos se reconocen añadiendo un caso (o un alias) aquí.
func _color_terreno(c: Vector2i) -> Color:
	match str(Mapas.tipo_en(c)["nombre"]):
		"Agua":
			return Color(0.20, 0.40, 0.66)  # azul
		"Camino":
			return Color(0.72, 0.59, 0.40)  # marrón claro
		"Flores":
			return Color(0.91, 0.55, 0.72)  # rosa
		"Árbol":
			return Color(0.13, 0.32, 0.16)  # verde oscuro
		"Seto":
			return Color(0.27, 0.53, 0.27)  # verde
		"Casa":
			return Color(0.66, 0.26, 0.20)  # rojo teja
		"Roca":
			return Color(0.52, 0.52, 0.56)  # gris
		"Arena", "Desierto", "Arena/Desierto":  # "D"
			return Color(0.88, 0.79, 0.48)  # amarillo arena
		"Nieve":  # "N"
			return Color(0.82, 0.88, 0.97)  # blanco azulado
		"Pantano":  # "P"
			return Color(0.30, 0.36, 0.22)  # verde oscuro-marrón
		"Pavimento", "Pavimento de ciudad", "Ciudad":  # "V"
			return Color(0.70, 0.70, 0.73)  # gris claro
		"Estatua":  # "S": fuente monumental, hito de la plaza
			return Color(0.35, 0.76, 0.8)  # turquesa de fuente
		"Playa":
			return Color(0.93, 0.86, 0.62)  # arena clara
		"Puente":
			return Color(0.55, 0.38, 0.22)  # madera
		"Acantilado":
			return Color(0.45, 0.44, 0.48)  # roca
		"Hierba":
			return Color(0.36, 0.58, 0.32)  # verde
		_:
			return Color(0.36, 0.58, 0.32)  # desconocido: verde hierba


## Zona del mundo que se ve ahora en el tablero, en coordenadas de celda. En
## isométrico la vista es un rombo: se devuelve su caja envolvente en celdas.
func _rect_visible_mundo(lx: float, ly: float, origen: Vector2) -> Rect2:
	if lx <= 0.0 or ly <= 0.0:
		return Rect2()
	var p0 := _celda_flotante(Vector2.ZERO, lx, ly, origen)
	var p1 := _celda_flotante(Vector2(size.x, 0), lx, ly, origen)
	var p2 := _celda_flotante(Vector2(0, size.y), lx, ly, origen)
	var p3 := _celda_flotante(Vector2(size.x, size.y), lx, ly, origen)
	var minimo := Vector2(
		minf(minf(p0.x, p1.x), minf(p2.x, p3.x)),
		minf(minf(p0.y, p1.y), minf(p2.y, p3.y))
	)
	var maximo := Vector2(
		maxf(maxf(p0.x, p1.x), maxf(p2.x, p3.x)),
		maxf(maxf(p0.y, p1.y), maxf(p2.y, p3.y))
	)
	var mundo := Rect2(Vector2.ZERO, Vector2(Mapas.ANCHO, Mapas.ALTO))
	return Rect2(minimo, maximo - minimo).intersection(mundo)


## Pinta el minimapa completo: terreno cacheado, área visible, enemigos vivos
## y jugador. Solo se llama con seguir_jugador activo (exploración).
func _dibujar_minimapa(lx: float, origen: Vector2) -> void:
	var marco := _rect_minimapa()
	if marco.size.x < 8.0 or marco.size.y < 8.0:
		return
	# Fondo semitransparente y borde para que se lea sobre cualquier terreno.
	draw_rect(marco, Color(0.04, 0.05, 0.08, 0.72))
	var interior := marco.grow(-2.0)
	if interior.size.x <= 0.0 or interior.size.y <= 0.0:
		return
	var tex := _textura_minimapa()
	if tex:
		draw_texture_rect(tex, interior, false, Color(1, 1, 1, 0.9))
	var celda := interior.size / Vector2(float(Mapas.ANCHO), float(Mapas.ALTO))
	var radio := clampf(minf(celda.x, celda.y) * 0.5, 1.8, 5.0)

	# Área visible actual de la cámara: rectángulo continuo, no la rejilla entera.
	var zona_visible := _rect_visible_mundo(lx, _lado_y(lx), origen)
	if zona_visible.size.x > 0.0 and zona_visible.size.y > 0.0:
		var rect_cam := Rect2(interior.position + zona_visible.position * celda, zona_visible.size * celda)
		draw_rect(rect_cam, Color(1.0, 0.95, 0.55, 0.16))
		draw_rect(rect_cam, Color(1.0, 0.95, 0.55, 0.9), false, 1.0)

	# Enemigos vivos (posición visual suavizada si está disponible).
	for i in enemigos.size():
		var e: Dictionary = enemigos[i]
		if int(e.get("hp", 1)) <= 0:
			continue
		var pos := Vector2(e["pos"])
		if usar_visuales and enemigos_visuales.has(i):
			pos = enemigos_visuales[i]
		draw_circle(interior.position + (pos + Vector2(0.5, 0.5)) * celda, radio * 0.8, COLOR_ENEMIGO)

	# Jugador: punto azul con borde oscuro.
	var jug := interior.position + (_centro_jugador() + Vector2(0.5, 0.5)) * celda
	draw_circle(jug, radio + 1.0, Color(0, 0, 0, 0.55))
	draw_circle(jug, radio, COLOR_JUGADOR)

	draw_rect(marco, Color(0, 0, 0, 0.8), false, 1.0)


# =====================================================================
# Utilidades
# =====================================================================

## Rectángulo cuadrado centrado: escala sin deformar el sprite.
func _rect_cuadrado(centro: Vector2, tam: float) -> Rect2:
	return Rect2(centro - Vector2(tam, tam) * 0.5, Vector2(tam, tam))


## Región de una celda del atlas de Kenney (16x16 con 1 px de margen).
func _celda_atlas(columna: int, fila: int) -> Rect2:
	return Rect2(columna * PASO_ATLAS, fila * PASO_ATLAS, 16, 16)


## Color de las sombras: marrón cálido muy oscuro, no negro puro, para que se
## integre con la paleta beige del suelo de Astrub.
const COLOR_SOMBRA := Color(0.16, 0.13, 0.09)


## Sombra de contacto difusa a los pies de un objeto (elipse achatada, sin
## deformar el sprite). `radio` es la fracción de lx de la parte opaca: crece
## con los sprites más grandes.
func _dibujar_sombra(centro: Vector2, lx: float, radio := 0.2) -> void:
	_sombra_suave(centro, lx * radio, 0.11)


## Elipse de sombra suave: tres círculos concéntricos bajo una única
## transformación achatada. El alfa decrece hacia fuera, así el borde queda
## difuso en vez de un disco de contorno duro.
func _sombra_suave(centro: Vector2, radio: float, alfa: float, achatado := 0.4) -> void:
	if radio <= 0.0 or alfa <= 0.0:
		return
	draw_set_transform(centro, 0.0, Vector2(1.0, achatado))
	draw_circle(
		Vector2.ZERO, radio * 1.6,
		Color(COLOR_SOMBRA.r, COLOR_SOMBRA.g, COLOR_SOMBRA.b, alfa * 0.4)
	)
	draw_circle(
		Vector2.ZERO, radio * 1.15,
		Color(COLOR_SOMBRA.r, COLOR_SOMBRA.g, COLOR_SOMBRA.b, alfa * 0.68)
	)
	draw_circle(
		Vector2.ZERO, radio * 0.72,
		Color(COLOR_SOMBRA.r, COLOR_SOMBRA.g, COLOR_SOMBRA.b, alfa)
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Rectángulo cuadrado en pie apoyado en el centro del rombo (árboles y rocas).
func _rect_en_pie(centro: Vector2, lx: float, escala: float) -> Rect2:
	var tam := lx * escala
	return Rect2(centro - Vector2(tam * 0.5, tam * 0.92), Vector2(tam, tam))


## Igual que _rect_en_pie pero con el tamaño ya en píxeles.
func _rect_en_pie_px(centro: Vector2, tam: float) -> Rect2:
	return Rect2(centro - Vector2(tam * 0.5, tam * 0.92), Vector2(tam, tam))


## Tamaño en píxeles del sprite de un personaje. Es proporcional al ancho de
## celda en todo el rango de zoom (redondeado a píxel entero): así el personaje
## mantiene siempre la misma proporción respecto al mundo al acercar o alejar.
func _tam_sprite(lx: float, escala: float) -> float:
	return maxf(8.0, roundf(lx * escala))


## Hash estable por celda: la variación del terreno no cambia entre redibujados.
func _hash_celda(c: Vector2i) -> int:
	return ((c.x * 73856093) ^ (c.y * 19349663)) & 0x7fffffff


func _en_tablero(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < Mapas.ANCHO and c.y >= 0 and c.y < Mapas.ALTO


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var c := _celda_en(event.position)
		if c.x >= 0:
			celda_hover.emit(c)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				# Rueda arriba acerca (menos celdas visibles), abajo aleja.
				var paso := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
				_cambiar_zoom(paso)
				accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			celda_soltada.emit()
			return
		if not event.pressed:
			return
		var c := _celda_en(event.position)
		if c.x < 0:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			celda_clicada.emit(c)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			celda_clicada_derecha.emit(c)


## Ajusta el zoom de exploración en pasos de una celda visible (14-24). Los
## sectores no se regeneran en cada muesca: se sigue dibujando su textura
## estirada y, cuando la rueda para (ZOOM_ESPERA), se regeneran poco a poco a
## un lx cuantizado, empezando por los visibles.
func _cambiar_zoom(paso: float) -> void:
	celdas_visibles = clampf(celdas_visibles + paso, CELDAS_VISIBLES_MIN, CELDAS_VISIBLES_MAX)
	_zoom_pendiente = ZOOM_ESPERA
	queue_redraw()


## Celda bajo un punto del Control: inversa de la proyección isométrica.
## Se despejan x e y y se redondea hacia abajo para quedarse con la celda que
## contiene el punto (u = x + fracción pertenece a la celda floor(u)).
func _celda_en(p: Vector2) -> Vector2i:
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0:
		return Vector2i(-1, -1)
	var f := _celda_flotante(p, lx, ly, _origen())
	var c := Vector2i(floori(f.x), floori(f.y))
	if c.x < 0 or c.y < 0 or c.x >= Mapas.ANCHO or c.y >= Mapas.ALTO:
		return Vector2i(-1, -1)
	return c
