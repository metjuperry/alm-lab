#!/usr/bin/env pwsh
#
# ╔════════════════════════════════════════════════════════════════════════════════════════╗
# ║             CP18: Assign connections and environment variables                         ║
# ╚════════════════════════════════════════════════════════════════════════════════════════╝
#
# CP16 and CP17 bound the flows' connection references by hand, in Dev only. Here the package
# brings the values along: one deployment settings file per environment, in
#
#   src/Packages.Main/PkgAssets/DeploymentSettings/<environment>/<solution unique name>.json
#
# and 'txc env pkg import --settings "DeploymentSettings=<environment>"' picks the folder. The
# files are the standard format 'pac solution create-settings' writes. Package Deployer assigns
# the values natively; the code in Packages.Main only hands it the right file.
#
#   1. The pipeline     - deploys the custom connector to Test before the package, because you
#                         can only create a connection to a connector that is there.
#   2. The settings     - an environment variable for the Teams recipient, the package code, and
#                         the files for Dev and Test. Then deploy to Dev and check the result.
#
# Connection ids are not secrets: using a connection takes permission on it. Never put a secret
# in these files. An environment variable can point to Azure Key Vault instead.
#
# Step 2 waits for a key press while you share the Test connections, so run this in your own
# terminal.
#
# Run:  .lab-scripts/CP18-assign-deployment-settings.ps1
# ──────────────────────────────────────────────────────────────────────────────────────────

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/lib/Lab.Common.ps1"
$PublisherPrefix = Get-LabValue 'publisherPrefix' $LabDefaultPublisherPrefix

$devUrl = Get-LabValue 'devEnvUrl'
$devProfile = Get-LabValue 'devProfile'
$testUrl = Get-LabValue 'testEnvUrl'
$testProfile = Get-LabValue 'testProfile'
if (-not $devUrl -or -not $devProfile -or -not $testUrl -or -not $testProfile) { Write-Err "Dev/Test environments not found in lab state. Run CP04 first."; exit 1 }

$EnrichFlowName     = "enrichproducts"
$ConnectorDisplay   = "Open Food Facts"
$DataverseReference = "${PublisherPrefix}_sharedcommondataserviceforapps"
$ConnectorReference = "${PublisherPrefix}_openfoodfacts"
$TeamsReference     = "${PublisherPrefix}_sharedteams"

# Runs a pa command and returns its JSON answer. pa prints status lines around the JSON even with
# --json: keep what sits between the first bracket and the last.
function Invoke-PaJson {
    $raw = pa @args --json | Out-String
    if ($LASTEXITCODE -ne 0) { throw "pa $($args[0..1] -join ' ') failed: $raw" }
    $start = $raw.IndexOfAny([char[]]'{['); $end = $raw.LastIndexOfAny([char[]]'}]')
    if ($start -lt 0 -or $end -lt $start) { throw "pa $($args[0..1] -join ' ') returned no JSON: $raw" }
    return $raw.Substring($start, $end - $start + 1) | ConvertFrom-Json
}

# The Power Platform environment id, stored by CP04 or looked up by the environment's URL.
function Get-EnvironmentId {
    param([string]$StateKey, [string]$Url, [string]$ProfileName)
    $id = Get-LabValue $StateKey
    if (-not $id) {
        $id = @(txc env list --profile $ProfileName --format json | ConvertFrom-Json |
            Where-Object { "$($_.environmentUrl)".TrimEnd('/') -eq $Url.TrimEnd('/') })[0].environmentId
        if (-not $id) { throw "Could not find the environment id of $Url - run CP04 again." }
        Set-LabValue $StateKey $id
    }
    return $id
}

# The connector's id in an environment, like shared_lab-5fopen-20food-20facts-5f7e99... The end of it
# differs per environment. Nothing when the connector isn't there.
function Find-ConnectorName {
    param([string]$EnvironmentId)
    $prefix = "shared_${PublisherPrefix}-5f"
    @(Invoke-PaJson connector list --search $ConnectorDisplay --environment-id $EnvironmentId) |
        ForEach-Object { $_.name } | Where-Object { "$_".StartsWith($prefix) } | Select-Object -First 1
}

Push-Location $LabRoot
try {

# ── Step 1: the connector reaches Test through the pipeline ───────────────────────────────
Write-Step "CP18: Deployment settings (step 1: the pipeline)"

$wf = Join-Path $LabRoot ".github/workflows"
Copy-Item "$PSScriptRoot/workflows/build.yml" $wf -Force
Expand-LabTemplate -Path "../workflows/deploy.yml" -Destination "$wf/deploy.yml" -Tokens @{
    AZURE_CLIENT_ID    = Get-LabValue 'appId'
    AZURE_TENANT_ID    = Get-LabValue 'tenantId'
    DATAVERSE_TEST_URL = $testUrl
}
Set-LabValue 'connectorPipelineScaffolded' $true
Write-Ok "build.yml + deploy.yml deploy the custom connector, then the package with its settings"

# Already on main? Then don't save again: a re-run would put a half-finished step 2 in this PR.
$base = "main"
if (-not $env:LAB_LOCAL_MODE) { git fetch origin main --quiet 2>&1 | Out-Null; $base = "origin/main" }
git diff --quiet $base -- .github/workflows/build.yml .github/workflows/deploy.yml
if ($LASTEXITCODE -eq 0) {
    Write-Ok "The pipeline is already on main"
} else {
    Save-Checkpoint -Id "cp18" -Message "Deploy the custom connector to Test before the package" -Body @'
The Open Food Facts connector was only ever deployed to Dev, but the enrichproducts flow in the package needs it. The pipeline now builds Solutions.Connectors along with the package and imports it into Test first. It also passes the DeploymentSettings setting, which the package starts to use in the next update of this checkpoint, and keeps the Package Deployer log when a deployment fails.

## Changes
- build.yml: add Solutions.Connectors.zip to the build artifact
- deploy.yml: import the connector before the package, pass --settings "DeploymentSettings=test", keep the log of a failed deployment
## Testing
- the deploy workflow's "Import custom connectors" step passes and the connector shows up in Test
'@
}

# ── Step 2: the settings travel in the package ────────────────────────────────────────────
Write-Step "CP18: Deployment settings (step 2: settings in the package)"

. "$PSScriptRoot/scaffold/21-deployment-settings.ps1"
dotnet build --nologo --verbosity quiet
if ($LASTEXITCODE -ne 0) { Write-Err "dotnet build failed"; exit 1 }

$variables = @{}
if (Get-LabValue 'teamsRecipient') { $variables[$RecipientVariable] = Get-LabValue 'teamsRecipient' }

if ($env:LAB_LOCAL_MODE) {
    Write-Info "LAB_LOCAL_MODE: skipped, would create Dataverse, Open Food Facts and Teams connections in"
    Write-Info "  Dev and Test with 'pa connection create', wait for you to share the Test ones with the"
    Write-Info "  deployment app, and deploy the package to Dev with --settings `"DeploymentSettings=dev`"."
    foreach ($name in "dev", "test") { Update-DeploymentSettings -Environment $name -Variables $variables }
} else {
    $environments = @(
        @{ Name = "dev";  Id = Get-EnvironmentId 'devEnvId' $devUrl $devProfile }
        @{ Name = "test"; Id = Get-EnvironmentId 'testEnvId' $testUrl $testProfile }
    )
    foreach ($environment in $environments) {
        Write-Info "Connections in $($environment.Name):"
        # Test gets the connector from the pipeline run that step 1's merge started.
        $deadline = (Get-Date).AddMinutes(20)
        while (-not ($connectorName = Find-ConnectorName $environment.Id)) {
            if ($environment.Name -eq "dev") { Write-Err "The $ConnectorDisplay connector is not in Dev. Run CP11 first."; exit 1 }
            if ((Get-Date) -gt $deadline) {
                Write-Err "The $ConnectorDisplay connector has not reached Test. Check the deploy workflow: https://github.com/$(Get-LabValue 'repo')/actions/workflows/deploy.yml"
                exit 1
            }
            Write-Info "  Waiting for the pipeline to deploy the $ConnectorDisplay connector (up to 20 minutes)..."
            Start-Sleep 30
        }

        $connections = @{}
        foreach ($c in @(
            @{ Reference = $DataverseReference; Connector = "shared_commondataserviceforapps"; Name = "Microsoft Dataverse" }
            @{ Reference = $ConnectorReference; Connector = $connectorName;                    Name = $ConnectorDisplay }
            @{ Reference = $TeamsReference;     Connector = "shared_teams";                    Name = "Microsoft Teams" })) {
            # Your settings file already names one on a re-run: keep it.
            $file = Get-ChildItem "$settingsRoot/$($environment.Name)" -Filter *.json -ErrorAction SilentlyContinue | Select-Object -First 1
            $connectionId = if ($file) {
                ((Get-Content -Raw $file.FullName | ConvertFrom-Json).ConnectionReferences | Where-Object LogicalName -eq $c.Reference).ConnectionId
            }
            if (-not $connectionId) {
                # A connector that needs a sign-in opens it in your browser.
                $connectionId = (Invoke-PaJson connection create --connector $c.Connector `
                    --display-name "$($c.Name) (package)" --environment-id $environment.Id).connectionId
                if (-not $connectionId) { Write-Err "pa gave no id for the $($c.Name) connection in $($environment.Name)"; exit 1 }
            }
            $connections[$c.Reference] = @{ ConnectionId = $connectionId; ConnectorId = "/providers/Microsoft.PowerApps/apis/$($c.Connector)" }
            # Written after each one, so an interrupted run doesn't create them again.
            Update-DeploymentSettings -Environment $environment.Name -Connections $connections -Variables $variables
        }
    }

    # The pipeline signs in as the deployment app, which may only turn on a flow whose connections
    # it can use. Dev needs no sharing: you deploy there yourself.
    if ($env:LAB_AUTO -ne '1') {
        Write-Info "Share the three Test connections with the app that deploys to Test:"
        Write-Info "  1. Open https://make.powerapps.com/environments/$($environments[1].Id)/connections"
        Write-Info "  2. For each connection ending in '(package)': ... > Share, add wm-deploy-$(Get-LabValue 'randomIdentifier'), pick Can use, Save."
        Read-Host "`n  Share all three, then press Enter"
    }

    Write-Info "Building the package and deploying it to Dev ($devUrl) with its dev settings..."
    dotnet publish "src/Packages.Main/Packages.Main.csproj" -c Debug --nologo --verbosity quiet
    if ($LASTEXITCODE -ne 0) { Write-Err "dotnet publish failed"; exit 1 }
    txc env pkg import "src/Packages.Main/bin/Debug/Packages.Main.pdpkg.zip" --settings "DeploymentSettings=dev" --profile $devProfile
    if ($LASTEXITCODE -ne 0) { Write-Err "Package import to Dev failed"; exit 1 }

    # Compare what Dev holds now with what the file says.
    $settings = Get-Content -Raw (Get-ChildItem "$settingsRoot/dev" -Filter *.json | Select-Object -First 1).FullName | ConvertFrom-Json
    foreach ($expected in $settings.ConnectionReferences) {
        $row = @(txc env data query odata connectionreferences --filter "connectionreferencelogicalname eq '$($expected.LogicalName)'" `
            --select connectionid --profile $devProfile --format json | Out-String | ConvertFrom-Json)[0]
        if ($row.connectionid -ne $expected.ConnectionId) { Write-Err "$($expected.LogicalName) is bound to '$($row.connectionid)', not $($expected.ConnectionId)"; exit 1 }
        Write-Ok "$($expected.LogicalName) is bound to $($row.connectionid)"
    }
    foreach ($expected in $settings.EnvironmentVariables) {
        $row = @(txc env data query odata environmentvariablevalues --filter "EnvironmentVariableDefinitionId/schemaname eq '$($expected.SchemaName)'" `
            --select value --profile $devProfile --format json | Out-String | ConvertFrom-Json)[0]
        if ($row.value -ne $expected.Value) { Write-Err "$($expected.SchemaName) is '$($row.value)', not '$($expected.Value)'"; exit 1 }
        Write-Ok "$($expected.SchemaName) = $($row.value)"
    }
    foreach ($flowXml in Get-ChildItem "src/Solutions.Logic/Workflows" -Filter "*.json.data.xml") {
        $workflow = ([xml](Get-Content -Raw $flowXml.FullName)).Workflow
        $row = @(txc env data query odata workflows --filter "workflowid eq $($workflow.WorkflowId.Trim('{}'))" `
            --select statecode --profile $devProfile --format json | Out-String | ConvertFrom-Json)[0]
        if ($row.statecode -ne 1) { Write-Err "The $($workflow.Name) flow is not on. Open it at https://make.powerautomate.com to see why."; exit 1 }
        Write-Ok "$($workflow.Name) is on"
    }
}

Save-Checkpoint -Id "cp18" -Message "Assign connections and environment variables from the package" -Body @'
The package now carries each environment's connections and environment variable values and assigns them while it deploys, so nobody binds connection references by hand. The files are standard deployment settings files; the runtime setting DeploymentSettings picks the environment.

## Changes
- add the lab_teamsrecipient environment variable; the enrichproducts flow reads its Teams recipient from it
- Packages.Main: read PkgAssets/DeploymentSettings/<environment>/<solution>.json, stop before importing anything when a value is missing, and point the flows at the environment's custom connector
- Packages.Main: import a solution that has settings even when its version is unchanged, so a settings-only change lands
- Packages.Main: turn on the flows that ship turned on, because an import leaves an existing flow off
- add the settings files for Dev and Test
## Testing
- dotnet build --nologo --verbosity quiet passes from the repository root
- Dev: the package import binds the three connection references, sets the variable, and both flows are on
'@

if (-not $env:LAB_LOCAL_MODE) {
    Write-Info "The pipeline now deploys to Test with the test settings: https://github.com/$(Get-LabValue 'repo')/actions/workflows/deploy.yml"
}

} finally { Pop-Location }
