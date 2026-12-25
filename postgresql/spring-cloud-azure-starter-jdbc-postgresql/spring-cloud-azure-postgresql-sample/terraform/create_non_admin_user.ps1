if (-not (Get-Command psql -ErrorAction SilentlyContinue)) {
    throw "psql not found. Install the PostgreSQL client and add it to PATH."
}

$role = $env:AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME
if ($null -eq $role) { $role = "spring_sample" }
if (-not $role -or [Text.Encoding]::UTF8.GetByteCount($role) -gt 63) {
    throw "Set AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME to a role name of 1 to 63 UTF-8 bytes."
}

$adminUsername = terraform -chdir=terraform output -raw aad_admin_user_name
if ($LASTEXITCODE -ne 0 -or -not $adminUsername) { throw "Missing PostgreSQL administrator output." }
$server = terraform -chdir=terraform output -raw azure_postgresql_server_name
if ($LASTEXITCODE -ne 0 -or -not $server) { throw "Missing PostgreSQL server output." }
$resourceGroup = terraform -chdir=terraform output -raw resource_group_name
if ($LASTEXITCODE -ne 0 -or -not $resourceGroup) { throw "Missing PostgreSQL resource group output." }

$tenant = az postgres flexible-server show -g $resourceGroup -n $server --query authConfig.tenantId -o tsv
if ($LASTEXITCODE -ne 0 -or -not $tenant) { throw "Unable to determine the PostgreSQL server's Entra tenant." }
$cliTenant = az account show --query tenantId -o tsv
if ($LASTEXITCODE -ne 0 -or $tenant -ne $cliTenant) {
    throw "Sign in to Azure CLI in the PostgreSQL server's Entra tenant."
}
$objectId = az ad signed-in-user show --query id -o tsv
if ($LASTEXITCODE -ne 0 -or $objectId -notmatch '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') {
    throw "Azure CLI did not return a valid Entra user object ID."
}

$token = az account get-access-token --resource-type oss-rdbms --output tsv --query accessToken
if ($LASTEXITCODE -ne 0 -or -not $token) { throw "Unable to obtain a PostgreSQL access token from Azure CLI." }
$clientEnvironment = @{
    AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME = $role
    SAMPLE_ENTRA_OBJECT_ID = $objectId
    SAMPLE_ENTRA_TENANT_ID = $tenant
    PGPASSWORD = $token
    PGSSLMODE = "verify-full"
    PGSSLROOTCERT = if ($env:PGSSLROOTCERT) { $env:PGSSLROOTCERT } else { "system" }
    PGCONNECT_TIMEOUT = "10"
    PGCLIENTENCODING = "UTF8"
}
$previousEnvironment = @{}
try {
    foreach ($name in $clientEnvironment.Keys) {
        $previousEnvironment[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, $clientEnvironment[$name])
    }
    psql -X --no-password -v ON_ERROR_STOP=1 -h "$server.postgres.database.azure.com" `
        -U $adminUsername -d postgres -p 5432 -f terraform/postgresql_create_user.sql
    if ($LASTEXITCODE -ne 0) { throw "PostgreSQL role initialization failed (psql exit $LASTEXITCODE)." }
} finally {
    foreach ($name in $previousEnvironment.Keys) {
        if ($null -eq $previousEnvironment[$name]) {
            Remove-Item -LiteralPath "Env:$name"
        } else {
            [Environment]::SetEnvironmentVariable($name, $previousEnvironment[$name])
        }
    }
    $clientEnvironment.Clear()
    $token = $null
}
