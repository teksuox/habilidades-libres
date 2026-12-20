# Habilidades Libres — prototipo táctico en Godot 4

Prototipo de RPG táctico por turnos **inspirado en el combate de Wakfu** pero con
un sistema propio: no hay clases ni profesiones, el personaje arma su build
eligiendo hechizos de cualquier escuela con un presupuesto de puntos.

> Este proyecto no contiene código, datos ni recursos de Wakfu. Solo toma ideas
> generales de diseño (PA/PM, elementos, alcance, área de efecto, tablero).

## Ejecutar

Con Godot 4.6 instalado:

```
godot --path "prototipo-godot"
```

O abre `prototipo-godot/project.godot` desde el editor y pulsa F5.

Prueba automática del combate (headless):

```
godot --headless --path "prototipo-godot" res://pruebas/prueba_combate.tscn
```

## Qué se prueba

- **Selección sin clases**: 28 hechizos de 7 escuelas (Fuego, Agua, Tierra,
  Aire, Neutro, Soporte, Movilidad) y 8 puntos para repartir (coste 1–3).
- **Maestrías**: 4 puntos extra a repartir entre escuelas (+3 de poder por punto).
- **Sinergias de escuela**: mezclar estilos da bonificaciones (p. ej. Fuego+Aire
  = +20% de daño, Agua+Soporte = +30% de curación, Aire+Movilidad = +1 PA).
- **Combate táctico por turnos**: tablero 13×13 con obstáculos, PA/PM,
  movimiento con coste, alcance, área 3×3 o cruz, empuje y escudos.
- **Modo laboratorio**: PA/PM infinitos, los muñecos no atacan y se restauran
  solos para probar combinaciones rápido.

## Controles

| Acción | Cómo |
| --- | --- |
| Seleccionar hechizo | Botón o teclas `1`–`9` |
| Lanzar hechizo | Clic en una casilla resaltada |
| Moverte | Clic en una casilla azul (sin hechizo activo) |
| Cancelar hechizo | `Esc` |
| Terminar turno | Botón o `Espacio` |

## Estructura

```
prototipo-godot/
├─ project.godot
├─ assets/                    # Packs 2D (licencias en assets/LICENCIAS.md)
├─ escenas/
│  ├─ principal.tscn          # Escena raíz (Control con el script principal)
│  └─ creacion_personaje.tscn # Pantalla de creación de personaje
└─ scripts/
   ├─ principal.gd            # Estado del juego, flujo, reglas, IA y UI
   ├─ tablero.gd              # Mundo: cámara, minimapa, terreno y sprites
   ├─ mapas.gd                # Isla 61x45: 4 zonas + ciudad
   ├─ configuracion.gd        # Bases del juego: stats genéricas y elementos
   ├─ datos.gd                # Hechizos, escuelas y sinergias
   ├─ aptitudes.gd            # Catálogo de aptitudes
   ├─ progresion.gd           # Niveles, ranuras y XP
   ├─ personajes.gd           # Apariencias del personaje
   └─ creacion_personaje.gd   # UI de la pantalla de creación
```

## Assets

El tablero y los personajes usan pixel art de packs gratuitos (Kenney, Pipoya)
guardados en `assets/`. Si falta algún asset, `tablero.gd` cae de vuelta al
dibujo vectorial original, así que el juego sigue funcionando.
Autores, licencias exactas y archivos usados en
[`assets/LICENCIAS.md`](assets/LICENCIAS.md).

## Siguientes pasos sugeridos

1. **Progresión**: puntos de habilidad por nivel, mejores prerequisitos y
   rangos de hechizo.
2. **Sinergias**: bonificaciones por combinar escuelas (p. ej. fuego+aire) para
   reforzar la idea de build libre.
3. **Maestrías**: reparto de estadísticas además de hechizos.
4. **Más IA**: enemigos que se muevan en grupo o usen habilidades.
5. **Datos externos**: mover `datos.gd` a JSON/Resources para editar hechizos sin tocar código.
