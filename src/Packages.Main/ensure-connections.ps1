#!/usr/bin/env pwsh
#
# Creates the connections that a package's deployment settings name, where they are missing.
#
# Each environment's settings file fixes the id of every connection. The id is picked by us, not by
# Power Platform, so running this again finds the same connections instead of adding more, and a new
# environment gets them without anyone opening it. deploy.yml runs it right before the package import.
#
# It creates connections that need no person:
#   - a connector without a sign-in, such as the lab's Open Food Facts connector;
#   - Microsoft Dataverse, signed in as the deployment app. That takes AZURE_CLIENT_ID,
#     AZURE_TENANT_ID and DATAVERSE_CLIENT_SECRET in the environment. With a secret at hand, an
#     existing connection is updated, so a new secret takes effect with the next deployment.
#
# Uses the Azure CLI's sign-in: yours, or the deployment app's in the pipeline. Whoever runs it owns
# the connections it creates, and may use them.
#
# Run:  ensure-connections.ps1 -Package Packages.Main.pdpkg.zip -Settings test -Url https://org.crm.dynamics.com
#       -CheckOnly creates nothing and prints the connector of each missing connection.
# ──────────────────────────────────────────────────────────────────────────────────────────
param(
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$Settings,
    [Parameter(Mandatory)][string]$Url,
    [switch]$CheckOnly
)
$ErrorActionPreference = "Stop"
$Url = $Url.TrimEnd('/')
$dataverseConnector = "shared_commondataserviceforapps"

function Get-AuthHeader {
    param([string]$Resource)
    $token = az account get-access-token --resource $Resource --query accessToken -o tsv
    if ($LASTEXITCODE -ne 0 -or -not $token) { throw "The Azure CLI gave no token for $Resource" }
    return @{ Authorization = "Bearer $token"; Accept = "application/json" }
}

# ── What the package needs ────────────────────────────────────────────────────────────────
$references = @()
$zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $Package).Path)
try {
    $files = @($zip.Entries | Where-Object { $_.FullName -like "PkgAssets/DeploymentSettings/$Settings/*.json" })
    if (-not $files) { throw "The package has no deployment settings for '$Settings'." }
    foreach ($file in $files) {
        $reader = [System.IO.StreamReader]::new($file.Open())
        try { $references += ($reader.ReadToEnd() | ConvertFrom-Json).ConnectionReferences } finally { $reader.Dispose() }
    }
} finally { $zip.Dispose() }

$blank = @($references | Where-Object { -not $_.ConnectionId -or -not $_.ConnectorId })
if ($blank) { throw "No ConnectionId or ConnectorId in the '$Settings' settings for: $($blank.LogicalName -join ', ')" }

# ── What the environment has ──────────────────────────────────────────────────────────────
$dataverse = Get-AuthHeader $Url
$powerApps = Get-AuthHeader "https://service.powerapps.com/"
$api = "$Url/api/data/v9.2"
$environmentId = (Invoke-RestMethod "$api/RetrieveCurrentOrganization(AccessType=Microsoft.Dynamics.CRM.EndpointAccessType'Default')" -Headers $dataverse).Detail.EnvironmentId

foreach ($reference in $references) {
    $connector = $reference.ConnectorId.Split('/')[-1]
    if (-not $connector.StartsWith("shared_")) {
        # A custom connector: the file has its name, the environment its id.
        $found = (Invoke-RestMethod "$api/connectors?`$select=connectorinternalid&`$filter=name eq '$connector'" -Headers $dataverse).value
        if (-not $found) { throw "The custom connector $connector is not in $Url. Import the solution that has it first." }
        $connector = $found[0].connectorinternalid
    }
    $uri = "https://api.powerapps.com/providers/Microsoft.PowerApps/apis/$connector/connections/$($reference.ConnectionId)" +
        "?api-version=2020-06-01&`$filter=environment eq '$environmentId'"

    $connection = Invoke-RestMethod $uri -Headers $powerApps -SkipHttpErrorCheck -StatusCodeVariable status
    if ($status -notin 200, 404) { throw "Looking up the connection for $($reference.LogicalName) failed ($status): $($connection | ConvertTo-Json -Depth 5 -Compress)" }
    $exists = $status -eq 200

    if ($CheckOnly) {
        if (-not $exists) { $connector }
        continue
    }

    $isDataverse = $connector -eq $dataverseConnector
    if (-not $exists -or ($isDataverse -and $env:DATAVERSE_CLIENT_SECRET)) {
        $parameters = @{}
        if ($isDataverse) {
            foreach ($name in "AZURE_CLIENT_ID", "AZURE_TENANT_ID", "DATAVERSE_CLIENT_SECRET") {
                if (-not [Environment]::GetEnvironmentVariable($name)) { throw "$($reference.LogicalName) has no connection yet, and creating one takes $name." }
            }
            $parameters = @{
                "token:TenantId"     = $env:AZURE_TENANT_ID
                "token:clientId"     = $env:AZURE_CLIENT_ID
                "token:clientSecret" = $env:DATAVERSE_CLIENT_SECRET
                "token:grantType"    = "client_credentials"
            }
        }
        $body = @{ properties = @{
            displayName          = "$($reference.LogicalName) (package)"
            environment          = @{ id = "/providers/Microsoft.PowerApps/environments/$environmentId"; name = $environmentId }
            connectionParameters = $parameters
        } } | ConvertTo-Json -Depth 5
        $connection = Invoke-RestMethod $uri -Method Put -Headers $powerApps -ContentType "application/json" -Body $body
    }

    $problem = @($connection.properties.statuses | Where-Object { $_.status -ne "Connected" })[0]
    if ($problem) {
        throw "The connection $($reference.ConnectionId) for $($reference.LogicalName) is not connected: $($problem.error.message ?? $problem.status). If the connector needs a person to sign in, a pipeline can't create the connection."
    }
    Write-Host "  ✓ $($reference.LogicalName): $($exists ? 'connection is there' : 'connection created') ($($reference.ConnectionId))" -ForegroundColor Green
}

