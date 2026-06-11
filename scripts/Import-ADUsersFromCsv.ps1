<#
.TITRE
    Création d'utilisateurs Active Directory à partir d'un fichier CSV

.AUTEUR
    Portet Wilfried

.DATE
    22/01/2026

.VERSION
    1.1

.USAGE
    Exécuter ce script sur un poste ou serveur joint au domaine
    pour créer automatiquement des comptes utilisateurs Active Directory
    à partir d'un fichier CSV, avec gestion des erreurs, logs et mode simulation.

.DESCRIPTION
    - Lit un fichier CSV contenant plusieurs comptes à créer
    - Vérifie l'existence de l'OU et de l'utilisateur
    - Crée les comptes manquants
    - Ajoute éventuellement l'utilisateur à un groupe
    - Journalise toutes les actions et erreurs dans un fichier log
    - Propose un mode "DryRun" pour simuler la création sans modification réelle

.PREREQUIS
    - Poste/serveur joint au domaine
    - Module ActiveDirectory installé
    - Fichier CSV avec les colonnes :
      SamAccountName, GivenName, Surname, OU, Group, Password
#>

# ==========================
#   PARAMETRES GENERAUX
# ==========================

param(
    [switch]$DryRun
)

# ==========================
#   MODULES
# ==========================
Import-Module ActiveDirectory

# ==========================
#   VARIABLES GLOBALES
# ==========================

# Domaine (pour l'UPN)
$DomainName = "ch-ocean.co"

# OU de base pour les utilisateurs
$BaseOU = "OU=Utilisateurs,OU=CentreHospitalier,DC=ch-ocean,DC=co"

# Fichier CSV à importer
$CsvPath   = "C:\Scripts\usersP7-test.csv"

# Délimiteur du CSV
$Delimiter = ','

# Dossier et fichier de logs
$LogFolder = "C:\Scripts\Logs"
# Fichier horodaté
$LogFile   = Join-Path $LogFolder ("ADUserImport_{0:yyyyMMdd_HHmmss}.log" -f (Get-Date))

# Mapping du nom d'OU (valeur de la colonne OU du CSV) vers le DN complet
$OuMap = @{
    "Administratifs"       = "OU=Administratifs,$BaseOU"
    "AdminSys"             = "OU=AdminSys,$BaseOU"
    "Direction"            = "OU=Direction,$BaseOU"
    "Etudiants-Stagiaires" = "OU=Etudiants-Stagiaires,$BaseOU"
    "Infirmiers"           = "OU=Infirmiers,$BaseOU"
    "Medecins"             = "OU=Medecins,$BaseOU"
    "PrestatairesExternes" = "OU=PrestatairesExternes,$BaseOU"
}

# ==========================
#   FONCTION DE LOG
# ==========================

function Write-Log {
    param(
        [string]$Message,
        [ValidateSet("INFO","WARN","ERROR")]
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "$timestamp`t$Level`t$Message"

    # Affichage console (couleurs selon le niveau)
    switch ($Level) {
        "INFO"  { Write-Host $Message -ForegroundColor White }
        "WARN"  { Write-Host $Message -ForegroundColor Yellow }
        "ERROR" { Write-Host $Message -ForegroundColor Red }
    }

    # Écriture dans le fichier log (protégée par un try/catch)
    try {
        Add-Content -Path $LogFile -Value $line -ErrorAction Stop
    }
    catch {
        # Si même le log échoue, on affiche au moins l'erreur en console
        Write-Host "Erreur lors de l'écriture dans le log : $($_.Exception.Message)" -ForegroundColor Red
    }
}

# ==========================
#   FONCTIONS METIER
# ==========================

function New-RandomPassword {
    param(
        [int]$Length = 12
    )

    $upper    = "ABCDEFGHJKLMNPQRSTUVWXYZ"
    $lower    = "abcdefghijkmnopqrstuvwxyz"
    $digits   = "23456789"
    $specials = "!$%?&*#"

    $all      = ($upper + $lower + $digits + $specials).ToCharArray()
    $passwordChars = @()

    $passwordChars += $upper[(Get-Random -Minimum 0 -Maximum $upper.Length)]
    $passwordChars += $lower[(Get-Random -Minimum 0 -Maximum $lower.Length)]
    $passwordChars += $digits[(Get-Random -Minimum 0 -Maximum $digits.Length)]
    $passwordChars += $specials[(Get-Random -Minimum 0 -Maximum $specials.Length)]

    for ($i = $passwordChars.Count; $i -lt $Length; $i++) {
        $passwordChars += $all[(Get-Random -Minimum 0 -Maximum $all.Length)]
    }

    $password = ($passwordChars | Sort-Object { Get-Random }) -join ""
    return $password
}

function Get-TargetOUFromName {
    <#
    .SYNOPSIS
        Retourne le DN complet d'une OU à partir du nom fourni dans le CSV
        et vérifie son existence dans AD.
    #>
    param(
        [string]$OuName
    )

    if (-not $OuName) {
        Write-Log "OU vide dans le CSV, compte ignoré." "WARN"
        return $null
    }

    if (-not $OuMap.ContainsKey($OuName)) {
        Write-Log "OU '$OuName' non mappée, compte ignoré." "WARN"
        return $null
    }

    $ouPath = $OuMap[$OuName]

    try {
        $ou = Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ouPath'" -ErrorAction Stop
        return $ouPath
    }
    catch {
        Write-Log "OU '$ouPath' introuvable dans AD : $($_.Exception.Message)" "ERROR"
        return $null
    }
}

function New-CompanyAdUserFromCsvRow {
    <#
    .SYNOPSIS
        Crée un utilisateur AD à partir d'une ligne du CSV
        avec gestion des erreurs et logs.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$UserRow
    )

    $samAccountName = $UserRow.SamAccountName
    $givenName      = $UserRow.GivenName
    $surname        = $UserRow.Surname
    $ouName         = $UserRow.OU
    $groupName      = $UserRow.Group
    $csvPassword    = $UserRow.Password

    if (-not $samAccountName -or -not $givenName -or -not $surname) {
        Write-Log "Données incomplètes pour une ligne (SamAccountName/GivenName/Surname), compte ignoré." "WARN"
        return $false
    }

    # Vérification de l'existence de l'utilisateur
    try {
        $existingUser = Get-ADUser -Filter "SamAccountName -eq '$samAccountName'" -ErrorAction Stop
    }
    catch {
        # Si la recherche renvoie une erreur autre que "not found"
        Write-Log "Erreur lors de la recherche de l'utilisateur '$samAccountName' : $($_.Exception.Message)" "ERROR"
        return $false
    }

    if ($existingUser) {
        Write-Log "Utilisateur '$samAccountName' existe déjà, ignoré. DN : $($existingUser.DistinguishedName)" "WARN"
        return $false
    }

    # Détermination de l'OU cible
    $ouPath = Get-TargetOUFromName -OuName $ouName
    if (-not $ouPath) {
        return $false   # log déjà géré par Get-TargetOUFromName
    }

    # Mot de passe : CSV ou génération
    if ([string]::IsNullOrWhiteSpace($csvPassword)) {
        $plainPassword = New-RandomPassword -Length 12
        Write-Log "Mot de passe généré automatiquement pour '$samAccountName'." "INFO"
    }
    else {
        $plainPassword = $csvPassword
    }

    $securePassword = ConvertTo-SecureString $plainPassword -AsPlainText -Force

    if ($DryRun) {
        Write-Log "[DRY-RUN] Création simulée de l'utilisateur '$samAccountName' dans l'OU '$ouPath'." "INFO"
        if ($groupName) {
            Write-Log "[DRY-RUN] Ajout simulé de l'utilisateur '$samAccountName' au groupe '$groupName'." "INFO"
        }
        return $true
    }

    Write-Log "Création de l'utilisateur '$samAccountName' dans l'OU '$ouPath'..." "INFO"

    try {
        New-ADUser `
            -Name "$givenName $surname" `
            -GivenName $givenName `
            -Surname $surname `
            -SamAccountName $samAccountName `
            -UserPrincipalName "$samAccountName@$DomainName" `
            -Path $ouPath `
            -AccountPassword $securePassword `
            -Enabled $true `
            -ChangePasswordAtLogon $true `
            -ErrorAction Stop

        Write-Log "Utilisateur '$samAccountName' créé avec succès." "INFO"
    }
    catch {
        Write-Log "Erreur lors de la création de l'utilisateur '$samAccountName' : $($_.Exception.Message)" "ERROR"
        return $false
    }

    # Ajout éventuel au groupe
    if ($groupName) {
        try {
            Add-ADGroupMember -Identity $groupName -Members $samAccountName -ErrorAction Stop
            Write-Log "Utilisateur '$samAccountName' ajouté au groupe '$groupName'." "INFO"
        }
        catch {
            Write-Log "Échec de l'ajout de '$samAccountName' au groupe '$groupName' : $($_.Exception.Message)" "WARN"
        }
    }

    return $true
}

# ==========================
#   PROGRAMME PRINCIPAL
# ==========================

Write-Host "=== Création d'utilisateurs AD depuis un fichier CSV ===" -ForegroundColor Cyan

if ($DryRun) {
    Write-Host "MODE SIMULATION (Dry-Run) : aucune modification réelle ne sera effectuée." -ForegroundColor Yellow
    Write-Log "Exécution en mode DRY-RUN (simulation, aucune création réelle)." "INFO"
}

# Création du dossier de logs si besoin
if (-not (Test-Path $LogFolder)) {
    try {
        New-Item -Path $LogFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    catch {
        Write-Host "Impossible de créer le dossier de logs '$LogFolder' : $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}

Write-Log "Démarrage du script. Fichier CSV : $CsvPath" "INFO"

# Vérification de l'existence du CSV
if (-not (Test-Path $CsvPath)) {
    Write-Log "Fichier CSV introuvable : $CsvPath" "ERROR"
    exit 1
}

# Chargement du CSV avec gestion d'erreur
try {
    $csvUsers = Import-Csv -Path $CsvPath -Delimiter $Delimiter -ErrorAction Stop
}
catch {
    Write-Log "Erreur lors du chargement du CSV '$CsvPath' : $($_.Exception.Message)" "ERROR"
    exit 1
}

if (-not $csvUsers -or $csvUsers.Count -eq 0) {
    Write-Log "Le fichier CSV ne contient aucune ligne exploitable." "WARN"
    exit 0
}

Write-Host "`nPremier enregistrement du CSV pour vérification :" -ForegroundColor Yellow
$csvUsers[0] | Format-List

# Compteurs
$createdCount = 0
$skippedCount = 0

Write-Host "`n=== Début de la création des comptes ===`n" -ForegroundColor Cyan
Write-Log "Début de la boucle de création des comptes." "INFO"

foreach ($user in $csvUsers) {
    Write-Host "Traitement de '$($user.SamAccountName)'..." -ForegroundColor White
    $result = New-CompanyAdUserFromCsvRow -UserRow $user
    if ($result) {
        $createdCount++
    }
    else {
        $skippedCount++
    }
}

Write-Host "`n=== Résumé ===" -ForegroundColor Cyan
Write-Host "Comptes traités avec succès : $createdCount" -ForegroundColor Green
Write-Host "Comptes ignorés           : $skippedCount" -ForegroundColor Yellow

Write-Log "Fin du script. Comptes traités avec succès : $createdCount ; comptes ignorés : $skippedCount." "INFO"
Write-Log "Fichier log : $LogFile" "INFO"
