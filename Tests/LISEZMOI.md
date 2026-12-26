# Contrôles rapides (sans Xcode, quelques secondes)

Depuis le dossier du projet, sur un Mac avec Xcode :

```bash
swiftc -parse-as-library -swift-version 5 Rose/Core/PronoteSession.swift Tests/connexion/main.swift -o /tmp/connexion && /tmp/connexion
```

```bash
S=$(xcrun --sdk macosx --show-sdk-path); I=$S/System/iOSSupport; swiftc -swift-version 5 -sdk $S -target arm64-apple-ios26.0-macabi -Fsystem $I/System/Library/Frameworks -I $I/usr/lib/swift -L $I/usr/lib/swift Rose/Shared/*.swift Tests/revisions/main.swift -o /tmp/revisions && /tmp/revisions
```

```bash
swiftc Rose/Core/EvalDetector.swift Tests/evals/main.swift -o /tmp/evals && /tmp/evals
```

- `connexion` : la reconnexion à Pronote (clé à usage unique, coupures, refus), avec un faux Pronote.
- `revisions` : les questions proposées et ce que montrent les widgets.
- `evals` : les mots qui signalent une éval.
