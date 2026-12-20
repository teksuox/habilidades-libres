extends Control

## Tablero táctico. Pinta el terreno y los personajes con pixel art de los packs
## CC0 (ver assets/LICENCIAS.md) y cae al dibujo vectorial original si falta
## algún asset. No conoce las reglas del juego: solo dibuja el estado que le
## pasa principal.gd y emite clics/hover por celda.
##
## Tiene dos vistas:
##  - Mapa completo (por defecto): encaja todo el mapa en el Control. Es la que
##    usa el combate.
##  - Cámara que sigue al jugador (seguir_jugador = true): escala fija centrada
##    en el personaje, con recorte en los bordes del mapa y un minimapa en la
##    esquina superior derecha. Es la de exploración.

signal celda_clicada(celda: Vector2i)
signal celda_clicada_derecha(celda: Vector2i)
signal celda_soltada()
signal celda_hover(celda: Vector2i)

const Mapas = preload("res://scripts/mapas.gd")

const COLOR_JUGADOR := Color(0.29, 0.56, 0.91)
const COLOR_ENEMIGO := Color(0.85, 0.36, 0.36)
const COLOR_TEXTO := Color(1, 1, 1)

# --- Cámara de seguimiento ---
# Con la cámara activa se ven ~18 celdas de ancho. El tamaño de celda no
# depende del tamaño del mundo: el mapa puede crecer sin cambiar el zoom.
const CELDAS_VISIBLES := 18.0
const LADO_MIN := 40.0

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

# Fotogramas de los sprites de Pipoya: 32x32, 3 columnas por dirección.
const TAM_JUGADOR := 32
const TAM_MONSTRUO := 32
const FRAMES := 3
const VELOCIDAD_ANIM := 0.18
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

# Imagen base del minimapa cacheada (1 px por celda). Solo se regenera si
# cambia el tamaño del mundo; los marcadores se dibujan aparte cada frame.
var _mini_textura: ImageTexture = null
var _mini_tam := Vector2i.ZERO

var _frame := 0
var _tiempo_anim := 0.0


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
	# Ciclo de caminata continuo: el fotograma sale del tiempo acumulado, así no
	# se congela entre pasos. Parado se vuelve a la pose neutra (fotograma 1).
	if caminando:
		_tiempo_anim += delta
		_frame = int(_tiempo_anim / VELOCIDAD_ANIM) % FRAMES
	else:
		_tiempo_anim = 0.0
		_frame = 1
	# La hierba se mece, la cámara sigue al jugador y la caminata anima:
	# en esos casos hay que redibujar cada frame.
	if ambiente or seguir_jugador or caminando:
		queue_redraw()


# =====================================================================
# Cámara y proyección
# =====================================================================

## Tamaño en píxeles de una celda. Con la cámara activa se fija por el ancho
## para mostrar ~18 celdas (sin tope superior: en pantallas anchas se mantiene
## la misma vista); sin ella se encaja el mapa completo en el Control.
func _lado() -> float:
	if seguir_jugador:
		return maxf(size.x / CELDAS_VISIBLES, LADO_MIN)
	return min(size.x / float(Mapas.ANCHO), size.y / float(Mapas.ALTO))


## Esquina superior izquierda del mapa en coordenadas del Control.
func _origen() -> Vector2:
	var lado := _lado()
	var mapa := Vector2(lado * Mapas.ANCHO, lado * Mapas.ALTO)
	if not seguir_jugador:
		return (size - mapa) * 0.5
	# Centra la cámara en el jugador y la recorta a los bordes del mapa para no
	# mostrar vacío fuera de la isla.
	var centro := (_centro_jugador() + Vector2(0.5, 0.5)) * lado
	var origen := size * 0.5 - centro
	origen.x = (size.x - mapa.x) * 0.5 if mapa.x <= size.x else clampf(origen.x, size.x - mapa.x, 0.0)
	origen.y = (size.y - mapa.y) * 0.5 if mapa.y <= size.y else clampf(origen.y, size.y - mapa.y, 0.0)
	return origen


## Posición del jugador en coordenadas de celda (visual si está disponible).
func _centro_jugador() -> Vector2:
	return jugador_visual if usar_visuales else Vector2(jugador_pos)


## Celdas que caen dentro del Control: sirve para no dibujar lo que no se ve.
func _rango_visible(lado: float, origen: Vector2) -> Rect2i:
	if lado <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return Rect2i(0, 0, Mapas.ANCHO, Mapas.ALTO)
	var x0 := maxi(0, floori(-origen.x / lado))
	var y0 := maxi(0, floori(-origen.y / lado))
	var x1 := mini(Mapas.ANCHO - 1, floori((size.x - origen.x) / lado))
	var y1 := mini(Mapas.ALTO - 1, floori((size.y - origen.y) / lado))
	if x1 < x0 or y1 < y0:
		return Rect2i(0, 0, 0, 0)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## ¿El punto cae dentro del Control (con margen)? Evita dibujar personajes
## fuera de la vista de la cámara.
func _visible(p: Vector2, margen: float) -> bool:
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	return Rect2(Vector2(-margen, -margen), size + Vector2(margen, margen) * 2.0).has_point(p)


func _draw() -> void:
	var fuente := ThemeDB.fallback_font
	var lado := _lado()
	var origen := _origen()
	var vista := _rango_visible(lado, origen)

	# --- Suelo, decoración, resaltados y rejilla (solo celdas visibles) ---
	for y in range(vista.position.y, vista.end.y):
		for x in range(vista.position.x, vista.end.x):
			var c := Vector2i(x, y)
			var rect := Rect2(origen + Vector2(x, y) * lado, Vector2(lado, lado))
			_dibujar_suelo(c, rect)
			_dibujar_decoracion(c, rect)
			if alcanzables.has(c):
				draw_rect(rect.grow(-1.0), Color(0.35, 0.65, 1.0, 0.28))
			if rango_resaltado.has(c):
				draw_rect(rect.grow(-1.0), Color(1.0, 0.8, 0.3, 0.18))
			if aoe_preview.has(c):
				draw_rect(rect.grow(-1.0), Color(1.0, 0.45, 0.3, 0.38))
			draw_rect(rect, Color(0.067, 0.078, 0.102, 0.6), false, 1.0)

	# --- Obstáculos (árboles, rocas, casas y setos) ---
	# Un margen de una celda deja entrar los sprites altos que sobresalen.
	var margen := vista.grow(1)
	for c in obstaculos:
		if not _en_tablero(c) or not margen.has_point(c):
			continue
		if str(Mapas.tipo_en(c)["nombre"]) == "Agua":
			continue  # el agua ya se dibuja como suelo
		_dibujar_obstaculo(c, lado, origen)

	# --- Personajes ---
	_dibujar_jugador(fuente, lado, origen)
	for i in enemigos.size():
		_dibujar_enemigo(i, enemigos[i], fuente, lado, origen)
	for npc in npcs:
		_dibujar_npc(npc, fuente, lado, origen)

	# --- Minimapa (solo en la vista de exploración) ---
	if seguir_jugador:
		_dibujar_minimapa(lado, origen)


# =====================================================================
# Terreno
# =====================================================================

## Terreno según el mapa de mapas.gd. El agua sigue siendo un obstáculo para la
## lógica (la define principal.gd); aquí solo se pinta. Los nombres vienen de
## Mapas.TERRENOS, así que los terrenos nuevos se reconocen sin tocar este código.
func _tipo_suelo(c: Vector2i) -> String:
	match str(Mapas.tipo_en(c)["nombre"]):
		"Agua":
			return "agua"
		"Camino":
			return "tierra"
		"Flores":
			return "flores"
		"Seto":
			return "seto"
		_:
			return "hierba"


func _dibujar_suelo(c: Vector2i, rect: Rect2) -> void:
	match _tipo_suelo(c):
		"agua":
			if _atlas_rogue:
				# Dos celdas de agua del atlas para un pequeño oleaje continuo.
				var columna := int(_tiempo * 3.0) % 2
				draw_texture_rect_region(_atlas_rogue, rect, Rect2(columna * PASO_ATLAS, 0, 16, 16))
			else:
				draw_rect(rect, Color(0.18, 0.35, 0.55))
		"tierra":
			if _atlas_rogue:
				draw_texture_rect_region(_atlas_rogue, rect, Rect2(6 * PASO_ATLAS, 1 * PASO_ATLAS, 16, 16))
			else:
				draw_rect(rect, Color(0.35, 0.26, 0.18))
		"flores":
			# Terreno transitable de flores: base del tileset y flores que se mecen.
			if _tex_flores:
				draw_texture_rect(_tex_flores, rect, false)
			else:
				_dibujar_hierba(c, rect)
			_dibujar_matas_y_flores(rect, _hash_celda(c), true)
		"seto":
			# El seto se pinta como obstáculo encima; aquí va su base de hierba
			# con una sombra suave para que se asiente en el suelo.
			_dibujar_hierba(c, rect)
			draw_rect(rect, Color(0, 0, 0, 0.14))
		_:
			_dibujar_hierba(c, rect)
			if ambiente:
				_dibujar_matas_y_flores(rect, _hash_celda(c), false)


## Base de hierba con variación determinista por celda (y fallback vectorial).
func _dibujar_hierba(c: Vector2i, rect: Rect2) -> void:
	var tex := _tex_hierba
	var h := _hash_celda(c)
	if h % 11 == 0 and _tex_flores:
		tex = _tex_flores
	elif h % 5 == 0 and _tex_hierba_var:
		tex = _tex_hierba_var
	if tex:
		draw_texture_rect(tex, rect, false)
	else:
		var base := Color(0.125, 0.141, 0.18) if (c.x + c.y) % 2 == 0 else Color(0.149, 0.169, 0.216)
		draw_rect(rect, base)


## Matas de hierba y flores que se mecen. `denso` se usa en el terreno de flores.
func _dibujar_matas_y_flores(rect: Rect2, semilla: int, denso: bool) -> void:
	var lado := rect.size.x
	var cantidad := 3 if denso else 1
	for i in cantidad:
		var h := (semilla + i * 977) & 0x7fffffff
		# Punto determinista dentro de la celda y fase distinta por mata.
		var punto := rect.position + Vector2(
			0.18 + float(h % 64) / 100.0,
			0.5 + float((h >> 6) % 40) / 100.0
		) * lado
		var fase := _tiempo * 2.0 + float(h % 628) / 100.0
		if h % 3 == 0:
			_dibujar_flor(punto, lado * 0.8, fase, _color_flor(h))
		else:
			_dibujar_mata(punto, lado * 0.8, fase)


## Mata de tres briznas que se inclina con el viento.
func _dibujar_mata(centro: Vector2, tam: float, fase: float) -> void:
	var vaiven := sin(fase) * tam * 0.1
	var color := Color(0.33, 0.6, 0.28, 0.95)
	var ancho := maxf(1.0, tam * 0.05)
	for i in 3:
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
## Nunca se pinta sobre casas, agua, rocas, árboles ni setos.
func _dibujar_decoracion(c: Vector2i, rect: Rect2) -> void:
	var tipo := str(Mapas.tipo_en(c)["nombre"])
	if tipo == "Agua" or tipo == "Casa" or tipo == "Roca" or tipo == "Árbol" or tipo == "Seto":
		return
	var h := _hash_celda(c)
	var lado := rect.size.x
	# Matas y flores vectoriales que se mecen.
	if h % 5 == 1:
		_dibujar_mata(rect.position + _punto_celda(c, 11) * lado, lado * 0.85, _fase(c, 13))
	if h % 7 == 2:
		_dibujar_flor(
			rect.position + _punto_celda(c, 5) * lado,
			lado * 0.85,
			_fase(c, 7),
			_color_flor(h)
		)
	# Parches de textura pequeños: flores del tileset y arbustos del atlas.
	if h % 19 == 3 and _tex_flores:
		var tam := lado * 0.42
		draw_texture_rect(
			_tex_flores,
			Rect2(
				rect.position + _punto_celda(c, 17) * lado - Vector2(tam, tam) * 0.5,
				Vector2(tam, tam)
			),
			false,
			Color(1, 1, 1, 0.85)
		)
	if h % 31 == 4 and _atlas_rogue:
		var tam := lado * 0.5
		draw_texture_rect_region(
			_atlas_rogue,
			Rect2(
				rect.position + _punto_celda(c, 23) * lado - Vector2(tam, tam * 0.4),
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


func _dibujar_obstaculo(c: Vector2i, lado: float, origen: Vector2) -> void:
	var esquina := origen + Vector2(c) * lado
	var tipo := str(Mapas.tipo_en(c)["nombre"])
	var h := _hash_celda(c)
	match tipo:
		"Casa":
			_dibujar_casa(esquina, lado)
		"Roca":
			if h % 2 == 0 and _tex_roca_grande:
				draw_texture_rect(_tex_roca_grande, _rect_apoyado(esquina, lado, 0.8), false)
			elif _tex_roca:
				draw_texture_rect(_tex_roca, _rect_apoyado(esquina, lado, 0.72), false)
			else:
				draw_rect(Rect2(esquina, Vector2(lado, lado)).grow(-2.0), Color(0.3, 0.3, 0.34))
		"Seto":
			_dibujar_seto(esquina, lado, h)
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
				draw_texture_rect_region(_atlas_rogue, _rect_apoyado(esquina, lado, 1.05), region)
			elif _tex_roca:
				draw_texture_rect(_tex_roca, _rect_apoyado(esquina, lado, 0.72), false)
			else:
				draw_rect(Rect2(esquina, Vector2(lado, lado)).grow(-2.0), Color(0.235, 0.275, 0.345))


## Seto/arbusto verde: varias bolas superpuestas que se balancean con el viento.
func _dibujar_seto(esquina: Vector2, lado: float, semilla: int) -> void:
	var vaiven := 0.0
	if ambiente:
		vaiven = sin(_tiempo * 1.6 + float(semilla % 17)) * lado * 0.015
	# Sombra/base oscura para asentar el seto en la celda.
	draw_rect(
		Rect2(esquina + Vector2(lado * 0.08, lado * 0.42), Vector2(lado * 0.84, lado * 0.5)),
		Color(0.12, 0.24, 0.13)
	)
	for i in 5:
		var h := semilla + i * 53
		var cx := 0.18 + float(h % 64) / 100.0
		var cy := 0.42 + float((h >> 6) % 28) / 100.0
		var radio := lado * (0.16 + float((h >> 4) % 10) / 100.0)
		var col := Color(0.22, 0.45, 0.2) if i % 2 == 0 else Color(0.27, 0.52, 0.24)
		draw_circle(esquina + Vector2(cx * lado + vaiven, cy * lado), radio, col)
	# Brillo superior para dar volumen.
	draw_circle(
		esquina + Vector2(lado * 0.35 + vaiven, lado * 0.4),
		lado * 0.16,
		Color(0.35, 0.6, 0.3, 0.8)
	)


## Casa vectorial: pared, tejado y puerta. Se usa cuando el mapa marca "Casa".
func _dibujar_casa(esquina: Vector2, lado: float) -> void:
	var pared := Rect2(esquina + Vector2(lado * 0.14, lado * 0.4), Vector2(lado * 0.72, lado * 0.5))
	draw_rect(pared, Color(0.78, 0.62, 0.42))
	draw_rect(pared, Color(0.35, 0.26, 0.18), false, 2.0)
	var tejado := PackedVector2Array([
		esquina + Vector2(lado * 0.06, lado * 0.42),
		esquina + Vector2(lado * 0.5, lado * 0.1),
		esquina + Vector2(lado * 0.94, lado * 0.42),
	])
	draw_colored_polygon(tejado, Color(0.62, 0.24, 0.2))
	var puerta := Rect2(esquina + Vector2(lado * 0.41, lado * 0.62), Vector2(lado * 0.18, lado * 0.28))
	draw_rect(puerta, Color(0.3, 0.2, 0.14))


# =====================================================================
# Personajes
# =====================================================================

func _dibujar_jugador(fuente: Font, lado: float, origen: Vector2) -> void:
	var pos := _centro_jugador()
	var centro := origen + (pos + Vector2(0.5, 0.5)) * lado
	if not _visible(centro, lado):
		return
	_dibujar_sombra(centro, lado)
	if _tex_jugador:
		var region := Rect2(_frame * TAM_JUGADOR, 0, TAM_JUGADOR, TAM_JUGADOR)
		draw_texture_rect_region(_tex_jugador, _rect_cuadrado(centro, lado * 1.25), region)
	else:
		draw_circle(centro, lado * 0.32, COLOR_JUGADOR)
		draw_string(
			fuente,
			centro + Vector2(-lado * 0.5, lado * 0.14),
			"TÚ",
			HORIZONTAL_ALIGNMENT_CENTER,
			lado,
			int(lado * 0.26),
			COLOR_TEXTO
		)


func _dibujar_enemigo(indice: int, e: Dictionary, fuente: Font, lado: float, origen: Vector2) -> void:
	if int(e["hp"]) <= 0:
		return
	var cpos: Vector2i = e["pos"]
	var pos := Vector2(cpos)
	if usar_visuales and enemigos_visuales.has(indice):
		pos = enemigos_visuales[indice]
	var centro := origen + (pos + Vector2(0.5, 0.5)) * lado
	if not _visible(centro, lado):
		return
	var tex: Texture2D = null
	if not _tex_enemigos.is_empty():
		tex = _tex_enemigos[indice % _tex_enemigos.size()]
	_dibujar_sombra(centro, lado)
	if tex:
		var region := Rect2(_frame * TAM_MONSTRUO, 0, TAM_MONSTRUO, TAM_MONSTRUO)
		draw_texture_rect_region(tex, _rect_cuadrado(centro, lado * 0.95), region)
	else:
		draw_circle(centro, lado * 0.30, COLOR_ENEMIGO)
		draw_string(
			fuente,
			centro + Vector2(-lado * 0.5, lado * 0.1),
			"E%d" % (indice + 1),
			HORIZONTAL_ALIGNMENT_CENTER,
			lado,
			int(lado * 0.24),
			COLOR_TEXTO
		)
	# Barra de vida (se mantiene siempre, con o sin sprites).
	var ratio := clampf(float(e["hp"]) / float(e["hp_max"]), 0.0, 1.0)
	var barra := Rect2(
		origen + (pos + Vector2(0.12, 0.8)) * lado,
		Vector2(lado * 0.76, lado * 0.1)
	)
	draw_rect(barra, Color(0.23, 0.11, 0.11))
	draw_rect(Rect2(barra.position, Vector2(barra.size.x * ratio, barra.size.y)), Color(0.88, 0.39, 0.39))


## NPC del pueblo: marcador dorado con un "!" para indicar que se puede hablar.
func _dibujar_npc(npc: Dictionary, fuente: Font, lado: float, origen: Vector2) -> void:
	var pos := Vector2(npc["pos"])
	var centro := origen + (pos + Vector2(0.5, 0.5)) * lado
	if not _visible(centro, lado):
		return
	_dibujar_sombra(centro, lado)
	draw_circle(centro, lado * 0.3, Color(0.85, 0.72, 0.35))
	draw_circle(centro, lado * 0.3, Color(0.35, 0.28, 0.12), false, 2.0)
	draw_string(
		fuente,
		centro + Vector2(-lado * 0.5, lado * 0.14),
		"!",
		HORIZONTAL_ALIGNMENT_CENTER,
		lado,
		int(lado * 0.4),
		Color(0.15, 0.12, 0.05)
	)


# =====================================================================
# Minimapa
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
		"Hierba":
			return Color(0.36, 0.58, 0.32)  # verde
		_:
			return Color(0.36, 0.58, 0.32)  # desconocido: verde hierba


## Zona del mundo que se ve ahora en el tablero, en coordenadas de celda.
func _rect_visible_mundo(lado: float, origen: Vector2) -> Rect2:
	if lado <= 0.0:
		return Rect2()
	var x0 := clampf(-origen.x / lado, 0.0, float(Mapas.ANCHO))
	var y0 := clampf(-origen.y / lado, 0.0, float(Mapas.ALTO))
	var x1 := clampf((size.x - origen.x) / lado, 0.0, float(Mapas.ANCHO))
	var y1 := clampf((size.y - origen.y) / lado, 0.0, float(Mapas.ALTO))
	return Rect2(x0, y0, maxf(0.0, x1 - x0), maxf(0.0, y1 - y0))


## Pinta el minimapa completo: terreno cacheado, área visible, enemigos vivos
## y jugador. Solo se llama con seguir_jugador activo (exploración).
func _dibujar_minimapa(lado_tablero: float, origen_tablero: Vector2) -> void:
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
	var zona_visible := _rect_visible_mundo(lado_tablero, origen_tablero)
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


## Sombra elíptica bajo el personaje (se dibuja achatada sin deformar el sprite).
func _dibujar_sombra(centro: Vector2, lado: float) -> void:
	draw_set_transform(centro + Vector2(0, lado * 0.3), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, lado * 0.22, Color(0, 0, 0, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Rectángulo cuadrado apoyado en la base de la celda (para árboles y rocas).
func _rect_apoyado(esquina: Vector2, lado: float, escala: float) -> Rect2:
	var tam := lado * escala
	return Rect2(esquina + Vector2((lado - tam) * 0.5, lado - tam), Vector2(tam, tam))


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


func _celda_en(p: Vector2) -> Vector2i:
	var lado := _lado()
	if lado <= 0.0:
		return Vector2i(-1, -1)
	var rel := p - _origen()
	if rel.x < 0.0 or rel.y < 0.0:
		return Vector2i(-1, -1)
	var c := Vector2i(int(rel.x / lado), int(rel.y / lado))
	if c.x >= Mapas.ANCHO or c.y >= Mapas.ALTO:
		return Vector2i(-1, -1)
	return c
