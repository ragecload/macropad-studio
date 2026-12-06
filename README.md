<p align="center">
  <img src="docs/macropad.jpg" alt="Macropad 12 touches et 2 encodeurs (USB Composite Device)" width="640">
</p>

# MacroPad Studio

Programmez votre mini clavier macro « USB Composite Device » (famille CH57x, USB `0x1189:0x8840`) :
touches, encodeurs (rotation ⟲ / appui / rotation ⟳), raccourcis clavier et logiciels, touches média,
couches et rétroéclairage. Les réglages sont **envoyés automatiquement** au pad à chaque modification.

Deux versions, même protocole :

| Version | Systèmes | Dossier |
|---|---|---|
| **Multi-plateforme** (Electron, WebHID) | Windows, macOS, Linux | [`desktop/`](desktop) |
| **Native macOS** (SwiftUI) | macOS 13+ | racine (`Sources/`, `build.sh`) |

La version native macOS ajoute en plus l'import des raccourcis existants d'une application installée
(lecture des menus via l'API Accessibilité, spécifique à macOS).

## Version multi-plateforme (Windows, macOS, Linux)

<p align="center">
  <img src="docs/screenshot-desktop.png" alt="Version multi-plateforme : pad et éditeur de touche" width="49%">
  <img src="docs/screenshot-desktop-settings.png" alt="Version multi-plateforme : réglages" width="49%">
</p>

Prérequis : [Node.js](https://nodejs.org) 18+.

```bash
cd desktop
npm install
npm start          # lancer l'application
npm test           # tester le protocole
```

Créer un installeur pour le système courant :

```bash
npm run dist       # .dmg (macOS) · .exe installeur + portable (Windows) · .AppImage + .deb (Linux)
```

> `electron-builder` fabrique l'installeur du système sur lequel il tourne : lancez la commande
> sur chaque OS visé (ou utilisez `npm run dist:win` / `dist:mac` / `dist:linux`).

**Linux** : donnez l'accès au pad sans root avec la règle udev fournie, puis rebranchez le pad.

```bash
sudo cp desktop/linux/99-macropad.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
```

**Fonctionnement** : l'application utilise WebHID (intégré à Electron), donc aucun module natif ni
pilote à installer. Le pad est détecté tout seul (1189:8840), sans boîte de dialogue.
Dans les réglages, l'option « Trame de 65 octets » est à essayer si l'envoi standard n'a aucun effet.

Les profils s'exportent/importent en JSON, et un profil exporté par la version macOS s'ouvre dans la
version multi-plateforme (les actions Souris/App, retirées, sont ignorées).

## Version native macOS

<p align="center">
  <img src="docs/screenshot-macos.png" alt="Version macOS : pad et éditeur de touche" width="49%">
  <img src="docs/screenshot-macos-assign.png" alt="Version macOS : raccourcis d'une application assignés aux touches" width="49%">
</p>

```bash
./build.sh                               # signature ad hoc
SIGN_ID="Nom du certificat" ./build.sh   # signature stable (garde l'autorisation Accessibilité)
open MacroPadStudio.app
```

Prérequis : macOS 13+, Xcode / Swift 5.9+. La lecture des raccourcis d'une application demande
l'autorisation **Accessibilité**.

## Notes

- Protocole : `Sources/MacroPadStudio/Models.swift` (`PadProtocol`) et `desktop/src/protocol.js`,
  d'après le projet open source `ch57x-keyboard-tool`.
- Testé sur macOS avec le pad branché (connexion et envoi sans erreur). Les versions Windows et Linux
  n'ont pas encore été testées sur ces systèmes.
