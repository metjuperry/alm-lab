#
# ╔════════════════════════════════════════════════════════════════════════════════════════╗
# ║                 21: Deployment Settings — Connections and Variables                    ║
# ╚════════════════════════════════════════════════════════════════════════════════════════╝
#
# Teaches the package to assign connections and environment variable values while it deploys, and
# leaves only connections in it that a pipeline can create by itself:
#   - the Teams message goes through a Teams webhook instead of a Teams connection, which only takes
#     a person's sign-in. The webhook's URL is an environment variable; without one there is no message;
#   - code in Packages.Main that reads PkgAssets/DeploymentSettings/<environment>/ and hands the
#     values to Package Deployer;
#   - the settings files themselves, one per environment and solution, and ensure-connections.ps1,
#     which creates the connections they name.
#
# Expects: $PublisherPrefix, $EnrichFlowName, $TeamsReference from parent scope.
# Expects: the enrichproducts flow with its Teams message (20d-enrich-notify.ps1, via CP17).
# Gives:   Update-DeploymentSettings, which writes the settings files.
# ──────────────────────────────────────────────────────────────────────────────────────────

Write-Host "`n── Deployment settings ──" -ForegroundColor Cyan

$WebhookVariable    = "${PublisherPrefix}_teamswebhookurl"
$settingsRoot       = "src/Packages.Main/PkgAssets/DeploymentSettings"
$webhookDescription = "Teams webhook that gets a message about each product filled in from Open Food Facts. No message is sent while it is 'none'."

if (-not (Get-LabValue 'deploymentSettingsScaffolded')) {
    # ── The environment variable ──────────────────────────────────────────────────────────
    $flowJson = Get-ChildItem -Path "src/Solutions.Logic/Workflows" -Filter "${PublisherPrefix}_${EnrichFlowName}-*.json" |
                Select-Object -First 1
    $flow = if ($flowJson) { Get-Content -Raw $flowJson.FullName | ConvertFrom-Json }
    $actions = $flow.properties.definition.actions.Has_barcode.actions
    if (-not $actions.Post_in_Teams -and -not $actions.Teams_webhook_is_set) { throw "The ${PublisherPrefix}_$EnrichFlowName flow has no Teams message - run CP17 first." }

    if (-not (Test-Path "src/Solutions.Logic/environmentvariabledefinitions/$WebhookVariable")) {
        # A flow whose environment variable has no value at all can't be turned on, so the default says
        # there is no webhook.
        txc workspace component create pp-environment-variable-definition `
            --output "src/Solutions.Logic" `
            --param "PublisherPrefix=$PublisherPrefix" `
            --param "LogicalName=teamswebhookurl" `
            --param "DisplayName=Teams Webhook URL" `
            --param "Description=$webhookDescription" `
            --param "Type=String" `
            --param "DefaultValue=none"
        if ($LASTEXITCODE -ne 0) { throw "Environment variable scaffold failed - re-run this step." }
    }
    # Lets the build accept an environment variable in the solution. The file says why.
    Expand-LabTemplate -Path "21-deployment-settings/Directory.Build.targets" -Destination "src/Solutions.Logic/Directory.Build.targets"
    Write-Host "  ✓ $WebhookVariable environment variable" -ForegroundColor Green

    # ── The Teams message ─────────────────────────────────────────────────────────────────
    if ($actions.Post_in_Teams) {
        # A flow reads an environment variable through a parameter that names it.
        $parameterName = "Teams Webhook URL ($WebhookVariable)"
        $partPath = Join-Path ([System.IO.Path]::GetTempPath()) "lab-webhook.json"
        Expand-LabTemplate -Path "21-deployment-settings/webhook-parameter.json" -Destination $partPath -Tokens @{
            SCHEMA_NAME = $WebhookVariable
            DESCRIPTION = $webhookDescription
        }
        $flow.properties.definition.parameters | Add-Member -NotePropertyName $parameterName `
            -NotePropertyValue (Get-Content -Raw $partPath | ConvertFrom-Json) -Force
        Expand-LabTemplate -Path "21-deployment-settings/webhook-message.json" -Destination $partPath -Tokens @{
            PARAMETER = $parameterName
            PREFIX    = $PublisherPrefix
        }
        $actions | Add-Member -NotePropertyName Teams_webhook_is_set `
            -NotePropertyValue (Get-Content -Raw $partPath | ConvertFrom-Json).Teams_webhook_is_set -Force
        Remove-Item $partPath
        $actions.PSObject.Properties.Remove('Post_in_Teams')
        $flow.properties.connectionReferences.PSObject.Properties.Remove('shared_teams')
        $flow | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $flowJson.FullName -Encoding UTF8
    }
    # The connection reference is nobody's any more: take its lines out of the solution.
    $customizationsPath = "src/Solutions.Logic/Other/Customizations.xml"
    $customizations = Get-Content -Raw $customizationsPath
    $pattern = "(?s)\s*<connectionreference connectionreferencelogicalname=`"$TeamsReference`">.*?</connectionreference>"
    Set-Content -LiteralPath $customizationsPath -Encoding utf8BOM -NoNewline -Value ([regex]::Replace($customizations, $pattern, ''))
    Write-Host "  ✓ The message goes to the webhook; $TeamsReference is gone" -ForegroundColor Green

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
    Expand-LabTemplate -Path "21-deployment-settings/ensure-connections.ps1" -Destination "src/Packages.Main/ensure-connections.ps1"
    Write-Host "  ✓ Packages.Main assigns deployment settings, ensure-connections.ps1 creates the connections" -ForegroundColor Green

    Set-LabValue 'deploymentSettingsScaffolded' $true
} else {
    Write-Host "  ✓ Deployment settings (exists)" -ForegroundColor Green
}

# Writes DeploymentSettings/<environment>/<solution>.json for Solutions.Logic, the one solution with
# connection references and environment variables. 'pac solution create-settings' lists what the built
# solution needs. Values already in the file stay. A connection without an id gets a new one, which
# ensure-connections.ps1 then creates the connection with.
#   -Variables  environment variable schema name -> value
function Update-DeploymentSettings {
    param(
        [Parameter(Mandatory)][string]$Environment,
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
            [ordered]@{ SchemaName = $name; Value = "$($before.Value ? $before.Value : $Variables[$name])" }
        })
        ConnectionReferences = @($skeleton.ConnectionReferences | ForEach-Object {
            $name = $_.LogicalName
            $before = $current.ConnectionReferences | Where-Object LogicalName -eq $name
            [ordered]@{
                LogicalName  = $name
                ConnectionId = "$($before.ConnectionId ? $before.ConnectionId : (New-Guid).ToString('N'))"
                # A custom connector goes by its name here; its id is looked up while deploying.
                ConnectorId  = $_.ConnectorId
            }
        })
    }
    New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
    $content | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
    Write-Host "  ✓ $path" -ForegroundColor Green
}
