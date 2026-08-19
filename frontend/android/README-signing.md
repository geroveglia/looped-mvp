# Firma de release (Android)

El build de release se firma con una **upload key** propia. Sin ella, Google Play
rechaza el artefacto ("You uploaded an APK signed with a debug certificate").

## Archivos

| Archivo | En git | Qué es |
|---|---|---|
| `upload-keystore.jks` | **NO** (gitignored) | El keystore PKCS12 con la upload key. |
| `key.properties` | **NO** (gitignored) | Alias y contraseñas del keystore. |
| `app/build.gradle.kts` | Sí | Lee `key.properties` y arma el `signingConfig`. |

Si `key.properties` no existe (clon nuevo, CI sin secretos), el build de release
**cae al keystore de debug** y Gradle imprime un warning. Eso sirve para probar
`flutter run --release` en local, pero ese APK no se puede subir a la tienda.

## ⚠️ Backup

El keystore es irreemplazable. **Si lo perdés, no podés volver a publicar
actualizaciones de `com.looped.app` nunca más** — habría que publicar una app
nueva con otro package name y perder todos los usuarios.

Guardá una copia de `upload-keystore.jks` **y** de `key.properties` fuera de la
máquina (gestor de contraseñas, disco cifrado, caja fuerte). No los subas al repo.

Mitigación adicional: activá **Play App Signing** al crear la app en Play Console.
Con eso Google guarda la clave de firma real y la upload key se puede resetear
por soporte si se pierde.

## Fingerprints de la upload key

```
SHA-1:   36:A2:2A:2B:35:98:96:1F:C9:89:94:7F:53:7A:10:5F:73:C6:72:A2
SHA-256: 4B:D9:CE:7B:31:A1:EE:30:6C:8A:85:07:CA:1B:06:C4:50:C5:14:82:7F:33:19:14:2B:E8:06:15:B9:75:9F:D7
```

Estos hay que registrarlos, o cosas firmadas con esta clave van a fallar:

1. **Google Sign-In** — Google Cloud Console → Credenciales → cliente OAuth de
   tipo Android para `com.looped.app` → agregar el SHA-1. Sin esto,
   `loginWithGoogle()` falla en release con `ApiException: 10`.
2. **Firebase** (cuando se configure el push) — Firebase Console → Project
   settings → tu app Android → "Add fingerprint" → SHA-1 y SHA-256, y volver a
   bajar `google-services.json`.

Si activás Play App Signing, Google genera **otro** certificado para firmar lo
que llega al usuario. Su SHA-1 aparece en Play Console → Setup → App signing, y
**también** hay que agregarlo en los dos lugares de arriba.

## Regenerar el keystore (solo si todavía no publicaste)

```bash
cd frontend/android
keytool -genkeypair -v -keystore upload-keystore.jks -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Después actualizá `key.properties` con la contraseña nueva y volvé a registrar
los fingerprints (`keytool -list -v -keystore upload-keystore.jks -alias upload`).

## Build para la tienda

```bash
cd frontend
flutter build appbundle --release        # .aab -> Play Store
flutter build apk --release              # .apk -> pruebas / sideload
```

Verificar con qué clave quedó firmado:

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

El SHA-1 tiene que coincidir con el de arriba, no con el del debug keystore
(`~/.android/debug.keystore`, alias `androiddebugkey`).
