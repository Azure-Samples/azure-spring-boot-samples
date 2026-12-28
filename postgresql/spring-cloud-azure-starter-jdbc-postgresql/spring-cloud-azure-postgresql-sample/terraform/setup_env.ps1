$role = $env:AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME
if ($null -eq $role) { $role = "spring_sample" }
if (-not $role -or [Text.Encoding]::UTF8.GetByteCount($role) -gt 63) {
    throw "Set AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME to a role name of 1 to 63 UTF-8 bytes."
}

$server = terraform -chdir=terraform output -raw azure_postgresql_server_name
if ($LASTEXITCODE -ne 0 -or -not $server) { throw "Missing PostgreSQL server output." }
$database = terraform -chdir=terraform output -raw azure_postgresql_server_database_name
if ($LASTEXITCODE -ne 0 -or -not $database) { throw "Missing PostgreSQL database output." }
$env:AZ_DATABASE_SERVER_NAME = $server
$env:AZ_DATABASE_NAME = $database
$env:AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME = $role

echo AZ_DATABASE_SERVER_NAME=$env:AZ_DATABASE_SERVER_NAME
echo AZ_DATABASE_NAME=$env:AZ_DATABASE_NAME
echo AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME=$env:AZ_POSTGRESQL_AD_NON_ADMIN_USERNAME
