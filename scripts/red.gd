extends Node

## Puente de red del cliente (protocolo v1: JSON sobre WebSocket, puerto 9080).
##
## Autocontenido y pensado para usarse por instancia, sin autoload:
##
##     var red := preload("res://scripts/red.gd").new()
##     add_child(red)
##     red.conectado.connect(_al_conectar)
##     red.estado_mundo.connect(_al_estado_mundo)
##     red.conectar("ws://127.0.0.1:9080")
##     ...
##     red.entrar("Ana")
##
## API pública:
##   conectar(url: String) -> bool        Abre la conexión (ws:// o wss://).
##   desconectar() -> void               Cierra la conexión y vacía la cola.
##   entrar(nombre: String) -> bool       Envía {"tipo":"entrar"}.
##   mover(x: int, y: int) -> bool        Envía {"tipo":"mover"}.
##   iniciar_combate(objetivo: int) -> bool  Envía {"tipo":"iniciar_combate"}.
##   accion(hechizo: String, celda: Vector2i) -> bool  Envía {"tipo":"accion"}.
##   pasar_turno() -> bool               Envía {"tipo":"pasar_turno"}.
##   esta_conectado() -> bool            true si el WebSocket está abierto.
##   mi_id() -> int                      Id asignado por el servidor (0 si no hay).
##
## Señales:
##   conectado
##   desconectado
##   mensaje(tipo: String, datos: Dictionary)   Todos los mensajes válidos.
##   bienvenida(id: int, jugadores: Array)
##   estado_mundo(jugadores: Array, enemigos: Array)
##   combate_iniciado(datos: Dictionary)
##   turno(datos: Dictionary)
##   accion_resuelta(datos: Dictionary)
##   fin_combate(datos: Dictionary)
##   error_servidor(mensaje: String)            Errores de red, URL o del servidor.
##
## Los mensajes se envían en _process: si se llaman mientras la conexión aún
## está en curso, se guardan en una cola (máx. COLA_MAX) y se envían al abrirse.

signal conectado
signal desconectado
signal mensaje(tipo: String, datos: Dictionary)
signal bienvenida(id: int, jugadores: Array)
signal estado_mundo(jugadores: Array, enemigos: Array)
signal combate_iniciado(datos: Dictionary)
signal turno(datos: Dictionary)
signal accion_resuelta(datos: Dictionary)
signal fin_combate(datos: Dictionary)
signal error_servidor(mensaje: String)

## Puerto por defecto del servidor del prototipo.
const PUERTO_DEFECTO := 9080
## Versión del protocolo de mensajes que habla este cliente.
const VERSION_PROTOCOLO := 1
## Tamaño máximo de la cola de salida mientras se conecta.
const COLA_MAX := 64

var _socket := WebSocketPeer.new()
var _url := ""
var _estado := WebSocketPeer.STATE_CLOSED
var _activo := false
var _mi_id := 0
var _cola := PackedStringArray()


func _process(_delta: float) -> void:
	if not _activo:
		return
	_socket.poll()
	var nuevo := _socket.get_ready_state()
	if nuevo != _estado:
		_estado = nuevo
		if _estado == WebSocketPeer.STATE_OPEN:
			conectado.emit()
		elif _estado == WebSocketPeer.STATE_CLOSED:
			_finalizar_desconexion()
			return
	if _estado == WebSocketPeer.STATE_OPEN:
		_enviar_pendientes()
		_recibir_mensajes()


func _exit_tree() -> void:
	_activo = false
	_cola.clear()
	_cerrar_socket("nodo liberado")


# --- API pública -----------------------------------------------------------

## Conecta con el servidor. Devuelve false si la URL no es válida o si el
## WebSocket no pudo iniciar la conexión (en ese caso emite error_servidor).
func conectar(url: String) -> bool:
	var limpia := url.strip_edges()
	if limpia.is_empty():
		error_servidor.emit("URL vacía: no se puede conectar.")
		return false
	if not (limpia.begins_with("ws://") or limpia.begins_with("wss://")):
		error_servidor.emit("URL no válida '%s': debe empezar por ws:// o wss://." % limpia)
		return false
	if _activo:
		desconectar()
	_socket = WebSocketPeer.new()
	_url = limpia
	var err := _socket.connect_to_url(_url)
	if err != OK:
		error_servidor.emit("No se pudo conectar a %s: %s" % [_url, error_string(err)])
		_estado = WebSocketPeer.STATE_CLOSED
		return false
	_estado = _socket.get_ready_state()
	_activo = true
	return true


## Cierra la conexión (si la había) y emite desconectado una sola vez.
func desconectar() -> void:
	var estaba := _activo
	_activo = false
	_cola.clear()
	_cerrar_socket("cierre del cliente")
	_estado = WebSocketPeer.STATE_CLOSED
	_mi_id = 0
	if estaba:
		desconectado.emit()


## Pide entrar al mundo con un nombre visible.
func entrar(nombre: String) -> bool:
	var limpio := nombre.strip_edges()
	if limpio.is_empty():
		error_servidor.emit("El nombre de jugador no puede estar vacío.")
		return false
	return _enviar({"tipo": "entrar", "nombre": limpio})


## Envía la posición deseada en el mapa.
func mover(x: int, y: int) -> bool:
	return _enviar({"tipo": "mover", "x": x, "y": y})


## Pide un combate contra el enemigo indicado.
func iniciar_combate(objetivo: int) -> bool:
	return _enviar({"tipo": "iniciar_combate", "objetivo": objetivo})


## Lanza un hechizo sobre una celda del tablero.
func accion(hechizo: String, celda: Vector2i) -> bool:
	var limpio := hechizo.strip_edges()
	if limpio.is_empty():
		error_servidor.emit("Se necesita un hechizo para la acción.")
		return false
	return _enviar({
		"tipo": "accion",
		"hechizo": limpio,
		"celda": {"x": celda.x, "y": celda.y},
	})


## Termina el turno actual.
func pasar_turno() -> bool:
	return _enviar({"tipo": "pasar_turno"})


## true si la conexión WebSocket está abierta.
func esta_conectado() -> bool:
	return _estado == WebSocketPeer.STATE_OPEN


## Id que nos asignó el servidor en la bienvenida (0 si aún no hay).
func mi_id() -> int:
	return _mi_id


# --- Envío ----------------------------------------------------------------

func _enviar(datos: Dictionary) -> bool:
	var texto := JSON.stringify(datos)
	if _estado == WebSocketPeer.STATE_OPEN:
		return _enviar_texto(texto)
	if _estado == WebSocketPeer.STATE_CONNECTING:
		if _cola.size() >= COLA_MAX:
			error_servidor.emit("Cola de salida llena: mensaje '%s' descartado." % datos.get("tipo", "?"))
			return false
		_cola.append(texto)
		return true
	push_warning("red.gd: sin conexión, mensaje '%s' descartado." % datos.get("tipo", "?"))
	return false


func _enviar_texto(texto: String) -> bool:
	var err := _socket.send_text(texto)
	if err != OK:
		error_servidor.emit("No se pudo enviar el mensaje: %s" % error_string(err))
		return false
	return true


func _enviar_pendientes() -> void:
	while not _cola.is_empty():
		if not _enviar_texto(_cola[0]):
			return
		_cola.remove_at(0)


# --- Recepción ------------------------------------------------------------

func _recibir_mensajes() -> void:
	while _socket.get_available_packet_count() > 0:
		var paquete := _socket.get_packet()
		_procesar_texto(paquete.get_string_from_utf8())


func _procesar_texto(texto: String) -> void:
	var json := JSON.new()
	if json.parse(texto) != OK:
		push_warning("red.gd: JSON malformado en la línea %d (%s)." % [
			json.get_error_line(), json.get_error_message()
		])
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		push_warning("red.gd: se esperaba un objeto JSON y llegó: %s" % texto)
		return
	var datos: Dictionary = json.data
	var tipo := str(datos.get("tipo", ""))
	if tipo.is_empty():
		push_warning("red.gd: mensaje sin 'tipo': %s" % texto)
		return
	mensaje.emit(tipo, datos)
	match tipo:
		"bienvenida":
			_mi_id = int(datos.get("id", 0))
			bienvenida.emit(_mi_id, _lista(datos.get("jugadores", [])))
		"estado_mundo":
			estado_mundo.emit(
				_lista(datos.get("jugadores", [])),
				_lista(datos.get("enemigos", []))
			)
		"combate_iniciado":
			combate_iniciado.emit(datos)
		"turno":
			turno.emit(datos)
		"accion_resuelta":
			accion_resuelta.emit(datos)
		"fin_combate":
			fin_combate.emit(datos)
		"error":
			error_servidor.emit(str(datos.get("mensaje", "Error desconocido del servidor.")))
		"jugador_unido", "jugador_salido":
			pass
		_:
			push_warning("red.gd: mensaje desconocido '%s'." % tipo)


# --- Utilidades -----------------------------------------------------------

func _finalizar_desconexion() -> void:
	_activo = false
	_cola.clear()
	_mi_id = 0
	desconectado.emit()


func _cerrar_socket(motivo: String) -> void:
	var est := _socket.get_ready_state()
	if est == WebSocketPeer.STATE_OPEN or est == WebSocketPeer.STATE_CONNECTING:
		_socket.close(1000, motivo)
		_socket.poll()


static func _lista(valor) -> Array:
	if valor is Array:
		return valor
	return []
