# Planify Mobile

Aplicación Flutter de Planify.

## Ejecutar en desarrollo

Inicia el backend en otra terminal desde `C:\planify` y déjala abierta:

```powershell
cd C:\planify
npm run start:dev
```

En VS Code, conecta el teléfono por USB, autoriza la depuración USB, selecciónalo
en la barra inferior y presiona **F5** usando la configuración
**Planify (Android USB)**. Esta configuración vuelve a crear automáticamente
el puente ADB antes de iniciar la app.

El backend debe tener su conexión MySQL configurada en su propio `.env`; no
copies ese archivo ni sus credenciales a la aplicación. Mantén el backend y el
teléfono conectado por USB mientras usas la app. El puente ADB evita depender
de Wi-Fi o de una regla de entrada en el firewall.

Si ejecutas la app manualmente desde PowerShell, usa:

```powershell
cd C:\planify_mobile
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000
flutter run
```

Si desconectas o reconectas el teléfono, vuelve a iniciar la app con **F5** o
repite el comando `adb reverse`. El puente desaparece al desconectar el USB.

Para usar Wi-Fi, compila con `--dart-define=PLANIFY_API_BASE_URL=http://<IPv4-del-equipo>:8000`;
el teléfono debe poder acceder al puerto `8000` del equipo. Para el emulador
Android usa `http://10.0.2.2:8000`.

El valor de `PLANIFY_API_BASE_URL` se incorpora al paquete durante la
compilación; recompila la app si cambias la dirección.

El registro envía `identificacion`, `nombres`, `apellidos`, `email` y `password`
a `POST /auth/register`. El permiso HTTP sin cifrar está habilitado únicamente
en compilaciones de depuración; una versión de producción debe usar HTTPS.

La pantalla **Crear Actividad** guarda actividades autenticadas en
`POST /activities`, y la pantalla principal consulta `GET /activities` para
mostrar las próximas ordenadas por la hora del recordatorio. La descripción es
opcional; las prioridades válidas son `Alta`, `Media` y `Baja`, y los intervalos
de recordatorio son 15, 25, 35, 45 o 60 minutos.

Desde el menú de tres puntos de cada actividad próxima se puede editar sus
datos o eliminarla tras confirmar la acción. Al editar fecha, hora o
recordatorio, el backend actualiza de forma atómica el recordatorio asociado.

## Recuperación de contraseña

El backend envía el código por SMTP. Su `.env` debe tener `SMTP_HOST`,
`SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_APP_PASSWORD` y `SMTP_FROM`
configurados con datos válidos. El código vence en 10 minutos y se aplica una
espera de 60 segundos entre solicitudes. Revisa también spam y vuelve a iniciar
el backend si cambias su configuración.

## Notificaciones Android

Permite las notificaciones cuando Android lo solicite. Para enviar notificaciones
desde el backend, además de `FIREBASE_PROJECT_ID`, Firebase Admin necesita
credenciales ADC. Una opción local es establecer
`GOOGLE_APPLICATION_CREDENTIALS` en el proceso que inicia el backend:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = 'C:\ruta-segura\firebase-service-account.json'
cd C:\planify
npm run start:dev
```

Obtén el archivo de cuenta de servicio desde Firebase y guárdalo fuera del
repositorio; nunca lo compartas ni lo subas a Git. El `google-services.json`
configura la app Android, pero no sustituye las credenciales de Firebase Admin
del backend. En compilación de depuración, el botón de campana permite enviar
una notificación de prueba. Los recordatorios programados requieren que el
backend permanezca activo; los que vencen hace más de 15 minutos se omiten.
