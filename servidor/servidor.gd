extends Node

## Servidor autoritativo multijugador del prototipo (protocolo v1, JSON sobre WebSocket).
##
## Escucha en el puerto 9080 (configurable) y mantiene una única sala global.
## Es autoritativo: valida el nombre, el movimiento contra el mapa y las acciones
## de combate (turno, PA, alcance, celda objetivo) antes de difundir nada.
## Solo LEE scripts/mapas.gd y scripts/datos.gd; no los modifica.
##
## Usa TCPServer + WebSocketPeer (en vez de WebSocketMultiplayerPeer) para que el
## protocolo sea JSON puro desde el primer paquete, sin saludos binarios internos.
##
## Arranque headless:
##   godot --headless --path prototipo-godot res://servidor/servidor.tscn
##   godot --headless --path prototipo-godot res://servidor/servidor.tscn -- --puerto=9081

const Mapas = preload("res://scripts/mapas.gd")
const Datos = preload("res://scripts/datos.gd")

const PUERTO_POR_DEFECTO := 9080
const MAX_LARGO_NOMBRE := 24
const PA_INICIAL := 6
const PM_INICIAL := 3
const HP_INICIAL := 100
const ENEMIGOS_POR_COMBATE := 2

@export var puerto: int = PUERTO_POR_DEFECTO

var _tcp: TCPServer = null
var _sockets: Array = []          # todas las conexiones WebSocket abiertas
var _socket_a_cliente := {}      # id de instancia del socket -> id de cliente
var _conexiones := {}            # id de cliente -> WebSocketPeer
var _jugadores := {}             # id de cliente -> {id, nombre, x, y, hp, hp_max, pa, pm}
var _enemigos_mundo: Array = []
var _combate := {}               # estado del combate actual; vacío si no hay combate
var _siguiente_id := 1


func _ready() -> void:
	_leer_argumentos()
	_crear_enemigos_mundo()
	_arrancar_servidor()


func _exit_tree() -> void:
	for ws in _sockets:
		ws.close()
	_sockets.clear()
	if _tcp != null:
		_tcp.stop()
		_tcp = null


# ---------------------------------------------------------------------------
# Arranque
# ---------------------------------------------------------------------------

func _leer_argumentos() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var arg := args[i]
		if arg.begins_with("--puerto="):
			puerto = int(arg.get_slice("=", 1))
		elif arg == "--puerto" and i + 1 < args.size():
			puerto = int(args[i + 1])


func _arrancar_servidor() -> void:
	_tcp = TCPServer.new()
	var err := _tcp.listen(puerto, "*")
	if err != OK:
		push_error("No se pudo abrir el puerto %d (error %d)" % [puerto, err])
		_tcp = null
		get_tree().quit(1)
		return
	print("[servidor] escuchando en ws://0.0.0.0:%d" % puerto)


func _crear_enemigos_mundo() -> void:
	var i := 1
	for celda in Mapas.ENEMIGOS_INICIO:
		_enemigos_mundo.append({
			"id": i,
			"nombre": "Muñeco %d" % i,
			"x": celda.x,
			"y": celda.y,
			"hp": int(Datos.ENEMIGO_BASE["hp"]),
			"hp_max": int(Datos.ENEMIGO_BASE["hp"]),
		})
		i += 1


# ---------------------------------------------------------------------------
# Bucle de red
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _tcp == null:
		return
	# Acepta conexiones TCP nuevas y las envuelve en un WebSocketPeer.
	while _tcp.is_connection_available():
		var conexion := _tcp.take_connection()
		if conexion == null:
			continue
		var ws := WebSocketPeer.new()
		if ws.accept_stream(conexion) != OK:
			continue
		_sockets.append(ws)
		print("[servidor] conexión abierta")
	# Sondea cada socket: handshake, paquetes y cierres.
	for ws in _sockets.duplicate():
		ws.poll()
		match ws.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				while ws.get_available_packet_count() > 0:
					_procesar_paquete(ws, ws.get_packet())
			WebSocketPeer.STATE_CLOSED:
				_cerrar_socket(ws)


func _cerrar_socket(ws: WebSocketPeer) -> void:
	_sockets.erase(ws)
	var id := int(_socket_a_cliente.get(ws.get_instance_id(), -1))
	_socket_a_cliente.erase(ws.get_instance_id())
	print("[servidor] conexión cerrada (jugador %d)" % id)
	if id < 0:
		return
	_conexiones.erase(id)
	_jugadores.erase(id)
	if _combate_activo():
		_quitar_del_combate(id)
	_difundir({"tipo": "jugador_salido", "id": id})
	_difundir_estado()


func _procesar_paquete(ws: WebSocketPeer, bytes: PackedByteArray) -> void:
	var texto := bytes.get_string_from_utf8()
	var datos = JSON.parse_string(texto)
	if typeof(datos) != TYPE_DICTIONARY:
		_error_socket(ws, "mensaje inválido: se esperaba un objeto JSON")
		return
	var tipo := str(datos.get("tipo", ""))
	match tipo:
		"entrar":
			_entrar(ws, datos)
		"mover":
			_mover(ws, datos)
		"iniciar_combate":
			_iniciar_combate(ws, datos)
		"accion":
			_accion(ws, datos)
		"pasar_turno":
			_pasar_turno(ws)
		"":
			_error_socket(ws, "falta el campo 'tipo'")
		_:
			_error_socket(ws, "tipo desconocido: %s" % tipo)


# ---------------------------------------------------------------------------
# Mensajes de cliente
# ---------------------------------------------------------------------------

func _entrar(ws: WebSocketPeer, datos: Dictionary) -> void:
	var instancia := ws.get_instance_id()
	if _socket_a_cliente.has(instancia):
		_error_socket(ws, "ya has entrado en la partida")
		return
	var nombre := str(datos.get("nombre", "")).strip_edges()
	if nombre.is_empty():
		_error_socket(ws, "el nombre no puede estar vacío")
		return
	if nombre.length() > MAX_LARGO_NOMBRE:
		nombre = nombre.substr(0, MAX_LARGO_NOMBRE)
	var id := _siguiente_id
	_siguiente_id += 1
	var inicio := _celda_libre_cerca(Mapas.JUGADOR_INICIO)
	_jugadores[id] = {
		"id": id,
		"nombre": nombre,
		"x": inicio.x,
		"y": inicio.y,
		"hp": HP_INICIAL,
		"hp_max": HP_INICIAL,
		"pa": PA_INICIAL,
		"pm": PM_INICIAL,
	}
	_socket_a_cliente[instancia] = id
	_conexiones[id] = ws
	print("[servidor] entra el jugador %d '%s' en (%d,%d)" % [id, nombre, inicio.x, inicio.y])
	_enviar(id, {"tipo": "bienvenida", "id": id, "jugadores": _lista_jugadores()})
	_difundir_excepto(id, {"tipo": "jugador_unido", "id": id, "nombre": nombre})
	_difundir_estado()


func _mover(ws: WebSocketPeer, datos: Dictionary) -> void:
	var id := _id_de_socket(ws)
	if id < 0:
		_error_socket(ws, "primero envía 'entrar'")
		return
	if _combate_activo():
		_error_jugador(id, "no puedes moverte durante el combate")
		return
	var x = _entero(datos, "x")
	var y = _entero(datos, "y")
	if x == null or y == null:
		_error_jugador(id, "mover requiere 'x' e 'y' enteros")
		return
	var celda := Vector2i(int(x), int(y))
	if not _dentro_del_mapa(celda):
		_error_jugador(id, "celda fuera del mapa (%d,%d); el mapa mide %dx%d" % [celda.x, celda.y, Mapas.ANCHO, Mapas.ALTO])
		return
	if Mapas.bloquea(celda):
		_error_jugador(id, "la celda (%d,%d) está bloqueada (%s)" % [celda.x, celda.y, str(Mapas.tipo_en(celda)["nombre"])])
		return
	var ocupante := _jugador_en(celda)
	if ocupante >= 0 and ocupante != id:
		_error_jugador(id, "la celda (%d,%d) ya la ocupa el jugador %d" % [celda.x, celda.y, ocupante])
		return
	var jugador: Dictionary = _jugadores[id]
	jugador["x"] = celda.x
	jugador["y"] = celda.y
	print("[servidor] jugador %d se mueve a (%d,%d)" % [id, celda.x, celda.y])
	_difundir_estado()


func _iniciar_combate(ws: WebSocketPeer, datos: Dictionary) -> void:
	var id := _id_de_socket(ws)
	if id < 0:
		_error_socket(ws, "primero envía 'entrar'")
		return
	if _combate_activo():
		_error_jugador(id, "ya hay un combate en curso")
		return
	var objetivo = _entero(datos, "objetivo")
	if objetivo == null:
		_error_jugador(id, "iniciar_combate requiere 'objetivo'")
		return
	if int(objetivo) < 0 or int(objetivo) >= _enemigos_mundo.size():
		_error_jugador(id, "objetivo inválido: %d (hay %d enemigos en el mundo)" % [int(objetivo), _enemigos_mundo.size()])
		return
	var participantes := _ids_por_llegada()
	var enemigos := _crear_enemigos_combate(int(participantes[0]), int(objetivo))
	_combate = {
		"participantes": participantes,
		"turno": 0,
		"ronda": 1,
		"enemigos": enemigos,
	}
	for j_id in participantes:
		_jugadores[j_id]["pa"] = PA_INICIAL
		_jugadores[j_id]["pm"] = PM_INICIAL
	print("[servidor] combate iniciado: participantes=%s enemigos=%d" % [str(participantes), enemigos.size()])
	_difundir({
		"tipo": "combate_iniciado",
		"participantes": participantes,
		"enemigos": _enemigos_publicos(enemigos),
		"turno": int(participantes[0]),
	})
	_anunciar_turno()


func _accion(ws: WebSocketPeer, datos: Dictionary) -> void:
	var id := _id_de_socket(ws)
	if id < 0:
		_error_socket(ws, "primero envía 'entrar'")
		return
	if not _combate_activo():
		_error_jugador(id, "no hay ningún combate en curso")
		return
	if _quien_actua() != id:
		_error_jugador(id, "no es tu turno (actúa el jugador %d)" % _quien_actua())
		return
	var hechizo_id := str(datos.get("hechizo", ""))
	var hechizo := _hechizo(hechizo_id)
	if hechizo.is_empty():
		_error_jugador(id, "hechizo desconocido: '%s'" % hechizo_id)
		return
	var celda_leida = _leer_celda(datos)
	if celda_leida == null:
		_error_jugador(id, "accion requiere 'celda' con 'x' e 'y' enteros")
		return
	var celda: Vector2i = celda_leida
	if not _dentro_del_mapa(celda):
		_error_jugador(id, "celda objetivo fuera del mapa (%d,%d)" % [celda.x, celda.y])
		return
	var jugador: Dictionary = _jugadores[id]
	var coste := int(hechizo.get("pa", 0))
	if int(jugador["pa"]) < coste:
		_error_jugador(id, "PA insuficientes para %s: quedan %d, cuesta %d" % [hechizo_id, int(jugador["pa"]), coste])
		return
	var origen := Vector2i(int(jugador["x"]), int(jugador["y"]))
	var distancia := absi(celda.x - origen.x) + absi(celda.y - origen.y)
	var rango_min := int(hechizo.get("rango_min", 0))
	var rango_max := int(hechizo.get("rango_max", 0))
	if distancia < rango_min or distancia > rango_max:
		_error_jugador(id, "%s fuera de alcance: distancia %d, rango %d-%d" % [hechizo_id, distancia, rango_min, rango_max])
		return

	# Acción válida: se descuenta el coste y se aplica el efecto simplificado.
	jugador["pa"] = int(jugador["pa"]) - coste
	var afectados: Array = []
	var danio_total := 0
	var cura_total := 0
	match str(hechizo.get("tipo", "")):
		"danio":
			for enemigo in _combate["enemigos"]:
				if int(enemigo["hp"]) <= 0:
					continue
				if _celda_afectada(hechizo, celda, Vector2i(int(enemigo["x"]), int(enemigo["y"]))):
					var danio := int(hechizo.get("danio", 0))
					enemigo["hp"] = int(enemigo["hp"]) - danio
					danio_total += danio
					afectados.append({"id": int(enemigo["id"]), "hp": int(enemigo["hp"])})
		"cura":
			cura_total = int(hechizo.get("cura", 0))
			jugador["hp"] = mini(int(jugador["hp_max"]), int(jugador["hp"]) + cura_total)
		_:
			pass  # escudo, teletransporte e impulso quedan pendientes (ver README)

	var resultado := {
		"celda": {"x": celda.x, "y": celda.y},
		"danio": danio_total,
		"afectados": afectados,
	}
	if cura_total > 0:
		resultado["cura"] = cura_total
	_difundir({"tipo": "accion_resuelta", "hechizo": hechizo_id, "resultado": resultado})
	print("[servidor] %s del jugador %d: daño=%d afectados=%s" % [hechizo_id, id, danio_total, str(afectados)])
	_comprobar_fin_combate()
	if _combate_activo():
		_anunciar_turno()


func _pasar_turno(ws: WebSocketPeer) -> void:
	var id := _id_de_socket(ws)
	if id < 0:
		_error_socket(ws, "primero envía 'entrar'")
		return
	if not _combate_activo():
		_error_jugador(id, "no hay ningún combate en curso")
		return
	if _quien_actua() != id:
		_error_jugador(id, "no es tu turno (actúa el jugador %d)" % _quien_actua())
		return
	var total := int(_combate["participantes"].size())
	_combate["turno"] = (int(_combate["turno"]) + 1) % total
	_combate["ronda"] = int(_combate["ronda"]) + 1
	var nuevo := _quien_actua()
	_jugadores[nuevo]["pa"] = PA_INICIAL
	_jugadores[nuevo]["pm"] = PM_INICIAL
	print("[servidor] pasa el turno al jugador %d" % nuevo)
	_anunciar_turno()


# ---------------------------------------------------------------------------
# Combate
# ---------------------------------------------------------------------------

func _combate_activo() -> bool:
	return not _combate.is_empty()


func _quien_actua() -> int:
	if not _combate_activo():
		return -1
	return int(_combate["participantes"][int(_combate["turno"])])


func _anunciar_turno() -> void:
	var id := _quien_actua()
	if id < 0:
		return
	var jugador: Dictionary = _jugadores[id]
	_difundir({"tipo": "turno", "quien": id, "pa": int(jugador["pa"]), "pm": int(jugador["pm"])})


func _crear_enemigos_combate(lider_id: int, objetivo: int) -> Array:
	var centro := Vector2i(int(_jugadores[lider_id]["x"]), int(_jugadores[lider_id]["y"]))
	var nombre_base := "Muñeco de práctica"
	if objetivo >= 0 and objetivo < _enemigos_mundo.size():
		nombre_base = str(_enemigos_mundo[objetivo]["nombre"])
	var celdas := _celdas_libres_cerca(centro, ENEMIGOS_POR_COMBATE)
	var enemigos: Array = []
	for i in ENEMIGOS_POR_COMBATE:
		var celda: Vector2i = celdas[i] if i < celdas.size() else centro + Vector2i(i + 1, 0)
		enemigos.append({
			"id": i + 1,
			"nombre": "%s %d" % [nombre_base, i + 1],
			"x": celda.x,
			"y": celda.y,
			"hp": int(Datos.ENEMIGO_BASE["hp"]),
			"hp_max": int(Datos.ENEMIGO_BASE["hp"]),
		})
	return enemigos


func _celda_afectada(hechizo: Dictionary, centro: Vector2i, objetivo: Vector2i) -> bool:
	match str(hechizo.get("aoe", "unica")):
		"radio1":
			return maxi(absi(objetivo.x - centro.x), absi(objetivo.y - centro.y)) <= 1
		"cruz":
			return absi(objetivo.x - centro.x) + absi(objetivo.y - centro.y) <= 1
		_:
			return objetivo == centro


func _comprobar_fin_combate() -> void:
	if not _combate_activo():
		return
	for enemigo in _combate["enemigos"]:
		if int(enemigo["hp"]) > 0:
			return
	print("[servidor] combate ganado")
	_difundir({"tipo": "fin_combate", "victoria": true})
	_combate = {}
	for jugador in _jugadores.values():
		jugador["pa"] = PA_INICIAL
		jugador["pm"] = PM_INICIAL
	_difundir_estado()


func _quitar_del_combate(id: int) -> void:
	var participantes: Array = _combate["participantes"]
	var indice := participantes.find(id)
	if indice < 0:
		return
	var turno := int(_combate["turno"])
	participantes.remove_at(indice)
	if participantes.is_empty():
		_difundir({"tipo": "fin_combate", "victoria": false})
		_combate = {}
		return
	if indice < turno:
		turno -= 1
	elif indice == turno and turno >= participantes.size():
		turno = 0
	_combate["turno"] = turno % participantes.size()
	_anunciar_turno()


# ---------------------------------------------------------------------------
# Mensajería
# ---------------------------------------------------------------------------

func _enviar(id: int, msg: Dictionary) -> void:
	if not _conexiones.has(id):
		return
	var ws: WebSocketPeer = _conexiones[id]
	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws.send_text(JSON.stringify(msg))


func _difundir(msg: Dictionary) -> void:
	var texto := JSON.stringify(msg)
	for id in _conexiones.keys():
		var ws: WebSocketPeer = _conexiones[id]
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(texto)


func _difundir_excepto(excluido: int, msg: Dictionary) -> void:
	var texto := JSON.stringify(msg)
	for id in _conexiones.keys():
		if int(id) == excluido:
			continue
		var ws: WebSocketPeer = _conexiones[id]
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(texto)


func _difundir_estado() -> void:
	_difundir({
		"tipo": "estado_mundo",
		"jugadores": _lista_jugadores(),
		"enemigos": _enemigos_publicos(_enemigos_mundo),
	})


func _error_socket(ws: WebSocketPeer, mensaje: String) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify({"tipo": "error", "mensaje": mensaje}))
	print("[servidor] error de conexión: %s" % mensaje)


func _error_jugador(id: int, mensaje: String) -> void:
	_enviar(id, {"tipo": "error", "mensaje": mensaje})
	print("[servidor] error al jugador %d: %s" % [id, mensaje])


# ---------------------------------------------------------------------------
# Utilidades de mundo y datos
# ---------------------------------------------------------------------------

func _id_de_socket(ws: WebSocketPeer) -> int:
	return int(_socket_a_cliente.get(ws.get_instance_id(), -1))


func _ids_por_llegada() -> Array:
	var ids := _jugadores.keys()
	ids.sort()
	return ids


func _lista_jugadores() -> Array:
	var salida: Array = []
	for id in _ids_por_llegada():
		var jugador: Dictionary = _jugadores[id]
		salida.append({
			"id": int(id),
			"nombre": str(jugador["nombre"]),
			"x": int(jugador["x"]),
			"y": int(jugador["y"]),
		})
	return salida


func _enemigos_publicos(enemigos: Array) -> Array:
	var salida: Array = []
	for enemigo in enemigos:
		salida.append({
			"id": int(enemigo["id"]),
			"nombre": str(enemigo["nombre"]),
			"x": int(enemigo["x"]),
			"y": int(enemigo["y"]),
			"hp": int(enemigo["hp"]),
			"hp_max": int(enemigo["hp_max"]),
		})
	return salida


func _jugador_en(celda: Vector2i) -> int:
	for id in _jugadores:
		var jugador: Dictionary = _jugadores[id]
		if int(jugador["x"]) == celda.x and int(jugador["y"]) == celda.y:
			return int(id)
	return -1


func _dentro_del_mapa(celda: Vector2i) -> bool:
	return celda.x >= 0 and celda.y >= 0 and celda.x < Mapas.ANCHO and celda.y < Mapas.ALTO


func _celda_transitable(celda: Vector2i) -> bool:
	return _dentro_del_mapa(celda) and not Mapas.bloquea(celda)


func _celda_libre_cerca(centro: Vector2i) -> Vector2i:
	if _celda_transitable(centro) and _jugador_en(centro) < 0:
		return centro
	var libres := _celdas_libres_cerca(centro, 1)
	if libres.is_empty():
		return centro
	return libres[0]


func _celdas_libres_cerca(centro: Vector2i, cuantas: int, extra_ocupadas: Array = []) -> Array:
	var salida: Array = []
	for radio in range(1, 8):
		for dy in range(-radio, radio + 1):
			for dx in range(-radio, radio + 1):
				if maxi(absi(dx), absi(dy)) != radio:
					continue
				var celda := centro + Vector2i(dx, dy)
				if not _celda_transitable(celda):
					continue
				if _jugador_en(celda) >= 0:
					continue
				if extra_ocupadas.has(celda) or salida.has(celda):
					continue
				salida.append(celda)
				if salida.size() >= cuantas:
					return salida
	return salida


func _hechizo(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for hechizo in Datos.HECHIZOS:
		if str(hechizo["id"]) == id:
			return hechizo
	return {}


func _entero(datos: Dictionary, clave: String) -> Variant:
	var valor = datos.get(clave)
	if typeof(valor) == TYPE_INT:
		return valor
	if typeof(valor) == TYPE_FLOAT and is_equal_approx(float(valor), roundf(float(valor))):
		return int(roundf(float(valor)))
	return null


func _leer_celda(datos: Dictionary) -> Variant:
	var celda = datos.get("celda")
	if typeof(celda) != TYPE_DICTIONARY:
		return null
	var x = _entero(celda, "x")
	var y = _entero(celda, "y")
	if x == null or y == null:
		return null
	return Vector2i(int(x), int(y))
