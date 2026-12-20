extends Node

## Prueba unitaria headless de reglas y datos (nivel N1).
## Solo precarga scripts RefCounted: NO carga la escena del juego.
##   godot --headless --path prototipo-godot res://pruebas/prueba_reglas.tscn
## Si todo pasa imprime "REGLAS OK · N comprobaciones" y sale con código 0.
## Si algo falla, imprime cada fallo y sale con código 1.
## Un temporizador de seguridad de 15 s evita que el proceso headless se cuelgue.

const Datos = preload("res://scripts/datos.gd")
const Aptitudes = preload("res://scripts/aptitudes.gd")
const Progresion = preload("res://scripts/progresion.gd")
const Mapas = preload("res://scripts/mapas.gd")
const Personajes = preload("res://scripts/personajes.gd")
const Npcs = preload("res://scripts/npcs.gd")

const AOE_VALIDOS := ["unica", "radio1", "cruz"]
const TIPOS_VALIDOS := ["danio", "cura", "escudo", "teletransporte", "impulso"]

var _comprobaciones := 0
var _fallos := 0
var _terminado := false


func _ready() -> void:
	get_tree().create_timer(15.0).timeout.connect(_on_timeout)
	_probar_datos()
	_probar_sinergias()
	_probar_aptitudes()
	_probar_progresion()
	_probar_npcs()
	_probar_mapa()
	_terminado = true
	if _fallos == 0:
		print("REGLAS OK · %d comprobaciones" % _comprobaciones)
		get_tree().quit(0)
	else:
		print("REGLAS FALLIDAS · %d fallo(s) en %d comprobaciones" % [_fallos, _comprobaciones])
		get_tree().quit(1)


func _on_timeout() -> void:
	if _terminado:
		return
	print("TIMEOUT · la prueba no terminó en 15 s")
	get_tree().quit(1)


## Cuenta una comprobación y, si falla, la anota con un mensaje legible.
func _comprobar(condicion: bool, mensaje: String) -> void:
	_comprobaciones += 1
	if condicion:
		return
	_fallos += 1
	print("FALLO: " + mensaje)


# --- DATOS: hechizos -------------------------------------------------------

func _probar_datos() -> void:
	var ids := {}
	for h in Datos.HECHIZOS:
		var id := str(h.get("id", ""))
		_comprobar(id != "", "hay un hechizo sin id")
		_comprobar(not ids.has(id), "id de hechizo duplicado: " + id)
		ids[id] = true
		_comprobar(int(h.get("pa", 0)) > 0, "hechizo %s: pa debe ser > 0" % id)
		var rmin := int(h.get("rango_min", 0))
		var rmax := int(h.get("rango_max", 0))
		_comprobar(rmin <= rmax, "hechizo %s: rango_min (%d) > rango_max (%d)" % [id, rmin, rmax])
		var aoe := str(h.get("aoe", ""))
		_comprobar(aoe in AOE_VALIDOS, "hechizo %s: aoe inválida '%s'" % [id, aoe])
		var tipo := str(h.get("tipo", ""))
		_comprobar(tipo in TIPOS_VALIDOS, "hechizo %s: tipo inválido '%s'" % [id, tipo])
		var escuela := str(h.get("escuela", ""))
		_comprobar(Datos.ESCUELAS.has(escuela), "hechizo %s: escuela inexistente '%s'" % [id, escuela])
		if tipo == "danio":
			_comprobar(int(h.get("danio", 0)) > 0, "hechizo %s: tipo danio exige danio > 0" % id)
		if h.has("cura"):
			_comprobar(int(h["cura"]) > 0, "hechizo %s: cura debe ser > 0" % id)
		if h.has("escudo"):
			_comprobar(int(h["escudo"]) > 0, "hechizo %s: escudo debe ser > 0" % id)


# --- DATOS: sinergias ------------------------------------------------------

func _probar_sinergias() -> void:
	var ids := {}
	for s in Datos.SINERGIAS:
		var id := str(s.get("id", ""))
		_comprobar(id != "", "hay una sinergia sin id")
		_comprobar(not ids.has(id), "id de sinergia duplicado: " + id)
		ids[id] = true
		var escuelas: Array = s.get("escuelas", [])
		_comprobar(not escuelas.is_empty(), "sinergia %s: no define escuelas" % id)
		for e in escuelas:
			_comprobar(Datos.ESCUELAS.has(str(e)), "sinergia %s: escuela inexistente '%s'" % [id, str(e)])
		_comprobar(float(s.get("valor", 0)) > 0.0, "sinergia %s: valor debe ser > 0" % id)


# --- APTITUDES ------------------------------------------------------------

func _probar_aptitudes() -> void:
	var ids := {}
	for a in Aptitudes.APTITUDES:
		var id := str(a.get("id", ""))
		_comprobar(id != "", "hay una aptitud sin id")
		_comprobar(not ids.has(id), "id de aptitud duplicado: " + id)
		ids[id] = true
		_comprobar(int(a.get("coste", 0)) >= 1, "aptitud %s: coste debe ser >= 1" % id)
		_comprobar(int(a.get("max", 0)) >= 1, "aptitud %s: max debe ser >= 1" % id)
		_comprobar(int(a.get("valor", 0)) >= 1, "aptitud %s: valor debe ser >= 1" % id)

	# APTITUD_HECHIZO debe cubrir todos los hechizos y no tener entradas sobrantes.
	var hechizos := {}
	for h in Datos.HECHIZOS:
		hechizos[str(h.get("id", ""))] = true
	for id_h in hechizos:
		_comprobar(Aptitudes.APTITUD_HECHIZO.has(id_h), "APTITUD_HECHIZO no cubre el hechizo " + str(id_h))
	for id_h in Aptitudes.APTITUD_HECHIZO:
		_comprobar(hechizos.has(str(id_h)), "APTITUD_HECHIZO tiene una entrada sobrante: " + str(id_h))
		var maestria := str(Aptitudes.APTITUD_HECHIZO[id_h])
		var aptitud: Dictionary = Aptitudes.por_id(maestria)
		_comprobar(str(aptitud.get("id", "")) == maestria,
			"APTITUD_HECHIZO[%s] apunta a una maestría inexistente: %s" % [str(id_h), maestria])
		_comprobar(str(aptitud.get("grupo", "")) == "elemento",
			"la maestría %s de %s no es de grupo elemento" % [maestria, str(id_h)])


# --- PROGRESIÓN -----------------------------------------------------------

func _probar_progresion() -> void:
	_comprobar(Progresion.NIVEL_MAX == 16, "NIVEL_MAX debe ser 16 (es %d)" % Progresion.NIVEL_MAX)
	var ranuras_previas := -1
	var puntos_previos := -1
	for nivel in range(1, Progresion.NIVEL_MAX + 1):
		var ranuras := Progresion.ranuras_en(nivel)
		_comprobar(ranuras >= 2 and ranuras <= 6, "nivel %d: ranuras_en=%d fuera de 2..6" % [nivel, ranuras])
		_comprobar(ranuras >= ranuras_previas,
			"nivel %d: ranuras_en no es monótona (%d tras %d)" % [nivel, ranuras, ranuras_previas])
		ranuras_previas = ranuras
		var puntos := Progresion.puntos_totales(nivel)
		_comprobar(puntos >= puntos_previos,
			"nivel %d: puntos_totales no es monótono (%d tras %d)" % [nivel, puntos, puntos_previos])
		puntos_previos = puntos
		_comprobar(Progresion.xp_para_subir(nivel) > 0, "nivel %d: xp_para_subir debe ser > 0" % nivel)
	for n in Progresion.RANURAS_POR_NIVEL:
		var nivel := int(n)
		_comprobar(nivel >= 1 and nivel <= Progresion.NIVEL_MAX,
			"RANURAS_POR_NIVEL: clave %d fuera de 1..%d" % [nivel, Progresion.NIVEL_MAX])
		var valor := int(Progresion.RANURAS_POR_NIVEL[n])
		_comprobar(valor >= 2 and valor <= 6, "RANURAS_POR_NIVEL[%d]=%d fuera de 2..6" % [nivel, valor])


# --- NPCs -----------------------------------------------------------------

func _probar_npcs() -> void:
	var ids := {}
	var escuelas := {}
	var apariencias := {}
	for a in Personajes.APARIENCIAS:
		apariencias[str(a.get("id", ""))] = true
	for npc in Npcs.NPCS:
		var id := str(npc.get("id", ""))
		_comprobar(id != "", "hay un NPC sin id")
		_comprobar(not ids.has(id), "id de NPC duplicado: " + id)
		ids[id] = true
		var escuela := str(npc.get("escuela", ""))
		if escuela != "":
			escuelas[escuela] = true
		var apariencia := str(npc.get("apariencia", ""))
		_comprobar(apariencias.has(apariencia), "NPC %s: apariencia inexistente '%s'" % [id, apariencia])
	for escuela in Datos.ESCUELAS:
		_comprobar(escuelas.has(str(escuela)), "no hay maestro para la escuela " + str(escuela))


# --- MAPA -----------------------------------------------------------------

func _probar_mapa() -> void:
	_comprobar(Mapas.MAPA_PRINCIPAL.size() == Mapas.ALTO,
		"MAPA_PRINCIPAL tiene %d filas y ALTO es %d" % [Mapas.MAPA_PRINCIPAL.size(), Mapas.ALTO])
	for y in Mapas.MAPA_PRINCIPAL.size():
		var fila := str(Mapas.MAPA_PRINCIPAL[y])
		_comprobar(fila.length() == Mapas.ANCHO,
			"fila %d mide %d y ANCHO es %d" % [y, fila.length(), Mapas.ANCHO])
	_comprobar(_transitable(Mapas.JUGADOR_INICIO),
		"JUGADOR_INICIO %s no es transitable" % str(Mapas.JUGADOR_INICIO))
	for i in Mapas.ENEMIGOS_INICIO.size():
		var celda: Vector2i = Mapas.ENEMIGOS_INICIO[i]
		_comprobar(_transitable(celda), "ENEMIGOS_INICIO[%d] %s no es transitable" % [i, str(celda)])
	var alcanzables := _alcanzables_desde(Mapas.JUGADOR_INICIO)
	for i in Mapas.ENEMIGOS_INICIO.size():
		var celda: Vector2i = Mapas.ENEMIGOS_INICIO[i]
		_comprobar(alcanzables.has(celda),
			"ENEMIGOS_INICIO[%d] %s no es alcanzable desde JUGADOR_INICIO" % [i, str(celda)])


func _transitable(celda: Vector2i) -> bool:
	if celda.x < 0 or celda.y < 0 or celda.x >= Mapas.ANCHO or celda.y >= Mapas.ALTO:
		return false
	return not Mapas.bloquea(celda)


## BFS en 4 direcciones desde `inicio`; devuelve un diccionario Vector2i -> true.
func _alcanzables_desde(inicio: Vector2i) -> Dictionary:
	var visitadas := {inicio: true}
	var cola: Array[Vector2i] = [inicio]
	var siguiente := 0
	var direcciones: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	while siguiente < cola.size():
		var actual: Vector2i = cola[siguiente]
		siguiente += 1
		for dir in direcciones:
			var vecina: Vector2i = actual + dir
			if visitadas.has(vecina):
				continue
			if not _transitable(vecina):
				continue
			visitadas[vecina] = true
			cola.append(vecina)
	return visitadas
