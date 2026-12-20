extends Node

## Cliente de prueba del servidor. Se ejecuta en headless:
##   godot --headless --path prototipo-godot res://servidor/prueba_cliente.tscn
##
## Arranca una instancia del servidor en el mismo proceso (loopback real por
## WebSocket, sin abrir ventanas), se conecta como cliente y comprueba:
##   entrar -> bienvenida + estado_mundo
##   mover válido -> estado_mundo con la nueva posición
##   mover fuera del mapa / a celda bloqueada -> error
##   iniciar_combate -> combate_iniciado + turno
##   accion sin enemigos -> descuenta PA; sin PA -> error
##   pasar_turno -> recarga PA; accion sobre enemigo -> daño
##   segundo cliente -> jugador_unido + rechazo de acción fuera de turno

const Mapas = preload("res://scripts/mapas.gd")
const SERVIDOR_ESCENA = preload("res://servidor/servidor.tscn")
const PUERTO := 9080

var _ws := WebSocketPeer.new()
var _ws2 := WebSocketPeer.new()
var _comprobaciones := 0
var _fallos := 0
var _recibidos: Array = []
var _pendientes: Array = []
var _pendientes2: Array = []
var _pos := Mapas.JUGADOR_INICIO
var _externo := false


func _ready() -> void:
	# Red de seguridad: el proceso nunca se queda colgado.
	get_tree().create_timer(30.0).timeout.connect(func() -> void:
		print("PRUEBA ABORTADA · tiempo agotado")
		get_tree().quit(2))

	# Por defecto arranca su propio servidor (loopback en el mismo proceso).
	# Con "-- --externo" se conecta a uno ya arrancado en el puerto 9080.
	_externo = "--externo" in OS.get_cmdline_user_args()
	if not _externo:
		var servidor = SERVIDOR_ESCENA.instantiate()
		servidor.puerto = PUERTO
		add_child(servidor)
		await get_tree().create_timer(0.2).timeout

	_ws.connect_to_url("ws://127.0.0.1:%d" % PUERTO)
	var abierta := await _esperar_apertura(5.0)
	_comprobar(abierta, "conexión WebSocket abierta")
	if not abierta:
		_terminar()
		return

	await _probar_mundo()
	await _probar_combate()
	await _probar_multijugador()
	_terminar()


# ---------------------------------------------------------------------------
# Fases
# ---------------------------------------------------------------------------

func _probar_mundo() -> void:
	print("-- mundo --")
	_enviar({"tipo": "entrar", "nombre": "Prueba"})
	var bienvenida := await _esperar_mensaje("bienvenida")
	_comprobar(not bienvenida.is_empty(), "el servidor responde a 'entrar' con 'bienvenida'")
	_comprobar(int(bienvenida.get("id", -1)) == 1, "el primer cliente recibe id 1")
	_comprobar((bienvenida.get("jugadores", []) as Array).size() == 1, "la bienvenida incluye la lista de jugadores")
	var estado := await _esperar_mensaje("estado_mundo")
	_comprobar(not estado.is_empty(), "tras entrar se difunde 'estado_mundo'")

	var destino := _vecino_transitable(_pos)
	_comprobar(destino.x >= 0, "hay una celda transitable junto al inicio")
	_enviar({"tipo": "mover", "x": destino.x, "y": destino.y})
	estado = await _esperar_mensaje("estado_mundo")
	var yo := _buscar_jugador(estado, 1)
	_comprobar(not yo.is_empty() and int(yo["x"]) == destino.x and int(yo["y"]) == destino.y,
		"el servidor valida y difunde el movimiento a (%d,%d)" % [destino.x, destino.y])
	_pos = destino

	_enviar({"tipo": "mover", "x": -5, "y": -5})
	var error := await _esperar_mensaje("error")
	_comprobar("fuera del mapa" in str(error.get("mensaje", "")), "rechaza una celda fuera del mapa")

	_enviar({"tipo": "mover", "x": 0, "y": 0})
	error = await _esperar_mensaje("error")
	_comprobar("bloqueada" in str(error.get("mensaje", "")), "rechaza una celda bloqueada (0,0 es agua)")


func _probar_combate() -> void:
	print("-- combate --")
	_enviar({"tipo": "iniciar_combate", "objetivo": 0})
	var inicio := await _esperar_mensaje("combate_iniciado")
	_comprobar(not inicio.is_empty(), "el servidor inicia el combate")
	var participantes: Array = inicio.get("participantes", [])
	_comprobar(participantes.size() == 1 and int(participantes[0]) == 1, "participa el cliente conectado")
	var enemigos: Array = inicio.get("enemigos", [])
	_comprobar(enemigos.size() == 2, "se crean 2 enemigos simples")
	var turno := await _esperar_mensaje("turno")
	_comprobar(int(turno.get("quien", -1)) == 1 and int(turno.get("pa", 0)) == 6,
		"empieza el turno del jugador 1 con 6 PA")

	# Chispa sobre una celda vacía: gasta PA sin tocar enemigos.
	var vacia := _celda_vacia_en_rango(enemigos)
	_comprobar(vacia.x >= 0, "hay una celda vacía dentro del alcance")
	_enviar({"tipo": "accion", "hechizo": "chispa", "celda": {"x": vacia.x, "y": vacia.y}})
	var resuelta := await _esperar_mensaje("accion_resuelta")
	var resultado: Dictionary = resuelta.get("resultado", {})
	_comprobar(int(resultado.get("danio", -1)) == 0, "chispa sobre celda vacía hace 0 de daño")
	turno = await _esperar_mensaje("turno")
	_comprobar(int(turno.get("pa", -1)) == 3, "chispa descuenta 3 PA (quedan 3)")

	_enviar({"tipo": "accion", "hechizo": "chispa", "celda": {"x": vacia.x, "y": vacia.y}})
	await _esperar_mensaje("accion_resuelta")
	turno = await _esperar_mensaje("turno")
	_comprobar(int(turno.get("pa", -1)) == 0, "la segunda chispa deja 0 PA")

	_enviar({"tipo": "accion", "hechizo": "chispa", "celda": {"x": vacia.x, "y": vacia.y}})
	var error := await _esperar_mensaje("error")
	_comprobar("PA" in str(error.get("mensaje", "")), "rechaza la acción sin PA suficientes")

	_enviar({"tipo": "pasar_turno"})
	turno = await _esperar_mensaje("turno")
	_comprobar(int(turno.get("pa", -1)) == 6, "pasar_turno recarga los PA del nuevo turno")

	var objetivo: Dictionary = enemigos[0]
	_enviar({"tipo": "accion", "hechizo": "chispa", "celda": {"x": int(objetivo["x"]), "y": int(objetivo["y"])}})
	resuelta = await _esperar_mensaje("accion_resuelta")
	resultado = resuelta.get("resultado", {})
	_comprobar(int(resultado.get("danio", 0)) >= 12, "chispa sobre un enemigo aplica al menos 12 de daño")
	turno = await _esperar_mensaje("turno")
	_comprobar(int(turno.get("pa", -1)) == 3, "la acción válida vuelve a descontar PA")


func _probar_multijugador() -> void:
	print("-- multijugador --")
	_ws2.connect_to_url("ws://127.0.0.1:%d" % PUERTO)
	var abierta := await _esperar_apertura_en(_ws2, 5.0)
	_comprobar(abierta, "el segundo cliente conecta")
	if not abierta:
		return
	_ws2.send_text(JSON.stringify({"tipo": "entrar", "nombre": "Luis"}))
	var bienvenida := await _esperar_en(_ws2, _pendientes2, "bienvenida")
	_comprobar(int(bienvenida.get("id", -1)) == 2, "el segundo cliente recibe id 2")
	_comprobar((bienvenida.get("jugadores", []) as Array).size() == 2, "la sala global ya lista 2 jugadores")
	var unido := await _esperar_mensaje("jugador_unido")
	_comprobar(int(unido.get("id", -1)) == 2, "el primer cliente recibe 'jugador_unido'")
	await _esperar_mensaje("estado_mundo")

	# En pleno combate del jugador 1, el jugador 2 no puede actuar.
	_ws2.send_text(JSON.stringify({"tipo": "accion", "hechizo": "chispa", "celda": {"x": _pos.x, "y": _pos.y}}))
	var error := await _esperar_en(_ws2, _pendientes2, "error")
	_comprobar("turno" in str(error.get("mensaje", "")), "rechaza la acción del jugador que no tiene el turno")

	_ws2.close()
	var salido := await _esperar_mensaje("jugador_salido")
	_comprobar(int(salido.get("id", -1)) == 2, "el primer cliente recibe 'jugador_salido' al desconectarse el segundo")
	var estado := await _esperar_mensaje("estado_mundo")
	_comprobar((estado.get("jugadores", []) as Array).size() == 1, "el estado del mundo vuelve a 1 jugador")


# ---------------------------------------------------------------------------
# Red
# ---------------------------------------------------------------------------

func _esperar_apertura(timeout: float) -> bool:
	return await _esperar_apertura_en(_ws, timeout)


func _esperar_apertura_en(socket: WebSocketPeer, timeout: float) -> bool:
	var limite := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < limite:
		socket.poll()
		match socket.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				return true
			WebSocketPeer.STATE_CLOSED:
				return false
		await get_tree().process_frame
	return false


func _enviar(msg: Dictionary) -> void:
	_ws.send_text(JSON.stringify(msg))


func _esperar_mensaje(tipo: String, timeout: float = 4.0) -> Dictionary:
	return await _esperar_en(_ws, _pendientes, tipo, timeout)


func _esperar_en(socket: WebSocketPeer, cola: Array, tipo: String, timeout: float = 4.0) -> Dictionary:
	var limite := Time.get_ticks_msec() + int(timeout * 1000.0)
	while true:
		var pendiente := _tomar_pendiente(cola, tipo)
		if not pendiente.is_empty():
			return pendiente
		socket.poll()
		while socket.get_available_packet_count() > 0:
			var texto := socket.get_packet().get_string_from_utf8()
			var datos = JSON.parse_string(texto)
			if typeof(datos) == TYPE_DICTIONARY:
				cola.append(datos)
				if socket == _ws:
					_recibidos.append(datos)
			else:
				print("  aviso · paquete no JSON ignorado: " + texto.c_escape())
		pendiente = _tomar_pendiente(cola, tipo)
		if not pendiente.is_empty():
			return pendiente
		if Time.get_ticks_msec() >= limite:
			return {}
		await get_tree().process_frame
	return {}


func _tomar_pendiente(cola: Array, tipo: String) -> Dictionary:
	for i in cola.size():
		if str(cola[i].get("tipo", "")) == tipo:
			var msg: Dictionary = cola[i]
			cola.remove_at(i)
			return msg
	return {}


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------

func _vecino_transitable(desde: Vector2i) -> Vector2i:
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var celda: Vector2i = desde + d
		if celda.x >= 0 and celda.y >= 0 and celda.x < Mapas.ANCHO and celda.y < Mapas.ALTO and not Mapas.bloquea(celda):
			return celda
	return Vector2i(-1, -1)


func _buscar_jugador(estado: Dictionary, id: int) -> Dictionary:
	for jugador in estado.get("jugadores", []):
		if int(jugador.get("id", -1)) == id:
			return jugador
	return {}


func _celda_vacia_en_rango(enemigos: Array) -> Vector2i:
	var desplazamientos := [
		Vector2i(0, 4), Vector2i(0, -4), Vector2i(4, 0), Vector2i(-4, 0),
		Vector2i(0, 3), Vector2i(3, 0), Vector2i(0, -3), Vector2i(-3, 0),
	]
	for d in desplazamientos:
		var celda: Vector2i = _pos + d
		if celda.x < 0 or celda.y < 0 or celda.x >= Mapas.ANCHO or celda.y >= Mapas.ALTO:
			continue
		var distancia := absi(celda.x - _pos.x) + absi(celda.y - _pos.y)
		if distancia < 1 or distancia > 5:
			continue
		var cerca_de_enemigo := false
		for enemigo in enemigos:
			if maxi(absi(celda.x - int(enemigo["x"])), absi(celda.y - int(enemigo["y"]))) <= 1:
				cerca_de_enemigo = true
				break
		if not cerca_de_enemigo:
			return celda
	return Vector2i(-1, -1)


func _comprobar(condicion: bool, descripcion: String) -> void:
	_comprobaciones += 1
	if condicion:
		print("  ok · " + descripcion)
	else:
		_fallos += 1
		print("  FALLO · " + descripcion)


func _terminar() -> void:
	_ws.close()
	_ws2.close()
	if _fallos == 0:
		print("PRUEBA OK · %d comprobaciones superadas" % _comprobaciones)
		get_tree().quit(0)
	else:
		print("PRUEBA FALLIDA · %d de %d comprobaciones" % [_fallos, _comprobaciones])
		for msg in _recibidos:
			print("  recibido: " + JSON.stringify(msg))
		get_tree().quit(1)
