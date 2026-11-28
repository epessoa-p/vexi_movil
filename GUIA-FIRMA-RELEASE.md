# Guía: firmar y generar el APK de release (Vexi móvil)

Guía paso a paso para firmar la app de Vexi con **tu propia firma** y generar el
APK o App Bundle que se instala en los celulares o se sube a Play Store. Se hace
**una sola vez**; después solo se compila.

---

## ¿Qué es esto y por qué es necesario?

Android **no instala** una app si no está "firmada" digitalmente. La firma es
como la **cédula de identidad de la app**: garantiza que todas las versiones
(la de hoy y las actualizaciones futuras) vienen del mismo autor.

- En **desarrollo**, Flutter usa una firma "debug" automática (por eso
  `flutter run` funciona sin hacer nada). Esa firma es genérica y **no sirve
  para distribuir** la app.
- Para **entregar o publicar** hace falta la firma **propia**: el **keystore**
  (`vexi-release.jks`, protegido con contraseña).

### ⚠️ Lo más importante
El **keystore y su contraseña son para siempre**. Cada actualización de Vexi
debe firmarse con el **mismo** keystore. Si se pierde (o se olvida la contraseña):
- No se pueden publicar **actualizaciones** (Android las rechaza por tener otra firma).
- Habría que publicar una app **nueva** (otro paquete) y las veterinarias
  tendrían que desinstalar e instalar de nuevo.

Por eso: **respalda `vexi-release.jks` y guarda la contraseña** en un lugar
seguro (gestor de contraseñas, USB, nube privada). No se sube al repositorio
(ya está en `android/.gitignore`).

---

## Cómo está armado en Vexi

| Archivo | Para qué |
|---|---|
| `android/app/vexi-release.jks` | El keystore (la firma). **Respaldar.** |
| `android/key.properties` | Dónde está el keystore y sus contraseñas. No va al repo. |
| `android/key.properties.example` | Plantilla para crear el anterior. |
| `android/app/build.gradle.kts` | Lee `key.properties` y firma el release con él. |

- Si `android/key.properties` **existe**, `flutter build apk/appbundle` firma
  con el keystore de Vexi.
- Si **no existe**, firma con la clave debug y Gradle muestra el aviso
  `⚠ android/key.properties no existe: el APK de release se firma con la clave DEBUG.`
  Así `flutter run --release` sigue funcionando en otra PC sin el keystore.

> **Ojo:** el template de Flutter trae el release firmado con debug
> (`signingConfig = signingConfigs.getByName("debug")`). Si alguna vez se
> regenera la carpeta `android/`, hay que volver a poner el bloque
> `signingConfigs` de `build.gradle.kts`; si no, el APK sale con firma debug
> aunque `key.properties` esté bien.

---

## Paso 1 — Crear el keystore (una sola vez)

> **Ya hecho** (`android/app/vexi-release.jks`). Repetir solo si se empieza de cero
> y **nunca** después de haber distribuido una app firmada.

`keytool` viene con el JDK de Android Studio, que **no está en el PATH**, así que
va con la ruta completa (verifícala con `flutter doctor -v` → "Java binary at:";
`keytool.exe` está en esa misma carpeta `bin`):

```
cd d:\repository\vexi\vexi_movil\android\app
"C:\Program Files\Android\Android Studio\jbr\bin\keytool" -genkeypair -v -keystore vexi-release.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias vexi
```

- **`-storetype PKCS12`** (no `JKS`): es el formato estándar actual.
- Pide la **contraseña del keystore** (dos veces) y tus datos (nombre,
  organización, ciudad, país `BO`). Al final se confirma con `si`/`yes`.
- En PKCS12 **la clave usa la misma contraseña del keystore**.
- El alias `vexi` es el nombre de la clave dentro del keystore; debe coincidir
  con `keyAlias` en `key.properties`.

---

## Paso 2 — Crear `android/key.properties`

> **Ya hecho.**

1. Copia `android/key.properties.example` a `android/key.properties` (en
   `android/`, **no** dentro de `android/app/`).
2. Complétalo:
   ```
   storePassword=LA_CONTRASEÑA_DEL_KEYSTORE
   keyPassword=LA_CONTRASEÑA_DEL_KEYSTORE
   keyAlias=vexi
   storeFile=vexi-release.jks
   ```
   - En PKCS12, `keyPassword` y `storePassword` son **la misma**.
   - `storeFile` es relativo a `android/app/`. Si el `.jks` está en otro lado,
     pon la ruta completa con `/`, por ejemplo
     `storeFile=C:/Users/Eric/llaves/vexi-release.jks`.

---

## Paso 3 — Antes de compilar: la URL de producción

El APK de release **no** usa el servidor local: usa `productionApiUrl` de
`lib/core/config.dart`.

```dart
static const productionApiUrl = 'https://app.vexi.com/api/v1';
```

⚠️ Hoy ese valor es **provisional**. Cámbialo por el dominio real del servidor
(siempre terminando en `/api/v1`) antes de entregar un APK. Para una prueba puntual
sin tocar el código se puede forzar otra URL:

```
flutter build apk --release --dart-define=API_URL=https://mi-servidor/api/v1
```

---

## Paso 4 — Compilar

Desde `d:\repository\vexi\vexi_movil`:

```
flutter build apk --release
```
- Sale en `build\app\outputs\flutter-apk\app-release.apk`. Es el que se instala
  en los celulares o se comparte.
- Antes de cada entrega sube la versión en `pubspec.yaml`
  (`version: 1.0.1+2`: el número después de `+` debe crecer siempre, si no
  Android no lo instala como actualización).

Para **Play Store** se usa un App Bundle:
```
flutter build appbundle --release
```
(sale en `build\app\outputs\bundle\release\app-release.aab`).

---

## Paso 5 — Verificar que quedó con tu firma

Desde la raíz del proyecto (`d:\repository\vexi\vexi_movil`). Los APK usan la
firma **v2/v3**, que `keytool` no sabe leer ("No es un archivo jar firmado"); la
herramienta correcta es `apksigner`, del SDK de Android:

```
cd d:\repository\vexi\vexi_movil
& "C:\Users\Eric\AppData\Local\Android\Sdk\build-tools\37.0.0\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk
```

Debe mostrar tus datos, por ejemplo:
```
V2 Signer: certificate DN: CN=eric pessoa montaño, OU=sczsoft, O=sczsoft, L=santa cruz, ...
```
Si dice `CN=Android Debug`, salió con la firma debug: revisa que exista
`android/key.properties` y que `build.gradle.kts` tenga el bloque `signingConfigs`.

> La huella **SHA-256** que muestra ese comando es la que pide Play Console o
> Firebase (notificaciones push) más adelante.

---

## Checklist

- [x] Crear `vexi-release.jks` (PKCS12, alias `vexi`) en `android/app/`.
- [ ] **Respaldar** `vexi-release.jks` y la contraseña fuera de esta PC.
- [x] Crear `android/key.properties` desde el `.example`.
- [x] `build.gradle.kts` firma el release con `key.properties`.
- [ ] Poner la URL real en `productionApiUrl` (`lib/core/config.dart`).
- [ ] Subir la versión en `pubspec.yaml` antes de cada entrega.
- [ ] `flutter build apk --release` y verificar con `apksigner` (Paso 5).
