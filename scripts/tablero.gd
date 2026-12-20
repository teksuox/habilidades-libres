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
##    de 30-72 px de ancho) centrada en el personaje, con recorte en los bordes
##    del mapa y un minimapa ortogonal en la esquina superior derecha. Es la de
##    exploración.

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
# Con la cámara activa se ven ~24 celdas de ancho. El tamaño de celda no
# depende del tamaño del mundo: el mapa puede crecer sin cambiar el zoom.
const CELDAS_VISIBLES := 24.0
# Ancho del rombo de celda con la cámara activa (el alto siempre es la mitad).
# Un mínimo bajo deja las casillas pequeñas incluso en ventanas estrechas.
const CELDA_ANCHA_MIN := 30.0
const CELDA_ANCHA_MAX := 72.0
# Aspecto isométrico 2:1: alto = ancho * RELACION_ISO.
const RELACION_ISO := 0.5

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
# claramente más de una casilla y los monstruos algo menos, al estilo Wakfu.
const ESCALA_JUGADOR := 1.8
const ESCALA_MONSTRUO := 1.4
# Los NPC del pueblo ocupan algo menos que el jugador para que la plaza respire.
const ESCALA_NPC := 1.35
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
		seguir_jugador = valor
		if is_inside_tree():
			queue_redraw()
var _tiempo := 0.0
var _acumulado_redibujo := 0.0
# Comparador de profundidad listo para reutilizar: evita crear una lambda por
# cubo en cada _draw.
var _cmp_profundidad: Callable

# --- Caché del suelo estático -------------------------------------------
# El terreno se dibuja una vez en un SubViewport y luego se pinta como una
# única textura cada frame. Se regenera solo si cambia el zoom.
var zoom_forzado := 0.0
var mostrar_rejilla := true
var mostrar_minimapa := true
var _cache: SubViewport
var _cache_lx := 0.0
var _cache_listo := false
# Desfase entre el origen del caché y el del tablero principal: se compensa al
# dibujar la textura para que suelo, personajes y monstruos queden alineados.
var _cache_desfase := Vector2.ZERO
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
	_actualizar_animaciones(delta)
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
## (entre 30 y 72 px) para que el zoom no dependa del tamaño del mundo; sin
## cámara se encoge lo necesario para que todo el mapa quepa en el Control.
func _lado() -> float:
	if zoom_forzado > 0.0:
		return zoom_forzado
	if seguir_jugador:
		return clampf(size.x / CELDAS_VISIBLES, CELDA_ANCHA_MIN, CELDA_ANCHA_MAX)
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
## cámara activa se centra en el jugador y se recorta a los bordes del mapa.
func _origen() -> Vector2:
	var lx := _lado()
	var ly := _lado_y(lx)
	if lx <= 0.0:
		return size * 0.5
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
	# Centra la cámara en el jugador (posición continua, +0.5 para el centro).
	var pos := _centro_jugador() + Vector2(0.5, 0.5)
	var centro := Vector2((pos.x - pos.y) * lx * 0.5, (pos.x + pos.y) * ly * 0.5)
	var origen := size * 0.5 - centro
	# Recorte a los bordes del mapa para no mostrar vacío fuera de la isla.
	if ancho <= size.x:
		origen.x = (size.x - ancho) * 0.5 - min_x
	else:
		origen.x = clampf(origen.x, size.x - max_x, -min_x)
	if max_y <= size.y:
		origen.y = (size.y - max_y) * 0.5
	else:
		origen.y = clampf(origen.y, size.y - max_y, 0.0)
	return origen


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
	# Objetos y personajes agrupados por profundidad (x + y) para intercalarlos
	# con el suelo en el mismo recorrido.
	var entidades := _cubos_entidades(lx, ly, origen, vista)
	var d0 := vista.position.x + vista.position.y
	var d1 := (vista.end.x - 1) + (vista.end.y - 1)

	_preparar_cache(lx)
	if _cache_listo and _cache:
		# Suelo estático cacheado: un solo comando para todo el mapa.
		draw_texture_rect(_cache.get_texture(), Rect2(origen - _cache_desfase, Vector2(_cache.size)), false)
		# El caché no puede mecerse: encima se repinta el viento cerca del jugador.
		_dibujar_hierba_animada(lx, ly, origen)
		_dibujar_resaltados_visibles(lx, ly, origen)

	# Recorrido por diagonales: todo lo que tiene x + y = d se dibuja antes que
	# lo que tiene x + y = d + 1, así lo cercano tapa a lo lejano.
	for d in range(entidades.size()):
		if not _cache_listo and d >= d0 and d <= d1:
			var x0 := maxi(vista.position.x, d - (vista.end.y - 1))
			var x1 := mini(vista.end.x - 1, d - vista.position.y)
			for x in range(x0, x1 + 1):
				var c := Vector2i(x, d - x)
				if not _rombo_visible(c, lx, ly, origen):
					continue
				_dibujar_suelo(c, lx, ly, origen)
				_dibujar_decoracion(c, lx, ly, origen)
				_dibujar_resaltados(c, lx, ly, origen)
				if not seguir_jugador:
					draw_polyline(_rombo_cerrado(c, lx, ly, origen), COLOR_REJILLA, 1.0)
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
	# Cubos perezosos: solo se crea el array de las diagonales con entidades.
	var cubos: Array = []
	cubos.resize(Mapas.ANCHO + Mapas.ALTO + 1)
	var margen := vista.grow(1)

	# Obstáculos: un margen de una celda deja entrar los sprites altos que
	# sobresalen de su rombo.
	for c in obstaculos:
		if not _en_tablero(c) or not margen.has_point(c):
			continue
		# Visibilidad antes que el tipo de terreno: descarta casi todo el mapa
		# con la cámara activa y evita consultar el terreno de lo que no se ve.
		if not _rombo_visible(c, lx, ly, origen):
			continue
		if Mapas.tipo_en(c)["nombre"] == "Agua":
			continue  # el agua ya se dibuja como suelo
		_agregar_entidad(cubos, float(c.x + c.y), {"tipo": "obstaculo", "celda": c})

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
	return cubos


## Inserta una entidad en el cubo de su profundidad (creándolo si hace falta).
func _agregar_entidad(cubos: Array, profundidad: float, datos: Dictionary) -> void:
	# +1: el sprite se apoya en el borde frontal de su rombo, así que se dibuja
	# después del suelo de su propia diagonal y no queda tapado al moverse.
	var d := profundidad + 1.0
	datos["_d"] = d
	var i := clampi(int(floorf(d)), 0, cubos.size() - 1)
	var cubo = cubos[i]
	if cubo == null:
		cubo = []
		cubos[i] = cubo
	cubo.append(datos)


## Dibuja una entidad ya reunida (siempre en pie, sin cizallar).
func _dibujar_entidad(e: Dictionary, fuente: Font, lx: float, ly: float, origen: Vector2) -> void:
	match str(e["tipo"]):
		"obstaculo":
			_dibujar_obstaculo(e["celda"], lx, ly, origen)
		"jugador":
			_dibujar_jugador(fuente, lx, ly, origen)
		"enemigo":
			_dibujar_enemigo(int(e["indice"]), e["datos"], fuente, lx, ly, origen)
		"npc":
			_dibujar_npc(e["npc"], fuente, lx, ly, origen)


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
			return "tierra"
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
		"Playa":
			return "playa"
		"Puente":
			return "puente"
		"Acantilado":
			return "acantilado"
		_:
			return "hierba"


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
			return Color(0.56, 0.56, 0.6)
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
			if _atlas_rogue:
				# Dos celdas de agua del atlas para un pequeño oleaje continuo.
				var columna := int(_tiempo * 3.0) % 2
				_textura_rombo(
					_atlas_rogue, c, lx, ly, origen,
					Rect2(columna * PASO_ATLAS, 0, 16, 16), Color(1, 1, 1, 0.9)
				)
			else:
				_detalle_agua(c, lx, ly, origen)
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


## ¿El terreno se pinta con una textura opaca que cubre el rombo entero?
func _terreno_texturizado(tipo: String) -> bool:
	match tipo:
		"agua", "tierra":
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
	# Por anillos: primero lo más cercano al jugador y se corta al llegar al tope.
	for radio in range(HIERBA_RADIO + 1):
		for dx in range(-radio, radio + 1):
			var dy := radio - absi(dx)
			if _mata_animada(Vector2i(cx + dx, cy + dy), lx, ly, origen):
				dibujadas += 1
			if dy != 0 and _mata_animada(Vector2i(cx + dx, cy - dy), lx, ly, origen):
				dibujadas += 1
			if dibujadas >= HIERBA_MAX_CELDAS:
				return


## Dibuja una mata mecida si la celda es hierba transitable y libre. El hash
## salpica la capa (no es una alfombra uniforme) y aporta su fase de viento.
func _mata_animada(c: Vector2i, lx: float, ly: float, origen: Vector2) -> bool:
	if not _en_tablero(c) or obstaculos.has(c):
		return false
	var h := _hash_celda(c)
	if h % 2 != 0 or _tipo_suelo(c) != "hierba":
		return false
	_dibujar_mata(_punto_rombo(c, _punto_celda(c, 11), lx, ly, origen), ly * 0.8, _fase(c, 13))
	return true


## Mata de tres briznas que se inclina con el viento.
func _dibujar_mata(centro: Vector2, tam: float, fase: float) -> void:
	var vaiven := sin(fase) * tam * 0.1
	var color := Color(0.33, 0.6, 0.28, 0.95)
	var ancho := maxf(1.0, tam * 0.05)
	for i in 2:
		var dx := (float(i) - 1.0) * tam * 0.14
		var alto := tam * (0.3 + 0.08 * float(i))
		draw_line(
			centro + Vector2(dx, tam * 0.18),
			centro + Vector2(dx + vaiven, tam * 0.18 - alto),
			color,
			ancho
		)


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
	if tipo in ["Agua", "Casa", "Roca", "Árbol", "Seto", "Acantilado", "Puente"]:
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


## Olas del agua cuando no hay atlas.
func _detalle_agua(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	var centro := _centro_celda(c, lx, ly, origen)
	var vaiven := sin(_tiempo * 2.0 + float(_hash_celda(c) % 17)) * ly * 0.06
	var ancho := maxf(1.0, ly * 0.04)
	draw_line(
		centro + Vector2(-lx * 0.25, vaiven),
		centro + Vector2(lx * 0.05, vaiven),
		Color(0.5, 0.7, 0.9, 0.5), ancho
	)
	draw_line(
		centro + Vector2(-lx * 0.05, ly * 0.18),
		centro + Vector2(lx * 0.25, ly * 0.18),
		Color(0.5, 0.7, 0.9, 0.35), ancho
	)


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


## Pavimento: junta diagonal ocasional y brillo interior.
func _detalle_pavimento(c: Vector2i, lx: float, ly: float, origen: Vector2) -> void:
	draw_colored_polygon(_rombo_inset(c, lx, ly, origen, 0.82), Color(1, 1, 1, 0.05))
	if _hash_celda(c) % 5 == 0:
		var r := _rombo(c, lx, ly, origen)
		draw_line(r[0], r[2], Color(0.35, 0.35, 0.38, 0.6), 1.0)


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
				draw_texture_rect(_tex_roca_grande, _rect_en_pie(centro, lx, 0.8), false)
			elif _tex_roca:
				draw_texture_rect(_tex_roca, _rect_en_pie(centro, lx, 0.72), false)
			else:
				_dibujar_penasco(centro, lx, ly, h, false)
		"Seto":
			_dibujar_seto(centro, lx, ly, h)
		"Acantilado":
			_dibujar_penasco(centro, lx, ly, h, true)
		_:
			# Árboles (y cualquier otro obstáculo bloqueante).
			if _atlas_rogue:
				var region: Rect2
				match h % 3:
					0:
						region = _celda_atlas(13, 9)  # árbol redondo
					1:
						region = _celda_atlas(16, 9)  # conífera
					_:
						region = _celda_atlas(15, 9)  # árbol redondo alternativo
				draw_texture_rect_region(_atlas_rogue, _rect_en_pie(centro, lx, 1.05), region)
			elif _tex_roca:
				draw_texture_rect(_tex_roca, _rect_en_pie(centro, lx, 0.72), false)
			else:
				_dibujar_arbol_vectorial(centro, lx, h)


## Peñasco vectorial (rocas y acantilados) con una cara iluminada.
func _dibujar_penasco(centro: Vector2, lx: float, ly: float, semilla: int, grande: bool) -> void:
	var alto := lx * (0.62 if grande else 0.38)
	var ancho := lx * (0.72 if grande else 0.5)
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


## Árbol vectorial: tronco y copa de bolas.
func _dibujar_arbol_vectorial(centro: Vector2, lx: float, semilla: int) -> void:
	var base := centro + Vector2(0, lx * 0.12)
	draw_line(base, base - Vector2(0, lx * 0.3), Color(0.35, 0.24, 0.16), maxf(2.0, lx * 0.08))
	for i in 3:
		var dx := (float(i) - 1.0) * lx * 0.16
		var dy := lx * 0.42 + float((semilla >> i) % 5)
		draw_circle(base - Vector2(dx, dy), lx * 0.22, Color(0.2, 0.42, 0.2))


## Seto/arbusto verde: varias bolas superpuestas que se balancean con el viento.
func _dibujar_seto(centro: Vector2, lx: float, ly: float, semilla: int) -> void:
	var vaiven := 0.0
	if ambiente:
		vaiven = sin(_tiempo * 1.6 + float(semilla % 17)) * lx * 0.01
	# Sombra/base oscura para asentar el seto en el rombo.
	draw_set_transform(centro + Vector2(0, ly * 0.25), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, lx * 0.32, Color(0.12, 0.24, 0.13, 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 5:
		var h := semilla + i * 53
		var cx := (float(h % 64) / 100.0 - 0.32) * lx
		var cy := -(float((h >> 6) % 28) / 100.0) * lx * 0.45
		var radio := lx * (0.13 + float((h >> 4) % 10) / 100.0)
		var col := Color(0.22, 0.45, 0.2) if i % 2 == 0 else Color(0.27, 0.52, 0.24)
		draw_circle(centro + Vector2(cx + vaiven, cy), radio, col)
	# Brillo superior para dar volumen.
	draw_circle(centro + Vector2(vaiven - lx * 0.1, -lx * 0.3), lx * 0.13, Color(0.35, 0.6, 0.3, 0.8))


## Casa vectorial: pared, tejado y puerta. Se usa cuando el mapa marca "Casa".
func _dibujar_casa(centro: Vector2, lx: float, ly: float) -> void:
	var base := centro + Vector2(0, ly * 0.15)
	draw_set_transform(base, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, lx * 0.34, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var pared := Rect2(base + Vector2(-lx * 0.3, -lx * 0.36), Vector2(lx * 0.6, lx * 0.36))
	draw_rect(pared, Color(0.78, 0.62, 0.42))
	draw_rect(pared, Color(0.35, 0.26, 0.18), false, 2.0)
	var tejado := PackedVector2Array([
		base + Vector2(-lx * 0.4, -lx * 0.34),
		base + Vector2(0, -lx * 0.72),
		base + Vector2(lx * 0.4, -lx * 0.34),
	])
	draw_colored_polygon(tejado, Color(0.62, 0.24, 0.2))
	draw_polyline(_cerrar(tejado), Color(0.4, 0.15, 0.12), 1.5)
	var puerta := Rect2(base + Vector2(-lx * 0.08, -lx * 0.2), Vector2(lx * 0.16, lx * 0.2))
	draw_rect(puerta, Color(0.3, 0.2, 0.14))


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
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx, 0.3)
	if _tex_jugador:
		var region := Rect2(
			_frame * TAM_JUGADOR, _dir_jugador * TAM_JUGADOR, TAM_JUGADOR, TAM_JUGADOR
		)
		draw_texture_rect_region(_tex_jugador, _rect_en_pie(centro, lx, ESCALA_JUGADOR), region)
	else:
		draw_circle(centro - Vector2(0, lx * ESCALA_JUGADOR * 0.55), lx * 0.3, COLOR_JUGADOR)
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
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx, 0.24)
	if tex:
		var region := Rect2(
			int(_frame_enemigos.get(indice, 1)) * TAM_MONSTRUO,
			int(_dir_enemigos.get(indice, DIR_ABAJO)) * TAM_MONSTRUO,
			TAM_MONSTRUO,
			TAM_MONSTRUO
		)
		draw_texture_rect_region(tex, _rect_en_pie(centro, lx, ESCALA_MONSTRUO), region)
	else:
		draw_circle(centro - Vector2(0, lx * ESCALA_MONSTRUO * 0.55), lx * 0.28, COLOR_ENEMIGO)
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
		centro + Vector2(-ancho_barra * 0.5, -lx * ESCALA_MONSTRUO - alto_barra - lx * 0.06),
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
	_dibujar_sombra(centro + Vector2(0, ly * 0.3), lx)
	var tex := _textura_npc(str(npc.get("archivo", "")))
	if tex:
		# Misma hoja 3x4 que jugador y monstruos: fila 0 = frente. El ciclo de
		# caminata va por tiempo (los NPC no se mueven) y cada uno lleva un
		# desfase estable según su celda para que no marchen al unísono.
		var celda := Vector2i(npc["pos"])
		var fase := float((celda.x * 7 + celda.y * 13) & 1023)
		var frame := int(_tiempo * VELOCIDAD_ANIM_NPC + fase) % FRAMES
		var region := Rect2(frame * TAM_MONSTRUO, 0, TAM_MONSTRUO, TAM_MONSTRUO)
		draw_texture_rect_region(tex, _rect_en_pie(centro, lx, ESCALA_NPC), region)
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
# Caché del suelo
# =====================================================================

## Prepara (o rehace) el cache del suelo para el zoom actual. La instancia hija
## que dibuja el cache tiene zoom_forzado, así que nunca genera otro cache.
func _preparar_cache(lx: float) -> void:
	if zoom_forzado > 0.0:
		return
	if _cache != null and absf(_cache_lx - lx) < 0.01:
		return
	_cache_listo = false
	if _cache:
		_cache.queue_free()
		_cache = null
	var ancho := int(ceil((Mapas.ANCHO + Mapas.ALTO) * lx * 0.5))
	var alto := int(ceil((Mapas.ANCHO + Mapas.ALTO) * lx * 0.25))
	if ancho <= 0 or alto <= 0:
		return
	_cache = SubViewport.new()
	_cache.name = "CacheSuelo"
	_cache.size = Vector2i(ancho, alto)
	_cache.transparent_bg = true
	_cache.disable_3d = true
	_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cache)
	var hijo = load("res://scripts/tablero.gd").new()
	hijo.zoom_forzado = lx
	hijo.seguir_jugador = false
	hijo.ambiente = false
	hijo.mostrar_rejilla = false
	hijo.mostrar_minimapa = false
	_cache.add_child(hijo)
	hijo.size = Vector2(ancho, alto)
	# El caché dibuja el mapa centrado en su viewport: guardamos su origen para
	# restarlo al dibujar la textura en el tablero principal.
	_cache_desfase = hijo._origen()
	_cache_lx = lx
	var cache_ref := _cache
	# El SubViewport se renderiza en este frame; damos margen antes de usarlo.
	get_tree().create_timer(0.1).timeout.connect(func() -> void:
		if _cache == cache_ref:
			_cache_listo = true
			queue_redraw()
	)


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


## Sombra elíptica a los pies del personaje (achatada, sin deformar el sprite).
## `radio` es la fracción de lx que ocupa: crece con los sprites más grandes.
func _dibujar_sombra(centro: Vector2, lx: float, radio := 0.2) -> void:
	draw_set_transform(centro, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, lx * radio, Color(0, 0, 0, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Rectángulo cuadrado en pie apoyado en el centro del rombo (árboles y rocas).
func _rect_en_pie(centro: Vector2, lx: float, escala: float) -> Rect2:
	var tam := lx * escala
	return Rect2(centro - Vector2(tam * 0.5, tam * 0.92), Vector2(tam, tam))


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
