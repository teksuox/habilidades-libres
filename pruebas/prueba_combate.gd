extends Node

## Prueba de humo del combate. Se ejecuta en headless:
##   godot --headless --path prototipo-godot res://pruebas/prueba_combate.tscn
## Simula jugadas y comprueba reglas básicas, maestrías y sinergias.


func _ready() -> void:
	# Temporizador de seguridad: si algo falla, el proceso headless termina igual.
	get_tree().create_timer(20.0).timeout.connect(func() -> void: get_tree().quit())
	var escena = load("res://escenas/principal.tscn").instantiate()
	add_child(escena)
	await get_tree().process_frame

	# --- Fase 0: el pueblo se construye y permite moverse ---
	escena._ir_a_pueblo()
	await get_tree().process_frame
	assert(escena.raiz_pueblo != null, "El pueblo debe construirse")
	assert(escena.tablero._tex_jugador != null, "El sprite del jugador de Pipoya debe cargar")
	var destino := Vector2i(-1, -1)
	var alcanzables: Dictionary = escena._alcanzables_pueblo()
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if alcanzables.has(escena.mundo_pos + d):
			destino = escena.mundo_pos + d
			break
	assert(destino.x >= 0, "Debe haber una casilla libre junto al jugador")
	escena._on_celda_pueblo(destino)
	escena._avanzar_hacia_destino()
	assert(escena.mundo_pos == destino, "El personaje debe moverse por el pueblo")
	# Con el clic mantenido, arrastrar el ratón cambia el destino.
	escena._on_hover_pueblo(destino)
	assert(escena._destino == destino, "El destino debe seguir al ratón con el clic mantenido")
	escena._on_celda_soltada()
	escena.mundo_pos = Vector2i(30, 23)

	# --- Fase 1: mundo, movimiento, daño con maestría, laboratorio y turno enemigo ---
	escena.paginas[0]["habilidades"] = ["chispa", "golpe_neutro", "curacion", "salto", "impulso"]
	escena.paginas[0]["aptitudes"]["fuego"] = 1
	escena.mundo_pos = Vector2i(13, 11)
	escena._iniciar_combate_con(0)
	await get_tree().process_frame
	assert(escena.tablero != null, "El tablero debe existir tras comenzar el combate")

	escena._mover_jugador(Vector2i(13, 12))
	assert(escena.jugador["pm"] == 2, "Mover una casilla debe gastar 1 PM")

	escena._seleccionar_hechizo("chispa")
	escena._on_celda_clicada(Vector2i(12, 11))
	await get_tree().process_frame
	assert(escena.jugador["pa"] == 3, "Chispa debe gastar 3 PA")
	assert(escena.enemigos[0]["hp"] == 30, "12 de base + 3 de maestría = 15 de daño")

	escena._on_laboratorio_toggled(true)
	escena._seleccionar_hechizo("salto")
	escena._on_celda_clicada(Vector2i(14, 12))
	await get_tree().process_frame
	escena._terminar_turno()
	assert(escena.jugador["pa"] == 6, "El laboratorio restaura PA")

	escena._on_laboratorio_toggled(false)
	escena._terminar_turno()
	await get_tree().create_timer(2.5).timeout
	print("SMOKE OK · fase 1 · ronda=%d · vida=%d · enemigos=%s" % [
		escena.ronda,
		escena.jugador["hp"],
		str(escena.enemigos.map(func(e): return e["hp"])),
	])

	# --- Fase 2: sinergia Fuego + Aire = +20% de daño ---
	escena.paginas[0]["habilidades"] = ["chispa", "rafaga", "golpe_neutro"]
	escena.mundo_pos = Vector2i(13, 11)
	escena._iniciar_combate_con(0)
	await get_tree().process_frame
	escena._mover_jugador(Vector2i(13, 12))
	escena._seleccionar_hechizo("chispa")
	escena._on_celda_clicada(Vector2i(12, 11))
	await get_tree().process_frame
	# base 12 + 3 (maestría) = 15; x1.2 = 18 de daño.
	assert(escena.enemigos[0]["hp"] == 27, "Vendaval ardiente debe aplicar +20% de daño")
	print("SMOKE OK · fase 2 · con sinergia el muñeco queda a %d de vida" % escena.enemigos[0]["hp"])

	get_tree().quit()
