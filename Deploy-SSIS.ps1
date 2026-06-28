## Deploy-SSIS.ps1
# This script restores NuGet packages, builds the SSIS project, and deploys the resulting .ispac to the SSIS catalog.
# Adjust the `$serverInstance` and `$catalogName` variables as needed for your environment.

param(
    [string]$Configuration = "Debug",
    [string]$ServerInstance = ".\\SQLEXPRESS",
    [string]$CatalogName   = "SSISDB"
)

# 1. Restore NuGet packages for the entire solution
Write-Host "Restoring NuGet packages..."
& dotnet restore "EnterpriseAnalytics.sln";
if (-not $?) { Throw "dotnet restore failed" }

# 2. Build the SSIS project
$ssisProjectPath = "EnterpriseAnalytics.SSIS\EnterpriseAnalytics.SSIS.dtproj"
Write-Host "Building SSIS project..."
# Use Visual Studio's devenv to build the SSIS project, which provides the proper targets
& "C:\Program Files\Microsoft Visual Studio\2022\Professional\Common7\IDE\devenv.com" "EnterpriseAnalytics.sln" /Rebuild $Configuration;
if (-not $?) { Throw "SSIS project build failed" }

# 3. Locate the generated .ispac file
$ispacPath = Get-ChildItem -Path "EnterpriseAnalytics.SSIS\bin" -Recurse -Filter "*.ispac" | Select-Object -First 1
if (-not $ispacPath) {
    Throw "ISPAC file not found. Ensure the project built successfully."
}
Write-Host "Found ISPAC: $($ispacPath.FullName)"

# 4. Deploy the ISPAC to the SSIS catalog using SQLPackage
# Adjust the path to sqlpackage.exe if it is not on your PATH.
$sqlPackage = "sqlpackage.exe"
Write-Host "Deploying ISPAC to $ServerInstance/$CatalogName..."
& $sqlPackage /Action:Import /SourceFile:"$($ispacPath.FullName)" /TargetServerName:$ServerInstance /TargetDatabaseName:$CatalogName;
if (-not $?) { Throw "SQLPackage deployment failed" }

Write-Host "SSIS deployment completed successfully."
