# HiMelody para iOS

App hecha desde cero en Swift/SwiftUI, inspirada en HiMelody (Android).
Sirve para iPhone con iOS 16 o mas nuevo (probada con iPhone 12, iOS 27.3).

## Que hace

- **Buscar** canciones en YouTube Music y en YouTube (API interna InnerTube, igual que la app de Android).
- **Reproducir** el audio en segundo plano, con controles en la pantalla de bloqueo.
- **Favoritos**: guarda canciones con el corazon.
- **Descargar**: guarda el audio en el iPhone y lo reproduce sin internet.
- **Recientes**: ultimas canciones que escuchaste.
- Lista de reproduccion (siguiente / anterior) al tocar una cancion de la lista.

No tiene anuncios ni los SDK de publicidad de la version Android.

## Como se compila (sin PC)

GitHub Actions compila el IPA sin firmar en una maquina macOS:

1. Sube este proyecto a un repositorio de GitHub (rama `main`).
2. Abre la pestana **Actions** y espera el job **Build IPA**.
3. Entra en **Releases** y descarga `HiMelody.ipa` (o en Actions -> Artifacts).

## Como se instala en el iPhone

El IPA no esta firmado: Apple pide firmar la app. Opciones:

- **SideStore**: gratis. Necesita una PC **una sola vez** para el archivo de emparejamiento; despues instala y renueva desde el iPhone por Wi-Fi. Limite: 7 dias por app (se renueva) y 3 apps.
- **Feather / ESign**: todo en el telefono, pero necesitas tu propio certificado de desarrollador (.p12 + .mobileprovision).
- **AltStore Classic**: gratis, con AltServer en una PC (Windows o Mac) en el mismo Wi-Fi.
- **TrollStore**: no sirve en iOS 27. Solo funciona hasta iOS 17.0.
- **Cuenta de desarrollador de Apple (99 USD/ano)**: el IPA dura un ano y se renueva sin lios.

## Estructura

```
HiMelody/
  HiMelodyApp.swift          Arranque, AppDelegate (descargas en segundo plano)
  Info.plist                 Permisos: audio en segundo plano
  Models/Song.swift          Cancion (id de YouTube, titulo, artista, duracion, miniatura)
  Services/InnerTube.swift   Busqueda (WEB_REMIX) y audio (ANDROID_VR)
  Services/LibraryStore.swift Favoritos y recientes (JSON local)
  Services/DownloadManager.swift Descargas en segundo plano (URLSession background)
  Services/PlayerService.swift Reproductor AVPlayer + pantalla de bloqueo
  Views/                     Pantallas SwiftUI
.github/workflows/ios.yml    Compilacion y publicacion del IPA
project.yml                  Proyecto Xcode generado con XcodeGen
```

## Notas

- Uso personal. El audio sale de YouTube sin cuenta; respeta sus terminos.
- Los enlaces de audio de YouTube caducan (unas horas). La app los pide de nuevo cada vez que reproduce o descarga.
- Si YouTube cambia su API interna, habra que actualizar `InnerTube.swift`.
- Si un video no tiene audio en formato MP4/AAC, no se puede reproducir.
