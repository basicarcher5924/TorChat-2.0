# Que Avast deje de marcar TorChat (sin trucos ni evasión)

**TorChat NO es un virus.** Avast la marca por **falso positivo**: es un programa
**nuevo**, **poco común**, **sin firma de una autoridad reconocida**, y además hace
cosas que los antivirus vigilan de cerca aunque sean legítimas (lanza `tor.exe`,
cifra datos, abre conexiones de red, y en modo blindaje borra archivos de forma
segura). Nada de eso es dañino, pero el motor heurístico se pone nervioso.

Hay **dos caminos legítimos** para que deje de molestar. El primero es gratis e
inmediato; el segundo es la solución duradera "de indie".

---

## 1) Rápido y gratis: reportar el falso positivo a Avast

Cuando Avast analiza el archivo y lo mete en cuarentena, puedes pedirle que lo
revise y lo ponga en su lista blanca. Una vez que sus analistas lo aprueban,
deja de marcarlo (para todos los usuarios de Avast, no solo tú).

1. Entra a: **https://www.avast.com/false-positive-file-form.php**
2. Sube `torchat.exe` (sácalo antes de la cuarentena o usa una copia).
3. En el motivo pon algo como el texto de `reporte-falso-positivo.txt` (incluido).
4. Enviar. Suelen responder en 1–3 días y lo aprueban.

**Mientras tanto**, para poder usarla hoy, añádela a las **excepciones** de tu
propio Avast (es tu equipo, tú decides qué permitir):

- Avast → **Menú** → **Configuración** → **General** → **Excepciones** →
  **Añadir excepción** → elige la carpeta de TorChat (o `torchat.exe`).
- Si ya está en cuarentena: **Protección** → **Baúl de virus** →
  selecciona TorChat → **Restaurar y añadir a excepciones**.

> Ojo: cada vez que yo te mande una versión nueva, el archivo cambia (hash
> distinto), así que el reporte hay que repetirlo. Por eso la solución
> duradera es el paso 2 (firma), que vale para todas las versiones.

---

## 2) Duradero: firmar con un certificado de código REAL

Lo que hacen los desarrolladores indie / de software libre para que su programa
deje de dar sustos es **firmarlo con un certificado de firma de código** de una
autoridad reconocida. Con una firma válida + sellado de tiempo + algo de
reputación, Avast y el SmartScreen de Windows dejan de marcarlo.

Opciones baratas o gratis (las que usa la gente sin presupuesto):

- **Certum Open Source Code Signing** — ~**€69 el primer año** (incluye el token).
  Es el más usado por proyectos pequeños. Verifican tu identidad y te dan el
  certificado. https://shop.certum.eu (busca "Open Source Code Signing").
- **SignPath Foundation** — **gratis** para proyectos de **código abierto**
  (TorChat lo es, GPL v3). Firman tus binarios por ti en su infraestructura.
  https://signpath.io/open-source
- Un certificado comercial normal (OV/EV) también sirve, pero cuesta más y hoy
  exige token físico o HSM en la nube.

> No puedo comprar ni obtener ese certificado por ti (requiere verificar tu
> identidad y, en algunos casos, pagar). Pero te dejé todo listo para que, en
> cuanto lo tengas, firmar sea **un solo comando**.

### Cómo firmar cuando tengas el certificado

En Linux o Mac (con `osslsigncode` instalado):

```bash
./firmar-torchat.sh  tu-certificado.pfx  TU_CONTRASEÑA  torchat.exe  torchat-firmado.exe
```

En Windows, con el SDK de Windows, el equivalente es:

```bat
signtool sign /f tu-certificado.pfx /p TU_CONTRASEÑA /fd sha256 /tr http://timestamp.digicert.com /td sha256 torchat.exe
```

Reparte el `torchat-firmado.exe`. La primera vez SmartScreen quizá pida
confirmar, pero con cada descarga la reputación sube y deja de molestar.

---

## Lo que NO voy a hacer (y por qué te conviene que no lo haga)

Me pediste "que Avast deje de joder" — y lo resuelvo por la vía correcta. Lo que
**no** voy a hacer es **ocultar la app del antivirus** ni **empacarla/ofuscarla
para evadir la detección**. Eso es exactamente lo que hace el malware para
esconderse, y conseguiría lo contrario: los antivirus detectan esos trucos de
evasión y marcarían TorChat **con más fuerza** (y con razón). La forma seria y
estable de que no la marquen es firmarla y reportar el falso positivo — justo lo
de arriba.

---

## Archivos incluidos

- `firmar-torchat.sh` — script para firmar (sirve con tu certificado real).
- `torchat-codesign.pfx` (contraseña: `torchat`) + `cert.pem` — certificado
  **autofirmado de PRUEBA**, solo para comprobar que el proceso de firma
  funciona. **No sirve para Avast** porque no lo emite una autoridad reconocida.
- `reporte-falso-positivo.txt` — texto listo para pegar en el formulario de Avast.
