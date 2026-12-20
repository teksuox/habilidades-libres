extends Control

## Prototipo de combate táctico con habilidades libres (sin clases).
## Todo el estado del juego vive aquí; Tablero solo dibuja y Datos define las reglas.

const Datos = preload("res://scripts/datos.gd")
const Tablero = preload("res://scripts/tablero.gd")
const Mapas = preload("res://scripts/mapas.gd")
const Aptitudes = preload("res://scripts/aptitudes.gd")
const Progresion = preload("res://scripts/progresion.gd")
const Personajes = preload("res://scripts/personajes.gd")
const Configuracion = preload("res://scripts/configuracion.gd")
const Npcs = preload("res://scripts/npcs.gd")

const MIN_HABILIDADES := 2
## Velocidad de exploración en celdas por segundo (el deslizador del pueblo la ajusta).
const VELOCIDAD_CELDAS := 4.0
## Velocidad con la que vagan los monstruos dentro de su zona.
const VELOCIDAD_ERRANTE := 1.6
## LOD de los monstruos del mundo por distancia Manhattan al jugador (celdas).
## Cerca (< 8): IA completa, movimiento y animación normal. Media (8-16): la IA
## se actualiza a la mitad de frecuencia. Lejos (> 16): suspendida por completo
## (conserva posición, vida, zona y estado; se reactiva al acercarse).
const LOD_RADIO_CERCA := 8
const LOD_RADIO_MEDIA := 16
const LOD_ACTIVA := 0
const LOD_PARCIAL := 1
const LOD_SUSPENDIDA := 2
# Marco 9-patch opcional para el panel lateral (se ignora si falta el asset).
const RUTA_MARCO_PANEL := "res://assets/fantasy-ui-borders/PNG/Default/Border/panel-border-001.png"

## Identidad de las zonas del mundo: id -> nombre propio inventado.
## El reparto por cuadrantes lo hace `_zona_en` con Mapas.ANCHO/ALTO.
const NOMBRES_ZONA := {
	"ciudad": "Ciudad de Amara",
	"bosque": "Bosque de Musgo",
	"desierto": "Dunas Ardientes",
	"pantano": "Ciénaga Gris",
	"nieve": "Cumbres Heladas",
}

## Enemigos temáticos por zona: nombre, vida, daño, alcance y movimiento.
## Ojo: el primer spawn de ENEMIGOS_INICIO cae en el bosque y la prueba de humo
## comprueba 45 - 15 = 30 de vida tras Chispa, así que el lobo conserva 45.
const TIPOS_ENEMIGO := {
	"ciudad": {"nombre": "Muñeco de entrenamiento", "hp": 45, "danio": 6, "alcance": 3, "movimiento": 2},
	"bosque": {"nombre": "Lobo de musgo", "hp": 45, "danio": 6, "alcance": 2, "movimiento": 3},
	"desierto": {"nombre": "Gólem de arena", "hp": 60, "danio": 8, "alcance": 2, "movimiento": 1},
	"pantano": {"nombre": "Sapo de ciénaga", "hp": 40, "danio": 5, "alcance": 3, "movimiento": 2},
	"nieve": {"nombre": "Yeti de las cumbres", "hp": 55, "danio": 9, "alcance": 2, "movimiento": 2},
}

# --- Selección / páginas de personaje ---
var paginas: Array = []
var pagina_actual := 0
var botones_seleccion: Dictionary = {}
var botones_aptitud: Dictionary = {}
var raiz_seleccion: Control
var etiqueta_pagina: Label
var etiqueta_puntos: Label
var etiqueta_aptitudes: Label
var etiqueta_sinergias: Label
var boton_comenzar: Button

# --- Creación de personaje ---
var raiz_creacion: Control
var pantalla_creacion: Control

# --- Combate ---
var raiz_combate: Control
var tablero
var jugador: Dictionary = {}
var enemigos: Array = []
var obstaculos: Dictionary = {}
var turno := "jugador"
var ronda := 1
var hechizo_activo := ""
var laboratorio := false
var procesando := false
var terminado := false
var hover := Vector2i(-1, -1)

# --- Pueblo / exploración ---
var raiz_pueblo: Control
var raiz_dialogo: Control
var mundo_pos := Vector2i.ZERO
var mundo_enemigos: Array = []
var mundo_npcs: Array = []
var combate_indices: Array = []
## Posición continua del jugador en coordenadas de celda (puede estar entre dos
## casillas); `mundo_pos` es su celda lógica y la que usan las reglas.
var _pos_continua := Vector2.ZERO
## Waypoints pendientes de la ruta BFS actual del jugador.
var _camino: Array = []
## Hay un destino nuevo esperando a recalcularse al llegar a la siguiente casilla.
var _recalcular_pendiente := false
## Posiciones continuas de cada enemigo (índice -> Vector2 en celdas).
var _enemigos_visual: Dictionary = {}
## Ruta pendiente de cada enemigo (índice -> Array de celdas).
var _enemigos_camino: Dictionary = {}
## Tiempo de descanso antes de elegir un nuevo objetivo de vagabundeo.
var _enemigos_espera: Dictionary = {}
## Tiempo acumulado de cada monstruo de distancia media: su IA corre a la mitad
## de frecuencia pero con el delta completo, así la velocidad no cambia.
var _enemigos_dt: Dictionary = {}
## Alterna en cada fotograma: los monstruos medios piensan en uno de cada dos.
var _lod_mitad := false
var _destino := Vector2i(-1, -1)
var _raton_presionado := false
## Última celda lógica que conoce el movimiento. Si `mundo_pos` difiere es que
## alguien lo cambió desde fuera (prueba, teletransporte, reinicio) y hay que
## resincronizar la posición visual; el movimiento normal la mantiene al día.
var _celda_logica_vista := Vector2i.ZERO
## Zona actual del jugador (id de NOMBRES_ZONA) para el HUD y el registro.
var _zona_actual := ""
## Vida conservada entre combates; -1 = sin heridas (empieza con la máxima).
## La Sanadora del pueblo la restaura.
var vida_guardada := -1
## Velocidad de desplazamiento en celdas/segundo (deslizador del pueblo).
var velocidad_celdas := VELOCIDAD_CELDAS
var _tiempo_fps := 0.0

var lbl_estado: Label
var lbl_stats: Label
var lbl_fps: Label
var lbl_diagnostico: Label
var caja_habilidades: VBoxContainer
var botones_habilidad: Dictionary = {}
var registro: RichTextLabel
var boton_turno: Button
var check_lab: CheckBox
var capa_fin: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fondo := ColorRect.new()
	fondo.color = Color(0.08, 0.09, 0.12)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)
	paginas.append(_nueva_pagina())
	_construir_creacion()


## Mueve al jugador de forma continua y hace vagar a los monstruos por sus zonas.
func _process(delta: float) -> void:
	if raiz_pueblo == null or tablero == null:
		return
	# Si se suelta el clic fuera del tablero, deja de seguir al ratón.
	if _raton_presionado and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_raton_presionado = false

	# Solo un cambio externo de `mundo_pos` resincroniza la posición visual.
	# El movimiento normal actualiza `_celda_logica_vista` al pisar cada celda,
	# así que una parada a mitad de camino conserva su posición continua.
	if mundo_pos != _celda_logica_vista:
		_pos_continua = Vector2(mundo_pos)
		_celda_logica_vista = mundo_pos
		_destino = Vector2i(-1, -1)
		_camino = []
		_recalcular_pendiente = false

	if _destino.x >= 0:
		_mover_jugador_continuo(delta)

	# La cámara del tablero sigue la posición continua, no la casilla.
	tablero.jugador_visual = _pos_continua

	_actualizar_enemigos_errantes(delta)
	tablero.enemigos_visuales = _enemigos_visual

	# Contador de FPS y línea de diagnóstico (se refresca 4 veces por segundo).
	_tiempo_fps += delta
	if _tiempo_fps >= 0.25:
		_tiempo_fps = 0.0
		_actualizar_diagnostico()
	_comprobar_zona()


# =====================================================================
# Creación de personaje
# =====================================================================

func _construir_creacion() -> void:
	_descartar_seleccion()
	if raiz_creacion:
		raiz_creacion.queue_free()
	raiz_creacion = null

	raiz_creacion = preload("res://escenas/creacion_personaje.tscn").instantiate()
	add_child(raiz_creacion)
	pantalla_creacion = raiz_creacion

	pantalla_creacion.continuar.connect(_ir_a_pueblo)
	pantalla_creacion.pagina_cambiada.connect(_cambiar_pagina)
	pantalla_creacion.pagina_nueva.connect(_nueva_pagina_ui)
	pantalla_creacion.pagina_duplicada.connect(_duplicar_pagina)
	pantalla_creacion.pagina_borrada.connect(_borrar_pagina)
	pantalla_creacion.nombre_editado.connect(_on_nombre_editado)
	pantalla_creacion.apariencia_elegida.connect(_on_apariencia_elegida)
	pantalla_creacion.actualizar(_pagina(), pagina_actual, paginas.size())


func _crear_barra_paginas(columna: VBoxContainer) -> void:
	var barra_paginas := HBoxContainer.new()
	barra_paginas.add_theme_constant_override("separation", 6)
	columna.add_child(barra_paginas)

	var anterior := Button.new()
	anterior.text = "◀"
	anterior.pressed.connect(_cambiar_pagina.bind(-1))
	barra_paginas.add_child(anterior)

	etiqueta_pagina = Label.new()
	etiqueta_pagina.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	etiqueta_pagina.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	barra_paginas.add_child(etiqueta_pagina)

	var siguiente := Button.new()
	siguiente.text = "▶"
	siguiente.pressed.connect(_cambiar_pagina.bind(1))
	barra_paginas.add_child(siguiente)

	var nueva := Button.new()
	nueva.text = "Nueva"
	nueva.pressed.connect(_nueva_pagina_ui)
	barra_paginas.add_child(nueva)

	var duplicar := Button.new()
	duplicar.text = "Duplicar"
	duplicar.pressed.connect(_duplicar_pagina)
	barra_paginas.add_child(duplicar)

	var borrar := Button.new()
	borrar.text = "Borrar"
	borrar.pressed.connect(_borrar_pagina)
	barra_paginas.add_child(borrar)


func _on_nombre_editado(texto: String) -> void:
	if texto.strip_edges() == "":
		_pagina()["nombre"] = "Personaje %d" % (pagina_actual + 1)
	else:
		_pagina()["nombre"] = texto


func _on_apariencia_elegida(id: String) -> void:
	_pagina()["apariencia"] = id
	pantalla_creacion.actualizar(_pagina(), pagina_actual, paginas.size())


func _ir_a_build() -> void:
	_cerrar_dialogo()
	_descartar_creacion()
	_construir_seleccion()


func _cerrar_build() -> void:
	_descartar_seleccion()


func _ir_a_creacion() -> void:
	_cerrar_dialogo()
	_descartar_combate()
	_descartar_pueblo()
	_descartar_seleccion()
	_construir_creacion()


func _descartar_creacion() -> void:
	if raiz_creacion:
		raiz_creacion.visible = false
		raiz_creacion.queue_free()
	raiz_creacion = null
	pantalla_creacion = null


func _descartar_seleccion() -> void:
	if raiz_seleccion:
		raiz_seleccion.visible = false
		raiz_seleccion.queue_free()
	raiz_seleccion = null
	botones_seleccion = {}
	botones_aptitud = {}
	etiqueta_pagina = null
	etiqueta_puntos = null
	etiqueta_aptitudes = null
	etiqueta_sinergias = null
	boton_comenzar = null


func _reconstruir_pantalla() -> void:
	if raiz_creacion:
		_construir_creacion()
	else:
		_construir_seleccion()


# =====================================================================
# Selección de habilidades (sin clases)
# =====================================================================

func _construir_seleccion() -> void:
	_descartar_seleccion()

	raiz_seleccion = Control.new()
	raiz_seleccion.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(raiz_seleccion)

	# Velo oscuro: la caja se abre encima del mundo sin sustituirlo.
	var velo := ColorRect.new()
	velo.color = Color(0, 0, 0, 0.55)
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	raiz_seleccion.add_child(velo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz_seleccion.add_child(centro)

	var caja := PanelContainer.new()
	caja.custom_minimum_size = Vector2(1100, 700)
	caja.add_theme_stylebox_override("panel", _estilo_caja())
	centro.add_child(caja)

	var margen := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 18)
	caja.add_child(margen)

	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 10)
	margen.add_child(columna)

	var titulo := Label.new()
	titulo.text = "Habilidades y aptitudes"
	titulo.add_theme_font_size_override("font_size", 24)
	columna.add_child(titulo)

	var subtitulo := Label.new()
	subtitulo.text = "Empiezas con 2 habilidades y ganas ranuras al subir de nivel (hasta 6). Cada nivel da 1 punto de aptitud: vida, elementos, PA, PM..."
	subtitulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitulo.modulate = Color(0.78, 0.81, 0.9)
	columna.add_child(subtitulo)

	# --- Páginas de personaje (como los slots de Wakfu) ---
	_crear_barra_paginas(columna)

	# --- Base del personaje y nivel ---
	var barra_nivel := HBoxContainer.new()
	barra_nivel.add_theme_constant_override("separation", 6)
	columna.add_child(barra_nivel)

	var lbl_base := Label.new()
	lbl_base.text = "Personaje genérico · sin clases"
	lbl_base.modulate = Color(0.78, 0.81, 0.9)
	barra_nivel.add_child(lbl_base)

	var subir := Button.new()
	subir.text = "Subir nivel"
	subir.pressed.connect(_subir_nivel)
	barra_nivel.add_child(subir)

	var redistribuir := Button.new()
	redistribuir.text = "Redistribuir aptitudes"
	redistribuir.pressed.connect(_redistribuir)
	barra_nivel.add_child(redistribuir)

	etiqueta_puntos = Label.new()
	columna.add_child(etiqueta_puntos)

	etiqueta_sinergias = Label.new()
	etiqueta_sinergias.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etiqueta_sinergias.modulate = Color(0.85, 0.75, 0.45)
	columna.add_child(etiqueta_sinergias)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columna.add_child(scroll)

	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 14)
	scroll.add_child(lista)

	for escuela in Datos.ESCUELAS.keys():
		var escuela_datos: Dictionary = Datos.ESCUELAS[escuela]
		var titulo_escuela := Label.new()
		titulo_escuela.text = str(escuela_datos["nombre"])
		titulo_escuela.add_theme_color_override("font_color", Color(escuela_datos["color"]))
		titulo_escuela.add_theme_font_size_override("font_size", 18)
		lista.add_child(titulo_escuela)

		var grilla := GridContainer.new()
		grilla.columns = 3
		grilla.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grilla.add_theme_constant_override("h_separation", 8)
		grilla.add_theme_constant_override("v_separation", 8)
		lista.add_child(grilla)

		for h in Datos.HECHIZOS:
			if str(h["escuela"]) != str(escuela):
				continue
			var boton := Button.new()
			boton.toggle_mode = true
			boton.custom_minimum_size = Vector2(0, 92)
			boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			boton.text = _texto_habilidad(h)
			boton.tooltip_text = str(h["desc"])
			boton.alignment = HORIZONTAL_ALIGNMENT_LEFT
			boton.toggled.connect(_on_habilidad_toggled.bind(str(h["id"])))
			if _pagina()["habilidades"].has(str(h["id"])):
				boton.set_pressed_no_signal(true)
			grilla.add_child(boton)
			botones_seleccion[str(h["id"])] = boton

	var panel_aptitudes := VBoxContainer.new()
	panel_aptitudes.add_theme_constant_override("separation", 4)
	columna.add_child(panel_aptitudes)

	etiqueta_aptitudes = Label.new()
	panel_aptitudes.add_child(etiqueta_aptitudes)

	var lbl_apt_base := Label.new()
	lbl_apt_base.text = "Aptitudes base"
	panel_aptitudes.add_child(lbl_apt_base)
	var grilla_base := GridContainer.new()
	grilla_base.columns = 3
	grilla_base.add_theme_constant_override("h_separation", 12)
	panel_aptitudes.add_child(grilla_base)
	_crear_filas_aptitud(grilla_base, Aptitudes.de_grupo("base"))

	var lbl_apt_elementos := Label.new()
	lbl_apt_elementos.text = "Maestrías elementales"
	panel_aptitudes.add_child(lbl_apt_elementos)
	var grilla_elementos := GridContainer.new()
	grilla_elementos.columns = 3
	grilla_elementos.add_theme_constant_override("h_separation", 12)
	panel_aptitudes.add_child(grilla_elementos)
	_crear_filas_aptitud(grilla_elementos, Aptitudes.de_grupo("elemento"))

	var pie := HBoxContainer.new()
	pie.add_theme_constant_override("separation", 8)
	columna.add_child(pie)

	var pista := Label.new()
	pista.text = "Mínimo %d habilidades. Sin prerrequisitos: el límite son las ranuras de tu nivel." % MIN_HABILIDADES
	pista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pie.add_child(pista)

	var editar := Button.new()
	editar.text = "← Editar personaje"
	editar.pressed.connect(_ir_a_creacion)
	pie.add_child(editar)

	var limpiar := Button.new()
	limpiar.text = "Limpiar"
	limpiar.pressed.connect(_limpiar_seleccion)
	pie.add_child(limpiar)

	boton_comenzar = Button.new()
	boton_comenzar.text = "Cerrar"
	boton_comenzar.pressed.connect(_cerrar_build)
	pie.add_child(boton_comenzar)

	_actualizar_puntos()


func _texto_habilidad(h: Dictionary) -> String:
	var escuela: Dictionary = Datos.ESCUELAS[str(h["escuela"])]
	return "%s\n%s · %d PA · Nivel %d\nAlcance %d-%d" % [
		str(h["nombre"]), str(escuela["nombre"]), int(h["pa"]), int(h["nivel"]),
		int(h["rango_min"]), int(h["rango_max"]),
	]


func _nueva_pagina(nombre := "") -> Dictionary:
	return {
		"nombre": nombre if nombre != "" else "Personaje %d" % (paginas.size() + 1),
		"apariencia": "male_01",
		"nivel": 1,
		"xp": 0,
		"habilidades": [],
		"aptitudes": {},
	}


func _pagina() -> Dictionary:
	return paginas[pagina_actual]


func _ranuras() -> int:
	return Progresion.ranuras_en(int(_pagina()["nivel"]))


func _apt(id: String) -> int:
	return int((_pagina()["aptitudes"] as Dictionary).get(id, 0))


func _gastados_aptitudes() -> int:
	var total := 0
	var apts: Dictionary = _pagina()["aptitudes"]
	for id in apts:
		total += int(Aptitudes.por_id(str(id))["coste"]) * int(apts[id])
	return total


func _puntos_libres() -> int:
	return Progresion.puntos_totales(int(_pagina()["nivel"])) - _gastados_aptitudes()


func _crear_filas_aptitud(grilla: GridContainer, lista_apt: Array) -> void:
	for a in lista_apt:
		var id := str(a["id"])
		var fila := HBoxContainer.new()
		var etiqueta := Label.new()
		etiqueta.text = str(a["nombre"])
		etiqueta.custom_minimum_size = Vector2(120, 0)
		etiqueta.tooltip_text = "%s (coste %d por nivel)" % [str(a["desc"]), int(a["coste"])]
		if Datos.ESCUELAS.has(id):
			etiqueta.add_theme_color_override("font_color", Color(Datos.ESCUELAS[id]["color"]))
		fila.add_child(etiqueta)
		var menos := Button.new()
		menos.text = "-"
		menos.pressed.connect(_cambiar_aptitud.bind(id, -1))
		fila.add_child(menos)
		var valor := Label.new()
		valor.custom_minimum_size = Vector2(24, 0)
		valor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fila.add_child(valor)
		var mas := Button.new()
		mas.text = "+"
		mas.pressed.connect(_cambiar_aptitud.bind(id, 1))
		fila.add_child(mas)
		grilla.add_child(fila)
		botones_aptitud[id] = {"valor": valor, "menos": menos, "mas": mas}


func _on_habilidad_toggled(activado: bool, id: String) -> void:
	var habilidades: Array = _pagina()["habilidades"]
	if activado:
		if habilidades.size() >= _ranuras():
			botones_seleccion[id].set_pressed_no_signal(false)
			etiqueta_puntos.text = "Ranuras llenas (%d): sube de nivel para desbloquear más." % _ranuras()
			return
		if not habilidades.has(id):
			habilidades.append(id)
	else:
		habilidades.erase(id)
	_actualizar_puntos()


func _cambiar_aptitud(id: String, delta: int) -> void:
	var datos := Aptitudes.por_id(id)
	var nuevo := _apt(id) + delta
	if nuevo < 0 or nuevo > int(datos["max"]):
		return
	if delta > 0 and _puntos_libres() < int(datos["coste"]):
		return
	var apts: Dictionary = _pagina()["aptitudes"]
	if nuevo == 0:
		apts.erase(id)
	else:
		apts[id] = nuevo
	_actualizar_puntos()


func _actualizar_puntos() -> void:
	if etiqueta_puntos == null:
		return
	var p := _pagina()
	var nivel := int(p["nivel"])
	var habilidades: Array = p["habilidades"]
	etiqueta_pagina.text = "%s · Nivel %d · XP %d/%d" % [
		str(p["nombre"]), nivel, int(p["xp"]), Progresion.xp_para_subir(nivel),
	]
	etiqueta_puntos.text = "Habilidades: %d / %d ranuras   ·   Aptitudes: %d puntos libres" % [
		habilidades.size(), _ranuras(), _puntos_libres(),
	]
	for id in botones_seleccion:
		var boton: Button = botones_seleccion[id]
		var elegido := habilidades.has(id)
		boton.disabled = not elegido and habilidades.size() >= _ranuras()
	_actualizar_aptitudes()
	_actualizar_sinergias()


func _actualizar_aptitudes() -> void:
	for id in botones_aptitud:
		var fila: Dictionary = botones_aptitud[id]
		var nivel := _apt(str(id))
		var datos := Aptitudes.por_id(str(id))
		fila["valor"].text = str(nivel)
		fila["menos"].disabled = nivel <= 0
		fila["mas"].disabled = nivel >= int(datos["max"]) or _puntos_libres() < int(datos["coste"])


func _cambiar_pagina(delta: int) -> void:
	pagina_actual = clampi(pagina_actual + delta, 0, paginas.size() - 1)
	_reconstruir_pantalla()


func _nueva_pagina_ui() -> void:
	paginas.append(_nueva_pagina())
	pagina_actual = paginas.size() - 1
	_reconstruir_pantalla()


func _duplicar_pagina() -> void:
	var copia: Dictionary = _pagina().duplicate(true)
	copia["nombre"] = str(copia["nombre"]) + " (copia)"
	paginas.append(copia)
	pagina_actual = paginas.size() - 1
	_reconstruir_pantalla()


func _borrar_pagina() -> void:
	if paginas.size() <= 1:
		return
	paginas.remove_at(pagina_actual)
	pagina_actual = clampi(pagina_actual, 0, paginas.size() - 1)
	_reconstruir_pantalla()


func _subir_nivel() -> void:
	var p := _pagina()
	p["nivel"] = int(p["nivel"]) + 1
	_construir_seleccion()


func _redistribuir() -> void:
	_pagina()["aptitudes"] = {}
	_construir_seleccion()


func _escuelas_seleccionadas() -> Dictionary:
	var escuelas := {}
	for id in _pagina()["habilidades"]:
		escuelas[str(_hechizo(str(id))["escuela"])] = true
	return escuelas


func _sinergias_activas() -> Array:
	var escuelas := _escuelas_seleccionadas()
	var activas: Array = []
	for s in Datos.SINERGIAS:
		var cumple := true
		for e in s["escuelas"]:
			if not escuelas.has(str(e)):
				cumple = false
				break
		if cumple:
			activas.append(s)
	return activas


func _actualizar_sinergias() -> void:
	if etiqueta_sinergias == null:
		return
	var activas := _sinergias_activas()
	if activas.is_empty():
		etiqueta_sinergias.text = "Sinergias: ninguna activa. Combina escuelas (p. ej. Fuego + Aire) para desbloquear bonificaciones."
		return
	var partes: Array = []
	for s in activas:
		partes.append("%s (%s)" % [str(s["nombre"]), str(s["desc"])])
	etiqueta_sinergias.text = "Sinergias activas: " + " · ".join(PackedStringArray(partes))


func _bono_danio() -> float:
	var bono := 0.0
	for s in _sinergias_activas():
		if str(s["efecto"]) in ["danio", "mixta"]:
			bono += float(s["valor"])
	return bono


func _bono_cura() -> float:
	var bono := 0.0
	for s in _sinergias_activas():
		if str(s["efecto"]) in ["cura", "mixta"]:
			bono += float(s["valor"])
	return bono


func _limpiar_seleccion() -> void:
	_pagina()["habilidades"] = []
	_pagina()["aptitudes"] = {}
	_construir_seleccion()


# =====================================================================
# Inicio y fin del combate
# =====================================================================

func _iniciar_combate_con(indice: int) -> void:
	var p := _pagina()
	var habilidades: Array = p["habilidades"]
	if habilidades.size() < MIN_HABILIDADES or indice < 0 or indice >= mundo_enemigos.size():
		if habilidades.size() < MIN_HABILIDADES:
			_log("Necesitas al menos %d habilidades: habla con el Maestro del pueblo." % MIN_HABILIDADES)
		return
	_descartar_combate()
	_descartar_creacion()
	_descartar_seleccion()
	_descartar_pueblo()

	var objetivo: Dictionary = mundo_enemigos[indice]
	combate_indices = [indice]
	for i in mundo_enemigos.size():
		if i != indice and _distancia(mundo_enemigos[i]["pos"], objetivo["pos"]) <= 3:
			combate_indices.append(i)

	var vida := int(Configuracion.STATS_BASE["hp"]) + _apt("vida") * int(Aptitudes.por_id("vida")["valor"])
	# Conserva las heridas del combate anterior (la Sanadora del pueblo cura).
	if vida_guardada >= 0:
		vida = clampi(vida_guardada, 1, vida)
	var pa_max := int(Configuracion.STATS_BASE["pa"]) + _apt("pa")
	var pm_max := int(Configuracion.STATS_BASE["pm"]) + _apt("pm")
	var maestrias_combate := {}
	for a in Aptitudes.APTITUDES:
		if str(a["grupo"]) == "elemento":
			maestrias_combate[str(a["id"])] = _apt(str(a["id"])) * int(a["valor"])

	jugador = {
		"pos": mundo_pos,
		"hp": vida,
		"hp_max": vida,
		"pa": pa_max,
		"pa_max": pa_max,
		"pm": pm_max,
		"pm_max": pm_max,
		"escudo": int(Configuracion.STATS_BASE["escudo"]),
		"hechizos": habilidades.duplicate(),
		"maestrias": maestrias_combate,
		"alcance": _apt("alcance"),
		"armadura": _apt("armadura"),
	}
	var sinergias := _sinergias_activas()
	for s in sinergias:
		match str(s["efecto"]):
			"pm":
				jugador["pm_max"] = int(jugador["pm_max"]) + int(s["valor"])
			"pa":
				jugador["pa_max"] = int(jugador["pa_max"]) + int(s["valor"])
			"escudo":
				jugador["escudo"] = int(jugador["escudo"]) + int(s["valor"])
	jugador["pa"] = jugador["pa_max"]
	jugador["pm"] = jugador["pm_max"]

	obstaculos = Mapas.celdas_bloqueadas()
	enemigos = []
	for i in combate_indices:
		var e: Dictionary = mundo_enemigos[i]
		enemigos.append({
			"nombre": str(e["nombre"]),
			"pos": e["pos"],
			"hp": int(e["hp"]),
			"hp_max": int(e["hp_max"]),
			"danio": int(e["danio"]),
			"alcance": int(e["alcance"]),
			"movimiento": int(e["movimiento"]),
		})
	turno = "jugador"
	ronda = 1
	hechizo_activo = ""
	laboratorio = false
	procesando = false
	terminado = false
	hover = Vector2i(-1, -1)

	_construir_combate()
	for s in sinergias:
		_log("[color=#d8b94a]Sinergia:[/color] %s (%s)." % [str(s["nombre"]), str(s["desc"])])
	_log("[color=#d8b94a]%s:[/color] combate contra %s." % [_nombre_zona(mundo_pos), str(objetivo["nombre"])])
	_log("[color=#8fb7ff]Ronda 1:[/color] tu turno. Elige un hechizo o haz clic en una casilla azul para moverte.")


func _descartar_combate() -> void:
	if raiz_combate:
		raiz_combate.visible = false
		raiz_combate.queue_free()
	raiz_combate = null
	tablero = null
	lbl_estado = null
	lbl_stats = null
	caja_habilidades = null
	botones_habilidad = {}
	registro = null
	boton_turno = null
	check_lab = null
	capa_fin = null


func _volver_a_seleccion() -> void:
	_descartar_combate()
	_construir_seleccion()


# =====================================================================
# Pueblo / exploración
# =====================================================================

func _ir_a_pueblo() -> void:
	_cerrar_dialogo()
	_descartar_combate()
	_descartar_creacion()
	_descartar_seleccion()
	_descartar_pueblo()
	if mundo_enemigos.is_empty():
		_reiniciar_mundo()
	_construir_pueblo()


func _reiniciar_mundo() -> void:
	mundo_enemigos = []
	mundo_pos = Mapas.JUGADOR_INICIO
	_zona_actual = ""
	# Roster de NPCs (un maestro por escuela + Maestro de habilidades) en la plaza.
	var ocupadas := Mapas.celdas_bloqueadas()
	ocupadas[Mapas.JUGADOR_INICIO] = true
	mundo_npcs = Npcs.colocar_en_plaza(ocupadas)
	for npc in mundo_npcs:
		ocupadas[npc["pos"]] = true
	# Extras: Sanadora y Guía en el primer hueco libre.
	var sanadora := {
		"nombre": "Sanadora",
		"tipo": "sanadora",
		"archivo": "res://assets/pipoya/npcs/npc_sanadora.png",
	}
	sanadora["pos"] = _hueco_cercano(Mapas.JUGADOR_INICIO, ocupadas)
	ocupadas[sanadora["pos"]] = true
	mundo_npcs.append(sanadora)
	var guia := {
		"nombre": "Guía",
		"tipo": "guia",
		"archivo": "res://assets/pipoya/npcs/npc_guia.png",
		"mensaje": "Leyenda de la isla: NO %s · NE %s · SO %s · SE %s · Centro %s." % [
			NOMBRES_ZONA["bosque"], NOMBRES_ZONA["desierto"], NOMBRES_ZONA["pantano"],
			NOMBRES_ZONA["nieve"], NOMBRES_ZONA["ciudad"],
		],
	}
	guia["pos"] = _hueco_cercano(Mapas.JUGADOR_INICIO, ocupadas)
	ocupadas[guia["pos"]] = true
	mundo_npcs.append(guia)
	# Villanos decorativos: pícaros, guardias, mascotas callejeras y tahúres
	# repartidos por la ciudad. Se anclan a puntos transitables de la plaza y del
	# mercado y cada uno toma el primer hueco libre a su alrededor sin pisar al
	# jugador, a los maestros, a la Sanadora, a la Guía ni los spawns de enemigos
	# (que se crean más abajo en esta misma función).
	for spawn in Mapas.ENEMIGOS_INICIO:
		ocupadas[spawn] = true
	var anclas_villanos := [
		Vector2i(40, 30),  # Plaza Mayor (fuente-estatua)
		Vector2i(52, 39),  # Mercado Mayor
		Vector2i(30, 23),  # Plaza de los Maestros
		Vector2i(40, 14),  # avenida norte
		Vector2i(40, 45),  # avenida sur
		Vector2i(20, 30),  # avenida oeste
		Vector2i(58, 30),  # avenida este
		Vector2i(36, 34),  # borde suroeste de la Plaza Mayor
		Vector2i(45, 35),  # entrada noroeste del mercado
	]
	for indice in Npcs.VILLANOS.size():
		var villano: Dictionary = Npcs.VILLANOS[indice].duplicate(true)
		var ancla: Vector2i = anclas_villanos[indice % anclas_villanos.size()]
		villano["pos"] = _hueco_cercano(ancla, ocupadas)
		ocupadas[villano["pos"]] = true
		mundo_npcs.append(villano)
	_pos_continua = Vector2(mundo_pos)
	_celda_logica_vista = mundo_pos
	_camino = []
	_recalcular_pendiente = false
	_destino = Vector2i(-1, -1)
	# Las posiciones continuas y rutas se indexan por enemigo: se descartan.
	_enemigos_visual = {}
	_enemigos_camino = {}
	_enemigos_espera = {}
	_enemigos_dt = {}
	var i := 0
	for pos in Mapas.ENEMIGOS_INICIO:
		i += 1
		# Cada spawn toma el tipo temático de la zona en la que cae.
		var region := _zona_en(pos)
		var tipo: Dictionary = TIPOS_ENEMIGO.get(region, TIPOS_ENEMIGO["bosque"])
		mundo_enemigos.append({
			"nombre": "%s %d" % [str(tipo["nombre"]), i],
			"pos": pos,
			"hp": int(tipo["hp"]),
			"hp_max": int(tipo["hp"]),
			"danio": int(tipo["danio"]),
			"alcance": int(tipo["alcance"]),
			"movimiento": int(tipo["movimiento"]),
			# Zona a la que pertenece (para mensajes y colores futuros).
			"region": region,
			# Zona de vagabundeo: centro en el spawn y radio de 3 a 5 celdas.
			"zona": pos,
			"radio": 3 + (i % 3),
		})


func _reiniciar_mundo_ui() -> void:
	_reiniciar_mundo()
	_comprobar_zona()
	_refrescar_pueblo()
	_log("Isla reiniciada: %d enemigos y personaje en el pueblo." % mundo_enemigos.size())


func _construir_pueblo() -> void:
	_pos_continua = Vector2(mundo_pos)
	_celda_logica_vista = mundo_pos
	_camino = []
	_recalcular_pendiente = false
	_destino = Vector2i(-1, -1)
	_raton_presionado = false
	_enemigos_visual = {}
	_enemigos_camino = {}
	_enemigos_espera = {}
	_enemigos_dt = {}
	for i in mundo_enemigos.size():
		_enemigos_visual[i] = Vector2(mundo_enemigos[i]["pos"])

	raiz_pueblo = Control.new()
	raiz_pueblo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(raiz_pueblo)

	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 16)
	raiz_pueblo.add_child(margen)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	margen.add_child(fila)

	tablero = Tablero.new()
	tablero.ruta_jugador = Personajes.ruta_idle(str(_pagina()["apariencia"]))
	tablero.usar_visuales = true
	tablero.ambiente = true
	tablero.seguir_jugador = true
	tablero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tablero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tablero.celda_clicada.connect(_on_celda_pueblo)
	tablero.celda_clicada_derecha.connect(_on_celda_derecha_pueblo)
	tablero.celda_hover.connect(_on_hover_pueblo)
	tablero.celda_soltada.connect(_on_celda_soltada)
	fila.add_child(tablero)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	panel.add_theme_constant_override("separation", 8)
	fila.add_child(panel)

	lbl_estado = Label.new()
	lbl_estado.add_theme_font_size_override("font_size", 18)
	panel.add_child(lbl_estado)

	lbl_stats = Label.new()
	lbl_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(lbl_stats)

	lbl_fps = Label.new()
	lbl_fps.modulate = Color(0.7, 0.75, 0.85)
	panel.add_child(lbl_fps)

	# Línea de diagnóstico: rendimiento del tablero y reparto de LOD de monstruos.
	lbl_diagnostico = Label.new()
	lbl_diagnostico.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_diagnostico.modulate = Color(0.62, 0.7, 0.8)
	panel.add_child(lbl_diagnostico)

	panel.add_child(HSeparator.new())

	var ayuda := Label.new()
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.text = "Clic izquierdo: moverte · Clic derecho: combatir o hablar con los NPC (marcadores dorados: Maestro, Sanadora y Guía)."
	panel.add_child(ayuda)

	# Deslizador para ajustar la velocidad de desplazamiento en vivo (celdas/segundo).
	var fila_velocidad := HBoxContainer.new()
	fila_velocidad.add_theme_constant_override("separation", 8)
	panel.add_child(fila_velocidad)
	var lbl_velocidad := Label.new()
	lbl_velocidad.text = "Velocidad (celdas/s):"
	fila_velocidad.add_child(lbl_velocidad)
	var deslizador := HSlider.new()
	deslizador.min_value = 1.0
	deslizador.max_value = 12.0
	deslizador.step = 0.5
	deslizador.value = velocidad_celdas
	deslizador.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deslizador.tooltip_text = "Celdas por segundo: más alto = más rápido."
	fila_velocidad.add_child(deslizador)
	var lbl_vel_valor := Label.new()
	lbl_vel_valor.text = "%.1f" % velocidad_celdas
	fila_velocidad.add_child(lbl_vel_valor)
	deslizador.value_changed.connect(func(v: float) -> void:
		velocidad_celdas = v
		lbl_vel_valor.text = "%.1f" % v
	)

	var reiniciar := Button.new()
	reiniciar.text = "Reiniciar enemigos"
	reiniciar.pressed.connect(_reiniciar_mundo_ui)
	panel.add_child(reiniciar)

	var lbl_registro := Label.new()
	lbl_registro.text = "Registro"
	panel.add_child(lbl_registro)

	registro = RichTextLabel.new()
	registro.bbcode_enabled = true
	registro.scroll_following = true
	registro.custom_minimum_size = Vector2(0, 150)
	registro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(registro)

	_refrescar_pueblo()
	_log("Bienvenido a la isla. %d enemigos esperan." % mundo_enemigos.size())
	_comprobar_zona()
	_actualizar_diagnostico()


func _refrescar_pueblo() -> void:
	if raiz_pueblo == null or tablero == null:
		return
	tablero.obstaculos = Mapas.celdas_bloqueadas()
	tablero.jugador_pos = mundo_pos
	tablero.jugador_visual = _pos_continua
	tablero.enemigos = mundo_enemigos
	tablero.enemigos_visuales = _enemigos_visual
	tablero.npcs = mundo_npcs
	tablero.alcanzables = {}
	tablero.rango_resaltado = {}
	tablero.aoe_preview = {}
	tablero.queue_redraw()
	lbl_estado.text = "Pueblo · %s · %s · Nivel %d" % [
		_nombre_zona(mundo_pos), str(_pagina()["nombre"]), int(_pagina()["nivel"]),
	]
	lbl_stats.text = "Enemigos restantes: %d\nPosición: (%d, %d)" % [mundo_enemigos.size(), mundo_pos.x, mundo_pos.y]
	if vida_guardada >= 0:
		lbl_stats.text += "\nHeridas pendientes: %d de vida (la Sanadora te cura)" % vida_guardada


## Línea de diagnóstico del pueblo (4 veces por segundo): FPS y milisegundos por
## frame, más los datos que exponga el tablero (caché, chunks y objetos
## visibles) si implementa `estadisticas()`, y el reparto LOD de los monstruos.
## Tolera que tablero.gd aún no tenga `estadisticas()`.
func _actualizar_diagnostico() -> void:
	var fps := Engine.get_frames_per_second()
	var frame_ms := 1000.0 / float(fps) if fps > 0 else 0.0
	if lbl_fps:
		lbl_fps.text = "FPS: %d" % fps
	if lbl_diagnostico == null:
		return
	var est := estadisticas_entidades()
	var texto := "FPS %d · frame %.1f ms · entidades %d/%d/%d (act/media/susp) · total %d" % [
		fps, frame_ms,
		int(est["activas"]), int(est["medias"]), int(est["suspendidas"]), int(est["total"]),
	]
	if tablero != null and tablero.has_method("estadisticas"):
		var datos: Dictionary = tablero.estadisticas()
		var cache_ms := -1.0
		var chunks := -1
		var objetos := -1
		# Se aceptan variantes de nombre ("cache_ms", "ms_cache", "chunks_visibles"...).
		for clave in datos:
			var nombre := str(clave).to_lower()
			var valor = datos[clave]
			if typeof(valor) != TYPE_INT and typeof(valor) != TYPE_FLOAT:
				continue
			if nombre.contains("cache") and cache_ms < 0.0:
				cache_ms = float(valor)
			elif nombre.contains("chunk") and chunks < 0:
				chunks = int(valor)
			elif (nombre.contains("objeto") or nombre.contains("entidad") or nombre.contains("visible")) and objetos < 0:
				objetos = int(valor)
		if cache_ms >= 0.0:
			texto += " · caché %.1f ms" % cache_ms
		if chunks >= 0:
			texto += " · chunks %d" % chunks
		if objetos >= 0:
			texto += " · objetos %d" % objetos
	lbl_diagnostico.text = texto


# =====================================================================
# Zonas del mundo
# =====================================================================

## Zona de una celda: ciudad central y cuatro cuadrantes. Usa Mapas.ANCHO/ALTO
## para seguir funcionando si el mapa cambia de tamaño.
func _zona_en(c: Vector2i) -> String:
	var centro := Vector2i(int(Mapas.ANCHO / 2.0), int(Mapas.ALTO / 2.0))
	# La ciudad ocupa un rectángulo central proporcional (muralla incluida).
	var mitad_x := maxi(4, int(round(float(Mapas.ANCHO) * 0.14)))
	var mitad_y := maxi(3, int(round(float(Mapas.ALTO) * 0.14)))
	if absi(c.x - centro.x) <= mitad_x and absi(c.y - centro.y) <= mitad_y:
		return "ciudad"
	if c.x < centro.x:
		return "bosque" if c.y < centro.y else "pantano"
	return "desierto" if c.y < centro.y else "nieve"


## Nombre propio de la zona donde cae una celda.
func _nombre_zona(c: Vector2i) -> String:
	return str(NOMBRES_ZONA.get(_zona_en(c), "Tierras desconocidas"))


## Detecta el cambio de zona al moverse, lo anota en el registro y refresca
## el HUD del pueblo.
func _comprobar_zona() -> void:
	var zona := _zona_en(mundo_pos)
	if zona == _zona_actual:
		return
	_zona_actual = zona
	_log("[color=#d8b94a]Zona:[/color] entras en %s." % _nombre_zona(mundo_pos))
	if raiz_pueblo != null:
		_refrescar_pueblo()


## La Sanadora del pueblo: restaura la vida para el próximo combate.
func _curar_en_pueblo() -> void:
	vida_guardada = -1
	_log("[color=#6fcf8f]La Sanadora te atiende: entrarás al próximo combate con toda la vida.[/color]")
	# Refresca el panel para quitar el aviso de heridas pendientes.
	if raiz_pueblo != null:
		_refrescar_pueblo()


func _on_celda_pueblo(c: Vector2i) -> void:
	if raiz_pueblo == null:
		return
	_raton_presionado = true
	_fijar_destino(c, true)


func _on_celda_soltada() -> void:
	_raton_presionado = false


func _on_hover_pueblo(c: Vector2i) -> void:
	# Con el clic mantenido, el destino sigue al ratón: la ruta se recalcula
	# en cuanto se pisa una casilla nueva, sin cortar el movimiento.
	if _raton_presionado:
		_fijar_destino(c)


## Cambia el destino. `inmediato` recalcula ya la ruta si el jugador está parado
## en el centro de una casilla (clic rápido); si va en tránsito, el destino nuevo
## se aplica al llegar a la siguiente casilla para no cortar la animación.
## Las celdas no válidas se ignoran: al arrastrar el ratón por una roca, un
## enemigo o un NPC se conserva el último destino bueno y no hay saltos.
func _fijar_destino(c: Vector2i, inmediato := false) -> void:
	if not _celda_destino_valida(c):
		return
	_destino = c
	_recalcular_pendiente = true
	if inmediato and _camino.is_empty() and _pos_continua == Vector2(mundo_pos):
		_recalcular_camino()


## ¿Se puede usar la celda como destino? Debe estar dentro del mapa y no estar
## bloqueada ni ocupada por un enemigo o un NPC.
func _celda_destino_valida(c: Vector2i) -> bool:
	if not _en_tablero(c):
		return false
	return not Mapas.bloquea(c) and not _ocupada_pueblo(c)


## Ruta más corta (BFS) del jugador hasta la celda, sin incluir el punto de
## partida. Evita obstáculos, enemigos y NPCs.
func _camino_hacia(destino: Vector2i) -> Array:
	return _buscar_camino(mundo_pos, destino, _ocupadas_pueblo())


## BFS genérico entre dos celdas. `ocupadas` son celdas que no se pueden pisar
## (además de los obstáculos del mapa). Devuelve el camino sin el punto de
## partida, o [] si no hay ruta. El camino sale suavizado (string pulling) para
## que no se vea en escalera.
func _buscar_camino(desde: Vector2i, hasta: Vector2i, ocupadas: Dictionary = {}) -> Array:
	if desde == hasta:
		return []
	var padres := {desde: desde}
	var cola: Array = [desde]
	while not cola.is_empty():
		var actual: Vector2i = cola.pop_front()
		if actual == hasta:
			break
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = actual + d
			if not _en_tablero(n) or padres.has(n):
				continue
			if Mapas.bloquea(n) or ocupadas.has(n):
				continue
			padres[n] = actual
			cola.append(n)
	if not padres.has(hasta):
		return []
	var camino: Array = []
	var paso := hasta
	while paso != desde:
		camino.push_front(paso)
		paso = padres[paso]
	return _suavizar_camino(desde, camino, ocupadas)


## "String pulling": recorta el camino en escalera del BFS. Desde un ancla salta
## al nodo más lejano que se vea en línea recta libre, así quedan pocos tramos
## rectos (a veces en diagonal) en vez de muchos pasos de una celda.
## Mantiene el mismo contrato: Array de Vector2i sin la celda de partida.
func _suavizar_camino(desde: Vector2i, camino: Array, ocupadas: Dictionary) -> Array:
	if camino.size() <= 1:
		return camino
	var suave: Array = []
	var ancla := desde
	var i := 0
	while i < camino.size():
		# El siguiente nodo siempre es visible (BFS de 4 direcciones), así que
		# `mas_lejos` avanza al menos uno y el bucle termina.
		var mas_lejos := i
		for j in range(camino.size() - 1, i, -1):
			if _linea_libre(ancla, camino[j], ocupadas):
				mas_lejos = j
				break
		suave.append(camino[mas_lejos])
		ancla = camino[mas_lejos]
		i = mas_lejos + 1
	return suave


## Celdas que cruza el segmento desde→hasta sobre la rejilla (supercover):
## incluye las dos celdas laterales cuando la línea pasa justo por una esquina,
## y la propia celda de partida como primer elemento.
func _linea_supercover(desde: Vector2i, hasta: Vector2i) -> Array:
	var celdas: Array = [desde]
	var nx := absi(hasta.x - desde.x)
	var ny := absi(hasta.y - desde.y)
	var sx := signi(hasta.x - desde.x)
	var sy := signi(hasta.y - desde.y)
	var p := desde
	var ix := 0
	var iy := 0
	while ix < nx or iy < ny:
		# Compara los instantes de cruce de cada eje sin usar flotantes.
		var decision := (1 + 2 * ix) * ny - (1 + 2 * iy) * nx
		if decision == 0:
			# Cruce exacto por una esquina: se tocan las dos celdas ortogonales.
			celdas.append(p + Vector2i(sx, 0))
			celdas.append(p + Vector2i(0, sy))
			p += Vector2i(sx, sy)
			ix += 1
			iy += 1
		elif decision < 0:
			p += Vector2i(sx, 0)
			ix += 1
		else:
			p += Vector2i(0, sy)
			iy += 1
		celdas.append(p)
	return celdas


## ¿El segmento desde→hasta solo cruza celdas libres? Comprueba TODAS las celdas
## que toca la línea (supercover), incluidas las diagonales que rozan esquinas,
## para no colarse entre dos obstáculos que solo se tocan en un vértice.
## La celda de partida se ignora: es de donde se sale.
func _linea_libre(desde: Vector2i, hasta: Vector2i, ocupadas: Dictionary) -> bool:
	for c in _linea_supercover(desde, hasta):
		if c == desde:
			continue
		if not _en_tablero(c):
			return false
		if Mapas.bloquea(c) or ocupadas.has(c):
			return false
	return true


## Celdas ocupadas en el pueblo por enemigos y NPCs (el jugador no las pisa).
func _ocupadas_pueblo() -> Dictionary:
	var ocupadas := {}
	for e in mundo_enemigos:
		ocupadas[e["pos"]] = true
	for npc in mundo_npcs:
		ocupadas[npc["pos"]] = true
	return ocupadas


## Avanza una casilla completa hacia el destino (compatibilidad: la prueba y
## los atajos lo usan). El movimiento normal es continuo y lo lleva
## `_mover_jugador_continuo`.
func _avanzar_hacia_destino() -> void:
	if tablero == null or _destino.x < 0:
		return
	if _camino.is_empty():
		_recalcular_camino()
	if _camino.is_empty():
		return
	# La ruta va suavizada: el waypoint puede estar a varias celdas. Se avanza
	# UNA celda siguiendo la línea recta hacia él (el segundo punto del
	# supercover siempre es un vecino ortogonal de la casilla actual).
	var tramo := _linea_supercover(mundo_pos, _camino[0])
	var siguiente: Vector2i = _camino[0] if tramo.size() < 2 else tramo[1]
	if Mapas.bloquea(siguiente) or _ocupada_pueblo(siguiente):
		_cancelar_destino()
		return
	mundo_pos = siguiente
	_celda_logica_vista = siguiente
	_pos_continua = Vector2(siguiente)
	if siguiente == _camino[0]:
		_camino.pop_front()
	if _camino.is_empty():
		_destino = Vector2i(-1, -1)
		tablero.caminando = false
	else:
		tablero.caminando = true


## Movimiento continuo del jugador: sigue los waypoints de la ruta a velocidad
## constante (celdas/segundo) sin saltar al centro de cada casilla.
func _mover_jugador_continuo(delta: float) -> void:
	if _destino == mundo_pos:
		# Ya estamos en el destino: se descarta también la ruta sobrante (con
		# el suavizado el waypoint antiguo puede estar lejos).
		_destino = Vector2i(-1, -1)
		_camino = []
		_recalcular_pendiente = false
		tablero.caminando = false
		return
	if _camino.is_empty():
		if _recalcular_pendiente:
			_recalcular_camino()
		if _camino.is_empty():
			return
	var restante := velocidad_celdas * delta
	# Ocupación de este fotograma (enemigos y NPC): no cambia dentro del bucle.
	var ocupadas := _ocupadas_pueblo()
	while restante > 0.0 and not _camino.is_empty():
		var siguiente: Vector2i = _camino[0]
		# No entra en casillas bloqueadas ni ocupadas por un enemigo.
		if Mapas.bloquea(siguiente) or ocupadas.has(siguiente):
			_cancelar_destino()
			return
		# La ruta va suavizada y puede tener tramos en diagonal: se comprueba
		# toda la línea (supercover) y no solo el waypoint, para no rozar
		# esquinas ocupadas al cortar entre dos casillas.
		if not _linea_libre(mundo_pos, siguiente, ocupadas):
			_cancelar_destino()
			return
		var dif := Vector2(siguiente) - _pos_continua
		var dist := dif.length()
		if dist <= restante or dist < 0.0001:
			_pos_continua = Vector2(siguiente)
			mundo_pos = siguiente
			_celda_logica_vista = siguiente
			_camino.pop_front()
			restante -= dist
			# Si el ratón cambió de destino, se recalcula en cuanto se pisa
			# una casilla nueva (sin cortar la animación a mitad de celda).
			if _recalcular_pendiente:
				break
		else:
			_pos_continua += dif / dist * restante
			restante = 0.0
	if _recalcular_pendiente:
		_recalcular_camino()
	tablero.caminando = not _camino.is_empty()


## Recalcula la ruta hacia `_destino` desde la celda lógica actual.
func _recalcular_camino() -> void:
	_recalcular_pendiente = false
	_camino = []
	if _destino.x < 0:
		return
	if _destino == mundo_pos:
		_destino = Vector2i(-1, -1)
		if tablero:
			tablero.caminando = false
		return
	_camino = _camino_hacia(_destino)
	if _camino.is_empty():
		# Sin ruta (destino bloqueado, ocupado o fuera): se descarta el destino
		# pero no se toca la posición visual (parada suave, sin salto atrás).
		_destino = Vector2i(-1, -1)
		if tablero:
			tablero.caminando = false


## Detiene el movimiento y descarta el destino actual. La posición visual se
## conserva tal cual (puede estar entre dos casillas): parada suave, sin saltos.
func _cancelar_destino() -> void:
	_destino = Vector2i(-1, -1)
	_camino = []
	_recalcular_pendiente = false
	if tablero:
		tablero.caminando = false


## Movimiento continuo de los monstruos dentro de su zona de vagabundeo, con LOD
## por distancia al jugador: cerca se actualiza cada fotograma; a media distancia
## uno de cada dos (con su delta acumulado, para no alterar la velocidad); lejos
## no se calcula nada y se conservan posición, vida, zona y ruta. Al acercarse el
## jugador el monstruo se reactiva solo.
func _actualizar_enemigos_errantes(delta: float) -> void:
	_lod_mitad = not _lod_mitad
	for i in mundo_enemigos.size():
		var e: Dictionary = mundo_enemigos[i]
		var nivel := _lod_nivel(e["pos"])
		if nivel == LOD_SUSPENDIDA:
			continue
		var dt := delta
		if nivel == LOD_PARCIAL:
			_enemigos_dt[i] = float(_enemigos_dt.get(i, 0.0)) + delta
			if not _lod_mitad:
				continue
			dt = float(_enemigos_dt[i])
			_enemigos_dt[i] = 0.0
		else:
			_enemigos_dt[i] = 0.0
		var pos_cont: Vector2 = _enemigos_visual.get(i, Vector2(e["pos"]))
		var camino: Array = _enemigos_camino.get(i, [])
		if camino.is_empty():
			# Descansa y, al acabar, elige un nuevo rincón de la zona.
			var espera: float = float(_enemigos_espera.get(i, 0.0)) - dt
			_enemigos_espera[i] = espera
			if espera <= 0.0:
				_elegir_objetivo_errante(i)
				camino = _enemigos_camino.get(i, [])
			_enemigos_visual[i] = pos_cont
			continue
		# Ocupación del fotograma: no cambia mientras este monstruo se mueve.
		var ocupadas := _ocupadas_enemigos_errantes(i)
		var restante := VELOCIDAD_ERRANTE * dt
		while restante > 0.0 and not camino.is_empty():
			var siguiente: Vector2i = camino[0]
			# No pisa al jugador ni a otro monstruo y, como la ruta va suavizada
			# (con tramos en diagonal), tampoco cruza sus casillas al cortar
			# esquinas: se comprueba la línea entera con supercover.
			if not _linea_libre(e["pos"], siguiente, ocupadas):
				camino.clear()
				_enemigos_espera[i] = randf_range(0.4, 1.2)
				pos_cont = Vector2(e["pos"])
				break
			var dif := Vector2(siguiente) - pos_cont
			var dist := dif.length()
			if dist <= restante or dist < 0.0001:
				pos_cont = Vector2(siguiente)
				e["pos"] = siguiente
				camino.pop_front()
				restante -= dist
			else:
				pos_cont += dif / dist * restante
				restante = 0.0
		if camino.is_empty():
			_enemigos_espera[i] = randf_range(0.5, 2.0)
		_enemigos_camino[i] = camino
		_enemigos_visual[i] = pos_cont


## Nivel de LOD de un monstruo según su distancia Manhattan al jugador.
func _lod_nivel(pos: Vector2i) -> int:
	var d := _distancia(mundo_pos, pos)
	if d < LOD_RADIO_CERCA:
		return LOD_ACTIVA
	if d <= LOD_RADIO_MEDIA:
		return LOD_PARCIAL
	return LOD_SUSPENDIDA


## Recuento de monstruos del mundo por nivel de LOD. Claves: activas, medias,
## suspendidas y total (lo usan el panel de diagnóstico y las pruebas).
func estadisticas_entidades() -> Dictionary:
	var activas := 0
	var medias := 0
	var suspendidas := 0
	for e in mundo_enemigos:
		match _lod_nivel(e["pos"]):
			LOD_ACTIVA:
				activas += 1
			LOD_PARCIAL:
				medias += 1
			_:
				suspendidas += 1
	return {
		"activas": activas,
		"medias": medias,
		"suspendidas": suspendidas,
		"total": mundo_enemigos.size(),
	}


## Elige una celda libre dentro de la zona del monstruo y calcula su ruta.
func _elegir_objetivo_errante(i: int) -> void:
	if i < 0 or i >= mundo_enemigos.size():
		return
	var e: Dictionary = mundo_enemigos[i]
	var centro: Vector2i = e.get("zona", e["pos"])
	var radio: int = int(e.get("radio", 4))
	var ocupadas := _ocupadas_enemigos_errantes(i)
	var opciones: Array = []
	for dy in range(-radio, radio + 1):
		for dx in range(-radio, radio + 1):
			if absi(dx) + absi(dy) > radio or (dx == 0 and dy == 0):
				continue
			var c := centro + Vector2i(dx, dy)
			if not _en_tablero(c) or Mapas.bloquea(c) or ocupadas.has(c):
				continue
			opciones.append(c)
	_enemigos_espera[i] = randf_range(0.5, 2.0)
	if opciones.is_empty():
		return
	var objetivo: Vector2i = opciones[randi() % opciones.size()]
	var desde: Vector2i = e["pos"]
	var camino := _buscar_camino(desde, objetivo, ocupadas)
	if not camino.is_empty():
		_enemigos_camino[i] = camino


## Celdas ocupadas por el jugador y los demás monstruos (incluye el final de su
## ruta para que no converjan en la misma casilla).
func _ocupadas_enemigos_errantes(excepto: int) -> Dictionary:
	var ocupadas := {mundo_pos: true}
	if not _camino.is_empty():
		ocupadas[_camino[0]] = true
	for j in mundo_enemigos.size():
		if j == excepto:
			continue
		ocupadas[mundo_enemigos[j]["pos"]] = true
		var camino: Array = _enemigos_camino.get(j, [])
		if not camino.is_empty():
			ocupadas[camino[camino.size() - 1]] = true
	return ocupadas


## ¿El jugador está en esa celda (o entrando en ella)?
func _jugador_en(c: Vector2i) -> bool:
	if c == mundo_pos:
		return true
	return not _camino.is_empty() and _camino[0] == c


## ¿La celda está ocupada por otro monstruo?
func _ocupada_por_otro_enemigo(excepto: int, c: Vector2i) -> bool:
	for j in mundo_enemigos.size():
		if j != excepto and mundo_enemigos[j]["pos"] == c:
			return true
	return false


func _on_celda_derecha_pueblo(c: Vector2i) -> void:
	if raiz_pueblo == null:
		return
	for i in mundo_enemigos.size():
		var logica: Vector2i = mundo_enemigos[i]["pos"]
		# Se acepta la celda lógica o la visual (el monstruo puede ir entre dos).
		var visual: Vector2 = _enemigos_visual.get(i, Vector2(logica))
		if logica == c or Vector2i(visual.round()) == c:
			_iniciar_combate_con(i)
			return
	for npc in mundo_npcs:
		if npc["pos"] == c:
			_log("Hablas con %s." % str(npc["nombre"]))
			# Cada NPC reacciona según su tipo.
			match str(npc.get("tipo", "")):
				"habilidades", "build":
					_ir_a_build()
				"escuela":
					_mostrar_escuela(npc)
				"sanadora":
					_curar_en_pueblo()
				"villano":
					_mostrar_caja_texto(
						str(npc.get("nombre", "Villano")),
						str(npc.get("saludo", "Te mira de reojo y no dice nada."))
					)
				_:
					_log(str(npc.get("mensaje", "No tiene nada que decir.")))
			return
	_log("Ahí no hay nada con lo que interactuar.")


## Diálogo de un maestro de escuela: su texto y los hechizos de su escuela.
func _mostrar_escuela(npc: Dictionary) -> void:
	var escuela := str(npc.get("escuela", ""))
	if not Datos.ESCUELAS.has(escuela):
		return
	var info: Dictionary = Datos.ESCUELAS[escuela]
	var color := str(info["color"])
	var texto := "[i]%s[/i]\n\n" % str(npc.get("descripcion", ""))
	for h in Datos.HECHIZOS:
		if str(h["escuela"]) != escuela:
			continue
		texto += "[color=%s][b]%s[/b][/color] · %d PA · Alcance %d-%d\n%s\n\n" % [
			color, str(h["nombre"]), int(h["pa"]),
			int(h["rango_min"]), int(h["rango_max"]), str(h["desc"]),
		]
	texto += "[color=#9aa3ba]Consejo: %s\nPara aprenderlas, abre tu build con el Maestro de habilidades (◆).[/color]" % str(npc.get("consejo", ""))
	_mostrar_caja_texto(
		"%s · %s" % [str(npc.get("nombre", "Maestro")), str(info["nombre"])],
		texto
	)


## Caja de diálogo genérica (velo + panel centrado).
func _mostrar_caja_texto(titulo: String, contenido: String) -> void:
	_cerrar_dialogo()
	raiz_dialogo = Control.new()
	raiz_dialogo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(raiz_dialogo)

	var velo := ColorRect.new()
	velo.color = Color(0, 0, 0, 0.5)
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	raiz_dialogo.add_child(velo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz_dialogo.add_child(centro)

	var caja := PanelContainer.new()
	caja.custom_minimum_size = Vector2(560, 0)
	caja.add_theme_stylebox_override("panel", _estilo_caja())
	centro.add_child(caja)

	var margen := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 16)
	caja.add_child(margen)

	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 8)
	margen.add_child(columna)

	var lbl := Label.new()
	lbl.text = titulo
	lbl.add_theme_font_size_override("font_size", 22)
	columna.add_child(lbl)

	var rico := RichTextLabel.new()
	rico.bbcode_enabled = true
	rico.fit_content = true
	rico.custom_minimum_size = Vector2(520, 0)
	rico.text = contenido
	columna.add_child(rico)

	var cerrar := Button.new()
	cerrar.text = "Cerrar"
	cerrar.pressed.connect(_cerrar_dialogo)
	columna.add_child(cerrar)


func _cerrar_dialogo() -> void:
	if raiz_dialogo:
		raiz_dialogo.queue_free()
	raiz_dialogo = null


## Primer hueco libre en anillos alrededor de `centro` (hasta 8 celdas).
func _hueco_cercano(centro: Vector2i, ocupadas: Dictionary) -> Vector2i:
	for radio in range(0, 9):
		for dy in range(-radio, radio + 1):
			for dx in range(-radio, radio + 1):
				if absi(dx) + absi(dy) != radio:
					continue
				var c := centro + Vector2i(dx, dy)
				if _en_tablero(c) and not ocupadas.has(c):
					return c
	return centro


func _alcanzables_pueblo() -> Dictionary:
	var resultado := {}
	var inicio := mundo_pos
	var visitados := {inicio: true}
	var cola: Array = [inicio]
	while not cola.is_empty():
		var actual: Vector2i = cola.pop_front()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = actual + d
			if not _en_tablero(n) or visitados.has(n):
				continue
			if Mapas.bloquea(n) or _ocupada_pueblo(n):
				continue
			visitados[n] = true
			resultado[n] = true
			cola.append(n)
	return resultado


## Celdas ocupadas en el pueblo: las de los enemigos y las de los NPC. El
## jugador no puede terminar dentro de ninguna.
func _ocupada_pueblo(c: Vector2i) -> bool:
	for e in mundo_enemigos:
		if e["pos"] == c:
			return true
	for npc in mundo_npcs:
		if npc["pos"] == c:
			return true
	return false


func _descartar_pueblo() -> void:
	if raiz_pueblo:
		raiz_pueblo.visible = false
		raiz_pueblo.queue_free()
	raiz_pueblo = null
	tablero = null
	lbl_estado = null
	lbl_stats = null
	lbl_fps = null
	lbl_diagnostico = null
	registro = null
	_destino = Vector2i(-1, -1)
	_raton_presionado = false
	_camino = []
	_recalcular_pendiente = false
	_enemigos_camino = {}
	_enemigos_espera = {}
	_enemigos_dt = {}


# =====================================================================
# Interfaz de combate
# =====================================================================

func _construir_combate() -> void:
	raiz_combate = Control.new()
	raiz_combate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(raiz_combate)

	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 16)
	raiz_combate.add_child(margen)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	margen.add_child(fila)

	tablero = Tablero.new()
	tablero.ruta_jugador = Personajes.ruta_idle(str(_pagina()["apariencia"]))
	tablero.seguir_jugador = true
	tablero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tablero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tablero.celda_clicada.connect(_on_celda_clicada)
	tablero.celda_hover.connect(_on_celda_hover)
	fila.add_child(tablero)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	panel.add_theme_constant_override("separation", 8)
	var marco := _marco_panel()
	if marco:
		# PanelContainer con marco de fantasía; el contenido sigue siendo el mismo VBox.
		var contenedor_panel := PanelContainer.new()
		contenedor_panel.add_theme_stylebox_override("panel", marco)
		contenedor_panel.add_child(panel)
		fila.add_child(contenedor_panel)
	else:
		fila.add_child(panel)

	lbl_estado = Label.new()
	lbl_estado.add_theme_font_size_override("font_size", 18)
	panel.add_child(lbl_estado)

	lbl_stats = Label.new()
	lbl_stats.add_theme_font_size_override("font_size", 16)
	panel.add_child(lbl_stats)

	panel.add_child(HSeparator.new())

	var lbl_habilidades := Label.new()
	lbl_habilidades.text = "Habilidades"
	panel.add_child(lbl_habilidades)

	caja_habilidades = VBoxContainer.new()
	caja_habilidades.add_theme_constant_override("separation", 4)
	panel.add_child(caja_habilidades)

	var barra := HBoxContainer.new()
	barra.add_theme_constant_override("separation", 8)
	panel.add_child(barra)

	check_lab = CheckBox.new()
	check_lab.text = "Modo laboratorio"
	check_lab.tooltip_text = "PA/PM infinitos, los muñecos no atacan y se restauran solos: ideal para probar combinaciones."
	check_lab.toggled.connect(_on_laboratorio_toggled)
	barra.add_child(check_lab)

	boton_turno = Button.new()
	boton_turno.text = "Terminar turno (Espacio)"
	boton_turno.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boton_turno.pressed.connect(_terminar_turno)
	barra.add_child(boton_turno)

	var volver := Button.new()
	volver.text = "Volver a elegir habilidades"
	volver.pressed.connect(_volver_a_seleccion)
	panel.add_child(volver)

	var lbl_registro := Label.new()
	lbl_registro.text = "Registro"
	panel.add_child(lbl_registro)

	registro = RichTextLabel.new()
	registro.bbcode_enabled = true
	registro.scroll_following = true
	registro.custom_minimum_size = Vector2(0, 150)
	registro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(registro)

	_crear_botones_habilidad()
	_actualizar_hud()
	_refrescar_tablero()


func _crear_botones_habilidad() -> void:
	for id in jugador["hechizos"]:
		var h := _hechizo(str(id))
		var boton := Button.new()
		boton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		boton.tooltip_text = str(h["desc"])
		boton.pressed.connect(_seleccionar_hechizo.bind(str(id)))
		caja_habilidades.add_child(boton)
		botones_habilidad[str(id)] = boton


func _actualizar_hud() -> void:
	if tablero == null or lbl_stats == null:
		return
	var estado := "Ronda %d · %s · %s" % [
		ronda, _nombre_zona(mundo_pos), "Tu turno" if turno == "jugador" else "Turno de los muñecos",
	]
	if hechizo_activo != "":
		estado += " · Hechizo: %s" % str(_hechizo(hechizo_activo)["nombre"])
	lbl_estado.text = estado
	lbl_stats.text = "Vida %d/%d   Escudo %d\nPA %d/%d   PM %d/%d" % [
		int(jugador["hp"]), int(jugador["hp_max"]), int(jugador["escudo"]),
		int(jugador["pa"]), int(jugador["pa_max"]), int(jugador["pm"]), int(jugador["pm_max"]),
	]
	var indice := 0
	for id in jugador["hechizos"]:
		indice += 1
		var boton: Button = botones_habilidad[str(id)]
		var h := _hechizo(str(id))
		var prefijo := "▶ " if str(id) == hechizo_activo else ""
		boton.text = "%s[%d] %s · %d PA" % [prefijo, indice, str(h["nombre"]), int(h["pa"])]
		boton.disabled = turno != "jugador" or procesando or terminado or int(jugador["pa"]) < int(h["pa"])
	if boton_turno:
		boton_turno.disabled = procesando or terminado


func _refrescar_tablero() -> void:
	if tablero == null:
		return
	tablero.obstaculos = obstaculos
	tablero.jugador_pos = jugador["pos"]
	tablero.enemigos = enemigos
	tablero.alcanzables = {}
	tablero.rango_resaltado = {}
	tablero.aoe_preview = {}
	if turno == "jugador" and not procesando and not terminado:
		if hechizo_activo == "":
			tablero.alcanzables = _alcanzables()
		else:
			var h := _hechizo(hechizo_activo)
			for y in Mapas.ALTO:
				for x in Mapas.ANCHO:
					var c := Vector2i(x, y)
					if _en_rango(c, h):
						tablero.rango_resaltado[c] = true
			if hover.x >= 0 and tablero.rango_resaltado.has(hover):
				tablero.aoe_preview = _celdas_aoe(hover, h)
	tablero.queue_redraw()


# =====================================================================
# Entrada
# =====================================================================

func _unhandled_input(event: InputEvent) -> void:
	var tecla := event as InputEventKey
	if tecla == null or not tecla.pressed or tecla.echo:
		return
	if raiz_combate != null:
		match tecla.keycode:
			KEY_ESCAPE:
				hechizo_activo = ""
				hover = Vector2i(-1, -1)
				_refrescar_tablero()
				_actualizar_hud()
			KEY_SPACE:
				_terminar_turno()
			_:
				var indice: int = int(tecla.keycode) - int(KEY_1)
				var ids: Array = jugador.get("hechizos", [])
				if indice >= 0 and indice < ids.size():
					_seleccionar_hechizo(str(ids[indice]))
	elif raiz_pueblo != null:
		var dir := Vector2i.ZERO
		match tecla.keycode:
			KEY_LEFT, KEY_A:
				dir = Vector2i.LEFT
			KEY_RIGHT, KEY_D:
				dir = Vector2i.RIGHT
			KEY_UP, KEY_W:
				dir = Vector2i.UP
			KEY_DOWN, KEY_S:
				dir = Vector2i.DOWN
		if dir != Vector2i.ZERO:
			_fijar_destino(mundo_pos + dir, true)


func _on_celda_hover(c: Vector2i) -> void:
	hover = c
	if hechizo_activo != "":
		_refrescar_tablero()


func _on_celda_clicada(c: Vector2i) -> void:
	if turno != "jugador" or procesando or terminado:
		return
	if hechizo_activo != "":
		_lanzar_hechizo(c)
	else:
		_mover_jugador(c)


func _on_laboratorio_toggled(activado: bool) -> void:
	laboratorio = activado
	if laboratorio:
		jugador["pa"] = jugador["pa_max"]
		jugador["pm"] = jugador["pm_max"]
		_log("[color=#9a7ad8]Laboratorio:[/color] PA/PM infinitos, los muñecos no actúan y se restauran solos.")
	else:
		_log("[color=#9a7ad8]Laboratorio:[/color] desactivado.")
	_actualizar_hud()
	_refrescar_tablero()


# =====================================================================
# Reglas del combate
# =====================================================================

func _mover_jugador(c: Vector2i) -> void:
	var alcanzables := _alcanzables()
	if not alcanzables.has(c):
		return
	var coste := int(alcanzables[c])
	jugador["pos"] = c
	jugador["pm"] = int(jugador["pm"]) - coste
	_log("Te mueves a (%d, %d) · %d PM." % [c.x, c.y, coste])
	_tras_accion()


func _seleccionar_hechizo(id: String) -> void:
	if turno != "jugador" or procesando or terminado:
		return
	if hechizo_activo == id:
		hechizo_activo = ""
	else:
		hechizo_activo = id
	hover = Vector2i(-1, -1)
	_refrescar_tablero()
	_actualizar_hud()


func _lanzar_hechizo(c: Vector2i) -> void:
	var h := _hechizo(hechizo_activo)
	if int(jugador["pa"]) < int(h["pa"]) or not _en_rango(c, h):
		return

	var tipo := str(h["tipo"])
	match tipo:
		"teletransporte":
			if obstaculos.has(c) or _ocupada(c):
				return
			jugador["pos"] = c
			_log("Salto a (%d, %d)." % [c.x, c.y])
		"impulso":
			jugador["pm"] = int(jugador["pm"]) + 2
			_log("Impulso: +2 PM.")
		"cura":
			_curar(int(h["cura"]), str(h["nombre"]))
		"escudo":
			_ganar_escudo(int(h["escudo"]), str(h["nombre"]))
		_:
			_lanzar_danio(h, c)

	jugador["pa"] = int(jugador["pa"]) - int(h["pa"])
	if not laboratorio:
		hechizo_activo = ""
	_tras_accion()


func _lanzar_danio(h: Dictionary, c: Vector2i) -> void:
	var celdas := _celdas_aoe(c, h)
	var alcanzados := 0
	for e in enemigos:
		if int(e["hp"]) <= 0 or not celdas.has(e["pos"]):
			continue
		alcanzados += 1
		var aptitud := Aptitudes.aptitud_de_hechizo(str(h["id"]))
		var base := int(h.get("danio", 0)) + int(jugador["maestrias"].get(aptitud, 0))
		var danio := int(round(base * (1.0 + _bono_danio())))
		e["hp"] = maxi(0, int(e["hp"]) - danio)
		_log("[color=#e06464]%s[/color] recibe %d de daño (%d/%d)." % [
			str(e["nombre"]), danio, int(e["hp"]), int(e["hp_max"]),
		])
		if int(e["hp"]) == 0:
			_log("%s queda fuera de combate." % str(e["nombre"]))
		elif h.has("empuje"):
			_empujar(e, int(h["empuje"]))
	if alcanzados == 0:
		_log("%s no alcanza a ningún muñeco." % str(h["nombre"]))
	if h.has("cura"):
		_curar(int(h["cura"]))


func _curar(base: int, origen := "") -> void:
	var maestria := int(jugador["maestrias"].get("luz", 0))
	var cantidad := int(round((base + maestria) * (1.0 + _bono_cura())))
	cantidad = mini(cantidad, int(jugador["hp_max"]) - int(jugador["hp"]))
	jugador["hp"] = int(jugador["hp"]) + cantidad
	var prefijo := ""
	if origen != "":
		prefijo = origen + ": "
	_log("[color=#6fcf8f]%sTe curas %d.[/color]" % [prefijo, cantidad])


func _ganar_escudo(base: int, origen := "") -> void:
	var maestria := int(jugador["maestrias"].get("luz", 0))
	var cantidad := int(round((base + maestria) * (1.0 + _bono_cura())))
	jugador["escudo"] = int(jugador["escudo"]) + cantidad
	var prefijo := ""
	if origen != "":
		prefijo = origen + ": "
	_log("[color=#d8b94a]%sGanas %d de escudo.[/color]" % [prefijo, cantidad])


func _empujar(e: Dictionary, pasos: int) -> void:
	var delta: Vector2i = e["pos"] - jugador["pos"]
	var dir: Vector2i
	if absi(delta.x) >= absi(delta.y):
		dir = Vector2i(signi(delta.x), 0)
	else:
		dir = Vector2i(0, signi(delta.y))
	if dir == Vector2i.ZERO:
		return
	var movido := 0
	for i in pasos:
		var siguiente: Vector2i = e["pos"] + dir
		if not _en_tablero(siguiente) or obstaculos.has(siguiente) or _ocupada(siguiente):
			break
		e["pos"] = siguiente
		movido += 1
	if movido > 0:
		_log("%s es empujado %d casilla(s)." % [str(e["nombre"]), movido])


func _tras_accion() -> void:
	var vivos := 0
	for e in enemigos:
		if int(e["hp"]) > 0:
			vivos += 1
	if vivos == 0 and not terminado:
		if laboratorio:
			for e in enemigos:
				e["hp"] = e["hp_max"]
			_log("[color=#9a7ad8]Laboratorio:[/color] muñecos restaurados.")
		else:
			terminado = true
			_otorgar_victoria()
	if laboratorio:
		jugador["pa"] = jugador["pa_max"]
		jugador["pm"] = jugador["pm_max"]
	_actualizar_hud()
	_refrescar_tablero()


func _otorgar_victoria() -> void:
	# Los enemigos derrotados desaparecen del mundo.
	combate_indices.sort()
	combate_indices.reverse()
	for i in combate_indices:
		if i >= 0 and i < mundo_enemigos.size():
			mundo_enemigos.remove_at(i)
	combate_indices = []
	var p := _pagina()
	var xp_ganada := 60
	p["xp"] = int(p["xp"]) + xp_ganada
	var subio := false
	while int(p["xp"]) >= Progresion.xp_para_subir(int(p["nivel"])):
		p["xp"] = int(p["xp"]) - Progresion.xp_para_subir(int(p["nivel"]))
		p["nivel"] = int(p["nivel"]) + 1
		subio = true
	_log("[color=#8fb7ff]Ganas %d XP.[/color]" % xp_ganada)
	if subio:
		_log("[color=#d8b94a]¡Subes de nivel! Ahora eres nivel %d.[/color]" % int(p["nivel"]))
	# Conserva las heridas para el próximo combate; la Sanadora las cura.
	vida_guardada = int(jugador["hp"]) if int(jugador["hp"]) < int(jugador["hp_max"]) else -1
	_mostrar_fin("¡Victoria!", true)


func _terminar_turno() -> void:
	if procesando or terminado or turno != "jugador":
		return
	if laboratorio:
		jugador["pa"] = jugador["pa_max"]
		jugador["pm"] = jugador["pm_max"]
		_log("[color=#9a7ad8]Laboratorio:[/color] PA y PM restaurados.")
		_actualizar_hud()
		_refrescar_tablero()
		return

	hechizo_activo = ""
	hover = Vector2i(-1, -1)
	turno = "enemigos"
	procesando = true
	_actualizar_hud()
	_refrescar_tablero()

	for e in enemigos:
		if int(e["hp"]) <= 0:
			continue
		await get_tree().create_timer(0.45).timeout
		if terminado or int(jugador["hp"]) <= 0:
			break
		_accion_enemigo(e)
		_refrescar_tablero()
		_actualizar_hud()

	procesando = false
	if int(jugador["hp"]) <= 0 and not terminado:
		terminado = true
		_mostrar_fin("Derrota", false)
	elif not terminado:
		ronda += 1
		turno = "jugador"
		jugador["pa"] = jugador["pa_max"]
		jugador["pm"] = jugador["pm_max"]
		_log("[color=#8fb7ff]Ronda %d:[/color] tu turno." % ronda)
	_actualizar_hud()
	_refrescar_tablero()


func _accion_enemigo(e: Dictionary) -> void:
	var distancia := _distancia(e["pos"], jugador["pos"])
	if distancia <= int(e["alcance"]):
		var danio := maxi(0, int(e["danio"]) - int(jugador.get("armadura", 0)))
		var absorbido := mini(int(jugador["escudo"]), danio)
		jugador["escudo"] = int(jugador["escudo"]) - absorbido
		jugador["hp"] = maxi(0, int(jugador["hp"]) - (danio - absorbido))
		var extra := ""
		if absorbido > 0:
			extra = " (%d absorbido por escudo)" % absorbido
		_log("[color=#e06464]%s[/color] te ataca: %d de daño%s." % [str(e["nombre"]), danio, extra])
		return

	for i in int(e["movimiento"]):
		var siguiente := _paso_hacia(e["pos"], jugador["pos"])
		if siguiente == e["pos"]:
			break
		e["pos"] = siguiente
		if _distancia(e["pos"], jugador["pos"]) <= int(e["alcance"]):
			break
	_log("%s se acerca." % str(e["nombre"]))


func _paso_hacia(desde: Vector2i, hacia: Vector2i) -> Vector2i:
	var mejor := desde
	var mejor_dist := _distancia(desde, hacia)
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n: Vector2i = desde + d
		if not _en_tablero(n) or obstaculos.has(n) or _ocupada(n):
			continue
		var dist := _distancia(n, hacia)
		if dist < mejor_dist:
			mejor_dist = dist
			mejor = n
	return mejor


func _alcanzables() -> Dictionary:
	var resultado := {}
	if int(jugador["pm"]) <= 0:
		return resultado
	var inicio: Vector2i = jugador["pos"]
	var costes := {inicio: 0}
	var cola: Array = [inicio]
	while not cola.is_empty():
		var actual: Vector2i = cola.pop_front()
		var coste := int(costes[actual])
		if coste >= int(jugador["pm"]):
			continue
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = actual + d
			if not _en_tablero(n) or costes.has(n):
				continue
			if obstaculos.has(n) or _ocupada(n):
				continue
			costes[n] = coste + 1
			resultado[n] = coste + 1
			cola.append(n)
	return resultado


func _celdas_aoe(centro: Vector2i, h: Dictionary) -> Dictionary:
	var celdas := {}
	match str(h["aoe"]):
		"radio1":
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var c := centro + Vector2i(dx, dy)
					if _en_tablero(c):
						celdas[c] = true
		"cruz":
			celdas[centro] = true
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var c: Vector2i = centro + d
				if _en_tablero(c):
					celdas[c] = true
		_:
			celdas[centro] = true
	return celdas


func _en_rango(c: Vector2i, h: Dictionary) -> bool:
	var distancia := _distancia(jugador["pos"], c)
	var maximo := int(h["rango_max"]) + int(jugador.get("alcance", 0))
	return distancia >= int(h["rango_min"]) and distancia <= maximo


func _ocupada(c: Vector2i) -> bool:
	if c == jugador["pos"]:
		return true
	for e in enemigos:
		if int(e["hp"]) > 0 and e["pos"] == c:
			return true
	return false


func _en_tablero(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < Mapas.ANCHO and c.y >= 0 and c.y < Mapas.ALTO


func _distancia(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# =====================================================================
# Utilidades
# =====================================================================

## Estilo de la caja de diálogo de los NPC.
func _estilo_caja() -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.09, 0.1, 0.145, 0.98)
	estilo.border_color = Color(0.62, 0.52, 0.3)
	estilo.set_border_width_all(2)
	estilo.set_corner_radius_all(10)
	estilo.shadow_color = Color(0, 0, 0, 0.45)
	estilo.shadow_size = 10
	estilo.content_margin_left = 12
	estilo.content_margin_right = 12
	estilo.content_margin_top = 10
	estilo.content_margin_bottom = 10
	return estilo


## Marco 9-patch del panel lateral. Devuelve null si el asset no está disponible.
func _marco_panel() -> StyleBox:
	if not ResourceLoader.exists(RUTA_MARCO_PANEL):
		return null
	var tex := load(RUTA_MARCO_PANEL) as Texture2D
	if tex == null:
		return null
	var estilo := StyleBoxTexture.new()
	estilo.texture = tex
	estilo.texture_margin_left = 10
	estilo.texture_margin_right = 10
	estilo.texture_margin_top = 10
	estilo.texture_margin_bottom = 10
	estilo.content_margin_left = 8
	estilo.content_margin_right = 8
	estilo.content_margin_top = 8
	estilo.content_margin_bottom = 8
	return estilo


func _hechizo(id: String) -> Dictionary:
	for h in Datos.HECHIZOS:
		if str(h["id"]) == id:
			return h
	return {}


func _log(texto: String) -> void:
	if registro:
		registro.append_text(texto + "\n")


func _mostrar_fin(titulo: String, victoria: bool) -> void:
	# Tras una derrota se reaparece descansado en el pueblo.
	if not victoria:
		vida_guardada = -1
	if capa_fin:
		capa_fin.queue_free()
	capa_fin = ColorRect.new()
	capa_fin.color = Color(0, 0, 0, 0.6)
	capa_fin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raiz_combate.add_child(capa_fin)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capa_fin.add_child(centro)

	var panel := PanelContainer.new()
	centro.add_child(panel)

	var caja := VBoxContainer.new()
	caja.custom_minimum_size = Vector2(340, 0)
	caja.add_theme_constant_override("separation", 12)
	panel.add_child(caja)

	var lbl := Label.new()
	lbl.text = titulo
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 30)
	lbl.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55) if victoria else Color(0.95, 0.45, 0.45))
	caja.add_child(lbl)

	var sub := Label.new()
	var p := _pagina()
	sub.text = "Rondas: %d · Vida restante: %d/%d\nNivel %d · XP %d/%d" % [
		ronda, maxi(int(jugador["hp"]), 0), int(jugador["hp_max"]),
		int(p["nivel"]), int(p["xp"]), Progresion.xp_para_subir(int(p["nivel"])),
	]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(sub)

	var otro := Button.new()
	otro.text = "Volver al pueblo" if victoria else "Reaparecer en el pueblo"
	otro.pressed.connect(_ir_a_pueblo)
	caja.add_child(otro)

	var volver := Button.new()
	volver.text = "Editar build"
	volver.pressed.connect(_ir_a_build)
	caja.add_child(volver)
