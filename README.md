# Projet 7 — Premiers scripts PowerShell : exploiter le potentiel de l'automatisation

> Projet réalisé dans le cadre de la formation **Technicien Informatique** (OpenClassrooms — RNCP niveau 5), janvier 2026.

## Contexte

Tout administrateur Windows finit par buter sur les **tâches répétitives chronophages** : déverrouiller un compte plusieurs fois par semaine, créer 30 utilisateurs à la rentrée d'un nouveau service, réinitialiser des mots de passe oubliés à la chaîne…

Ce projet livre **deux scripts PowerShell de qualité production** pour automatiser ces opérations Active Directory récurrentes, avec gestion d'erreurs, journalisation et mode simulation.

## Objectifs techniques

1. Concevoir des scripts **robustes** (gestion d'erreurs, validation des entrées, sécurité)
2. Mettre en place un **système de logs** centralisé et exploitable
3. Permettre une **exécution sans risque** via un mode `-DryRun` (simulation)
4. Documenter les scripts via le **comment-based help PowerShell** (`Get-Help`)
5. Suivre les **bonnes pratiques** (verbes-Noms approuvés, paramètres typés, modules importés explicitement)

## Les 2 scripts livrés

### 🔓 `Unlock-ADAccountAndReset.ps1` — Déverrouillage et reset de mot de passe

> Outil interactif pour le support N1/N2. L'administrateur saisit le SamAccountName, le compte est déverrouillé et un nouveau mot de passe temporaire est appliqué.

| Caractéristique | Détail |
|---|---|
| **Mode** | Interactif (`Read-Host`) |
| **Sécurité mot de passe** | Saisie via `-AsSecureString` (jamais en clair) |
| **Politique de sécurité** | Force le changement au prochain login (`ChangePasswordAtLogon $true`) |
| **Logs** | Fichier centralisé `C:\Logs\GestionComptes.log` avec horodatage et résultat (SUCCÈS / ÉCHEC) |
| **Robustesse** | Try/catch sur chaque étape, sortie propre en cas d'erreur, log détaillé du message d'exception |

📄 [Voir le script](scripts/Unlock-ADAccountAndReset.ps1)

**Exemple de log produit** :

```
01/22/2026 10:23:14 - INFO  - Utilisateur: jdupont - Action: Unlock         - Résultat: SUCCÈS
01/22/2026 10:23:22 - INFO  - Utilisateur: jdupont - Action: Reset Password - Résultat: SUCCÈS
01/22/2026 10:31:05 - ERROR - Utilisateur: zzzzz   - Action: Unlock         - Résultat: ECHEC (Cannot find an object with identity)
```

---

### 👥 `Import-ADUsersFromCsv.ps1` — Création en masse depuis un fichier CSV

> Création automatisée de comptes AD à partir d'un fichier CSV, avec routage vers l'OU adaptée, ajout aux groupes, génération de mot de passe complexe et **mode simulation**.

| Caractéristique | Détail |
|---|---|
| **Paramètre** | `-DryRun` (switch) → exécute sans aucune modification réelle |
| **Source** | Fichier CSV (`C:\Scripts\usersP7-test.csv` par défaut, délimiteur `,`) |
| **Colonnes attendues** | `SamAccountName, GivenName, Surname, OU, Group, Password` |
| **Routage OU** | Hashtable `$OuMap` qui mappe le nom de l'OU (lisible) vers le DN complet |
| **Génération de mot de passe** | Fonction `New-RandomPassword` : 12 caractères, mix `maj/min/chiffres/symboles`, **caractères ambigus exclus** (0/O, 1/l/I) |
| **Idempotent** | Détecte les utilisateurs déjà existants et les saute (jamais d'écrasement) |
| **Validation** | Vérifie que l'OU existe dans AD avant d'y créer un utilisateur |
| **Logs horodatés** | Fichier daté `ADUserImport_YYYYMMDD_HHMMSS.log` dans `C:\Scripts\Logs\` avec niveaux INFO / WARN / ERROR |
| **Compteurs** | Résumé final : nombre de comptes créés et nombre ignorés |

📄 [Voir le script](scripts/Import-ADUsersFromCsv.ps1)

#### Exemple d'utilisation

```powershell
# Simulation (aucune modification réelle) — recommandé en premier passage
.\Import-ADUsersFromCsv.ps1 -DryRun

# Exécution réelle après validation du dry-run
.\Import-ADUsersFromCsv.ps1
```

#### Exemple de CSV (`examples/usersP7-test.csv`)

```csv
SamAccountName,GivenName,Surname,OU,Group,Password
jdupont,Jean,Dupont,Administratifs,GG_Administratifs,
mleroy,Marie,Leroy,Infirmiers,GG_Infirmiers,
pmartin,Paul,Martin,Medecins,GG_Medecins,
sthomas,Sophie,Thomas,Direction,GG_Direction,Ch@ngeMoi2026!
```

> Une colonne `Password` vide → un mot de passe complexe est généré automatiquement.
> Une colonne `Password` renseignée → ce mot de passe est utilisé tel quel.

## Architecture des scripts

```
PORTET — Toolbox PowerShell AD
├── Bloc 1 : Help & métadonnées (comment-based help)
│   └── .SYNOPSIS / .DESCRIPTION / .PARAMETER / .EXAMPLE / .NOTES
├── Bloc 2 : Paramètres ($DryRun, $LogPath, $CsvPath, $OuMap…)
├── Bloc 3 : Fonctions utilitaires
│   ├── Write-Log         → journalisation avec niveaux INFO/WARN/ERROR
│   ├── New-RandomPassword → générateur de mots de passe sûr
│   └── Get-TargetOUFromName → validation de l'OU cible
├── Bloc 4 : Fonction métier
│   └── New-CompanyAdUserFromCsvRow → orchestre la création d'un compte
└── Bloc 5 : Programme principal
    ├── Validation des préreqs (CSV présent, dossier logs)
    ├── Boucle foreach sur les utilisateurs du CSV
    └── Résumé chiffré
```

## Bonnes pratiques appliquées

✅ **Comment-based help** — chaque script est interrogeable via `Get-Help .\script.ps1 -Full`
✅ **Verbes-Noms PowerShell approuvés** — `New-RandomPassword`, `Get-TargetOUFromName`, `Write-Log`
✅ **Paramètres typés** (`[string]`, `[switch]`, `[pscustomobject]`, `[ValidateSet(...)]`)
✅ **Try/catch sur chaque appel cmdlet sensible** avec `-ErrorAction Stop` pour forcer la levée d'exception
✅ **Logs horodatés** avec niveaux (INFO / WARN / ERROR)
✅ **Mot de passe en `SecureString`** — jamais de password en clair en mémoire prolongée
✅ **Idempotence** — un compte existant est sauté, pas écrasé
✅ **Mode DryRun** pour valider sans risquer de modifier l'AD en prod
✅ **Affichage console coloré** pour rendre les retours lisibles à l'œil

## Démarche

1. **Identification des besoins métier** — quelles tâches sont réellement répétitives en support N1 / N2 ?
2. **Recherche des cmdlets AD** : `Unlock-ADAccount`, `Set-ADAccountPassword`, `New-ADUser`, `Add-ADGroupMember`, `Get-ADUser`, `Get-ADOrganizationalUnit`
3. **Conception modulaire** — fonctions courtes et nommées par responsabilité (single responsibility)
4. **Implémentation incrémentale** — d'abord le happy path, puis ajout systématique des try/catch et des logs
5. **Test en environnement de laboratoire** — création d'un domaine de test, exécution du script en DryRun, vérification des logs
6. **Documentation** — comment-based help à jour, README de mise en main

## Prérequis d'exécution

- Poste ou serveur **joint au domaine AD**
- Module **ActiveDirectory** disponible (RSAT installé)
- Droits **Admin du domaine** ou **Account Operators** (au minimum) pour le compte qui exécute le script
- Pour `Import-ADUsersFromCsv.ps1` : le fichier CSV présent à l'emplacement attendu (`C:\Scripts\` par défaut)

## Difficultés rencontrées et solutions

### Problème 1 — Le script CSV plantait sur les utilisateurs existants

- **Symptôme** : exception `An account with the given identifier already exists` qui interrompait toute la boucle.
- **Cause** : pas de vérification préalable de l'existence du compte.
- **Solution** : ajout d'un `Get-ADUser -Filter` AVANT le `New-ADUser`. Si le compte existe → log en WARN et passage au suivant. La boucle continue.
- **Leçon** : l'**idempotence** est non négociable dans un script d'import — l'opérateur doit pouvoir relancer sans casser ce qui est déjà fait.

### Problème 2 — Comment tester sans risquer de polluer mon AD de prod ?

- **Symptôme** : impossible de valider le script sans créer de vrais comptes.
- **Solution** : ajout du paramètre `-DryRun` (switch) qui modifie le comportement de la fonction `New-CompanyAdUserFromCsvRow` → log "[DRY-RUN] Création simulée…" sans appel réel à `New-ADUser`.
- **Leçon** : un mode simulation est **indispensable** pour tout script destructif/créatif. C'est la condition pour qu'un opérateur puisse le relire sereinement avant la vraie exécution.

### Problème 3 — Les caractères ambigus (`O` vs `0`, `1` vs `l` vs `I`) dans les mots de passe générés

- **Symptôme** : les utilisateurs n'arrivaient pas à saisir leur premier mot de passe — confusion `0` (zéro) et `O` (lettre).
- **Solution** : dans `New-RandomPassword`, retrait des caractères ambigus des dictionnaires source (`I`, `O`, `l`, `0`, `1`).
- **Leçon** : la **sécurité ne sert à rien si le mot de passe n'est pas lisible** par l'utilisateur final. Un compromis ergonomie/entropie est nécessaire.

## Compétences validées

- Concevoir et écrire des scripts **PowerShell** structurés et documentés
- Appliquer les **bonnes pratiques** PowerShell (verbes approuvés, paramètres typés, comment-based help)
- Mettre en œuvre une **gestion d'erreurs** propre via try/catch et niveaux de log
- Concevoir un **mode simulation (`DryRun`)** pour les opérations sensibles
- Manipuler le **module ActiveDirectory** (utilisateurs, OU, groupes)
- Automatiser des **opérations système récurrentes** d'administration

## Livrables

- 💻 [Script de déverrouillage / reset de mot de passe](scripts/Unlock-ADAccountAndReset.ps1)
- 💻 [Script d'import en masse depuis CSV](scripts/Import-ADUsersFromCsv.ps1)
- 📄 [Documentation projet](docs/documentation.pdf)
- 📁 [Exemple de fichier CSV à importer](examples/usersP7-test.csv)

## Liens

- [← Retour au portfolio](https://github.com/PortetWilfried)
- [Projet 5 — Création du domaine AD (cible des scripts)](https://github.com/PortetWilfried/ti-p05-active-directory)
- [Projet 6 — Optimisation du domaine AD](https://github.com/PortetWilfried/ti-p06-optimisation-ad)
