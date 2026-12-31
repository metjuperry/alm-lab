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
# Nobody has to open Test for it. The files fix the id of every connection, and the package
# creates the missing ones under those ids before it imports anything, so a second deployment
# finds them again. That works for connections that need no person to sign in:
#
#   Open Food Facts   has no sign-in.
#   Dataverse         signs in as the deployment app, with a client secret. CP05 avoided secrets,
#                     but this connection has no other unattended way in. It is kept as the GitHub
#                     secret DATAVERSE_CLIENT_SECRET.
#   Teams             only takes a person's sign-in, so the Teams connection goes. The flow posts
#                     to a Teams webhook instead: you create that once, by hand, and every
#                     environment can use it. Its URL is the GitHub secret TEAMS_WEBHOOK_URL.
#                     Without it everything works, except that there is no message.
#
# Connection ids are not secrets: using a connection takes permission on it. Never put a secret
# in the settings files. A value like ${TEAMS_WEBHOOK_URL} is filled in while deploying.
#
# Run:  .lab-scripts/CP18-assign-deployment-settings.ps1
#       With a webhook, also in Dev:  $env:TEAMS_WEBHOOK_URL = "https://..." first
# ──────────────────────────────────────────────────────────────────────────────────────────

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/lib/Lab.Common.ps1"
$PublisherPrefix = Get-LabValue 'publisherPrefix' $LabDefaultPublisherPrefix

$devUrl = Get-LabValue 'devEnvUrl'
$devProfile = Get-LabValue 'devProfile'
$testUrl = Get-LabValue 'testEnvUrl'
if (-not $devUrl -or -not $devProfile -or -not $testUrl) { Write-Err "Dev/Test environments not found in lab state. Run CP04 first."; exit 1 }

$EnrichFlowName = "enrichproducts"
$TeamsReference = "${PublisherPrefix}_sharedteams"

Push-Location $LabRoot
try {

Write-Step "CP18: Deployment settings"

# ── The pipeline ──────────────────────────────────────────────────────────────────────────
$wf = Join-Path $LabRoot ".github/workflows"
Copy-Item "$PSScriptRoot/workflows/build.yml" $wf -Force
Expand-LabTemplate -Path "../workflows/deploy.yml" -Destination "$wf/deploy.yml" -Tokens @{
    AZURE_CLIENT_ID    = Get-LabValue 'appId'
    AZURE_TENANT_ID    = Get-LabValue 'tenantId'
    DATAVERSE_TEST_URL = $testUrl
}
Write-Ok "build.yml + deploy.yml: the custom connector, then the package with its settings"

# ── The package and its settings ──────────────────────────────────────────────────────────
. "$PSScriptRoot/scaffold/21-deployment-settings.ps1"
dotnet build --nologo --verbosity quiet
if ($LASTEXITCODE -ne 0) { Write-Err "dotnet build failed"; exit 1 }

foreach ($name in "dev", "test") {
    Update-DeploymentSettings -Environment $name -Variables @{ $WebhookVariable = '${TEAMS_WEBHOOK_URL}' }
}

if ($env:LAB_LOCAL_MODE) {
    Write-Info "LAB_LOCAL_MODE: skipped, would give the deployment app a client secret and save it on GitHub,"
    Write-Info "  add the app to Dev and deploy the package to Dev with --settings `"DeploymentSettings=dev`","
    Write-Info "  which creates the connections."
} else {
    $repo = Get-LabValue 'repo'
    $appId = Get-LabValue 'appId'

    Write-Info "Building the package..."
    dotnet publish "src/Packages.Main/Packages.Main.csproj" -c Debug --nologo --verbosity quiet
    if ($LASTEXITCODE -ne 0) { Write-Err "dotnet publish failed"; exit 1 }
    $settings = Get-Content -Raw (Get-ChildItem "$settingsRoot/dev" -Filter *.json | Select-Object -First 1).FullName | ConvertFrom-Json

    # ── The Dataverse connection's sign-in ────────────────────────────────────────────────
    # GitHub never gives a secret back, so one that Dev still needs has to be a new one.
    $dataverseId = ($settings.ConnectionReferences | Where-Object ConnectorId -like "*/shared_commondataserviceforapps").ConnectionId
    # By URL: a recreated Dev keeps its URL but gets a new id.
    $devEnvId = (@(txc env list --profile $devProfile --format json | Out-String | ConvertFrom-Json) |
        Where-Object { "$($_.environmentUrl)".TrimEnd('/') -eq "$devUrl".TrimEnd('/') } | Select-Object -First 1).environmentId
    if (-not $devEnvId) { Write-Err "Could not find the environment id of $devUrl"; exit 1 }
    # pa prints status lines around the JSON; the connection's id is all that matters here.
    $devConnections = pa connection list --environment-id $devEnvId --json | Out-String
    if ($LASTEXITCODE -ne 0) { Write-Err "Could not list the connections in Dev"; exit 1 }
    $saved = @(gh secret list -R $repo --json name --jq '.[].name')
    if ($LASTEXITCODE -ne 0) { Write-Err "Could not list the GitHub secrets of $repo"; exit 1 }
    $env:AZURE_CLIENT_ID = $appId
    $env:AZURE_TENANT_ID = Get-LabValue 'tenantId'
    $env:DATAVERSE_CLIENT_SECRET = $null
    if (-not $devConnections.Contains($dataverseId) -or $saved -notcontains "DATAVERSE_CLIENT_SECRET") {
        # --append: the app's other secrets keep working.
        $secret = az ad app credential reset --id $appId --append --display-name "Dataverse connections" --years 1 --query password -o tsv
        if ($LASTEXITCODE -ne 0 -or -not $secret) { Write-Err "Could not create a client secret for the deployment app"; exit 1 }
        # Over standard input, so it shows up in no command line.
        $secret | gh secret set DATAVERSE_CLIENT_SECRET -R $repo
        if ($LASTEXITCODE -ne 0) { Write-Err "Could not save DATAVERSE_CLIENT_SECRET on GitHub"; exit 1 }
        $env:DATAVERSE_CLIENT_SECRET = $secret
        Write-Ok "New client secret for the deployment app, saved on GitHub as DATAVERSE_CLIENT_SECRET (valid for a year)"
        # Entra takes a moment to accept a new secret everywhere.
        Start-Sleep 30
    }

    # The flows' Dataverse steps run as the app, so Dev has to know it. CP05 added it to Test.
    txc env service-principal get --service-principal $appId --profile $devProfile --format json 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        txc env service-principal create --service-principal $appId --role "System Administrator" --profile $devProfile
        if ($LASTEXITCODE -ne 0) { Write-Err "Could not add the deployment app to Dev"; exit 1 }
    }
    Write-Ok "The deployment app is in Dev"

    # ── The Teams webhook ─────────────────────────────────────────────────────────────────
    if ($env:TEAMS_WEBHOOK_URL) {
        $env:TEAMS_WEBHOOK_URL | gh secret set TEAMS_WEBHOOK_URL -R $repo
        if ($LASTEXITCODE -ne 0) { Write-Err "Could not save TEAMS_WEBHOOK_URL on GitHub"; exit 1 }
        Write-Ok "Teams webhook saved on GitHub as TEAMS_WEBHOOK_URL"
    } elseif ($saved -notcontains "TEAMS_WEBHOOK_URL") {
        Write-Info "No Teams webhook yet, so the flow sends no message. To get messages, once and by hand:"
        Write-Info "  1. In Teams, open Workflows and create one from 'Send webhook alerts to a channel' (or a chat)."
        Write-Info "  2. Copy its URL. Treat it like a password: whoever has it can post there."
        Write-Info "  3. Save it as TEAMS_WEBHOOK_URL at https://github.com/$repo/settings/secrets/actions/new"
        Write-Info "  Each deployment from then on takes it along."
    }

    # ── Deploy to Dev and check ───────────────────────────────────────────────────────────
    Write-Info "Deploying the package to Dev ($devUrl) with its dev settings..."
    txc env pkg import "src/Packages.Main/bin/Debug/Packages.Main.pdpkg.zip" --settings "DeploymentSettings=dev" --profile $devProfile
    if ($LASTEXITCODE -ne 0) { Write-Err "Package import to Dev failed"; exit 1 }

    # Compare what Dev holds now with what the file says.
    foreach ($expected in $settings.ConnectionReferences) {
        $row = @(txc env data query odata connectionreferences --filter "connectionreferencelogicalname eq '$($expected.LogicalName)'" `
            --select connectionid --profile $devProfile --format json | Out-String | ConvertFrom-Json)[0]
        if ($row.connectionid -ne $expected.ConnectionId) { Write-Err "$($expected.LogicalName) is bound to '$($row.connectionid)', not $($expected.ConnectionId)"; exit 1 }
        Write-Ok "$($expected.LogicalName) is bound to $($row.connectionid)"
    }
    if ($env:TEAMS_WEBHOOK_URL) {
        $row = @(txc env data query odata environmentvariablevalues --filter "EnvironmentVariableDefinitionId/schemaname eq '$WebhookVariable'" `
            --select value --profile $devProfile --format json | Out-String | ConvertFrom-Json)[0]
        # Compared, never printed.
        if ($row.value -ne $env:TEAMS_WEBHOOK_URL) { Write-Err "$WebhookVariable does not hold the webhook's URL"; exit 1 }
        Write-Ok "$WebhookVariable holds the webhook's URL"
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
The package now carries each environment's connections and environment variable values, creates the connections that are missing, and assigns everything while it deploys. Nobody opens Test to bind or share anything. The files are standard deployment settings files; the runtime setting DeploymentSettings picks the environment.

Only connections that need no person stay. The Teams connection needs a person's sign-in, so the enrichproducts flow posts to a Teams webhook instead.

## Changes
- enrichproducts: post to the webhook in the lab_teamswebhookurl environment variable, or skip the message when it has no value; remove the lab_sharedteams connection reference
- add the settings files for Dev and Test, with a fixed id for each connection
- Packages.Main: create the missing connections under those ids, Dataverse signed in as the deployment app
- Packages.Main: read the settings, take ${NAME} values from the deploying process, look up the custom connector's id, and stop before importing anything when a value is missing
- Packages.Main: import a solution that has settings even when its version is unchanged, and turn on the flows that ship turned on
- build.yml and deploy.yml: deploy the custom connector, then import the package with DeploymentSettings=test; keep the log of a failed deployment
## Testing
- dotnet build --nologo --verbosity quiet passes from the repository root
- Dev: the package import binds both connection references and both flows are on
'@

if (-not $env:LAB_LOCAL_MODE) {
    Write-Info "The pipeline now deploys to Test with the test settings: https://github.com/$(Get-LabValue 'repo')/actions/workflows/deploy.yml"
}

} finally { Pop-Location }
