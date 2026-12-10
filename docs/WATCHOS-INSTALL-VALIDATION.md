# Validación e instalación de GMapWatchNav en Apple Watch

## Qué comprueba la validación

El workflow `iOS Build` ejecuta `scripts/verify-watch-ipa.py` después de generar el IPA. La validación confirma:

- Hay exactamente una app iOS principal en `Payload/`.
- El Bundle ID y la plataforma de la app principal son los esperados (`iPhoneOS`).
- La app Watch está embebida en `GMapWatchNav.app/Watch/`.
- El Bundle ID de Watch coincide con `ios.extensions` en `builder.json`.
- La extensión declara la plataforma de dispositivo `WatchOS`, `WKApplication = true` y el Bundle ID de su app compañera.
- El ejecutable de la app Watch está presente.
- Si se solicita una compilación firmada, ambas apps deben incluir perfil y recursos de firma.

**Importante:** pasar esta validación no demuestra que el IPA pueda instalarse en un iPhone o Apple Watch. La compilación unsigned sirve para comprobar el empaquetado. La instalación real requiere una firma compatible y que el método de sideloading conserve la app Watch.

## Ejecutar localmente en Windows

Con Python 3 instalado y un IPA descargado:

```powershell
python .\scripts\verify-watch-ipa.py `
  --ipa .\dist\GMapWatchNav.ipa `
  --ios-bundle-id com.sebastianmartinez.gmapwatchnav `
  --watch-bundle-id com.sebastianmartinez.gmapwatchnav.watchkitapp
```

Para exigir perfiles y firmas en ambos bundles, añade `--require-signing`.

## Secuencia de despliegue pendiente de validar

1. Construir el IPA con `ios-builder`.
2. Ejecutar esta validación y conservar el artefacto.
3. Firmar mediante el método elegido (MobAI u otro compatible).
4. Volver a inspeccionar el IPA firmado para confirmar que el bundle Watch sigue presente.
5. Instalar en el iPhone emparejado.
6. Confirmar en la app Watch del iPhone que GMapWatchNav aparece como app disponible e instalarla en el reloj.
7. Abrir la app en el reloj y probar sincronización, ubicación, navegación y alertas hápticas.

No se debe considerar completado el despliegue hasta terminar las pruebas físicas del punto 7.

## Google Maps API key

La clave utilizada por una app móvil queda incorporada al paquete del cliente cuando se lee desde `Info.plist`; no debe tratarse como un secreto de servidor. Restringe la clave en Google Cloud a las APIs necesarias y a los identificadores de aplicación correspondientes. Revisa también cuotas y facturación. No publiques el valor de la clave en logs, capturas, documentación o commits.
