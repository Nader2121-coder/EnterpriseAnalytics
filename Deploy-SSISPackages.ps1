## Deploy-SSISPackages.ps1
# Deploy each .dtsx package in the EnterpriseAnalytics.SSIS project directly to the SSIS catalog (SSISDB).
# Requires dtutil.exe (installed with SQL Server tools). Adjust $serverInstance if needed.

param(
    [string]$ServerInstance = ".\\SQLEXPRESS",   # Target SQL Server instance
    [string]$CatalogName   = "SSISDB",         # SSIS catalog database
    [string]$FolderName    = "EnterpriseAnalytics" # Folder inside the catalog where packages will be placed
)

# Ensure dtutil is available
$dtutil = "dtutil.exe"
if (-not (Get-Command $dtutil -ErrorAction SilentlyContinue)) {
    Throw "dtutil.exe not found in PATH. Install SQL Server Client Tools."
}

# Create folder in SSIS catalog if it does not exist
Write-Host "Creating folder $FolderName in catalog $CatalogName on $ServerInstance..."
& $dtutil /SQL "/$CatalogName/$FolderName" /CREATE /SERVER $ServerInstance

# Deploy each .dtsx file
Get-ChildItem -Path "EnterpriseAnalytics.SSIS\Packages" -Filter "*.dtsx" | ForEach-Object {
    $pkgName = $_.BaseName
    $targetPath = "/$CatalogName/$FolderName/$pkgName"
    Write-Host "Deploying $($_.Name) to $targetPath"
    & $dtutil /FILE $_.FullName /SQL $targetPath /SERVER $ServerInstance /COPY SQL
    if (-not $?) { Throw "Failed to deploy $($_.Name)" }
}

Write-Host "All packages deployed successfully."
