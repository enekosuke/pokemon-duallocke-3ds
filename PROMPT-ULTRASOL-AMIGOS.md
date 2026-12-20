# Prompt para tu agente IA (copia TODO lo que hay debajo de la línea y pégaselo)

---

Configúrame en mi PC con Windows el juego **PKM UltraSol Nexus v0.93F4** (hack de Pokémon Ultra Sol con los 1025 Pokémon, "USUM Expanded") en el emulador **Azahar**, con **mi propia randomización**. Yo ya tengo el emulador y la ROM. Háblame en español, hazlo tú todo y al final dime qué has hecho, qué has comprobado y qué no.

## Reglas que no puedes saltarte
1. **No modifiques, muevas ni renombres mi ROM.** Todo se hace creando un archivo nuevo al lado.
2. **No me borres partidas.** Antes de tocar nada, si existe `...\title\00040000\001b5000\data\` dentro de la carpeta `sdmc` de Azahar, cópiala a una carpeta de copia de seguridad con la fecha. Si ya existe un `<mi_rom>.3ds.romfs`, no lo sobrescribas sin preguntarme (es mi randomización actual).
3. **No cierres Azahar a la fuerza.** Si está abierto, pídeme que guarde y lo cierre.
4. **No descargues ROMs ni ningún juego.** Si no encuentras mi ROM, pregúntame dónde está.
5. Antes de instalar cualquier programa (por ejemplo Python), dímelo y espera mi sí.
6. No subas nada mío a internet (ni la ROM, ni partidas, ni rutas).

## Por qué hace falta este proceso
Azahar guarda el tamaño del contenido del juego (RomFS) en un número de 32 bits y este hack ocupa 4,66 GB, así que **tal cual se queda en negro o da "error fatal"**. No es la configuración: cambiar ajustes no sirve. La solución es un archivo `<nombre de la rom>.3ds.romfs` junto a la ROM, que Azahar lee entero en su lugar. El randomizador crea ese archivo y randomiza dentro de él. Universal Pokémon Randomizer **no funciona** con este hack; no lo intentes.

## Paso 1. Localiza las cosas
- **La ROM:** un `.3ds` de exactamente **8.589.934.592 bytes** (nombre parecido a `PKM UltraSol Nexus (v0.93F4 ...).3ds`). Si es `.7z`/`.zip`, descomprímela en una carpeta mía. Si es otra versión del hack, el script lo dirá: no lo fuerces, avísame.
- **Azahar:** `azahar.exe` (probado con la versión 2126.2). Su carpeta de datos es `user\` junto al exe (modo portable) o `%APPDATA%\Azahar\`.
- **Espacio libre:** al menos 6 GB en el disco de la ROM.
- **Python 3.8 o superior** (solo librería estándar). Comprueba con `python --version`. Si falta, pídeme permiso e instala con `winget install Python.Python.3.11`.

## Paso 2. Descarga el randomizador
Descarga este archivo a una carpeta nueva, por ejemplo `Documentos\UltraSolRandom\`:

```
https://raw.githubusercontent.com/enekosuke/pokemon-duallocke-3ds/ultrasol-amigos/scripts/randomize-ultrasol.py
```

**Léelo entero antes de ejecutarlo** y confirma que solo lee mi ROM y escribe `<rom>.romfs` y `ULTRASOL-SEMILLA.txt` a su lado. Si hace otra cosa, para y avísame.

## Paso 3. Randomiza (mi semilla propia)
Con Azahar cerrado:

```
python "<carpeta>\scripts\randomize-ultrasol.py" --rom "<ruta completa de mi ROM.3ds>"
```

- **No pongas número de semilla**: así me toca una aleatoria, distinta a la de mis amigos. (Solo si quiero repetir una concreta se pone el número como primer argumento.)
- Tarda unos minutos (copia 4,7 GB y randomiza). Ponle un límite de al menos 15 minutos y no lo interrumpas.
- La ruta completa del `.3ds.romfs` debe tener menos de 260 caracteres.

La salida correcta es así:
- `Evoluciones por intercambio -> nivel: 37`
- `Habilidades aleatorias (232 posibles)`
- `Ataques por nivel aleatorios (781 ataques)`
- `Pokemon de entrenadores: 1663`
- `Zonas salvajes: 336 (sin cambiar: 0), ...`
- `Tiendas con Caramelo Raro: 8`
- mi `Semilla` y mis tres `Iniciales`

Comprueba además que `<rom>.3ds.romfs` mide **4.656.336.896 bytes**. Si algo no coincide, dímelo en vez de darlo por bueno.

## Paso 4. Ajustes de Azahar (con Azahar cerrado)
Haz copia de `user\config\qt-config.ini` y cambia estas claves. Cada una tiene al lado una línea `clave\default=...` que debe quedar en `false`:

| Clave | Valor | Para qué |
|---|---|---|
| `frame_limit` | `200` | velocidad normal del emulador como en la partida de referencia |
| `turbo_limit` | `400` | turbo al 400 % |
| `resolution_factor` | `2` | resolución x2 |
| `Shortcuts\Main%20Window\Toggle%20Turbo%20Mode\KeySeq` | `Tab` | **Tab** activa/desactiva el turbo |

Comprueba también que el volumen (`volume`) no esté a `0`. No toques mis controles.

## Paso 5. Lanzador
Crea en mi escritorio `Jugar UltraSol Nexus.bat` (finales de línea CRLF) que:
1. Compruebe que existen `azahar.exe`, la ROM y `<rom>.romfs`, con un mensaje claro si falta algo.
2. Si falta el `.romfs`, ejecute el randomizador antes de abrir.
3. Abra Azahar con la ruta de la ROM como argumento.

## Paso 6. Comprueba que arranca
Abre el juego con el lanzador (avísame antes). Debe llegar al **selector de idioma** en menos de un minuto. En `user\log\azahar_log.txt` debe aparecer `overriding built-in RomFS` y **no** debe aparecer `ThrowFatalError`. Si sigue en negro: comprueba que el `.romfs` está en la misma carpeta que la ROM y se llama exactamente como ella más `.romfs`, y enséñame las líneas `Critical`/`Error` del log. Luego yo elijo **Español** (no se puede cambiar después) y guardo pronto.

## Paso 7. Lanzador de combates online (sin VPN)
Con esto mis amigos y yo creamos sala y nos unimos con un código, sin tocar menús del emulador.

1. Descarga en `<carpeta>\scripts\` este archivo:
   https://raw.githubusercontent.com/enekosuke/pokemon-duallocke-3ds/ultrasol-amigos/scripts/combates-online.ps1
   y en `<carpeta>\` este otro, renombrándolo `Combates Online.bat`:
   https://raw.githubusercontent.com/enekosuke/pokemon-duallocke-3ds/ultrasol-amigos/5-Combates-Online.bat
2. **Léelos** antes de usarlos. Solo deben: abrir `azahar-room.exe` (que viene con Azahar), editar el nombre de usuario de la consola 3DS de Azahar (hace copia `.antes-de-combates`), abrir el juego y rellenar el diálogo "Conectar directamente a sala". Consulta mi IP pública a `api.ipify.org` solo si pulso "Crear sala" sin túnel ni "misma red". Si ves algo más, avísame.
3. Ponle un acceso directo a `Combates Online.bat` en mi escritorio.
4. Ábrelo una vez para comprobar que detecta solo Azahar y mi juego (en la parte de "Ajustes" se pueden cambiar). No pulses "Crear sala" ni "Unirme" sin avisarme: abrirían el juego.
5. La primera vez que cree una sala, Windows pedirá permiso de firewall para `azahar-room.exe`: tengo que aceptar en **redes privadas**.
6. Explícame cómo se usa: pongo mi nombre (máx. 10 letras, distinto al de mis amigos), uno de nosotros pulsa **Crear sala**, comparte el código y los demás lo pegan y pulsan **Unirme**. Luego, dentro del juego, hay que ir a la Festi Plaza y retarse.
7. Para jugar desde casas distintas **sin VPN** el anfitrión necesita una dirección pública: un túnel gratuito tipo playit.gg (UDP, puerto local 24872) o abrir el puerto UDP 24872 en el router. Si vivimos en la misma red, no hace falta nada. Es normal que no haya salas públicas ni UPnP: no lo intentes.

Qué se ha comprobado y qué no: se probó con dos Azahar en un mismo PC (uno crea la sala, otro entra con el código y los dos aparecen dentro, 2/4 miembros). **No** se ha probado un combate real, ni conexión desde otra casa por túnel.

## Lo que incluye
Iniciales, Pokémon salvajes (1025 de las 9 generaciones, fuerza parecida a los originales, sin legendarios), equipos de entrenadores, habilidades y ataques por nivel aleatorios, evoluciones por intercambio pasadas a nivel, Caramelo Raro en las tiendas normales a 10 ₽ y turbo con Tab.

## Lo que NO incluye (no me digas que sí)
Muerte permanente automática, tope de nivel automático, huevos aleatorios, objetos del suelo aleatorios ni panel de combate. Los legendarios fijos de la historia se quedan como en el original. Las reglas del locke las aplico yo a mano.

## Para volver a randomizar
Solo si yo te lo pido: copia mi partida, renombra el `.romfs` actual a `.romfs.anterior` y repite el paso 3. Hay que empezar partida nueva.

---
Aviso de quien te manda esto: en el PC donde se preparó, el juego llegó al selector de idioma sin errores, pero **no se ha probado jugando combates**. Si algo se cuelga, guarda captura y log.
