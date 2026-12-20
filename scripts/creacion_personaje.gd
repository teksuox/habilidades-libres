extends Control

## Pantalla de creación de personaje, autocontenida y solo de presentación.
##
## CONTRATO DE API
##
## Señales:
##   continuar                        -> el usuario pulsa "Continuar".
##   pagina_cambiada(delta: int)      -> ◀ / ▶ (-1 o +1).
##   pagina_nueva                     -> botón "Nueva".
##   pagina_duplicada                 -> botón "Duplicar".
##   pagina_borrada                   -> botón "Borrar".
##   nombre_editado(texto: String)     -> texto escrito en el campo de nombre.
##   apariencia_elegida(id: String)    -> id de Personajes.APARIENCIAS.
##
## Método:
##   func actualizar(pagina: Dictionary, indice: int, total: int) -> void
##     `pagina` contiene: nombre (String), apariencia (String), nivel (int),
##     habilidades (Array) y aptitudes (Dictionary).
##
## La escena NO guarda estado del juego: únicamente pinta lo que recibe y
## emite señales para que la pantalla que la instancie decida qué hacer.

signal continuar
signal pagina_cambiada(delta: int)
signal pagina_nueva
signal pagina_duplicada
signal pagina_borrada
signal nombre_editado(texto: String)
signal apariencia_elegida(id: String)

const Personajes = preload("res://scripts/personajes.gd")
const Configuracion = preload("res://scripts/configuracion.gd")

# Marco 9-patch opcional para la vista previa (se ignora si falta el asset).
const RUTA_MARCO := "res://assets/fantasy-ui-borders/PNG/Default/Border/panel-border-001.png"

# --- Paleta: fantasía oscura con acentos dorados y azules ---
# (Constructores numéricos para que sean expresiones constantes seguras.)
const COLOR_FONDO := Color(0.071, 0.078, 0.110)        # #12141c
const COLOR_PANEL := Color(0.106, 0.122, 0.173)        # #1b1f2c
const COLOR_PANEL_ALTO := Color(0.141, 0.165, 0.231)   # #242a3b
const COLOR_BORDE := Color(0.208, 0.239, 0.337)        # #353d56
const COLOR_BORDE_SUAVE := Color(0.165, 0.188, 0.267)  # #2a3044
const COLOR_TEXTO := Color(0.914, 0.902, 0.863)        # #e9e6dc
const COLOR_TENUE := Color(0.604, 0.639, 0.729)        # #9aa3ba
const COLOR_DORADO := Color(0.851, 0.706, 0.357)       # #d9b45b
const COLOR_DORADO_CLARO := Color(0.941, 0.831, 0.573) # #f0d492
const COLOR_AZUL := Color(0.435, 0.624, 0.878)         # #6f9fe0
const COLOR_VIDA := Color(0.851, 0.482, 0.482)         # #d97b7b
const COLOR_ESCUDO := Color(0.435, 0.753, 0.710)       # #6fc0b5

# --- Nodos que se actualizan desde actualizar() ---
var etiqueta_pagina: Label
var boton_anterior: Button
var boton_siguiente: Button
var boton_borrar: Button

var entrada_nombre: LineEdit
var vista_previa: TextureRect
var etiqueta_apariencia: Label
var _botones_apariencia: Dictionary = {}   # id -> Button
var _valores_stat: Dictionary = {}         # "hp"/"pa"/"pm"/"escudo" -> Label
var etiqueta_build: Label

# Evita reemitir señales mientras actualizar() pinta la interfaz.
var _actualizando := false


func _ready() -> void:
	_construir()
	# Estado inicial de cortesía por si nadie llama a actualizar() todavía.
	actualizar(_pagina_inicial(), 0, 1)


# =====================================================================
# Construcción de la interfaz
# =====================================================================

func _construir() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Fondo oscuro con un leve resplandor azulado en la parte superior.
	var fondo := ColorRect.new()
	fondo.color = COLOR_FONDO
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)

	var brillo := ColorRect.new()
	brillo.color = Color(0.35, 0.45, 0.75, 0.045)
	brillo.set_anchors_preset(Control.PRESET_TOP_WIDE)
	brillo.offset_bottom = 290.0
	brillo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(brillo)

	# Márgenes externos: la escena se adapta al tamaño de la ventana.
	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 28)
	add_child(margen)

	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 14)
	margen.add_child(raiz)

	# --- Cabecera ---
	var cabecera := VBoxContainer.new()
	cabecera.add_theme_constant_override("separation", 4)
	cabecera.add_child(_etiqueta("Crea tu personaje", 34, COLOR_DORADO))
	var subtitulo := _etiqueta(
		"Forja tu héroe: elige nombre, apariencia y estilo base. Después vendrán las habilidades y las aptitudes.",
		15, COLOR_TENUE
	)
	subtitulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cabecera.add_child(subtitulo)
	raiz.add_child(cabecera)

	# Línea decorativa dorada bajo el título.
	var linea := ColorRect.new()
	linea.color = Color(0.85, 0.70, 0.36, 0.35)
	linea.custom_minimum_size = Vector2(0, 2)
	linea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(linea)

	raiz.add_child(_construir_barra_paginas())

	# --- Dos columnas: apariencia | identidad y estilo base ---
	var columnas := HBoxContainer.new()
	columnas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columnas.add_theme_constant_override("separation", 18)
	raiz.add_child(columnas)
	columnas.add_child(_construir_panel_apariencia())
	columnas.add_child(_construir_panel_base())

	raiz.add_child(_construir_pie())


func _construir_barra_paginas() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _caja(COLOR_PANEL, COLOR_BORDE, 10, 1, 10, 6))

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	panel.add_child(fila)

	boton_anterior = _boton("◀", 40)
	boton_anterior.tooltip_text = "Página anterior"
	boton_anterior.pressed.connect(_on_anterior)
	fila.add_child(boton_anterior)

	etiqueta_pagina = _etiqueta("Página 1 de 1", 15, COLOR_TEXTO)
	etiqueta_pagina.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta_pagina.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiqueta_pagina.custom_minimum_size = Vector2(130, 0)
	fila.add_child(etiqueta_pagina)

	boton_siguiente = _boton("▶", 40)
	boton_siguiente.tooltip_text = "Página siguiente"
	boton_siguiente.pressed.connect(_on_siguiente)
	fila.add_child(boton_siguiente)

	# Empuja los botones de gestión a la derecha.
	var relleno := Control.new()
	relleno.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(relleno)

	var separador := VSeparator.new()
	separador.custom_minimum_size = Vector2(12, 0)
	fila.add_child(separador)

	var boton_nueva := _boton("Nueva")
	boton_nueva.tooltip_text = "Crear un personaje nuevo"
	boton_nueva.pressed.connect(_on_nueva)
	fila.add_child(boton_nueva)

	var boton_duplicar := _boton("Duplicar")
	boton_duplicar.tooltip_text = "Copiar el personaje actual"
	boton_duplicar.pressed.connect(_on_duplicar)
	fila.add_child(boton_duplicar)

	boton_borrar = _boton("Borrar")
	boton_borrar.tooltip_text = "Eliminar el personaje actual"
	boton_borrar.pressed.connect(_on_borrar)
	fila.add_child(boton_borrar)

	return panel


func _construir_panel_apariencia() -> Control:
	var contenido := VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 12)
	contenido.add_child(_etiqueta("APARIENCIA", 13, COLOR_DORADO))

	# Marco ornamentado con la vista previa grande del sprite.
	var marco := PanelContainer.new()
	marco.add_theme_stylebox_override("panel", _marco_previa())
	marco.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contenido.add_child(marco)

	var centro := CenterContainer.new()
	marco.add_child(centro)

	var pedestal := PanelContainer.new()
	pedestal.add_theme_stylebox_override(
		"panel", _caja(Color("#141824"), COLOR_BORDE_SUAVE, 14, 1, 18, 18)
	)
	centro.add_child(pedestal)

	vista_previa = TextureRect.new()
	vista_previa.custom_minimum_size = Vector2(192, 192)
	vista_previa.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vista_previa.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vista_previa.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pedestal.add_child(vista_previa)

	etiqueta_apariencia = _etiqueta("Chico 1", 16, COLOR_TEXTO)
	etiqueta_apariencia.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contenido.add_child(etiqueta_apariencia)

	# Cinco miniaturas seleccionables (una sola activa a la vez).
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 8)
	contenido.add_child(fila)

	var grupo := ButtonGroup.new()
	for ap in Personajes.APARIENCIAS:
		var id := str(ap["id"])
		var boton := Button.new()
		boton.toggle_mode = true
		boton.button_group = grupo
		boton.custom_minimum_size = Vector2(50, 50)
		boton.tooltip_text = str(ap["nombre"])
		boton.icon = _atlas_apariencia(id)
		boton.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		boton.add_theme_constant_override("icon_max_width", 36)
		_aplicar_estilo_boton(boton, COLOR_AZUL)
		boton.toggled.connect(_on_apariencia_toggled.bind(id))
		fila.add_child(boton)
		_botones_apariencia[id] = boton

	return _panel(contenido, 0.85)


func _construir_panel_base() -> Control:
	var contenido := VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 10)

	contenido.add_child(_etiqueta("NOMBRE", 13, COLOR_DORADO))
	entrada_nombre = LineEdit.new()
	entrada_nombre.max_length = 24
	entrada_nombre.placeholder_text = "Nombre de tu personaje"
	entrada_nombre.add_theme_stylebox_override(
		"normal", _caja(Color("#151823"), COLOR_BORDE, 8, 1, 12, 8)
	)
	entrada_nombre.add_theme_stylebox_override(
		"focus", _caja(Color("#151823"), COLOR_DORADO, 8, 1, 12, 8)
	)
	entrada_nombre.add_theme_color_override("font_color", COLOR_TEXTO)
	entrada_nombre.add_theme_color_override("font_placeholder_color", Color("#6b7490"))
	entrada_nombre.add_theme_color_override("caret_color", COLOR_DORADO)
	entrada_nombre.text_changed.connect(_on_nombre_cambiado)
	contenido.add_child(entrada_nombre)

	contenido.add_child(_etiqueta("PERSONAJE GENÉRICO", 13, COLOR_DORADO))

	# Resumen de las estadísticas base: iguales para todos (sin clases).
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	chips.add_child(_chip("hp", "Vida", COLOR_VIDA))
	chips.add_child(_chip("pa", "PA", COLOR_DORADO))
	chips.add_child(_chip("pm", "PM", COLOR_AZUL))
	chips.add_child(_chip("escudo", "Escudo", COLOR_ESCUDO))
	contenido.add_child(chips)

	for clave in Configuracion.STATS_BASE:
		if _valores_stat.has(clave):
			(_valores_stat[clave] as Label).text = str(Configuracion.STATS_BASE[clave])

	var descripcion := _etiqueta(
		"Sin clases ni profesiones: todos parten de las mismas estadísticas. Tu estilo lo definen las habilidades que elijas y las aptitudes que repartas.",
		14,
		COLOR_TENUE
	)
	descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	descripcion.size_flags_vertical = Control.SIZE_EXPAND_FILL
	descripcion.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	contenido.add_child(descripcion)

	etiqueta_build = _etiqueta("", 12, Color("#7b849e"))
	contenido.add_child(etiqueta_build)

	return _panel(contenido, 1.15)


func _construir_pie() -> Control:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)

	var pista := _etiqueta(
		"Puedes crear varios personajes y alternar entre ellos cuando quieras.",
		13, COLOR_TENUE
	)
	pista.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fila.add_child(pista)

	var relleno := Control.new()
	relleno.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(relleno)

	var boton := Button.new()
	boton.text = "Continuar"
	boton.custom_minimum_size = Vector2(210, 48)
	boton.add_theme_font_size_override("font_size", 18)
	boton.add_theme_stylebox_override(
		"normal", _caja(COLOR_DORADO, COLOR_DORADO_CLARO, 10, 1, 22, 10)
	)
	boton.add_theme_stylebox_override(
		"hover", _caja(COLOR_DORADO_CLARO, Color("#fff0c0"), 10, 1, 22, 10)
	)
	boton.add_theme_stylebox_override(
		"pressed", _caja(Color("#b8943f"), COLOR_DORADO, 10, 1, 22, 10)
	)
	boton.add_theme_color_override("font_color", Color("#1a1610"))
	boton.add_theme_color_override("font_hover_color", Color("#1a1610"))
	boton.add_theme_color_override("font_pressed_color", Color("#1a1610"))
	boton.add_theme_color_override("font_focus_color", Color("#1a1610"))
	boton.pressed.connect(_on_continuar)
	fila.add_child(boton)

	return fila


# =====================================================================
# Pintado desde el estado recibido
# =====================================================================

## Pinta una página de creación. No modifica el diccionario recibido.
func actualizar(pagina: Dictionary, indice: int, total: int) -> void:
	if etiqueta_pagina == null:
		return

	var total_seguro := maxi(total, 1)
	var idx := clampi(indice, 0, total_seguro - 1)
	_actualizando = true

	etiqueta_pagina.text = "Página %d de %d" % [idx + 1, total_seguro]
	boton_anterior.disabled = idx <= 0
	boton_siguiente.disabled = idx >= total_seguro - 1
	boton_borrar.disabled = total_seguro <= 1

	var nombre := str(pagina.get("nombre", ""))
	if entrada_nombre.text != nombre:
		entrada_nombre.text = nombre

	# Apariencia: marcamos la miniatura correspondiente y refrescamos la previa.
	var ap_id := str(pagina.get("apariencia", ""))
	if not _botones_apariencia.has(ap_id):
		ap_id = str(Personajes.APARIENCIAS[0]["id"]) if not Personajes.APARIENCIAS.is_empty() else ""
	for id in _botones_apariencia:
		(_botones_apariencia[id] as Button).set_pressed_no_signal(str(id) == ap_id)
	_pintar_apariencia(ap_id)

	# Resumen informativo del resto de datos de la página.
	var habilidades: Array = pagina.get("habilidades", [])
	var aptitudes: Dictionary = pagina.get("aptitudes", {})
	var puntos := 0
	for valor in aptitudes.values():
		puntos += int(valor)
	etiqueta_build.text = "Nivel %d · %d habilidades · %d puntos de aptitud" % [
		int(pagina.get("nivel", 1)), habilidades.size(), puntos,
	]

	_actualizando = false


func _pintar_apariencia(id: String) -> void:
	if vista_previa:
		var ruta := Personajes.ruta_idle(id)
		if ResourceLoader.exists(ruta):
			var atlas := AtlasTexture.new()
			atlas.atlas = load(ruta) as Texture2D
			# Fotograma frontal en reposo de la hoja 96x128.
			atlas.region = Rect2(32, 0, 32, 32)
			vista_previa.texture = atlas
		else:
			vista_previa.texture = null
	if etiqueta_apariencia:
		etiqueta_apariencia.text = _nombre_apariencia(id)


# =====================================================================
# Señales de interacción
# =====================================================================

func _on_anterior() -> void:
	pagina_cambiada.emit(-1)


func _on_siguiente() -> void:
	pagina_cambiada.emit(1)


func _on_nueva() -> void:
	pagina_nueva.emit()


func _on_duplicar() -> void:
	pagina_duplicada.emit()


func _on_borrar() -> void:
	pagina_borrada.emit()


func _on_continuar() -> void:
	continuar.emit()


func _on_nombre_cambiado(texto: String) -> void:
	if _actualizando:
		return
	nombre_editado.emit(texto)


func _on_apariencia_toggled(activado: bool, id: String) -> void:
	if _actualizando or not activado:
		return
	_pintar_apariencia(id)
	apariencia_elegida.emit(id)


# =====================================================================
# Utilidades de construcción
# =====================================================================

func _panel(contenido: Control, proporcion: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _caja_panel())
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = proporcion
	panel.add_child(contenido)
	return panel


func _caja_panel() -> StyleBoxFlat:
	var estilo := _caja(COLOR_PANEL, COLOR_BORDE_SUAVE, 12, 1, 18, 18)
	estilo.shadow_color = Color(0, 0, 0, 0.35)
	estilo.shadow_size = 8
	estilo.shadow_offset = Vector2(0, 3)
	return estilo


## Marco 9-patch para la vista previa; cae a una caja plana si falta el asset.
func _marco_previa() -> StyleBox:
	if ResourceLoader.exists(RUTA_MARCO):
		var tex := load(RUTA_MARCO) as Texture2D
		if tex != null:
			var estilo := StyleBoxTexture.new()
			estilo.texture = tex
			estilo.texture_margin_left = 10
			estilo.texture_margin_right = 10
			estilo.texture_margin_top = 10
			estilo.texture_margin_bottom = 10
			estilo.content_margin_left = 12
			estilo.content_margin_right = 12
			estilo.content_margin_top = 12
			estilo.content_margin_bottom = 12
			estilo.modulate_color = Color(0.72, 0.78, 0.95)
			return estilo
	return _caja(Color("#161a26"), COLOR_BORDE, 14, 1, 12, 12)


func _etiqueta(texto: String, tamano: int = 15, color: Color = COLOR_TEXTO) -> Label:
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.add_theme_font_size_override("font_size", tamano)
	etiqueta.add_theme_color_override("font_color", color)
	return etiqueta


func _boton(texto: String, ancho_min: int = 0) -> Button:
	var boton := Button.new()
	boton.text = texto
	if ancho_min > 0:
		boton.custom_minimum_size = Vector2(ancho_min, 34)
	else:
		boton.custom_minimum_size = Vector2(0, 34)
	_aplicar_estilo_boton(boton)
	return boton


func _aplicar_estilo_boton(boton: Button, acento: Color = COLOR_BORDE) -> void:
	boton.add_theme_stylebox_override(
		"normal", _caja(COLOR_PANEL_ALTO, acento, 8, 1, 10, 5)
	)
	boton.add_theme_stylebox_override(
		"hover", _caja(Color("#2b3246"), COLOR_DORADO, 8, 1, 10, 5)
	)
	boton.add_theme_stylebox_override(
		"pressed", _caja(Color("#3a3322"), COLOR_DORADO, 8, 2, 10, 5)
	)
	boton.add_theme_stylebox_override(
		"focus", _caja(Color(0, 0, 0, 0), COLOR_DORADO, 8, 1, 10, 5)
	)
	boton.add_theme_stylebox_override(
		"disabled", _caja(Color("#171a24"), Color("#282e40"), 8, 1, 10, 5)
	)
	boton.add_theme_color_override("font_color", COLOR_TEXTO)
	boton.add_theme_color_override("font_hover_color", COLOR_DORADO_CLARO)
	boton.add_theme_color_override("font_pressed_color", COLOR_DORADO_CLARO)
	boton.add_theme_color_override("font_focus_color", COLOR_TEXTO)
	boton.add_theme_color_override("font_disabled_color", Color("#59617a"))


func _chip(clave: String, titulo: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		"panel", _caja(color.darkened(0.78), color.darkened(0.35), 8, 1, 8, 4)
	)

	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 6)
	fila.add_child(_etiqueta(titulo, 12, COLOR_TENUE))

	var valor := _etiqueta("0", 16, color)
	fila.add_child(valor)
	panel.add_child(fila)

	_valores_stat[clave] = valor
	return panel


func _caja(
	fondo: Color,
	borde: Color,
	radio: int = 8,
	grosor: int = 1,
	margen_h: int = 10,
	margen_v: int = 6
) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = fondo
	estilo.border_color = borde
	estilo.set_border_width_all(grosor)
	estilo.set_corner_radius_all(radio)
	estilo.content_margin_left = margen_h
	estilo.content_margin_right = margen_h
	estilo.content_margin_top = margen_v
	estilo.content_margin_bottom = margen_v
	return estilo


func _atlas_apariencia(id: String) -> Texture2D:
	var ruta := Personajes.ruta_idle(id)
	if not ResourceLoader.exists(ruta):
		return null
	var tex := load(ruta) as Texture2D
	if tex == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(32, 0, 32, 32)
	return atlas


func _nombre_apariencia(id: String) -> String:
	for ap in Personajes.APARIENCIAS:
		if str(ap["id"]) == id:
			return str(ap["nombre"])
	return id


func _pagina_inicial() -> Dictionary:
	return {
		"nombre": "Personaje 1",
		"apariencia": "male_01",
		"nivel": 1,
		"habilidades": [],
		"aptitudes": {},
	}
