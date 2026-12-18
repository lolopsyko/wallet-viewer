# Mon Wallet

Galerie locale de vos cartes Apple Wallet (billets, cartes de fidélité, cartes d'embarquement…), consultable dans un navigateur ou via une petite app macOS native.

## Prérequis

- macOS 13+
- Python 3 (pour la version web)
- Xcode Command Line Tools (`swiftc`, pour l'app)

## Données

Les cartes sont lues depuis un dossier `Passes/` (copie de `~/Library/Passes`) placé à la racine du projet.
**Ce dossier contient des données personnelles et est exclu du dépôt** (voir `.gitignore`).

```sh
cp -R ~/Library/Passes ./Passes
```

## Version web

```sh
python3 build.py      # génère index.html depuis Passes/Cards
open index.html
```

`index.html` est généré à partir de `template.html` et n'est pas versionné.

## App macOS

```sh
./build_app.sh
open "Mon Wallet.app"
```

L'app cherche les cartes dans `Passes/` à côté de l'app, puis dans `~/Library/Passes`. Un autre dossier peut être choisi depuis le menu.

## Structure

| Fichier | Rôle |
|---|---|
| `build.py` | Lit les `.pkpass` et génère `index.html` |
| `template.html` | Interface (HTML/CSS/JS), partagée par le web et l'app |
| `build_app.sh` | Compile et signe (ad hoc) `Mon Wallet.app` |
| `macos/main.swift` | App Cocoa + WebKit |
| `macos/make_icon.swift` | Génère l'icône de l'app |
| `macos/qrcode.min.js` | [qrcode-generator](https://github.com/kazuhikoarase/qrcode-generator) 1.4.4 (MIT), embarqué pour le hors-ligne |

## Licence

[MIT](LICENSE) © 2026 lolopsyko. `macos/qrcode.min.js` reste sous sa propre licence MIT (© Kazuhiko Arase).
