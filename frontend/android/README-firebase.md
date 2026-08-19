# Push notifications (Firebase Cloud Messaging)

El código está completo de los dos lados. Lo único que falta es crear el
proyecto de Firebase y pegar dos credenciales.

## Estado actual

| Pieza | Dónde | Estado |
|---|---|---|
| Envío de push | `server/utils/push.js` (FCM HTTP v1) | ✅ listo |
| Disparadores | `server/routes/social.js`, `server/utils/backgroundJobs.js` | ✅ listos |
| `PUT /auth/fcm-token` | `server/routes/auth.js` | ✅ listo |
| `DELETE /auth/fcm-token` | `server/routes/auth.js` | ✅ listo |
| Registro del token en la app | `lib/services/push_notification_service.dart` | ✅ listo |
| Canal de notificación | `lib/services/notification_service.dart` + manifest | ✅ listo |
| `google-services.json` | `android/app/` | ❌ **falta** |
| `FIREBASE_SERVICE_ACCOUNT` | env var del backend | ❌ **falta** |

Mientras falten los dos últimos, todo el camino es un no-op silencioso: la app
arranca igual (Gradle avisa por warning, `PushNotificationService.isAvailable`
queda en `false`) y el backend tampoco intenta enviar nada.

## Pasos

### 1. Crear el proyecto

1. https://console.firebase.google.com → **Add project** → nombre `Looped`.
2. Google Analytics es opcional; no hace falta para FCM.

### 2. Registrar la app Android

1. En el proyecto → **Add app** → Android.
2. Package name: **`com.looped.app`** (tiene que ser exacto).
3. Agregar los fingerprints SHA-1 y SHA-256 de la upload key —
   están en [README-signing.md](README-signing.md). Si activás Play App
   Signing, agregar **también** el SHA-1 que Play muestra en
   *Setup → App signing*.
4. Bajar `google-services.json` y ponerlo en **`android/app/google-services.json`**.

Ese archivo está gitignoreado. `app/build.gradle.kts` aplica el plugin
`com.google.gms.google-services` solo si existe, así que un clon sin el archivo
igual compila.

### 3. Service account para el backend

1. Firebase Console → ⚙️ **Project settings** → **Service accounts** →
   **Generate new private key**. Baja un JSON.
2. Ese JSON entero, **en una sola línea**, va como env var en Render:

   ```
   FIREBASE_SERVICE_ACCOUNT={"type":"service_account","project_id":"...", ...}
   ```

   Para aplanarlo: `node -e "console.log(JSON.stringify(require('./ruta.json')))"`

3. Redeploy del servicio.

> El JSON tiene una clave privada. No lo commitees ni lo pegues en un chat.

### 4. Verificar

```bash
cd frontend
flutter build apk --release      # sin warning de google-services.json
flutter run --release
```

En los logs de la app tenés que ver `[push] token registered` después del login.
Confirmá del lado del servidor que el usuario tiene el token guardado:

```js
db.users.findOne({ email: "..." }, { fcm_tokens: 1 })
```

Prueba de punta a punta: Firebase Console → **Messaging** → **New campaign** →
*Firebase Notification messages* → **Send test message**, y pegá el token del
documento del usuario.

## Cómo se comporta

- **App en primer plano**: Android no muestra nada en la bandeja, así que
  `PushNotificationService` redibuja el mensaje con
  `flutter_local_notifications` en el canal `looped_push`.
- **App en segundo plano o cerrada**: la bandeja la dibuja el SO. El canal sale
  del meta-data `default_notification_channel_id` del manifest, que tiene que
  seguir coincidiendo con el que crea `NotificationService.init()`.
- **Logout**: `unregisterToken()` saca el token de la cuenta antes de limpiar
  las credenciales. Sin eso, el teléfono seguiría recibiendo push de la cuenta
  que se deslogueó.
- **Tokens viejos**: `pushToUsers()` borra del documento del usuario los tokens
  que FCM responde 404/410 (app desinstalada).
