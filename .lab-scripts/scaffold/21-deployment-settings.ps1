#
# ╔════════════════════════════════════════════════════════════════════════════════════════╗
# ║                 21: Deployment Settings — Connections and Variables                    ║
# ╚════════════════════════════════════════════════════════════════════════════════════════╝
#
# Teaches the package to assign connections and environment variable values while it deploys:
#   - an environment variable for the one value in a flow that differs per environment, the
#     person the Teams message goes to;
#   - code in Packages.Main that reads PkgAssets/DeploymentSettings/<environment>/ and hands the
#     values to Package Deployer;
#   - the settings files themselves, one per environment and solution.
#
# Expects: $PublisherPrefix, $EnrichFlowName from parent scope.
# Expects: the enrichproducts flow with its Teams message (20d-enrich-notify.ps1, via CP17).
# Gives:   Update-DeploymentSettings, which writes the settings files.
# ──────────────────────────────────────────────────────────────────────────────────────────

Write-Host "`n── Deployment settings ──" -ForegroundColor Cyan

$RecipientVariable    = "${PublisherPrefix}_teamsrecipient"
$settingsRoot         = "src/Packages.Main/PkgAssets/DeploymentSettings"
$recipientDescription = "Who the Flow bot tells about products filled in from Open Food Facts."

if (-not (Get-LabValue 'deploymentSettingsScaffolded')) {
    # ── The environment variable ──────────────────────────────────────────────────────────
    $flowJson = Get-ChildItem -Path "src/Solutions.Logic/Workflows" -Filter "${PublisherPrefix}_${EnrichFlowName}-*.json" |
                Select-Object -First 1
    $flow = if ($flowJson) { Get-Content -Raw $flowJson.FullName | ConvertFrom-Json }
    $message = $flow.properties.definition.actions.Has_barcode.actions.Post_in_Teams
    if (-not $message) { throw "The ${PublisherPrefix}_$EnrichFlowName flow has no Teams message - run CP17 first." }

    if (-not (Test-Path "src/Solutions.Logic/environmentvariabledefinitions/$RecipientVariable")) {
        # No default value: an environment without a value of its own should fail, not message the wrong person.
        txc workspace component create pp-environment-variable-definition `
            --output "src/Solutions.Logic" `
            --param "PublisherPrefix=$PublisherPrefix" `
            --param "LogicalName=teamsrecipient" `
            --param "DisplayName=Teams Recipient" `
            --param "Description=$recipientDescription" `
            --param "Type=String"
        if ($LASTEXITCODE -ne 0) { throw "Environment variable scaffold failed - re-run this step." }
    }
    # Lets the build accept an environment variable in the solution. The file says why.
    Expand-LabTemplate -Path "21-deployment-settings/Directory.Build.targets" -Destination "src/Solutions.Logic/Directory.Build.targets"
    Write-Host "  ✓ $RecipientVariable environment variable" -ForegroundColor Green

    # A flow reads an environment variable through a parameter that names it.
    $parameterName = "Teams Recipient ($RecipientVariable)"
    $recipient = $message.inputs.parameters.'body/recipient'
    if ($recipient -notlike "@parameters(*") {
        $partPath = Join-Path ([System.IO.Path]::GetTempPath()) "lab-recipient-parameter.json"
        Expand-LabTemplate -Path "21-deployment-settings/recipient-parameter.json" -Destination $partPath -Tokens @{
            SCHEMA_NAME = $RecipientVariable
            DESCRIPTION = $recipientDescription
        }
        $flow.properties.definition.parameters | Add-Member -NotePropertyName $parameterName `
            -NotePropertyValue (Get-Content -Raw $partPath | ConvertFrom-Json) -Force
        Remove-Item $partPath
        $message.inputs.parameters.'body/recipient' = "@parameters('$parameterName')"
        $flow | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $flowJson.FullName -Encoding UTF8
        Set-LabValue 'teamsRecipient' $recipient
    }
    Write-Host "  ✓ Post_in_Teams reads its recipient from $RecipientVariable" -ForegroundColor Green

    # ── The package code ──────────────────────────────────────────────────────────────────
    Expand-LabTemplate -Path "21-deployment-settings/DeploymentSettings.cs" -Destination "src/Packages.Main/DeploymentSettings.cs"

    $extensionPath = "src/Packages.Main/PackageImportExtension.cs"
    $extension = (Get-Content -Raw $extensionPath).Replace("`r`n", "`n")
    if (-not $extension.Contains("_deploymentSettings")) {
        # Two of the empty methods the pp-package template left get a body; the class gets a field.
        $templates = "$PSScriptRoot/../templates/21-deployment-settings"
        $replacements = [ordered]@{
            "        public override void InitializeCustomExtension()`n        {`n        }`n" =
                (Get-Content -Raw "$templates/InitializeCustomExtension.cs").Replace("`r`n", "`n")
            "        public override bool AfterPrimaryImport()`n        {`n            return true;`n        }`n" =
                (Get-Content -Raw "$templates/AfterPrimaryImport.cs").Replace("`r`n", "`n")
            "    public class PackageImportExtension : ImportExtension`n    {`n" =
                "    public class PackageImportExtension : ImportExtension`n    {`n        private DeploymentSettings _deploymentSettings;`n`n"
            "using System;`nusing System.ComponentModel.Composition;`n" =
                "using System;`nusing System.Collections.Generic;`nusing System.ComponentModel.Composition;`nusing System.IO;`nusing System.Linq;`nusing Microsoft.Xrm.Sdk;`nusing Microsoft.Xrm.Sdk.Query;`n"
        }
        foreach ($old in $replacements.Keys) {
            if (-not $extension.Contains($old)) {
                throw "$extensionPath is not the template's any more - add the code in .lab-scripts/templates/21-deployment-settings by hand."
            }
            $extension = $extension.Replace($old, $replacements[$old])
        }
        Set-Content -LiteralPath $extensionPath -Value $extension -Encoding UTF8 -NoNewline
    }

    $csprojPath = "src/Packages.Main/Packages.Main.csproj"
    $csproj = Get-Content -Raw $csprojPath
    if (-not $csproj.Contains('"System.IO.Compression"')) {
        $reference = '<Reference Include="System.ComponentModel.Composition" />'
        if (-not $csproj.Contains($reference)) { throw "$csprojPath has no reference to System.ComponentModel.Composition to add System.IO.Compression after." }
        Set-Content -LiteralPath $csprojPath -Encoding UTF8 -NoNewline `
            -Value $csproj.Replace($reference, "$reference`n    <Reference Include=`"System.IO.Compression`" />")
    }
    Write-Host "  ✓ Packages.Main assigns deployment settings" -ForegroundColor Green

    Set-LabValue 'deploymentSettingsScaffolded' $true
} else {
    Write-Host "  ✓ Deployment settings (exists)" -ForegroundColor Green
}

# Writes DeploymentSettings/<environment>/<solution>.json for Solutions.Logic, the one solution with
# connection references and environment variables. 'pac solution create-settings' lists what the built
# solution needs; values come from the parameters, else from the file as it was.
#   -Connections  connection reference logical name -> @{ ConnectionId; ConnectorId }
#   -Variables    environment variable schema name  -> value
function Update-DeploymentSettings {
    param(
        [Parameter(Mandatory)][string]$Environment,
        [hashtable]$Connections = @{},
        [hashtable]$Variables = @{}
    )
    $solutionZip = "src/Solutions.Logic/bin/Debug/net472/Solutions.Logic.zip"
    $skeletonPath = Join-Path ([System.IO.Path]::GetTempPath()) "lab-deployment-settings.json"
    pac solution create-settings --solution-zip $solutionZip --settings-file $skeletonPath | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "pac solution create-settings failed for $solutionZip" }
    $skeleton = Get-Content -Raw $skeletonPath | ConvertFrom-Json
    Remove-Item $skeletonPath

    $solution = ([xml](Get-Content -Raw "src/Solutions.Logic/Other/Solution.xml")).ImportExportXml.SolutionManifest.UniqueName
    $path = "$settingsRoot/$Environment/$solution.json"
    $current = if (Test-Path $path) { Get-Content -Raw $path | ConvertFrom-Json }

    $content = [ordered]@{
        EnvironmentVariables = @($skeleton.EnvironmentVariables | ForEach-Object {
            $name = $_.SchemaName
            $before = $current.EnvironmentVariables | Where-Object SchemaName -eq $name
            [ordered]@{ SchemaName = $name; Value = "$($Variables[$name] ?? $before.Value)" }
        })
        ConnectionReferences = @($skeleton.ConnectionReferences | ForEach-Object {
            $name = $_.LogicalName
            $before = $current.ConnectionReferences | Where-Object LogicalName -eq $name
            # Source names a custom connector by its logical name; its id is only known in the environment.
            $builtIn = if ($_.ConnectorId -like "*/apis/shared_*") { $_.ConnectorId }
            [ordered]@{
                LogicalName  = $name
                ConnectionId = "$($Connections[$name].ConnectionId ?? $before.ConnectionId)"
                ConnectorId  = "$($Connections[$name].ConnectorId ?? $before.ConnectorId ?? $builtIn)"
            }
        })
    }
    New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
    $content | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
    Write-Host "  ✓ $path" -ForegroundColor Green
}
