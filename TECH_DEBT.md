# Deuda Técnica — GMapWatchNav

## 1. Firma digital Apple Developer (Code Signing)
**Estado:** Pendiente (compilación inicial configurada en modo `--unsigned`).

### Por qué es necesaria
Para instalar el `.ipa` de forma nativa en tu **iPhone 13 Pro Max** y **Apple Watch Series 11**, y para que capacidades del sistema como `WatchConnectivity` y `AppIntents` (Siri) funcionen correctamente en hardware real, Apple exige que tanto el target iOS (`com.sebastianmartinez.gmapwatchnav`) como el target watchOS (`com.sebastianmartinez.gmapwatchnav.watchkitapp`) estén firmados con un certificado de desarrollo válido y el mismo Team ID.

### Cómo crear y configurar la firma paso a paso
1. **Cuenta Apple Developer:** Regístrate en [developer.apple.com](https://developer.apple.com) (se recomienda membresía de pago para evitar vencimiento cada 7 días y habilitar todas las capacidades de watchOS/Siri).
2. **Registrar Identifiers (App IDs):**
   - En *Certificates, Identifiers & Profiles → Identifiers*, registra:
     - `com.sebastianmartinez.gmapwatchnav`
     - `com.sebastianmartinez.gmapwatchnav.watchkitapp`
3. **Registrar dispositivos:**
   - Agrega el UDID de tu iPhone 13 Pro Max y tu Apple Watch Series 11 en *Devices* (o deja que MobAI los detecte automáticamente).
4. **Generar App Store Connect API Key:**
   - En *App Store Connect → Users and Access → Integrations → App Store Connect API*, crea una clave `.p8` y guarda el **Key ID** e **Issuer ID**.
5. **Configurar `ios-builder` desde Windows:**
   - Ejecuta:
     ```powershell
     builder auth apple
     builder signing setup --devices-from-mobai
     ```
   - A partir de ese momento, compila con:
     ```powershell
     builder ios build
     ```
     (sin la bandera `--unsigned`).
