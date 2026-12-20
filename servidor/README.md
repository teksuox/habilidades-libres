# Servidor multijugador (prototipo)

Servidor autoritativo del prototipo, pensado para ejecutarse **en headless** (sin
ventana). Habla **JSON sobre WebSocket** en el puerto **9080** (configurable) y
mantiene una única **sala global**. Solo lee `scripts/mapas.gd` y
`scripts/datos.gd`; no los modifica.

- `servidor.gd` + `servidor.tscn`: el servidor.
- `prueba_cliente.gd` + `prueba_cliente.tscn`: cliente de prueba automático.

## Cómo arrancar

Desde la raíz del proyecto (`wakfu/`), con el ejecutable de Godot 4.6:

```powershell
& "C:\Users\danie\Downloads\Godot_v4.6.2-stable_win64.exe" --headless --path "C:\Users\danie\Documents\Proyecto predeterminado\wakfu\prototipo-godot" res://servidor/servidor.tscn
```

Puerto distinto (por defecto 9080):

```powershell
& "C:\Users\danie\Downloads\Godot_v4.6.2-stable_win64.exe" --headless --path "C:\Users\danie\Documents\Proyecto predeterminado\wakfu\prototipo-godot" res://servidor/servidor.tscn -- --puerto=9081
```

El servidor escucha en `ws://0.0.0.0:9080` (o el puerto indicado) y no necesita
interfaz gráfica.

## Prueba

```powershell
& "C:\Users\danie\Downloads\Godot_v4.6.2-stable_win64.exe" --headless --path "C:\Users\danie\Documents\Proyecto predeterminado\wakfu\prototipo-godot" res://servidor/prueba_cliente.tscn
```

La prueba arranca su propio servidor en el mismo proceso (loopback WebSocket
real), se conecta y comprueba mundo, movimiento, validaciones, combate, PA,
turnos y un segundo cliente. Sale con código 0 si todo pasa.

Para probar contra un servidor ya arrancado:

```powershell
... res://servidor/prueba_cliente.tscn -- --externo
```

## Protocolo v1

Un mensaje JSON por paquete WebSocket (texto). Cada mensaje tiene el campo
`tipo`. Campos extra que el servidor añade a los documentados se indican abajo.

### Cliente -> servidor

| Mensaje | Ejemplo |
|---|---|
| Entrar en la sala | `{"tipo":"entrar","nombre":"Ana"}` |
| Mover por el mundo | `{"tipo":"mover","x":15,"y":18}` |
| Iniciar combate contra un enemigo del mundo | `{"tipo":"iniciar_combate","objetivo":0}` |
| Lanzar un hechizo en una celda | `{"tipo":"accion","hechizo":"chispa","celda":{"x":0,"y":0}}` |
| Terminar el turno | `{"tipo":"pasar_turno"}` |

### Servidor -> cliente

| Mensaje | Ejemplo |
|---|---|
| Bienvenida con el id asignado | `{"tipo":"bienvenida","id":1,"jugadores":[...]}` |
| Otro jugador entró | `{"tipo":"jugador_unido","id":2,"nombre":"Luis"}` |
| Un jugador se fue | `{"tipo":"jugador_salido","id":2}` |
| Estado del mundo | `{"tipo":"estado_mundo","jugadores":[{"id":1,"nombre":"Ana","x":15,"y":18}],"enemigos":[...]}` |
| Combate comenzado | `{"tipo":"combate_iniciado","participantes":[1,2],"enemigos":[...],"turno":1}` |
| Turno actual | `{"tipo":"turno","quien":1,"pa":6,"pm":3}` |
| Acción resuelta | `{"tipo":"accion_resuelta","hechizo":"chispa","resultado":{"celda":{"x":0,"y":0},"danio":12}}` |
| Fin del combate | `{"tipo":"fin_combate","victoria":true}` |
| Error de validación | `{"tipo":"error","mensaje":"..."}` |

Detalles:

- `bienvenida.jugadores` y `estado_mundo.jugadores`: lista de
  `{"id","nombre","x","y"}`.
- `estado_mundo.enemigos` y `combate_iniciado.enemigos`: lista de
  `{"id","nombre","x","y","hp","hp_max"}`.
- `accion_resuelta.resultado`: `{"celda":{"x","y"},"danio":<total>, "afectados":[{"id","hp"}], "cura":<n> (solo curas)}`.
- Tras cada acción válida el servidor vuelve a emitir `turno` con los PA
  actualizados, para que los clientes se sincronicen.

## Qué valida el servidor

- `entrar`: nombre no vacío (se recorta a 24 caracteres) y una sola entrada por
  conexión.
- `mover`: que el jugador haya entrado, que no haya combate en curso, que la
  celda esté dentro de `Mapas.ANCHO`/`Mapas.ALTO`, que no bloquee
  (`Mapas.bloquea`) y que no la ocupe otro jugador.
- `iniciar_combate`: que haya entrado, que no haya otro combate y que
  `objetivo` sea un índice válido de los enemigos del mundo.
- `accion`: que haya combate, que sea el turno del jugador, que el hechizo exista
  en `Datos.HECHIZOS`, que la celda esté en el mapa, que tenga PA para el coste
  del hechizo y que la celda esté dentro de `rango_min`/`rango_max` (distancia
  Manhattan desde el jugador).
- `pasar_turno`: que haya combate y que sea el turno del jugador.
- Cualquier campo mal formado, JSON inválido o tipo desconocido responde con
  `error` sin tirar el servidor.
- Las desconexiones (incluido cortar el socket a lo bruto) se limpian sin
  caídas: se difunde `jugador_salido`, se actualiza el estado y, si el que se va
  era el del turno, se rota el turno.

## Combate (esqueleto)

- Al iniciar combate participan **todos** los jugadores conectados, en orden de
  llegada (ids ascendentes). El turno empieza en el primero.
- Se crean 2 enemigos de práctica junto al primer participante, con vida y daño
  base de `Datos.ENEMIGO_BASE`.
- Cada turno empieza con 6 PA y 3 PM. Una acción válida descuenta el coste en PA
  del hechizo (`Datos.HECHIZOS`).
- El daño se aplica a los enemigos cuya celda coincide con la objetivo (o queda
  dentro del área `radio1`/`cruz`, según `aoe`), usando el campo `danio` del
  hechizo.
- Las curas se aplican al propio jugador. Escudo, teletransporte e impulso no
  tienen efecto todavía.
- Si todos los enemigos caen, se difunde `fin_combate` con `victoria: true` y se
  recargan PA/PM de los jugadores.
- `pasar_turno` rota el turno y recarga PA/PM del siguiente jugador.

## Pendiente

- Una sala por partida (ahora hay una única sala global) y límite de clientes.
- IA de los enemigos y su turno; ahora solo actúan los jugadores.
- Movimiento táctico durante el combate (PM), línea de visión y terreno para los
  hechizos, y áreas completas del cliente.
- Efectos de escudo, teletransporte, impulso y empuje.
- Replicar las reglas completas de `tablero.gd` (maestrías, sinergias, críticos).
- Persistencia, reconexión con token y registro de partidas.
- Cliente del juego conectado a este protocolo (el del prototipo sigue siendo local).
