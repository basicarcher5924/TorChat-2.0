# Firmar TorChat con SignPath (gratis, para open source)

SignPath Foundation firma gratis los binarios de proyectos de **código abierto**.
TorChat es GPL v3, así que califica. Es la opción "indie sin dinero" para que
Avast/SmartScreen dejen de marcar el `.exe`.

**Importante y honesto:** SignPath **no firma un .exe suelto que subes a mano**.
Firma binarios que se **compilan en un servidor de integración continua (CI)**
que ellos confían (normalmente GitHub Actions). Por eso hay tres cosas que
**solo puedes hacer tú** (necesitan tu cuenta y tu identidad), y yo no puedo
hacer desde aquí:

1. Tener el proyecto en un **repositorio público de GitHub** (un fork tuyo de
   TorChat con tus cambios; la licencia GPL lo permite).
2. **Registrar el proyecto** en el programa open source de SignPath y esperar su
   **aprobación**: https://about.signpath.io/open-source (es gratis; revisan que
   sea un proyecto real de código abierto).
3. **Conectar** tu SignPath con tu GitHub (lo guían ellos al aprobarte) y poner
   en los *Secrets* de GitHub los identificadores que te den
   (`SIGNPATH_ORGANIZATION_ID`, `SIGNPATH_API_TOKEN`).

Cuando tengas eso, el flujo de abajo (un *workflow* de GitHub Actions) compila
TorChat para Windows **en cada push** y manda el `.exe` a SignPath, que te lo
devuelve **firmado**. A partir de ahí repartes el `.exe` firmado y Avast deja de
marcarlo (con algo de reputación, también el SmartScreen).

---

## Paso a paso

1. Sube tu TorChat (esta carpeta de fuentes) a un **repo público** en GitHub.
2. Registra el proyecto en https://about.signpath.io/open-source con la URL del
   repo. Espera la aprobación.
3. Te crearán una *organización* en SignPath con un **proyecto** y una **política
   de firma** (signing policy). Anota sus *slugs* (p. ej. proyecto `torchat`,
   política `release-signing`) y tu `SIGNPATH_ORGANIZATION_ID`.
4. En GitHub: *Settings → Secrets and variables → Actions* añade
   `SIGNPATH_API_TOKEN` (te lo da SignPath) y `SIGNPATH_ORGANIZATION_ID`.
5. El workflow **ya está** en `.github/workflows/build-and-sign.yml` de este
   repo (usa `signpath/github-action-submit-signing-request@v3`). Solo ajusta
   `project-slug` y `signing-policy-slug` a los que te dé SignPath.
6. Haz push. En la pestaña **Actions** verás el build; al terminar, el `.exe`
   **firmado** queda como *artifact* descargable (y, si configuras la política,
   SignPath puede publicarlo en un *release*).

**Requisitos del programa open source de SignPath** (confirmados en su doc):
todos los *jobs* previos a la firma deben correr en *runners* de GitHub
(este workflow usa `windows-latest`, ✔), `actions/upload-artifact` v4 o superior
(✔), licencia aprobada por OSI (GPL v3, ✔), una *code signing policy* publicada,
**MFA activado** en GitHub y en SignPath, y **aprobación manual** de cada firma
en el panel de SignPath.

---

## El workflow (`.github/workflows/build-and-sign.yml`)

Ya viene incluido y listo en el repo. Compila en un runner **Windows**
(`windows-latest`), donde FPC/Lazarus genera el `.exe` de 64 bits nativo, le pasa
las rutas de la LCL (igual que el build de escritorio) con el define
`-dTORCHAT2`, y manda el `.exe` a SignPath con la Action oficial
`signpath/github-action-submit-signing-request@v3`.

- **Siempre** sube el `.exe` **sin firmar** como artefacto (`torchat-unsigned`),
  así el build te sirve aunque todavía no tengas SignPath.
- **Firma** solo cuando existe el secreto `SIGNPATH_API_TOKEN`.

> Nota honesta: no pude probar este workflow en el CI real de Windows. El paso de
> compilación replica el build que sí funciona; si la primera corrida falla por
> rutas de Lazarus, pásame el log y lo afino (o se genera un `.lpi` y se usa
> `lazbuild`). Alternativa sin CI: certificado **Certum Open Source** (~€69/año)
> con el script `firmar-torchat.sh`, que firma en tu PC en un comando.

---

## Resumen

- **Hoy, para que no moleste ya:** reporta el falso positivo + excepción local
  (ver `AVAST-Y-FIRMA.md`).
- **Gratis y duradero (open source):** SignPath, con los pasos de arriba (repo
  público + aprobación + este workflow).
- **De pago y más simple (sin CI):** Certum (~€69) + `firmar-torchat.sh`.
