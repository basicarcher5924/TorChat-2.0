# TorChat 2.0 (Windows)

**Por Basicarcher — © 2026 Basicarcher.**

Mensajería instantánea **anónima, cifrada y sin servidores**. Cada usuario es un
servicio onion de Tor; los mensajes y archivos van directamente de un TorChat al
otro por dentro de la red Tor. No hay cuentas, ni registro, ni servidor central.

**TorChat 2.0** muestra la lista de contactos en una ventana y cada conversación
en la suya. Está pensada para distribuirla y **firmarla** con un certificado de
código.

## Compilar en tu equipo

Es una aplicación [Lazarus / Free Pascal](https://www.lazarus-ide.org/) (FPC
3.2.2, widgetset win32, destino win64). Con Lazarus instalado:

```bash
cd src/gui
windres -O res -o torchat.res torchat.rc
fpc -Twin64 -Px86_64 -MObjFPC -Scgi -O2 -XX -CX -dTORCHAT2 -Fu../core -WG -WR -otorchat.exe torchat.lpr
```

La bandera **`-dTORCHAT2`** es la que arma TorChat 2.0. Ver `docs/COMO-COMPILAR.txt`.

## Firma automática (GitHub Actions + SignPath)

El flujo de trabajo [`.github/workflows/build-and-sign.yml`](.github/workflows/build-and-sign.yml)
compila TorChat 2.0 en `windows-latest` en cada *push* y:

- **Siempre** publica el `.exe` **sin firmar** como artefacto (`torchat-unsigned`),
  así el build sirve aunque todavía no tengas la firma configurada.
- **Firma con SignPath** solo cuando existen los secretos del repositorio
  `SIGNPATH_API_TOKEN` y `SIGNPATH_ORGANIZATION_ID`, y publica el `.exe` firmado
  (`torchat-signed`).

Para dar de alta el proyecto en SignPath (gratis para código abierto), ajustar
los *slugs* del workflow y añadir los secretos, sigue
[`docs/SIGNPATH-WINDOWS.md`](docs/SIGNPATH-WINDOWS.md). Para el tema de Avast y
los falsos positivos, [`docs/AVAST-Y-FIRMA.md`](docs/AVAST-Y-FIRMA.md).

## Estructura

```
src/core/     núcleo: protocolo TorChat, Tor, cripto del perfil (Pascal puro)
src/gui/      interfaz (Lazarus/LCL) + torchat.lpr (programa) + recursos .rc
installer/    instalador NSIS y utilidades de empaquetado
res/          iconos y traducciones (.po)
docs/         guías de firma y de compilación
```

## Licencia

**TorChat 2.0 — © 2026 Basicarcher.** Software libre, **GPL versión 3 o
posterior** (ver [`LICENSE.txt`](LICENSE.txt)).

Edición basada en TorChat © 2012 Bernd Kreuss. La GPL exige conservar este
crédito y la licencia; es, además, requisito para la firma gratuita de SignPath
(solo firma proyectos de código abierto con licencia aprobada). Independiente de
The Tor Project.
