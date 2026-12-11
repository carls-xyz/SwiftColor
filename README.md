<p align="center">
  <img src="Icon/icon-1024.png" width="128" alt="Icône de SwiftColor : une pipette blanche remplie de bleu sur fond bleu nuit">
</p>

# SwiftColor

Boîte à outils couleur pour macOS, native (SwiftUI) et entièrement locale : générer des palettes, prendre une couleur n'importe où à l'écran, vérifier les contrastes et exporter le résultat dans le format du projet. Rien n'est envoyé sur le réseau.

## Fonctions

**Palettes**
- Générateur plein écran : la barre d'espace propose une nouvelle palette, les couleurs verrouillées restent en place. De 2 à 10 couleurs, nuances de chaque couleur, réordonnement par glisser-déposer, annuler / rétablir (⌘Z).
- Sept méthodes de génération (auto, monochrome, analogue, complémentaire, complémentaire scindée, triade, carré), calculées en OKLCH.
- Réglage global de la palette : teinte, saturation, luminosité, température.
- Bibliothèque des palettes enregistrées et historique des dernières générations.
- Aperçu de la palette sur une interface d'exemple, avec le contraste de chaque rôle.

**Barre de menus**
- Icône pipette dans la barre de menus : prendre une couleur sans ouvrir la fenêtre, avec copie automatique du code (HEX, `rgb()`, `hsl()`, `oklch()` ou SwiftUI).
- Raccourci global ⌃⌥⌘P pour la pipette, depuis n'importe quelle app.
- Historique des 60 dernières couleurs prises, gardé entre les lancements ; un clic recopie un code.
- Fermer la fenêtre laisse l'app dans la barre de menus ; l'icône peut être masquée (menu Présentation).

**Outils**
- Couleur : valeurs HEX, RVB, TSL, TSV, CMJN, OKLCH ; teintes, ombres, tons ; harmonies ; échelle 50–950 avec son code Tailwind.
- Pipette écran (les fenêtres de l'app s'effacent pendant le choix).
- Extraction des couleurs dominantes d'une image (k-means), ou d'un pixel au clic.
- Contraste WCAG 2.2, proposition d'une variante qui passe, grille de contraste de toute la palette.
- Simulation de daltonisme (protanopie, deutéranopie, tritanopie, achromatopsie).
- Typo : associer une police de titre et une police de texte parmi celles du Mac (avec des suggestions), générer une échelle de tailles (fixe ou fluide) et l'exporter en CSS ou Tailwind v4.
- Trouver une police depuis une image : le texte est lu par Vision (macOS), puis comparé, forme contre forme, au même texte dessiné dans chaque police installée ; les plus proches sont proposées, sans rien envoyer sur le réseau.
- Dégradés (sRGB ou OKLab) avec leur code CSS, et mélange de deux couleurs façon peinture (approximation perceptive, pas une simulation spectrale).
- Plus de 32 000 noms de couleur : chaque couleur reçoit le nom le plus proche.
- Site : coller l'adresse d'une page web pour en sortir la palette (fond, surfaces, texte, accent, avec leur part de l'écran), les polices des titres et du texte (graisses, tailles) et ses variables CSS de couleur. La page est chargée dans un navigateur invisible (WebKit), sans garder de cookies, et lue sur ce qu'elle affiche vraiment ; une police absente du Mac est remplacée par la plus proche (comparaison des formes sur la capture) ou par la police de secours prévue par le site. C'est la seule fonction qui va sur internet.
- Inspiration : depuis une couleur ou la palette, ouvrir les créations Dribbble où elle domine (tout, sites, applis, identité, illustration) ou des palettes Pinterest ; depuis les polices de la page Typo, leurs usages sur Fonts In Use.
- Glisser une couleur hors de l'app : elle arrive comme couleur dans les apps qui en acceptent (puits de couleur, Pages, Keynote, Xcode) et comme code dans un éditeur.

**Exports** : CSS, SCSS, Tailwind v4, dégradé CSS, JSON, SwiftUI, Kotlin (Android), SVG, palette GIMP / Inkscape, Adobe Swatch Exchange (.ase), palette macOS (.clr, installable directement dans le sélecteur de couleurs du système), image PNG.

**Import** (⌘O, ou glisser un fichier sur la Bibliothèque) : Adobe (.ase, couleurs RVB, CMJN, Lab ou grises), GIMP (.gpl), macOS (.clr) et tout fichier texte (CSS, SCSS, Tailwind, JSON, Kotlin…), dont les couleurs `#hex`, `rgb()`, `hsl()` et `oklch()` sont reprises avec le nom de leur variable.

## Installer

Il faut macOS 14 ou plus récent et Xcode (ou les outils en ligne de commande avec Swift 5.10 ou plus).

```bash
git clone https://github.com/carls-xyz/SwiftColor.git
cd SwiftColor
./build-app.sh
```

Pour lancer les tests : `swift test`.

Le script compile l'app, la signe pour un usage local et l'installe dans `~/Applications/SwiftColor.app`. Elle n'est pas distribuée sur l'App Store.

Les palettes sont enregistrées dans `~/Library/Application Support/SwiftColor/`.

## Organisation du code

| Fichier | Rôle |
| --- | --- |
| `ColorMath.swift` | Conversions (sRGB, HSL, OKLab, OKLCH), gamut, contraste WCAG, simulation de daltonisme |
| `Generator.swift` | Génération de palettes, nuances, harmonies, échelle 50–950 |
| `ColorNames.swift` | Chargement de la liste de noms et recherche du nom le plus proche |
| `Fonts.swift` | Polices du Mac, suggestions d'associations, échelle typographique |
| `FontMatch.swift` | Recherche de police par image (lecture Vision, comparaison des formes) |
| `PaletteImport.swift` | Lecture des palettes (.ase, .gpl, .clr, fichiers texte) |
| `MenuBar.swift` | Panneau de la barre de menus, historique, raccourci global |
| `SiteAnalyzer.swift` | Analyse d'une page web : chargement WebKit hors écran, styles affichés, capture, palette et polices |
| `Inspiration.swift` | Adresses de recherche Dribbble, Pinterest et Fonts In Use |
| `ColorDrag.swift` | Glisser une couleur vers d'autres apps |
| `Tests/` | Calculs, générateur, échelle typo, allers-retours export / import de chaque format |
| `Export.swift` | Formats d'export, dont l'écriture binaire du `.ase` |
| `Model.swift` | État de l'app, annuler / rétablir, bibliothèque, sauvegarde |
| `*View.swift`, `Components.swift` | Interface |

L'icône vient de `Icon/source.webp` : `Icon/make-icns.sh` la place sur la grille d'icône macOS (`Icon/fit-icon.swift`) et génère le `.icns`.
