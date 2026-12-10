# Starboard

GitHub star and fork counts for any public account, as Liquid Glass cards on the macOS desktop.

![Starboard in its three sizes](Screenshots/preview.png)

*Rendered off screen for this README. On the desktop, each card sits on real Liquid Glass.*

## Why cards, not widgets

macOS gives a desktop widget a background of its own, so a widget can't show the wallpaper through it. Starboard is a menu bar app instead, and puts its cards on the desktop as panels that sit at the depth of the wallpaper.

## What it does

- Lists any account's public repositories, most-starred first, with each one's stars and forks.
- Comes in three sizes. A card's height follows the number of repositories, so a short list leaves no empty space.
- Asks GitHub every 15 minutes, and keeps showing the last numbers when GitHub can't be reached.
- Marks the stars and forks a repository has gained since you last looked, in green, until you open it.
- Reads public data only: no login, no token.
- Speaks Turkish and English, following the system language.

It needs macOS 14 or later. The cards are Liquid Glass on macOS 26 and later, and blurred panels before that.

## Use it

Click the star in the menu bar and choose **New Panel**, then enter a GitHub username. Drag a panel by an empty part of it to move it. Right-click it to edit the account, change the size, move it or remove it. The menu bar menu also has **Open at Login**.

## Build it

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen). There is no prebuilt download, so build the app from source:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Starboard.xcodeproj -scheme Starboard -configuration Release -derivedDataPath build/DerivedData build
```

The app is at `build/DerivedData/Build/Products/Release/Starboard.app`.

To run the tests and render the previews:

```sh
swift test --package-path Packages/StarboardKit
swift run --package-path Packages/StarboardKit starboard-snapshots build/snapshots
```

The app itself is in `Starboard/`. Everything it draws, and the code that talks to GitHub, is in the package in `Packages/StarboardKit`.

## Türkçe

Starboard, herkese açık bir GitHub hesabının yıldız ve fork sayılarını macOS masaüstünde Liquid Glass kartlar olarak gösterir. Menü çubuğundaki yıldıza tıklayıp **Yeni Panel**'i seçin ve bir GitHub kullanıcı adı girin. Panel, boş bir yerinden tutularak taşınır; üzerine sağ tıklayınca hesabı düzenleme, boyut, taşıma ve kaldırma seçenekleri çıkar. GitHub'a giriş gerekmez, yalnızca herkese açık veriler okunur. Bir deponun yeni kazandığı yıldız ve fork sayıları, depoyu açana kadar yeşil işaretle gösterilir. Derlemek için yukarıdaki adımları izleyin.

## License

[MIT](LICENSE)
