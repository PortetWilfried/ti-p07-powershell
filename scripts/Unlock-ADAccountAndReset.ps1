<#
.SYNOPSIS
    Script d'automatisation pour le déverrouillage et la réinitialisation de mot de passe AD.

.DESCRIPTION
    Ce script permet aux administrateurs de :
    1. Déverrouiller un compte utilisateur Active Directory.
    2. Réinitialiser son mot de passe de manière sécurisée.
    3. Journaliser l'action (Succès ou Échec) dans un fichier centralisé.

.PARAMETER TargetUser
    L'identifiant (SamAccountName) de l'utilisateur cible. (Demandé interactivement si non fourni).

.NOTES
    Auteur     : Wilfried
    Date       : 01/12/2025
    Version    : 1.0
    Requis     : Module ActiveDirectory, Droits Admin/Account Operator
#>

# --- VARIABLES DE CONFIGURATION ---
# Chemin du fichier de log centralisé
$LogPath = "C:\Logs\GestionComptes.log"

# --- INITIALISATION ---
# Vérification et création du dossier de logs si nécessaire
if (-not (Test-Path "C:\Logs")) {
    New-Item -Path "C:\Logs" -ItemType Directory | Out-Null
}

Clear-Host
Write-Host "=== OUTIL DE GESTION UTILISATEUR AD ===" -ForegroundColor Cyan
Write-Host "---------------------------------------" -ForegroundColor Cyan

# Demande de l'identifiant utilisateur
$TargetUser = Read-Host "Entrez l'identifiant (SamAccountName) du compte"

# --- ÉTAPE 1 : DÉVERROUILLAGE DU COMPTE ---
try {
    Write-Host "`n[1/2] Tentative de déverrouillage..." -ForegroundColor Yellow

    # Déverrouillage via l'AD
    Unlock-ADAccount -Identity $TargetUser -ErrorAction Stop

    # Log et Affichage Succès
    Write-Host " -> Compte déverrouillé avec succès." -ForegroundColor Green
    $LogMessage = "$(Get-Date) - INFO - Utilisateur: $TargetUser - Action: Unlock - Résultat: SUCCÈS"
    Add-Content -Path $LogPath -Value $LogMessage
}
catch {
    # Gestion d'erreur (Compte introuvable, droits insuffisants...)
    $ErrorDetail = $PSItem.Exception.Message
    Write-Host " -> ERREUR CRITIQUE : $ErrorDetail" -ForegroundColor Red

    # Log de l'erreur
    $LogMessage = "$(Get-Date) - ERROR - Utilisateur: $TargetUser - Action: Unlock - Résultat: ECHEC ($ErrorDetail)"
    Add-Content -Path $LogPath -Value $LogMessage

    # Arrêt du script car inutile de continuer
    break
}

# --- ÉTAPE 2 : RÉINITIALISATION DU MOT DE PASSE ---
try {
    Write-Host "`n[2/2] Réinitialisation du mot de passe..." -ForegroundColor Yellow

    # Saisie sécurisée (Le mot de passe n'apparait jamais en clair)
    $NewPasswordSecure = Read-Host "Entrez le nouveau mot de passe temporaire" -AsSecureString

    # Application du nouveau mot de passe (-Reset écrase l'ancien)
    Set-ADAccountPassword -Identity $TargetUser -NewPassword $NewPasswordSecure -Reset -ErrorAction Stop

    # Force le changement à la prochaine connexion (Bonne pratique de sécurité)
    Set-ADUser -Identity $TargetUser -ChangePasswordAtLogon $true -ErrorAction Stop

    # Log et Affichage Succès
    Write-Host " -> Mot de passe réinitialisé." -ForegroundColor Green
    Write-Host " -> L'utilisateur devra le changer à la prochaine connexion." -ForegroundColor Gray

    $LogMessage = "$(Get-Date) - INFO - Utilisateur: $TargetUser - Action: Reset Password - Résultat: SUCCÈS"
    Add-Content -Path $LogPath -Value $LogMessage
}
catch {
    # Gestion d'erreur (Complexité mot de passe non respectée...)
    $ErrorDetail = $PSItem.Exception.Message
    Write-Host " -> ERREUR : Impossible de changer le mot de passe." -ForegroundColor Red
    Write-Host " -> Vérifiez la complexité du mot de passe." -ForegroundColor DarkRed

    # Log de l'erreur
    $LogMessage = "$(Get-Date) - ERROR - Utilisateur: $TargetUser - Action: Reset Password - Résultat: ECHEC ($ErrorDetail)"
    Add-Content -Path $LogPath -Value $LogMessage
}

Write-Host "`nOpération terminée." -ForegroundColor Cyan